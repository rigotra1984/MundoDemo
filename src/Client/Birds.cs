using System;
using System.Collections.Generic;
using Godot;
using Mundo.Shared;

namespace Mundo.Client;

/// <summary>
/// Aves. Son puro decorado, asi que cada cliente tiene las suyas y no gastan red:
/// bandadas que cruzan el cielo y pajaritos en el suelo que echan a volar cuando te acercas.
/// </summary>
public partial class Birds : Node3D
{
	private class Bird
	{
		public required Node3D Body, Left, Right;
		public Vector3 Offset, From, To;
		public float Phase, Flap, Wait, Air = -1; // Air: progreso del vuelo de 0 a 1, o -1 si esta posado
		public float Duration, Hop;
	}

	private class Flock
	{
		public required Bird[] Members;
		public Vector3 Center;
		public float Radius, Speed, Angle;
		public string Voice = "";
		public float VoiceIn;
	}

	private class Group
	{
		public required Bird[] Members;
		public int Spot;
	}

	// Donde se posan los pajaritos: aldea, caminos, prado, orilla e isla.
	private static readonly Vector2[] Spots =
		{ new(-28, 15), new(-37, 25), new(-12, 15), new(-6, 20), new(-20, 9), new(-36, -10), new(-24, -20), new(-2, -14), new(-12, 34), new(43, 2), new(-52, 12), new(-17, -20) };

	private readonly List<Flock> _flocks = new();
	private readonly List<Group> _groups = new();

	public override void _Ready()
	{
		Color white = new("f2f0ea"), grey = new("8f979c"), black = new("2f3036"), brown = new("8a6340"), cream = new("d9c3a0"), blue = new("4f7fae"), orange = new("e09a3a");
		AddFlock(new(36, 15, 4), 24, 5.5f, 6, 1.5f, white, grey, "");
		AddFlock(new(8, 21, 30), 34, 6, 5, 1.3f, white, grey, "");
		AddFlock(new(-24, 27, -40), 30, 5, 5, 1.2f, black, black, "cuervo");
		AddFlock(new(-50, 24, 40), 26, 5, 4, 1.2f, black, black, "cuervo");
		for (int g = 0; g < 6; g++)
		{
			var members = new Bird[3 + g % 3];
			for (int i = 0; i < members.Length; i++) members[i] = Make(g % 2 == 0 ? brown : blue, g % 2 == 0 ? cream : orange, 0.42f);
			var group = new Group { Members = members, Spot = g * 2 };
			_groups.Add(group);
			foreach (var b in members) { b.To = Perch(group.Spot); b.Body.Position = b.To; }
		}
	}

	private void AddFlock(Vector3 center, float radius, float speed, int count, float size, Color back, Color wing, string voice)
	{
		var members = new Bird[count];
		for (int i = 0; i < count; i++)
		{
			members[i] = Make(back, wing, size);
			int row = (i + 1) / 2;
			members[i].Offset = new Vector3(row * 1.9f * (i % 2 == 0 ? 1 : -1), (float)GD.RandRange(-0.6, 0.6), row * 1.8f + GD.Randf()); // en V
		}
		_flocks.Add(new Flock { Members = members, Center = center, Radius = radius, Speed = speed, Angle = GD.Randf() * Mathf.Tau, Voice = voice, VoiceIn = GD.Randf() * 15 });
	}

	private static Vector3 Perch(int spot)
	{
		var p = Spots[spot % Spots.Length] + Vector2.FromAngle(GD.Randf() * Mathf.Tau) * (0.4f + GD.Randf() * 1.8f);
		return new Vector3(p.X, Terrain.SurfaceAt(p.X, p.Y), p.Y);
	}

	public void Update(IReadOnlyList<Vector3> people, float delta)
	{
		foreach (var f in _flocks) Fly(f, delta);
		foreach (var g in _groups) Live(g, people, delta);
	}

	private void Fly(Flock f, float delta)
	{
		f.Angle += f.Speed / f.Radius * delta;
		float r = f.Radius * (1 + 0.25f * Mathf.Sin(f.Angle * 1.7f));
		var lead = f.Center + new Vector3(Mathf.Cos(f.Angle) * r, 2.5f * Mathf.Sin(f.Angle * 2.3f), Mathf.Sin(f.Angle) * r);
		var turn = new Basis(Vector3.Up, -f.Angle - Mathf.Pi); // tangente al circulo
		foreach (var b in f.Members)
		{
			b.Phase += delta;
			b.Body.Position = lead + turn * b.Offset + Vector3.Up * 0.3f * Mathf.Sin(b.Phase * 1.3f + b.Offset.X);
			b.Body.Basis = turn * new Basis(Vector3.Back, 0.22f);
			b.Body.Scale = Vector3.One * b.Hop;
			// Aletea un rato y planea otro.
			bool glide = Mathf.Sin(b.Phase * 0.8f + b.Offset.Z) > 0.35f;
			b.Flap += delta * 9;
			Wings(b, glide ? 0.12f : 0.65f * Mathf.Sin(b.Flap), delta);
		}
		if (f.Voice == "" || (f.VoiceIn -= delta) > 0) return;
		f.VoiceIn = 7 + GD.Randf() * 14;
		Sfx.Play(f.Voice, lead, -4, 1, 75);
	}

	private void Live(Group g, IReadOnlyList<Vector3> people, float delta)
	{
		bool scared = false;
		foreach (var b in g.Members)
			if (b.Air < 0)
				foreach (var p in people) scared |= p.DistanceSquaredTo(b.Body.GlobalPosition) < 5.5f * 5.5f;
		if (scared)
		{
			// Uno se asusta y se van todos, a un sitio donde no haya nadie.
			for (int tries = 0; tries < 8; tries++)
			{
				g.Spot = (int)(GD.Randi() % Spots.Length);
				var there = new Vector3(Spots[g.Spot].X, 2, Spots[g.Spot].Y);
				bool free = there.DistanceTo(g.Members[0].Body.Position) > 9;
				foreach (var p in people) free &= p.DistanceTo(there) > 12;
				if (free) break;
			}
			foreach (var b in g.Members)
			{
				if (b.Air >= 0) continue;
				(b.From, b.To, b.Air, b.Wait) = (b.Body.Position, Perch(g.Spot), 0, GD.Randf() * 0.35f);
				b.Duration = b.From.DistanceTo(b.To) / 7.5f + 1.5f;
			}
			Sfx.Play("salto", g.Members[0].Body.GlobalPosition, -8, 1.5f, 20); // revuelo de alas
		}

		foreach (var b in g.Members)
		{
			if ((b.Wait -= delta) > 0 && b.Air <= 0) { if (b.Air < 0) Wings(b, -0.3f, delta, folded: true); continue; }
			if (b.Air >= 0)
			{
				b.Air += delta / b.Duration;
				if (b.Air >= 1) { b.Air = -1; b.Body.Position = b.To; b.Body.Rotation = new Vector3(0, b.Body.Rotation.Y, 0); b.Wait = 0.5f; continue; }
				var before = b.Body.Position;
				float arc = Mathf.Sin(Mathf.Pow(b.Air, 0.75f) * Mathf.Pi);
				b.Body.Position = b.From.Lerp(b.To, Mathf.SmoothStep(0, 1, b.Air)) + Vector3.Up * arc * (3 + b.Duration * 1.1f)
					+ new Vector3(Mathf.Sin(b.Air * 9 + b.Phase), 0, Mathf.Cos(b.Air * 7 + b.Phase)) * arc * 0.9f;
				var v = b.Body.Position - before;
				if (v.LengthSquared() > 1e-6f)
					b.Body.Rotation = new Vector3(Mathf.Clamp(Mathf.Atan2(v.Y, new Vector2(v.X, v.Z).Length()), -0.7f, 0.9f), Mathf.Atan2(-v.X, -v.Z), 0);
				b.Flap += delta * 26;
				Wings(b, 0.9f * Mathf.Sin(b.Flap), delta);
				continue;
			}
			// En el suelo: saltito, picotazo o giro.
			Wings(b, -0.3f, delta, folded: true);
			b.Phase += delta;
			b.Hop -= delta;
			float roll = GD.Randf();
			if (b.Hop <= 0)
			{
				b.Hop = 0.3f + GD.Randf() * 1.4f;
				b.From = b.Body.Position;
				b.Phase = 0;
				if (roll < 0.45f)
				{
					float yaw = b.Body.Rotation.Y + (float)GD.RandRange(-1.2, 1.2);
					var next = b.From + new Vector3(-Mathf.Sin(yaw), 0, -Mathf.Cos(yaw)) * 0.3f;
					var spot = Spots[g.Spot];
					if (new Vector2(next.X, next.Z).DistanceTo(spot) > 2.6f) { yaw = Mathf.Atan2(next.X - spot.X, next.Z - spot.Y); next = b.From; }
					next.Y = Terrain.SurfaceAt(next.X, next.Z);
					b.To = next;
					b.Body.Rotation = new Vector3(0, yaw, 0);
				}
				else b.To = b.From;
				b.Offset.X = roll > 0.6f ? 1 : 0; // 1 = picotear
			}
			float hop = Mathf.Min(b.Phase / 0.16f, 1);
			b.Body.Position = b.From.Lerp(b.To, hop) + Vector3.Up * (b.From != b.To ? 0.35f * hop * (1 - hop) : 0);
			b.Body.Rotation = new Vector3(b.Offset.X > 0 ? -0.6f * Mathf.Max(0, Mathf.Sin(b.Phase * 14)) : 0, b.Body.Rotation.Y, 0);
		}
	}

	private static void Wings(Bird b, float angle, float delta, bool folded = false)
	{
		float now = Mathf.Lerp(b.Right.Rotation.Z, angle, 1 - Mathf.Exp(-25 * delta));
		b.Right.Rotation = new Vector3(0, folded ? -1.25f : 0, now);
		b.Left.Rotation = new Vector3(0, folded ? 1.25f : 0, -now);
	}

	// ---------- Modelo: unos pocos triangulos de color plano, como el resto del mundo ----------

	private static readonly Dictionary<(Color, Color), (Mesh Body, Mesh Right, Mesh Left)> Meshes = new();

	private Bird Make(Color back, Color wing, float size)
	{
		if (!Meshes.TryGetValue((back, wing), out var m))
			Meshes[(back, wing)] = m = (BodyMesh(back, wing), WingMesh(back, wing, 1), WingMesh(back, wing, -1));
		var body = new MeshInstance3D { Mesh = m.Body, Scale = Vector3.One * size };
		var right = new MeshInstance3D { Mesh = m.Right, Position = new Vector3(0.05f, 0.21f, -0.05f) };
		var left = new MeshInstance3D { Mesh = m.Left, Position = new Vector3(-0.05f, 0.21f, -0.05f) };
		body.AddChild(right);
		body.AddChild(left);
		AddChild(body);
		body.RotateY(GD.Randf() * Mathf.Tau);
		return new Bird { Body = body, Left = left, Right = right, Phase = GD.Randf() * 9, Flap = GD.Randf() * 6, Hop = size };
	}

	private static Mesh BodyMesh(Color back, Color belly)
	{
		var pts = new List<Vector3>();
		var cols = new List<Color>();
		void Tri(Vector3 a, Vector3 b, Vector3 c, Color color)
		{
			var mid = (a + b + c) / 3 - new Vector3(0, 0.15f, 0);
			if ((c - a).Cross(b - a).Dot(new Vector3(mid.X, mid.Y, mid.Z * 0.2f)) < 0) (b, c) = (c, b);
			pts.AddRange(new[] { a, b, c });
			cols.AddRange(new[] { color, color, color });
		}
		// Anillos de proa a popa: (z, altura, ancho, alto)
		var rings = new[] { (-0.42f, 0.27f, 0.02f, 0.02f), (-0.34f, 0.28f, 0.09f, 0.09f), (-0.22f, 0.25f, 0.1f, 0.1f), (0f, 0.17f, 0.14f, 0.13f), (0.22f, 0.17f, 0.08f, 0.07f), (0.52f, 0.19f, 0.11f, 0.012f) };
		for (int r = 1; r < rings.Length; r++)
			for (int k = 0; k < 6; k++)
			{
				Vector3 P(int ring, int i)
				{
					var (z, y, w, h) = rings[ring];
					float a = i * Mathf.Tau / 6;
					return new Vector3(Mathf.Cos(a) * w, y + Mathf.Sin(a) * h, z);
				}
				var color = r == 1 ? new Color("e0a23c") : k >= 3 ? belly : back;
				Tri(P(r - 1, k), P(r - 1, k + 1), P(r, k + 1), color);
				Tri(P(r - 1, k), P(r, k + 1), P(r, k), color);
			}
		return Terrain.MakeMesh(pts.ToArray(), cols.ToArray());
	}

	private static Mesh WingMesh(Color back, Color wing, int side)
	{
		Vector3 a = new(0, 0, -0.1f), b = new(0, 0, 0.17f), c = new(side * 0.34f, 0.02f, -0.15f), d = new(side * 0.34f, 0.02f, 0.12f), tip = new(side * 0.72f, 0, 0.06f);
		var pts = new[] { a, c, d, a, d, b, c, tip, d, a, d, c, a, b, d, c, d, tip }; // las dos caras
		var cols = new Color[pts.Length];
		for (int i = 0; i < cols.Length; i++) cols[i] = i % 9 < 6 ? back : wing.Darkened(0.25f);
		return Terrain.MakeMesh(pts, cols);
	}
}
