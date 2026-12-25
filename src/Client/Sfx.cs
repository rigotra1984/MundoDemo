using System;
using System.Collections.Generic;
using Godot;

namespace Mundo.Client;

/// <summary>
/// Sonidos sueltos. Play("paso_hierba", ...) elige al azar entre assets/sonidos/paso_hierba_1.wav, _2, _3...
/// Para cambiar un sonido basta con cambiar los archivos; para tener mas variedad, añadir numeros.
/// </summary>
public static class Sfx
{
	/// <summary>Canal de los efectos (con eco en la cueva) y canal del ambiente. Los dos se apagan bajo el agua.</summary>
	public const string World = "Mundo", Background = "Ambiente";
	private const int MaxVoices = 40;

	private static readonly Dictionary<string, AudioStream[]> Cache = new();
	private static Node? _root;
	private static int _voices;
	private static readonly bool Silent = DisplayServer.GetName() == "headless"; // los bots no necesitan oir

	public static void Setup(Node root)
	{
		_root = root;
		_voices = 0;
		if (AudioServer.GetBusIndex(World) >= 0) return;
		foreach (string name in new[] { World, Background })
		{
			int bus = AudioServer.BusCount;
			AudioServer.AddBus();
			AudioServer.SetBusName(bus, name);
			AudioServer.AddBusEffect(bus, new AudioEffectLowPassFilter { CutoffHz = 550 });
			AudioServer.AddBusEffect(bus, new AudioEffectReverb { RoomSize = 0.75f, Damping = 0.55f, Wet = 0.28f, Dry = 0.9f });
			AudioServer.SetBusEffectEnabled(bus, 0, false);
			AudioServer.SetBusEffectEnabled(bus, 1, false);
		}
	}

	public static void SetPlace(bool underwater, bool cave)
	{
		foreach (string name in new[] { World, Background }) AudioServer.SetBusEffectEnabled(AudioServer.GetBusIndex(name), 0, underwater);
		AudioServer.SetBusEffectEnabled(AudioServer.GetBusIndex(World), 1, cave);
	}

	/// <summary>Volumen general, de 0 a 1.</summary>
	public static float Volume
	{
		get => AudioServer.IsBusMute(0) ? 0 : Mathf.DbToLinear(AudioServer.GetBusVolumeDb(0));
		set { AudioServer.SetBusMute(0, value < 0.01f); AudioServer.SetBusVolumeDb(0, Mathf.LinearToDb(Math.Clamp(value, 0.01f, 1))); }
	}

	private static AudioStream[] Load(string name)
	{
		if (Cache.TryGetValue(name, out var list)) return list;
		var found = new List<AudioStream>();
		for (int i = 1; ResourceLoader.Exists($"res://assets/sonidos/{name}_{i}.wav"); i++)
			found.Add(GD.Load<AudioStream>($"res://assets/sonidos/{name}_{i}.wav"));
		if (found.Count == 0) GD.PushWarning($"No hay sonidos llamados {name}_1.wav");
		return Cache[name] = found.ToArray();
	}

	public static void Play(string name, Vector3 at, float db = 0, float pitch = 1, float reach = 28)
	{
		if (Silent || _root == null || _voices >= MaxVoices) return;
		if (_root.GetViewport().GetCamera3D() is { } cam && cam.GlobalPosition.DistanceTo(at) > reach) return;
		var options = Load(name);
		if (options.Length == 0) return;
		var player = new AudioStreamPlayer3D
		{
			Stream = options[GD.Randi() % options.Length], VolumeDb = db, PitchScale = pitch * (float)GD.RandRange(0.92, 1.08),
			UnitSize = 7, MaxDistance = reach, Bus = World, MaxPolyphony = 1,
		};
		_voices++;
		player.TreeExited += () => _voices--;
		player.Finished += player.QueueFree;
		_root.AddChild(player);
		player.GlobalPosition = at;
		player.Play();
	}

	/// <summary>Gotas al entrar o salir del agua.</summary>
	public static void Splash(Vector3 at, float size)
	{
		if (Silent || _root == null) return;
		var drops = new CpuParticles3D
		{
			Amount = (int)(10 + 22 * size), Lifetime = 0.75f, OneShot = true, Explosiveness = 0.95f,
			Mesh = Drop, Direction = Vector3.Up, Spread = 38, InitialVelocityMin = 1.6f + size, InitialVelocityMax = 2.6f + 2.4f * size,
			Gravity = Vector3.Down * 11, ScaleAmountMin = 0.4f + 0.3f * size, ScaleAmountMax = 0.7f + 0.8f * size,
			EmissionShape = CpuParticles3D.EmissionShapeEnum.Sphere, EmissionSphereRadius = 0.08f + 0.3f * size, Emitting = true,
		};
		_root.AddChild(drops);
		drops.GlobalPosition = at;
		drops.Finished += drops.QueueFree;
	}

	private static Mesh? _drop;
	private static Mesh Drop => _drop ??= new SphereMesh
	{
		Radius = 0.05f, Height = 0.1f, RadialSegments = 5, Rings = 2,
		Material = new StandardMaterial3D { AlbedoColor = new Color(0.85f, 0.96f, 1), Roughness = 0.3f },
	};
}
