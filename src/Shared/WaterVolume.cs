using System.Collections.Generic;
using Godot;

namespace Mundo.Shared;

/// <summary>
/// Una zona de agua. El origen del nodo esta en la SUPERFICIE. Para otro lago, duplica este nodo
/// en Mundo.tscn, muevelo y cambia Size.
/// </summary>
[Tool]
public partial class WaterVolume : Node3D
{
	private static readonly List<WaterVolume> All = new();

	/// <summary>Ancho (X), profundidad (Y) y largo (Z) en metros.</summary>
	[Export] public Vector3 Size { get; set; } = new(40, 10, 40);

	public override void _EnterTree() => All.Add(this);
	public override void _ExitTree() => All.Remove(this);

	public override void _Ready()
	{
		if (DisplayServer.GetName() == "headless") return; // el servidor no dibuja
		AddChild(new MeshInstance3D
		{
			Mesh = new PlaneMesh
			{
				Size = new Vector2(Size.X, Size.Z),
				SubdivideWidth = (int)(Size.X / 1.5f), SubdivideDepth = (int)(Size.Z / 1.5f),
				Material = new ShaderMaterial { Shader = GD.Load<Shader>("res://shaders/agua.gdshader") },
			},
			CastShadow = GeometryInstance3D.ShadowCastingSetting.Off,
		});
	}

	/// <summary>Metros de agua por encima de un punto. Negativo o -999 si esta fuera del agua.</summary>
	public static float DepthAt(Vector3 p)
	{
		foreach (var w in All)
		{
			var d = p - w.GlobalPosition;
			if (Mathf.Abs(d.X) <= w.Size.X / 2 && Mathf.Abs(d.Z) <= w.Size.Z / 2 && d.Y > -w.Size.Y) return -d.Y;
		}
		return -999f;
	}
}
