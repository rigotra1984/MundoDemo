using System;
using System.Collections.Generic;
using Godot;

namespace Mundo.Client;

/// <summary>
/// Gestos que el paquete gratuito no trae (bailar, rascarse, saludar...), hechos moviendo los huesos.
/// Cada gesto se construye ENCIMA de la animacion "Idle": empieza y termina exactamente en esa postura,
/// asi que el personaje sigue respirando y no hay saltos al enlazar uno con otro.
/// </summary>
public static class GestureAnimations
{
	public const string Library = "gestos";
	private const int KeysPerSecond = 20;
	private static readonly Dictionary<string, AnimationLibrary> Cache = new();

	private class Frame
	{
		public readonly Dictionary<string, Vector3> Point = new();   // hacia donde apunta un hueso
		public readonly Dictionary<string, Quaternion> Turn = new(); // giro añadido a la postura
		public readonly Dictionary<string, Vector3> Foot = new();    // cuanto se despega un pie de su sitio
		public Vector3 Hips;                                         // desplazamiento de la cadera; las piernas se adaptan
	}

	private delegate void Pose(float t, Frame f);

	public static void AddTo(AnimationPlayer player, Skeleton3D sk, string model)
	{
		if (player.HasAnimationLibrary(Library)) return;
		if (!Cache.TryGetValue(model, out var lib)) // todas las copias de una clase comparten los clips
		{
			string path = player.GetNode(player.RootNode).GetPathTo(sk).ToString();
			var idle = player.GetAnimation("Idle");
			lib = new AnimationLibrary();
			lib.AddAnimation("saludar", Build(sk, path, idle, 2.6f, Wave));
			lib.AddAnimation("rascarse", Build(sk, path, idle, 2.8f, ScratchHead));
			lib.AddAnimation("barriga", Build(sk, path, idle, 2.6f, RubBelly));
			lib.AddAnimation("estirarse", Build(sk, path, idle, 3.4f, Stretch));
			lib.AddAnimation("mirar", Build(sk, path, idle, 4.2f, LookAround));
			lib.AddAnimation("impaciente", Build(sk, path, idle, 3.6f, TapFoot));
			lib.AddAnimation("reverencia", Build(sk, path, idle, 2.4f, Bow));
			lib.AddAnimation("aplaudir", Build(sk, path, idle, 2.4f, Clap));
			lib.AddAnimation("bailar", Build(sk, path, idle, 4 * 1.0666667f, Dance, loop: true));
			lib.AddAnimation("pasito", Build(sk, path, idle, 4 * 1.0666667f, Dance));
			Cache[model] = lib;
		}
		player.AddAnimationLibrary(Library, lib);
	}

	// ---------- Los gestos. +Y arriba, +Z al frente, +X la izquierda del personaje ----------

	private static Quaternion Nod(float a) => new(Vector3.Right, a);  // + agacha la cabeza o el tronco
	private static Quaternion Spin(float a) => new(Vector3.Up, a);    // + mira a su izquierda
	private static Quaternion Lean(float a) => new(Vector3.Back, a);  // + se inclina a su derecha
	private static float Sin(float x) => Mathf.Sin(x);

	private static void Wave(float t, Frame f)
	{
		float s = Sin(t * 11);
		f.Point["upperarm.r"] = new(-1, 0.55f, 0.15f);
		f.Point["lowerarm.r"] = new(-0.35f + 0.5f * s, 1, 0.15f);
		f.Turn["head"] = Lean(-0.14f) * Nod(-0.06f);
		f.Turn["chest"] = Lean(-0.07f);
	}

	private static void ScratchHead(float t, Frame f)
	{
		float s = Sin(t * 17);
		f.Point["upperarm.r"] = new(-1, 0.75f + 0.05f * s, 0.25f);
		f.Point["lowerarm.r"] = new(0.12f + 0.1f * s, 1, 0.05f);
		f.Turn["head"] = Lean(0.24f) * Nod(0.14f);
		f.Turn["chest"] = Lean(0.05f);
	}

	private static void RubBelly(float t, Frame f)
	{
		float a = t * 6;
		f.Point["upperarm.l"] = new(0.75f, -0.8f, 0.35f);
		f.Point["lowerarm.l"] = new(-0.55f + 0.15f * Sin(a), -0.15f + 0.2f * Mathf.Cos(a), 0.75f);
		f.Turn["head"] = Nod(0.2f) * Lean(0.05f * Sin(a));
		f.Turn["chest"] = Nod(-0.08f);
	}

	private static void Stretch(float t, Frame f)
	{
		float side = Sin(t * 1.85f);
		foreach (var (s, x) in new[] { ("l", 1f), ("r", -1f) })
		{
			f.Point["upperarm." + s] = new(x * 0.85f + 0.25f * side, 1, -0.12f);
			f.Point["lowerarm." + s] = new(x * 0.25f + 0.3f * side, 1, -0.1f);
		}
		f.Turn["chest"] = Nod(-0.14f) * Lean(-0.2f * side);
		f.Turn["head"] = Nod(-0.22f);
		f.Hips = new Vector3(0, 0.015f, 0);
	}

	private static void LookAround(float t, Frame f)
	{
		float look = Mathf.Clamp(1.6f * Sin(t * Mathf.Tau / 4.2f), -1, 1);
		f.Turn["head"] = Spin(0.75f * look);
		f.Turn["chest"] = Spin(0.22f * look);
		f.Turn["hips"] = Spin(0.06f * look);
		f.Hips = new Vector3(0.03f * look, 0, 0);
	}

	private static void TapFoot(float t, Frame f)
	{
		foreach (var (s, x) in new[] { ("l", 1f), ("r", -1f) }) // brazos en jarras
		{
			f.Point["upperarm." + s] = new(x, -0.6f, -0.1f);
			f.Point["lowerarm." + s] = new(-x * 0.3f, -0.7f, 0.6f);
		}
		float tap = Mathf.Max(0, Sin(t * 10));
		f.Turn["foot.r"] = Nod(-0.45f * tap);
		f.Hips = new Vector3(0.035f, 0, 0);
		f.Turn["head"] = Lean(0.1f) * Spin(0.25f * Sin(t * 1.4f));
	}

	private static void Bow(float t, Frame f)
	{
		f.Turn["spine"] = Nod(0.3f);
		f.Turn["chest"] = Nod(0.35f);
		f.Turn["head"] = Nod(0.45f);
		f.Point["upperarm.r"] = new(-0.6f, -0.75f, 0.45f);
		f.Point["lowerarm.r"] = new(0.75f, -0.2f, 0.65f);
		f.Point["upperarm.l"] = new(1, -0.1f, -0.55f);
		f.Point["lowerarm.l"] = new(0.8f, 0.25f, -0.55f);
		f.Hips = new Vector3(0, -0.02f, -0.06f);
	}

	private static void Clap(float t, Frame f)
	{
		float open = 0.5f + 0.5f * Sin(t * 19);
		foreach (var (s, x) in new[] { ("l", 1f), ("r", -1f) })
		{
			f.Point["upperarm." + s] = new(x * (0.55f + 0.3f * open), -0.4f, 0.8f);
			f.Point["lowerarm." + s] = new(-x * (0.5f - 0.6f * open), 0.45f, 0.8f);
		}
		f.Turn["head"] = Nod(-0.08f + 0.05f * open);
		f.Hips = new Vector3(0, -0.015f * open, 0);
	}

	// Ocho tiempos: cuatro meneando los brazos arriba y cuatro moviendo los codos con pasitos.
	private static void Dance(float t, Frame f)
	{
		float beat = t / 1.0666667f * Mathf.Tau;           // un ciclo cada dos tiempos
		float sway = Sin(beat), bounce = Mathf.Abs(Mathf.Cos(beat));
		float second = Terrace(t / 1.0666667f);      // 0 en la primera mitad, 1 en la segunda
		f.Hips = new Vector3(0.1f * sway, -0.06f * bounce, 0);
		f.Turn["hips"] = Lean(0.1f * sway) * Spin(0.3f * sway * second);
		f.Turn["chest"] = Lean(-0.24f * sway) * Spin(-0.45f * sway * second);
		f.Turn["head"] = Lean(0.16f * sway) * Nod(0.12f * bounce);
		foreach (var (s, x) in new[] { ("l", 1f), ("r", -1f) })
		{
			float mine = sway * x;
			Vector3 upA = new(x * 0.9f, 0.75f + 0.35f * mine, 0.2f), loA = new(x * 0.5f + 0.5f * sway, 1, 0.15f);
			Vector3 upB = new(x * 0.75f, -0.55f, 0.15f + 0.5f * mine), loB = new(-x * 0.3f, 0.35f + 0.35f * mine, 0.85f);
			f.Point["upperarm." + s] = upA.Lerp(upB, second);
			f.Point["lowerarm." + s] = loA.Lerp(loB, second);
			float lift = Mathf.Max(0, -mine);                // levanta el pie que no lleva el peso
			f.Foot[s] = new Vector3(x * 0.03f * lift, 0.1f * lift * lift, 0.05f * lift * second);
		}
	}

	// De 0 a 1 a mitad del baile y vuelta a 0 justo al final, para que el bucle no se note.
	private static float Terrace(float x) => Mathf.SmoothStep(1.75f, 2.25f, x) - Mathf.SmoothStep(3.5f, 4f, x);

	// ---------- Construccion ----------

	private static Animation Build(Skeleton3D sk, string path, Animation idle, float length, Pose pose, bool loop = false)
	{
		int bones = sk.GetBoneCount(), keys = Mathf.CeilToInt(length * KeysPerSecond);
		var anim = new Animation { Length = length, LoopMode = loop ? Animation.LoopModeEnum.Linear : Animation.LoopModeEnum.None };
		var tracks = new int[bones];
		var idleTracks = new int[bones];
		var origin = new Vector3[bones];
		var parents = new int[bones];
		var names = new string[bones];
		for (int b = 0; b < bones; b++)
		{
			names[b] = sk.GetBoneName(b);
			parents[b] = sk.GetBoneParent(b);
			origin[b] = sk.GetBoneRest(b).Origin;
			var full = new NodePath($"{path}:{names[b]}");
			tracks[b] = anim.AddTrack(Animation.TrackType.Rotation3D);
			anim.TrackSetPath(tracks[b], full);
			idleTracks[b] = idle.FindTrack(full, Animation.TrackType.Rotation3D);
		}
		int hips = sk.FindBone("hips");
		var hipsPath = new NodePath($"{path}:hips");
		int idleHips = idle.FindTrack(hipsPath, Animation.TrackType.Position3D);
		int hipsTrack = anim.AddTrack(Animation.TrackType.Position3D);
		anim.TrackSetPath(hipsTrack, hipsPath);

		var baseLocal = new Quaternion[bones];
		var baseTurn = new Quaternion[bones];
		var basePos = new Vector3[bones];
		var turn = new Quaternion[bones];
		var pos = new Vector3[bones];
		var aim = new Vector3[bones];
		for (int k = 0; k <= keys; k++)
		{
			float t = k * length / keys, idleTime = (float)(t % idle.Length);
			float fade = Mathf.Min(0.45f, length * 0.25f);
			float w = loop ? 1 : (float)(Mathf.SmoothStep(0, fade, t) * Mathf.SmoothStep(length, length - fade, t));
			var f = new Frame();
			pose(t, f);

			// Primero la postura de reposo, para saber donde estan plantados los pies.
			origin[hips] = idleHips >= 0 ? idle.PositionTrackInterpolate(idleHips, idleTime) : sk.GetBoneRest(hips).Origin;
			for (int b = 0; b < bones; b++)
			{
				baseLocal[b] = idleTracks[b] >= 0 ? idle.RotationTrackInterpolate(idleTracks[b], idleTime).Normalized() : sk.GetBoneRest(b).Basis.GetRotationQuaternion();
				int p = parents[b];
				baseTurn[b] = (p < 0 ? baseLocal[b] : baseTurn[p] * baseLocal[b]).Normalized();
				basePos[b] = p < 0 ? origin[b] : basePos[p] + baseTurn[p] * origin[b];
			}
			var hipsNow = origin[hips] + f.Hips * w;
			anim.PositionTrackInsertKey(hipsTrack, t, hipsNow);
			origin[hips] = hipsNow;

			for (int b = 0; b < bones; b++)
			{
				int p = parents[b];
				var above = p < 0 ? Quaternion.Identity : turn[p];
				pos[b] = p < 0 ? origin[b] : pos[p] + above * origin[b];
				var now = (above * baseLocal[b]).Normalized();
				string name = names[b];
				if (name.StartsWith("upperleg."))
				{
					// Las piernas buscan solas el pie: la cadera se mueve y los pies no patinan.
					int knee = b + 1, foot = b + 2;
					var target = basePos[foot] + (f.Foot.TryGetValue(name[9..], out var lift) ? lift * w : Vector3.Zero);
					float upper = origin[knee].Length(), lower = origin[foot].Length();
					var to = target - pos[b];
					float d = Mathf.Clamp(to.Length(), 0.05f, (upper + lower) * 0.999f);
					to = to.Normalized();
					var forward = (Vector3.Back - to * to.Dot(Vector3.Back)).Normalized();
					float along = (upper * upper - lower * lower + d * d) / (2 * d);
					var bend = to * along + forward * Mathf.Sqrt(Mathf.Max(0, upper * upper - along * along));
					aim[b] = bend;
					aim[knee] = to * d - bend;
				}
				if (name.StartsWith("upperleg.") || name.StartsWith("lowerleg.")) now = Align(now, origin[b + 1], aim[b]);
				else if (name.StartsWith("foot.")) now = baseTurn[b]; // la planta sigue apoyada
				else if (f.Point.TryGetValue(name, out var dir)) now = now.Slerp(Align(now, Vector3.Up, dir).Normalized(), w);
				if (f.Turn.TryGetValue(name, out var extra)) now = Quaternion.Identity.Slerp(extra.Normalized(), w) * now;
				turn[b] = now.Normalized();
				anim.RotationTrackInsertKey(tracks[b], t, (above.Inverse() * turn[b]).Normalized());
			}
		}
		return anim;
	}

	/// <summary>Gira lo minimo para que el eje "axis" del hueso apunte hacia "dir".</summary>
	private static Quaternion Align(Quaternion now, Vector3 axis, Vector3 dir) =>
		new Quaternion((now * axis.Normalized()).Normalized(), dir.Normalized()).Normalized() * now;
}
