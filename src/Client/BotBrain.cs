using Godot;
using Mundo.Shared;

namespace Mundo.Client;

/// <summary>
/// Jugador automatico (--bot): aldea, muelle, chapuzon, nado hasta la isla y vuelta.
/// Sirve para ver gente en el mundo y para medir cuantos jugadores aguanta el servidor.
/// </summary>
public class BotBrain
{
	private static readonly Vector2[] Route =
		{ new(-20, 18), new(-6, 13), new(1.5f, 8), new(19, 8), new(24, 6), new(38, 2), new(45, 1), new(36, 20), new(22, 26), new(2, 27), new(-8, 22), new(-20, 18), new(-31, 17) };

	private int _target;
	private int _ticks, _stuck, _pause;
	private float _yaw = -Mathf.Pi / 2;
	private readonly int _delay = (int)(GD.Randi() % 240);

	public PlayerInput Think(PlayerMotor m)
	{
		var input = new PlayerInput { Yaw = _yaw };
		if (_ticks++ < _delay) return input;

		var to = Route[_target] - new Vector2(m.GlobalPosition.X, m.GlobalPosition.Z);
		if (_pause > 0) { _pause--; return input; }
		if (to.Length() < 1.3f)
		{
			_target = (_target + 1) % Route.Length;
			if (m.Grounded && GD.Randf() < 0.4f) // se para un momento y hace algun gesto
			{
				_pause = 240 + (int)(GD.Randi() % 360);
				input.Emote = (byte)(1 + GD.Randi() % (uint)Emotes.All.Length);
			}
			return input;
		}

		_yaw = Mathf.RotateToward(_yaw, Mathf.Atan2(-to.X, -to.Y), 4f * Protocol.Dt);
		input.Yaw = _yaw;
		input.MoveZ = 1;
		if (new Vector2(m.Velocity.X, m.Velocity.Z).Length() < 0.8f) _stuck++; else _stuck = 0;
		if (!m.Swimming && (_ticks % 170 < 4 || _stuck > 20 && _stuck % 30 < 4)) input.Buttons |= InputButtons.Jump;
		if (_stuck > 90) { input.MoveX = 1; if (_stuck > 150) _stuck = 0; }
		if (m.Swimming) // bucea un rato y vuelve a subir
		{
			bool deep = Terrain.HeightAt(m.GlobalPosition.X, m.GlobalPosition.Z) < -5;
			if (deep && _ticks % 420 < 200) input.Buttons |= InputButtons.Down;
			else if (WaterVolume.DepthAt(m.GlobalPosition) > PlayerMotor.FloatDepth + 0.3f) input.Buttons |= InputButtons.Jump;
		}
		return input;
	}
}
