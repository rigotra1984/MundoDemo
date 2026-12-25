using System;
using System.Collections.Generic;
using System.Linq;
using Godot;
using Mundo.Shared;

namespace Mundo.Client;

/// <summary>Un animal en pantalla: modelo, animacion y voz. Donde esta y que hace lo decide el servidor (FaunaSim).</summary>
public partial class AnimalVisual : Node3D
{
	/// <summary>WalkRef y RunRef: metros por segundo a los que la animacion pisa sin patinar.</summary>
	private record Look(string Model, float Scale, float WalkRef = 1, float RunRef = 4, string Voice = "", string Fright = "", string Alert = "",
		float Pitch = 1, float Loudness = -8);

	private static readonly Dictionary<AnimalKind, Look> Looks = new()
	{
		[AnimalKind.Hen] = new("Gallina", 0.62f, 0.8f, 1.5f, "cacareo", "cacareo_susto", Loudness: -10),
		[AnimalKind.Chick] = new("Pollito", 0.3f, 0.5f, 1f, "cacareo", "cacareo", Pitch: 2.1f, Loudness: -20),
		[AnimalKind.Husky] = new("Husky", 0.25f, 1.1f, 5, "", "", "ladrido", 0.85f),
		[AnimalKind.Shiba] = new("Shiba", 0.21f, 1f, 4.6f, "", "", "ladrido", 1.15f),
		[AnimalKind.Cat] = new("Gato", 0.36f, 0.8f, 3, "maullido", "maullido", "", 1, -12),
		[AnimalKind.Stag] = new("Ciervo", 0.42f, 1.3f, 7), [AnimalKind.Doe] = new("Cierva", 0.37f, 1.2f, 6.5f),
		[AnimalKind.Fox] = new("Zorro", 0.23f, 1.1f, 5.5f, "", "", "", 1),
		[AnimalKind.Frog] = new("Rana", 0.17f, 1, 1, "", "croar", "croar", 1, -6),
		[AnimalKind.Trout] = new("PezTrucha", 0.13f, 0.8f, 2.5f), [AnimalKind.BlueFish] = new("PezAzul", 0.09f, 0.8f, 2.5f),
		[AnimalKind.OrangeFish] = new("PezNaranja", 0.09f, 0.8f, 2.5f),
		[AnimalKind.BigSpider] = new("Arana", 0.32f, 1.5f, 3, "", "", "arana", 0.7f, -4),
		[AnimalKind.SmallSpider] = new("Arana", 0.09f, 0.5f, 1.1f, "", "", "", 1),
		[AnimalKind.Bat] = new("Murcielago", 0.16f, 2, 5, "murcielago", "murcielago", "", 1.1f, -14),
		[AnimalKind.Rat] = new("Rata", 0.11f, 0.7f, 3, "", "murcielago", "", 1.8f, -24),
	};

	// Para cada accion, nombres de clip por orden de preferencia (cada modelo trae los suyos).
	private static readonly Dictionary<AnimalAct, string[]> Clips = new()
	{
		[AnimalAct.Idle] = new[] { "Idle", "Frog_Idle", "Spider_Idle", "Rat_Idle", "Swim", "Swim_001", "Bat_Flying" },
		[AnimalAct.Look] = new[] { "Idle_2", "Idle", "Spider_Idle", "Rat_Idle" },
		[AnimalAct.Eat] = new[] { "Eating", "Idle_Eating", "Idle_Peck", "Rat_Idle", "Spider_Idle" },
		[AnimalAct.Walk] = new[] { "Walk", "Spider_Walk", "Rat_Walk", "Swim", "Swim_001", "Bat_Flying", "Run", "Frog_Idle" },
		[AnimalAct.Run] = new[] { "Gallop", "Run", "Spider_Walk", "Rat_Run", "Swim", "Swim_001", "Bat_Flying" },
		[AnimalAct.Jump] = new[] { "Frog_Jump", "Swim", "Swim_001" },
		[AnimalAct.Alert] = new[] { "Spider_Attack", "Frog_Idle", "Idle_2" },
	};

	private readonly List<(double Time, AnimalState State)> _buffer = new();
	private readonly Dictionary<AnimalAct, string> _clips = new();
	private Look _look = null!;
	private AnimalKind _kind;
	private AnimationPlayer _player = null!;
	private AnimalAct _act = (AnimalAct)255;
	private float _speed, _pitch, _voiceIn, _barkIn;
	private bool _wasUnder;
	private static double _lastFright;

	public double LastSeen => _buffer.Count > 0 ? _buffer[^1].Time : 0;

	public void Setup(AnimalState s)
	{
		_kind = s.Kind;
		_look = Looks[s.Kind];
		var model = GD.Load<PackedScene>($"res://assets/animales/{_look.Model}.glb").Instantiate<Node3D>();
		model.Rotation = new Vector3(0, Mathf.Pi, 0); // los modelos miran a +Z
		model.Scale = Vector3.One * _look.Scale * (1 + 0.1f * Mathf.Sin(s.Id * 2.4f)); // ninguno mide exactamente igual
		AddChild(model);
		foreach (var mesh in model.FindChildren("*", "MeshInstance3D", true, false).OfType<MeshInstance3D>())
			for (int i = 0; i < mesh.Mesh.GetSurfaceCount(); i++)
				if (mesh.Mesh.SurfaceGetMaterial(i) is StandardMaterial3D m) (m.Roughness, m.Metallic, m.MetallicSpecular) = (0.9f, 0, 0.2f); // mate, como KayKit

		_player = model.FindChildren("*", "AnimationPlayer", true, false).OfType<AnimationPlayer>().First();
		var names = _player.GetAnimationList();
		foreach (var (act, options) in Clips)
			_clips[act] = options.Select(o => names.FirstOrDefault(n => n == o || n.EndsWith("|" + o))).FirstOrDefault(n => n != null) ?? names[0];
		_voiceIn = (float)GD.RandRange(2, 30);
		_wasUnder = true;
		Visible = false;
	}

	public void Push(double time, AnimalState s)
	{
		if (_buffer.Count > 0 && time - _buffer[^1].Time > 1) _buffer.Clear();
		_buffer.Add((time, s));
		if (_buffer.Count > 20) _buffer.RemoveAt(0);
	}

	public void Render(double time, float delta)
	{
		while (_buffer.Count > 2 && _buffer[1].Time <= time) _buffer.RemoveAt(0);
		bool was = Visible;
		Visible = _buffer.Count > 0 && time - _buffer[^1].Time < 1;
		if (!Visible || delta <= 0) return;

		var (t0, a) = _buffer[0];
		var (t1, b) = _buffer.Count > 1 ? _buffer[1] : _buffer[0];
		float f = t1 > t0 ? Mathf.Clamp((float)((time - t0) / (t1 - t0)), 0, 1) : 1;
		var velocity = t1 > t0 ? (b.Position - a.Position) / (float)(t1 - t0) : Vector3.Zero;
		GlobalPosition = a.Position.Lerp(b.Position, f);

		// La inclinacion sale del movimiento: cuestas, saltos y peces que suben o bajan.
		float flat = new Vector2(velocity.X, velocity.Z).Length();
		_speed = was ? Mathf.Lerp(_speed, velocity.Length(), 1 - Mathf.Exp(-8 * delta)) : velocity.Length();
		float limit = _kind == AnimalKind.Bat ? 0.4f : 0.9f;
		_pitch = Mathf.Lerp(_pitch, flat > 0.3f ? Mathf.Clamp(Mathf.Atan2(velocity.Y, flat), -limit, limit) : 0, 1 - Mathf.Exp(-6 * delta));
		Rotation = new Vector3(_pitch, Mathf.LerpAngle(a.Yaw, b.Yaw, f), 0);

		SetAct(f < 0.5f ? a.Act : b.Act);
		if (_act is AnimalAct.Walk or AnimalAct.Run)
			_player.SpeedScale = Mathf.Clamp(_speed / (_act == AnimalAct.Run ? _look.RunRef : _look.WalkRef), 0.4f, 2.6f);
		Voice(delta);
		Water();
	}

	private void SetAct(AnimalAct act)
	{
		if (act == _act) return;
		var before = _act;
		_act = act;
		string clip = _clips[act];
		_player.GetAnimation(clip).LoopMode = act == AnimalAct.Jump && _kind == AnimalKind.Frog ? Animation.LoopModeEnum.None : Animation.LoopModeEnum.Linear;
		_player.SpeedScale = act == AnimalAct.Jump && _kind == AnimalKind.Frog ? 1.5f : 1;
		if (_player.CurrentAnimation != clip) _player.Play(clip, act is AnimalAct.Run or AnimalAct.Jump ? 0.12 : 0.3);
		if (before == (AnimalAct)255) { _player.Seek(GD.Randf() * _player.CurrentAnimationLength); return; } // que no vayan todos a la vez

		double now = Time.GetTicksMsec() / 1000.0;
		if (act == AnimalAct.Run && _look.Fright != "" && now - _lastFright > 1.6) // si huye todo el gallinero, chilla solo una
		{
			_lastFright = now;
			Say(_look.Fright, -3);
		}
		if (act == AnimalAct.Alert) { Say(_look.Alert, 2); _barkIn = 0.45f; }
		if (act == AnimalAct.Jump && _kind == AnimalKind.Frog && GD.Randf() < 0.3f) Say(_look.Fright, 0);
	}

	private void Say(string sound, float extra)
	{
		if (sound != "") Sfx.Play(sound, GlobalPosition, _look.Loudness + extra, _look.Pitch, 32);
	}

	private void Voice(float delta)
	{
		if (_kind is AnimalKind.Husky or AnimalKind.Shiba && _act == AnimalAct.Alert && (_barkIn -= delta) <= 0)
		{
			_barkIn = (float)GD.RandRange(0.35, 0.8);
			Say(_look.Alert, 2);
		}
		if (_look.Voice == "" || (_voiceIn -= delta) > 0) return;
		_voiceIn = (float)GD.RandRange(14, 45);
		Say(_look.Voice, 0);
	}

	/// <summary>Salpica cuando una rana o un pez cruza la superficie.</summary>
	private void Water()
	{
		if (_kind is not (AnimalKind.Frog or AnimalKind.Trout or AnimalKind.BlueFish or AnimalKind.OrangeFish)) return;
		bool under = WaterVolume.DepthAt(GlobalPosition) > 0.12f;
		if (under != _wasUnder)
		{
			Sfx.Play("gota_grande", GlobalPosition, under ? -5 : -12, 1, 26);
			Sfx.Splash(GlobalPosition with { Y = 0 }, 0.15f);
		}
		_wasUnder = under;
	}
}
