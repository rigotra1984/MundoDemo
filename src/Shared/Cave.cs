using System;
using System.Collections.Generic;
using Godot;

namespace Mundo.Shared;

/// <summary>
/// La cueva bajo la colina del mirador. Es un tubo que sigue una lista de estaciones (Stations):
/// cada una dice por donde pasa, a que altura esta el suelo y como es de ancha y alta.
/// Igual que Terrain, es una formula: cliente y servidor obtienen exactamente la misma cueva.
/// El hueco de la entrada lo deja Terrain, asi que este nodo tiene que quedarse en el origen.
/// </summary>
[Tool]
public partial class Cave : StaticBody3D
{
	private readonly record struct Station(float X, float Z, float Floor, float Half, float Height);
	private readonly record struct Ring(float T, Vector3 Center, Vector3 Right, float Half, float Height);

	public const float MouthX = -17.143f, MouthZ = -37.8f, MouthFloor = 3.4f;

	// Entrada, bajada, sala grande, paso estrecho y sala de la laguna.
	private static readonly Station[] Stations =
	{
		new(MouthX, -36.4f, MouthFloor + 0.08f, 2.0f, 3.6f), new(-17.2f, -40, 3.35f, 2.2f, 3.8f), new(-17.6f, -44, 2.5f, 2.5f, 3.8f),
		new(-19, -47.5f, 1.6f, 3.2f, 4.2f), new(-21, -51, 1.0f, 6.5f, 6.5f), new(-23.5f, -55, 0.8f, 7.5f, 7.5f),
		new(-26, -58.5f, 0.3f, 4.5f, 5f), new(-28.5f, -61, -0.8f, 2.4f, 3.6f), new(-31.5f, -63, -2f, 3f, 4.2f),
		new(-35, -64.5f, -2.6f, 6f, 5.5f), new(-39, -65, -2.6f, 6f, 5.3f), new(-43, -64.5f, -2.4f, 3f, 3.2f),
	};

	/// <summary>Superficie de la laguna. El nodo "Laguna" de Mundo.tscn debe estar a esta altura.</summary>
	public const float PoolSurface = -2.75f;
	public static readonly Vector3 BigRoom = new(-23.5f, 0.8f, -55), PoolRoom = new(-37, -2.6f, -64.8f);

	private const int Steps = 3, FloorCells = 10, ArchCells = 11;
	private static readonly Ring[] Rings = MakeRings();

	public override void _Ready()
	{
		CollisionLayer = 1;
		var (points, colors) = Build();
		AddChild(new CollisionShape3D { Shape = new ConcavePolygonShape3D { Data = points } });
		if (DisplayServer.GetName() != "headless") AddChild(new MeshInstance3D { Mesh = Terrain.MakeMesh(points, colors) });
	}

	// ---------- Consultas ----------

	/// <summary>Busca el punto de la cueva mas cercano: t avanza de la entrada (0) al fondo; u va de pared (-1) a pared (1).</summary>
	public static void Locate(float x, float z, out float t, out float u, out float half)
	{
		var p = new Vector2(x, z);
		float best = float.MaxValue;
		(t, u, half) = (0, 99, 1);
		for (int i = 1; i < Rings.Length; i++)
		{
			Ring a = Rings[i - 1], b = Rings[i];
			Vector2 from = new(a.Center.X, a.Center.Z), line = new Vector2(b.Center.X, b.Center.Z) - from;
			float raw = (p - from).Dot(line) / line.LengthSquared(), f = Math.Clamp(raw, 0, 1);
			float d = p.DistanceSquaredTo(from + line * f);
			if (d >= best) continue;
			best = d;
			t = Mathf.Lerp(a.T, b.T, f);
			half = Mathf.Lerp(a.Half, b.Half, f);
			var right = a.Right.Lerp(b.Right, f);
			u = new Vector2(right.X, right.Z).Dot(p - from - line * f) / half;
			bool outside = i == 1 && raw < -0.05f || i == Rings.Length - 1 && raw > 1.05f;
			if (outside) u = 99;
		}
	}

	/// <summary>0 fuera; dentro crece de 0 (entrada) a 1 (donde ya no llega la luz del dia).</summary>
	public static float DepthAt(Vector3 p)
	{
		if (p.X is < -52 or > -10 || p.Z is < -78 or > -36) return 0;
		Locate(p.X, p.Z, out float t, out float u, out _);
		if (Mathf.Abs(u) > 1.15f) return 0;
		var s = At(t);
		return p.Y < s.Floor - 3 || p.Y > s.Floor + s.Height + 0.5f ? 0 : Math.Clamp(t / 3.5f, 0.02f, 1);
	}

	/// <summary>Altura del suelo de la cueva (solo tiene sentido si |u| es menor que 1).</summary>
	public static float FloorAt(float x, float z)
	{
		Locate(x, z, out float t, out float u, out _);
		return Floor(t, u);
	}

	private static float Floor(float t, float u)
	{
		float a = Mathf.Abs(u);
		float pool = Terrain.Smooth(8.7f, 9.6f, t) * Terrain.Smooth(10.8f, 9.9f, t) * Terrain.Smooth(0.8f, 0.2f, a);
		return At(t).Floor - 1.9f * pool + 0.25f * a * a * a + 0.05f * Terrain.Hash((int)(t * Steps), (int)(u * 7));
	}

	private static Station At(float t)
	{
		int i = Math.Clamp((int)t, 0, Stations.Length - 2);
		float f = Math.Clamp(t - i, 0, 1);
		Station p = Stations[Math.Max(i - 1, 0)], a = Stations[i], b = Stations[i + 1], n = Stations[Math.Min(i + 2, Stations.Length - 1)];
		float C(float v0, float v1, float v2, float v3) => Mathf.CubicInterpolate(v1, v2, v0, v3, f);
		return new Station(C(p.X, a.X, b.X, n.X), C(p.Z, a.Z, b.Z, n.Z), C(p.Floor, a.Floor, b.Floor, n.Floor),
			C(p.Half, a.Half, b.Half, n.Half), C(p.Height, a.Height, b.Height, n.Height));
	}

	// ---------- Construccion ----------

	private static Ring[] MakeRings()
	{
		var rings = new Ring[(Stations.Length - 1) * Steps + 1];
		for (int i = 0; i < rings.Length; i++)
		{
			float t = i / (float)Steps;
			Station s = At(t), a = At(Math.Max(t - 0.1f, 0)), b = At(Math.Min(t + 0.1f, Stations.Length - 1));
			var ahead = new Vector3(b.X - a.X, 0, b.Z - a.Z).Normalized();
			rings[i] = new Ring(t, new Vector3(s.X, s.Floor, s.Z), ahead.Cross(Vector3.Up), s.Half, s.Height);
		}
		return rings;
	}

	private static Vector3 FloorPoint(int r, int k)
	{
		var ring = Rings[r];
		float u = k * 2f / FloorCells - 1;
		var p = ring.Center + ring.Right * (u * ring.Half);
		return new Vector3(p.X, Floor(ring.T, u), p.Z);
	}

	// El arco va de la pared derecha (k = 0) a la izquierda pasando por el techo.
	private static Vector3 ArchPoint(int r, int k)
	{
		if (k == 0) return FloorPoint(r, FloorCells);
		if (k == ArchCells) return FloorPoint(r, 0);
		var ring = Rings[r];
		float angle = k * Mathf.Pi / ArchCells, rough = 1 + (r == 0 ? 0.04f : 0.1f) * Terrain.Hash(r * 31 + k, k * 17 + r);
		return ring.Center + ring.Right * (Mathf.Cos(angle) * ring.Half * rough)
			+ Vector3.Up * (Mathf.Pow(Mathf.Sin(angle), 0.75f) * ring.Height * rough);
	}

	private static (Vector3[], Color[]) Build()
	{
		var points = new List<Vector3>();
		var colors = new List<Color>();
		// "toward" es un punto del lado desde el que se ve la cara: decide el orden de los vertices.
		void Tri(Vector3 a, Vector3 b, Vector3 c, Vector3 toward, Color color)
		{
			var mid = (a + b + c) / 3;
			if ((c - a).Cross(b - a).Dot(toward - mid) < 0) (b, c) = (c, b);
			color *= 1 + 0.12f * Terrain.Hash((int)(mid.X * 9), (int)(mid.Z * 9 + mid.Y * 5));
			color.A = 1;
			points.Add(a); points.Add(b); points.Add(c);
			colors.Add(color); colors.Add(color); colors.Add(color);
		}
		void Quad(Vector3 a, Vector3 b, Vector3 c, Vector3 d, Vector3 toward, Color color) { Tri(a, b, c, toward, color); Tri(a, c, d, toward, color); }
		void Cone(Vector3 foot, float radius, float height, Color color)
		{
			for (int k = 0; k < 5; k++)
			{
				var a = foot + new Vector3(radius, 0, 0).Rotated(Vector3.Up, k * Mathf.Tau / 5);
				var b = foot + new Vector3(radius, 0, 0).Rotated(Vector3.Up, (k + 1) * Mathf.Tau / 5);
				Tri(a, b, foot + Vector3.Up * height, ((a + b) / 2 - foot) * 9 + foot, color);
			}
		}

		Color rock = new("8b8779"), wall = new("6d6672"), ground = new("7b6c5c");
		for (int r = 0; r < Rings.Length - 1; r++)
		{
			var ring = Rings[r];
			var inside = (ring.Center + Rings[r + 1].Center) / 2 + Vector3.Up * ring.Height * 0.45f;
			var tint = rock.Lerp(wall, Math.Clamp(ring.T / 2, 0, 1));
			for (int k = 0; k < FloorCells; k++)
				Quad(FloorPoint(r, k), FloorPoint(r, k + 1), FloorPoint(r + 1, k + 1), FloorPoint(r + 1, k), inside + Vector3.Up * 9, ground);
			for (int k = 0; k < ArchCells; k++)
				Quad(ArchPoint(r, k), ArchPoint(r, k + 1), ArchPoint(r + 1, k + 1), ArchPoint(r + 1, k), inside, tint);
		}

		// Pared del fondo.
		int last = Rings.Length - 1;
		var end = Rings[last];
		var back = end.Center - end.Right.Cross(Vector3.Up) * -0.8f + Vector3.Up * end.Height * 0.4f;
		var room = Rings[last - 3].Center + Vector3.Up;
		Vector3 Bulge(Vector3 p, int k) => p.Lerp(back, 0.5f) + new Vector3(-0.5f + 0.45f * Terrain.Hash(k, 41), 0.35f * Terrain.Hash(k, 42), 0.35f * Terrain.Hash(k, 43));
		for (int k = 0; k < ArchCells; k++)
		{
			Vector3 a = ArchPoint(last, k), b = ArchPoint(last, k + 1), c = Bulge(b, k + 1), d = Bulge(a, k);
			Quad(a, b, c, d, room, wall);
			Tri(d, c, back, room, wall);
		}
		Vector3 right = Bulge(ArchPoint(last, 0), 0), left = Bulge(ArchPoint(last, ArchCells), ArchCells), low = (right + left) / 2 + new Vector3(0, -0.25f, 0);
		for (int k = 0; k < FloorCells; k++) Tri(FloorPoint(last, k), FloorPoint(last, k + 1), low, room, wall);
		Tri(ArchPoint(last, 0), right, low, room, wall);
		Tri(ArchPoint(last, ArchCells), left, low, room, wall);
		Tri(right, back, low, room, wall);
		Tri(left, back, low, room, wall);

		// Portal de roca: une el arco de la entrada con el hueco del terreno. Su borde queda enterrado en la ladera.
		Vector3 Portal(int k, int layer)
		{
			var arch = ArchPoint(0, k);
			if (layer == 0) return arch;
			float angle = k * Mathf.Pi / ArchCells, cos = Mathf.Cos(angle), sin = Mathf.Sin(angle);
			// El borde asoma por encima de la ladera (capa 2) y luego se entierra en ella (capa 3).
			float y = MouthFloor - 0.4f + 7.2f * Mathf.Pow(Mathf.Max(sin, 0), 0.35f);
			var rim = new Vector3(MouthX + 4.4f * MathF.Sign(cos) * Mathf.Pow(Mathf.Abs(cos), 0.35f), y, -37.4f - (y - MouthFloor) * 0.15f);
			if (layer == 2) return rim;
			if (layer == 3) return rim + new Vector3(0.5f * MathF.Sign(cos), -1.1f, -1.7f);
			float n = Terrain.Hash(k * 7, 3);
			return arch.Lerp(rim, 0.45f) + new Vector3(0, 0.25f * n, 0.55f + 0.35f * n);
		}
		var front = new Vector3(MouthX, 6, -20);
		for (int layer = 0; layer < 3; layer++)
			for (int k = 0; k < ArchCells; k++)
				Quad(Portal(k, layer), Portal(k + 1, layer), Portal(k + 1, layer + 1), Portal(k, layer + 1), layer < 2 ? front : new Vector3(MouthX, 40, -30), rock);

		// Estalactitas por el techo y estalagmitas junto a las paredes.
		for (int i = 0; i < 46; i++)
		{
			float a = 0.5f + 0.5f * Terrain.Hash(i, 71), b = Terrain.Hash(i, 72), c = 0.5f + 0.5f * Terrain.Hash(i, 73);
			float t = i % 5 < 3 ? Mathf.Lerp(3.4f, 6.2f, a) : Mathf.Lerp(8.4f, 10.7f, a);
			bool hanging = i % 3 != 0;
			float u = hanging ? b * 0.75f : MathF.Sign(b) * Mathf.Lerp(0.76f, 0.9f, c);
			var s = At(t);
			var ring = Rings[Math.Clamp((int)(t * Steps), 0, last)];
			var foot = new Vector3(s.X, 0, s.Z) + ring.Right * (u * s.Half);
			if (hanging)
			{
				foot.Y = s.Floor + s.Height * Mathf.Pow(1 - u * u, 0.375f) + 0.25f;
				Cone(foot, 0.22f + 0.25f * c, -(0.8f + 1.3f * c), wall);
			}
			else
			{
				foot.Y = Floor(t, u) - 0.1f;
				Cone(foot, 0.25f + 0.2f * c, 0.6f + 1.0f * a, wall);
			}
		}
		return (points.ToArray(), colors.ToArray());
	}
}
