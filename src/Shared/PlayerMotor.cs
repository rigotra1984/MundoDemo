using System.IO;
using Godot;

namespace Mundo.Shared;

public enum MoveAnim : byte { Idle, Walk, Run, Back, StrafeLeft, StrafeRight, Air, SwimIdle, Swim,
    Wave, Dance, Scratch, Cheer, Sit, Stretch, Bow, Clap }

/// <summary>Todo lo necesario para reanudar la simulacion desde un punto exacto.</summary>
public struct MotorState
{
    public Vector3 Position, Velocity;
    public bool Grounded, Swimming, JumpHeld;

    public readonly void Write(BinaryWriter w)
    {
        w.Write(Position.X); w.Write(Position.Y); w.Write(Position.Z);
        w.Write(Velocity.X); w.Write(Velocity.Y); w.Write(Velocity.Z);
        w.Write((byte)((Grounded ? 1 : 0) | (Swimming ? 2 : 0) | (JumpHeld ? 4 : 0)));
    }

    public static MotorState Read(BinaryReader r)
    {
        var s = new MotorState
        {
            Position = new Vector3(r.ReadSingle(), r.ReadSingle(), r.ReadSingle()),
            Velocity = new Vector3(r.ReadSingle(), r.ReadSingle(), r.ReadSingle()),
        };
        byte f = r.ReadByte();
        s.Grounded = (f & 1) != 0; s.Swimming = (f & 2) != 0; s.JumpHeld = (f & 4) != 0;
        return s;
    }
}

/// <summary>
/// La fisica del personaje: caminar, saltar y nadar. Es EL MISMO codigo en cliente y servidor.
/// El servidor lo ejecuta para decidir la verdad; el cliente, para predecirla sin esperar.
/// Regla de oro: Simulate() solo puede depender del estado, del input y del mapa.
/// </summary>
public partial class PlayerMotor : CharacterBody3D
{
    // --- Numeros para ajustar la sensacion del juego ---
    public const float RunSpeed = 7f;
    public const float WalkSpeed = 2.6f;
    public const float BackSpeed = 4.2f;
    public const float SwimSpeed = 4.8f;
    public const float SwimBackSpeed = 2.6f;
    public const float JumpSpeed = 8.4f;
    public const float SurfaceJumpSpeed = 7f;
    public const float Gravity = 22f;
    public const float MaxFall = 40f;

    // Profundidad medida desde los pies hasta la superficie del agua.
    public const float FloatDepth = 1.2f;      // donde flotas
    public const float SwimEnterDepth = 1.25f; // empiezas a nadar
    public const float SwimExitDepth = 1.05f;  // vuelves a hacer pie

    public const float BodyHeight = 1.75f, BodyRadius = 0.38f;

    public float Yaw { get; private set; }
    public float Pitch { get; private set; }
    public bool Grounded { get; private set; }
    public bool Swimming { get; private set; }
    public MoveAnim Anim { get; private set; }

    private bool _jumpHeld;
    private int _airTicks;
    private MoveAnim _emote;
    private int _emoteTicks; // lo que le queda al gesto; a cero, no hay ninguno

    public override void _Ready()
    {
        AddChild(new CollisionShape3D
        {
            Shape = new CapsuleShape3D { Radius = BodyRadius, Height = BodyHeight },
            Position = Vector3.Up * (BodyHeight / 2),
        });
        CollisionLayer = 2; // los jugadores estan en la capa 2...
        CollisionMask = 1;  // ...y solo chocan con el mundo (capa 1), no entre ellos
        FloorMaxAngle = Mathf.DegToRad(48);
        FloorSnapLength = 0; // el pegado al suelo lo hacemos nosotros, ver el final de Simulate
    }

    public MotorState Capture() => new()
    {
        Position = GlobalPosition, Velocity = Velocity,
        Grounded = Grounded, Swimming = Swimming, JumpHeld = _jumpHeld,
    };

    public void Restore(in MotorState s)
    {
        GlobalPosition = s.Position;
        Velocity = s.Velocity;
        Grounded = s.Grounded;
        Swimming = s.Swimming;
        _jumpHeld = s.JumpHeld;
    }

    public void Face(float yaw) => Yaw = yaw;

    /// <summary>Avanza un tick. Llamar solo desde _PhysicsProcess.</summary>
    public void Simulate(in PlayerInput input)
    {
        Yaw = input.Yaw;
        Pitch = input.Pitch;
        bool jumpHeld = input.Has(InputButtons.Jump);
        bool jumpPressed = jumpHeld && !_jumpHeld;
        _jumpHeld = jumpHeld;

        float depth = WaterVolume.DepthAt(GlobalPosition);
        if (Swimming)
        {
            if (depth < SwimExitDepth) Swimming = false;
        }
        else if (depth > SwimEnterDepth && Velocity.Y <= 0) Swimming = true;

        bool jumped = false;
        if (Swimming) jumped = SwimStep(input, depth, jumpPressed);
        else jumped = GroundStep(input, depth, jumpPressed);

        bool wasGrounded = Grounded;
        MoveAndSlide();

        // Al bajar una cuesta, pega los pies al suelo en vez de salir volando.
        if (wasGrounded && !jumped && !Swimming && !IsOnFloor())
        {
            FloorSnapLength = 0.35f;
            ApplyFloorSnap();
            FloorSnapLength = 0;
        }
        Grounded = IsOnFloor() && !Swimming;
        _airTicks = Grounded || Swimming ? 0 : _airTicks + 1;
        UpdateEmote(input, jumped);
        Anim = _emoteTicks > 0 ? _emote : PickAnim(input);
    }

    // Un gesto no mueve al personaje: solo cambia como se le ve. Cualquier movimiento lo corta.
    private void UpdateEmote(in PlayerInput input, bool jumped)
    {
        if (_emoteTicks > 0) _emoteTicks--;
        if (input.Emote > 0)
        {
            var e = Emotes.All[input.Emote - 1];
            (_emote, _emoteTicks) = (e.Anim, e.Seconds > 0 ? (int)(e.Seconds * Protocol.TickRate) : int.MaxValue);
        }
        if (input.MoveX != 0 || input.MoveZ != 0 || jumped || Swimming || _airTicks > 8) _emoteTicks = 0;
    }

    private bool GroundStep(in PlayerInput input, float depth, bool jumpPressed)
    {
        var basis = new Basis(Vector3.Up, Yaw);
        var wish = basis * new Vector3(input.MoveX, 0, -input.MoveZ);
        if (wish.LengthSquared() > 1) wish = wish.Normalized();

        float speed = input.Has(InputButtons.Walk) ? WalkSpeed : input.MoveZ < 0 ? BackSpeed : RunSpeed;
        if (depth > 0.45f) speed *= 0.7f; // vadear es mas lento

        // En el suelo respondes al instante; en el aire casi conservas la inercia.
        float accel = Grounded ? 70f : 9f;
        var horizontal = new Vector3(Velocity.X, 0, Velocity.Z);
        if (Grounded || wish != Vector3.Zero)
            horizontal = horizontal.MoveToward(wish * speed, accel * Protocol.Dt);

        float vy = Velocity.Y;
        bool jumped = false;
        if (Grounded)
        {
            vy = 0;
            if (jumpPressed) { vy = JumpSpeed; jumped = true; }
        }
        else vy = Mathf.Max(vy - Gravity * Protocol.Dt, -MaxFall);

        Velocity = new Vector3(horizontal.X, vy, horizontal.Z);
        return jumped;
    }

    private bool SwimStep(in PlayerInput input, float depth, bool jumpPressed)
    {
        bool atSurface = depth < FloatDepth + 0.4f;

        // Espacio en la superficie: salto fuera del agua.
        if (jumpPressed && depth < FloatDepth + 0.15f)
        {
            Velocity = new Vector3(Velocity.X, SurfaceJumpSpeed, Velocity.Z);
            Swimming = false;
            return true;
        }

        // En la superficie hay que mirar claramente hacia abajo para sumergirse.
        float pitch = atSurface && Pitch > -0.45f ? 0 : Pitch;
        var basis = new Basis(Vector3.Up, Yaw) * new Basis(Vector3.Right, pitch);
        var wish = basis * new Vector3(input.MoveX, 0, -input.MoveZ);
        if (input.Has(InputButtons.Jump)) wish.Y += 1;
        if (input.Has(InputButtons.Down)) wish.Y -= 1;
        if (wish.LengthSquared() > 1) wish = wish.Normalized();

        float speed = input.MoveZ < 0 ? SwimBackSpeed : SwimSpeed;
        float accel = Velocity.LengthSquared() > 49 ? 45f : 14f; // el agua frena una caida fuerte
        var v = Velocity.MoveToward(wish * speed, accel * Protocol.Dt);

        // Flotar: cerca de la superficie, el agua te lleva a tu nivel de flotacion.
        if (atSurface && Mathf.Abs(wish.Y) < 0.05f)
            v.Y = Mathf.MoveToward(v.Y, (depth - FloatDepth) * 4f, 30f * Protocol.Dt);

        // Nadando no puedes subir por encima de la superficie.
        float maxRise = Mathf.Max((depth - FloatDepth) / Protocol.Dt, -0.5f);
        v.Y = Mathf.Min(v.Y, maxRise);
        Velocity = v;
        return false;
    }

    private MoveAnim PickAnim(in PlayerInput i)
    {
        bool moving = i.MoveX != 0 || i.MoveZ != 0;
        if (Swimming) return moving || i.Has(InputButtons.Jump | InputButtons.Down) && Mathf.Abs(Velocity.Y) > 1 ? MoveAnim.Swim : MoveAnim.SwimIdle;
        if (_airTicks > 8 || !Grounded && Velocity.Y > 2) return MoveAnim.Air;
        if (!moving) return MoveAnim.Idle;
        if (i.MoveZ < 0) return MoveAnim.Back;
        if (i.Has(InputButtons.Walk)) return MoveAnim.Walk;
        if (i.MoveZ == 0) return i.MoveX < 0 ? MoveAnim.StrafeLeft : MoveAnim.StrafeRight;
        return MoveAnim.Run;
    }
}
