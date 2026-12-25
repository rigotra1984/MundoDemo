using Godot;

namespace Mundo.Client;

/// <summary>Hace temblar una luz como si fuera fuego.</summary>
public partial class Flicker : OmniLight3D
{
	private float _energy, _time;

	public override void _Ready()
	{
		_energy = LightEnergy;
		_time = GD.Randf() * 50;
	}

	public override void _Process(double delta)
	{
		_time += (float)delta;
		LightEnergy = _energy * (1 + 0.1f * Mathf.Sin(_time * 11) + 0.07f * Mathf.Sin(_time * 23.7f) + 0.05f * Mathf.Sin(_time * 5.3f));
	}
}
