using System.Collections.Generic;
using Godot;
using Mundo.Shared;

namespace Mundo.Client;

/// <summary>
/// Otro jugador. No se predice: se dibuja 100 ms en el pasado, interpolando entre dos fotos del
/// servidor. Asi se ve fluido aunque los datos lleguen solo 20 veces por segundo.
/// </summary>
public partial class RemotePlayer : Node3D
{
    private readonly CharacterVisual _visual = new();
    private readonly List<(double Time, RemoteState State)> _buffer = new();
    private float _verticalSpeed;

    public void Setup(CharacterData c)
    {
        AddChild(_visual);
        _visual.Apply(c, showName: true);
        Visible = false; // hasta recibir la primera posicion
    }

    public void Push(double time, RemoteState s)
    {
        // Si estuvo fuera de alcance, no lo arrastres desde donde estaba.
        if (_buffer.Count > 0 && time - _buffer[^1].Time > 1) _buffer.Clear();
        _buffer.Add((time, s));
        if (_buffer.Count > 40) _buffer.RemoveAt(0);
    }

    public void Render(double time, float delta)
    {
        while (_buffer.Count > 2 && _buffer[1].Time <= time) _buffer.RemoveAt(0);
        Visible = _buffer.Count > 0 && time - _buffer[^1].Time < 1.5; // sin noticias: esta lejos
        if (!Visible) return;

        var (t0, a) = _buffer[0];
        var (t1, b) = _buffer.Count > 1 ? _buffer[1] : _buffer[0];
        float f = t1 > t0 ? Mathf.Clamp((float)((time - t0) / (t1 - t0)), 0, 1) : 1;
        var pos = a.Position.Lerp(b.Position, f);
        if (delta > 0) _verticalSpeed = Mathf.Lerp(_verticalSpeed, Mathf.Clamp((pos.Y - GlobalPosition.Y) / delta, -6, 6), 0.2f);
        GlobalPosition = pos;
        _visual.Rotation = new Vector3(0, Mathf.LerpAngle(a.Yaw, b.Yaw, f), 0);
        _visual.Play(f < 0.5f ? a.Anim : b.Anim);
        _visual.Animate(delta);
        _visual.UpdateTilt(0, _verticalSpeed, delta);
    }
}
