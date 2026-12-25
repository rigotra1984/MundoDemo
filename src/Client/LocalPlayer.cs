using System;
using System.Collections.Generic;
using Godot;
using Mundo.Shared;

namespace Mundo.Client;

/// <summary>
/// Tu personaje. Predice el movimiento al instante y, cuando llega la respuesta del servidor,
/// comprueba si acerto. Si no, vuelve al estado del servidor y repite los inputs pendientes.
/// </summary>
public partial class LocalPlayer : Node3D
{
    private const float ErrorTolerance = 0.02f; // metros
    private const float TurnSpeed = 3.1f;
    private const float PadTurnSpeed = 14f; // con el mando el personaje se gira hacia donde apunta el stick
    private const int InputsPerPacket = 4;

    public PlayerMotor Motor { get; } = new() { Name = "Motor", TopLevel = true };
    public CharacterVisual Visual { get; } = new() { Name = "Visual" };
    public int Corrections { get; private set; }
    /// <summary>Si se asigna (modo --bot), decide los inputs en lugar del teclado o el mando.</summary>
    public Func<PlayerMotor, PlayerInput>? Brain { get; set; }

    private readonly NetApi _net;
    private readonly FollowCamera _camera;
    private readonly List<PlayerInput> _pending = new();
    private readonly List<MotorState> _predicted = new(); // estado tras cada input pendiente
    private Snapshot? _snapshot;
    private uint _seq;
    private byte _emote; // gesto pedido que aun no ha salido en un input
    private float _yaw;
    private bool _padWalk;       // stick a medio recorrido: caminar despacio
    private bool _waitRelease;   // el boton que cerro un menu no debe hacer saltar ni bucear
    private Vector3 _previous, _smoothError;

    public LocalPlayer(NetApi net, FollowCamera camera) { _net = net; _camera = camera; }

    public void Spawn(CharacterData c, Vector3 position, float yaw)
    {
        AddChild(Motor);
        AddChild(Visual);
        Visual.Apply(c, showName: true);
        Motor.Restore(new MotorState { Position = position + Vector3.Up * 0.05f });
        Motor.Face(yaw);
        _yaw = _camera.Yaw = yaw;
        _previous = Motor.GlobalPosition;
    }

    /// <summary>Pide un gesto: posicion en Emotes.All.</summary>
    public void Emote(int index) => _emote = (byte)(index + 1);

    public void Receive(Snapshot s) => _snapshot = s;

    public override void _PhysicsProcess(double delta)
    {
        Reconcile();

        var input = Brain?.Invoke(Motor) ?? ReadControls();
        input.Seq = ++_seq;
        if (_emote > 0) (input.Emote, _emote) = (_emote, 0);
        _yaw = input.Yaw;

        _previous = Motor.GlobalPosition;
        Motor.Simulate(input);
        _pending.Add(input);
        _predicted.Add(Motor.Capture());
        if (_pending.Count > 240) { _pending.RemoveAt(0); _predicted.RemoveAt(0); }

        _net.SendInput(PlayerInput.Pack(_pending, InputsPerPacket));
    }

    private void Reconcile()
    {
        if (_snapshot is not { } s) return;
        _snapshot = null;

        int done = _pending.FindLastIndex(p => p.Seq <= s.AckSeq) + 1;
        if (done == 0) return; // nada nuevo confirmado
        var mine = _predicted[done - 1];
        _pending.RemoveRange(0, done);
        _predicted.RemoveRange(0, done);

        bool ok = mine.Position.DistanceTo(s.Self.Position) < ErrorTolerance
            && mine.Swimming == s.Self.Swimming && mine.Velocity.DistanceTo(s.Self.Velocity) < 0.2f;
        if (ok) return;

        // El servidor manda: volver a su estado y rehacer lo que aun no ha visto.
        Corrections++;
        var before = Motor.GlobalPosition;
        Motor.Restore(s.Self);
        for (int i = 0; i < _pending.Count; i++)
        {
            Motor.Simulate(_pending[i]);
            _predicted[i] = Motor.Capture();
        }
        // El salto se reparte en unas decimas de segundo para que no se note.
        _smoothError += before - Motor.GlobalPosition;
        if (_smoothError.Length() > 4) _smoothError = Vector3.Zero;
    }

    private PlayerInput ReadControls()
    {
        var input = new PlayerInput { Yaw = _yaw };
        if (!_camera.Enabled) { _waitRelease = true; return input; }

        bool jump = Input.IsActionPressed("jump"), dive = Input.IsActionPressed("dive");
        if (!jump && !dive) _waitRelease = false;
        if (jump && !_waitRelease) input.Buttons |= InputButtons.Jump;
        if (dive && !_waitRelease) input.Buttons |= InputButtons.Down;
        if (Input.IsActionPressed("walk")) input.Buttons |= InputButtons.Walk;

        var stick = Controls.MoveStick;
        if (stick != Vector2.Zero) ReadStick(ref input, stick); else ReadKeys(ref input);
        return input;
    }

    /// <summary>
    /// Mando: el personaje mira hacia donde apunta el stick, visto desde la camara, y avanza.
    /// El servidor recibe lo mismo que con teclado: un rumbo y "adelante".
    /// </summary>
    private void ReadStick(ref PlayerInput input, Vector2 stick)
    {
        float angle = Mathf.Atan2(-stick.X, stick.Y); // 0 = adelante, positivo = izquierda
        float wanted = _camera.Yaw + angle;
        input.Yaw = Mathf.Wrap(Mathf.RotateToward(_yaw, wanted, PadTurnSpeed * Protocol.Dt), -Mathf.Pi, Mathf.Pi);
        input.Pitch = _camera.Pitch * Mathf.Cos(angle); // al nadar, adelante es hacia donde mira la camara
        input.MoveZ = 1;
        // Dos umbrales, para que no alterne entre andar y correr con el stick justo en medio.
        _padWalk = stick.Length() < (_padWalk ? 0.65f : 0.5f);
        if (_padWalk) input.Buttons |= InputButtons.Walk;
    }

    private void ReadKeys(ref PlayerInput input)
    {
        int turn = (Input.IsActionPressed("turn_right") ? 1 : 0) - (Input.IsActionPressed("turn_left") ? 1 : 0);
        int side = (Input.IsActionPressed("strafe_right") ? 1 : 0) - (Input.IsActionPressed("strafe_left") ? 1 : 0);
        int ahead = (Input.IsActionPressed("forward") ? 1 : 0) - (Input.IsActionPressed("back") ? 1 : 0);
        if (_camera.Steering && _camera.Orbiting) ahead = 1; // los dos botones del raton: avanzar

        if (_camera.Steering)
        {
            side = Math.Clamp(side + turn, -1, 1); // con el raton girando, A y D pasan a ser paso lateral
            input.Yaw = _camera.Yaw;
            input.Pitch = _camera.Pitch;
        }
        else
        {
            float step = -turn * TurnSpeed * Protocol.Dt;
            input.Yaw = Mathf.Wrap(_yaw + step, -Mathf.Pi, Mathf.Pi);
            if (!_camera.Orbiting)
            {
                _camera.Yaw = Mathf.Wrap(_camera.Yaw + step, -Mathf.Pi, Mathf.Pi);
                if (ahead != 0 || side != 0) _camera.Yaw = Mathf.LerpAngle(_camera.Yaw, input.Yaw, 0.05f); // la camara vuelve a tu espalda
            }
        }
        input.MoveX = (sbyte)side;
        input.MoveZ = (sbyte)ahead;
    }

    public override void _Process(double delta)
    {
        float d = (float)delta;
        _smoothError *= Mathf.Exp(-12 * d);
        // La fisica va a 60 por segundo; el dibujo, a lo que de tu monitor. Se interpola entre ambos.
        float f = (float)Engine.GetPhysicsInterpolationFraction();
        GlobalPosition = _previous.Lerp(Motor.GlobalPosition, f) + _smoothError;
        Visual.Rotation = new Vector3(0, Mathf.LerpAngle(Visual.Rotation.Y, Motor.Yaw, 1 - Mathf.Exp(-25 * d)), 0);
        Visual.Play(Motor.Anim);
        Visual.Animate(d);
        Visual.UpdateTilt(0, Motor.Velocity.Y, d);
        if (Brain != null) _camera.Yaw = Mathf.LerpAngle(_camera.Yaw, Motor.Yaw, 1 - Mathf.Exp(-3 * d));
        _camera.Follow(GlobalPosition, d);
    }
}
