using System;
using System.Collections.Generic;
using System.Linq;
using Godot;
using Mundo.Shared;

namespace Mundo.Client;

/// <summary>Lo que da ambiente segun donde estes: sonido de fondo, luz dentro de la cueva y nubes que se mueven.</summary>
public partial class Ambience : Node
{
	private readonly Node3D _world;
	private readonly Godot.Environment _env;
	private readonly DirectionalLight3D _sun;
	private readonly float _ambientLight, _sunLight, _fogDensity;
	private readonly Color _fogColor;
	private readonly List<Node3D> _clouds;
	private readonly AudioStreamPlayer _forest, _cave, _shore, _bubbles;
	private float _dark, _roosterIn = 12;

	public Ambience(Node3D world)
	{
		_world = world;
		_env = world.GetNode<WorldEnvironment>("Ambiente").Environment;
		_sun = world.GetNode<DirectionalLight3D>("Sol");
		// Compatibility suma el sol ya en sRGB y lo quema todo; con esto queda con el brillo de Forward+.
		if (Platform.Compatibility) _sun.LightEnergy *= 0.45f;
		(_ambientLight, _sunLight, _fogDensity, _fogColor) = (_env.AmbientLightEnergy, _sun.LightEnergy, _env.FogDensity, _env.FogLightColor);
		_clouds = world.GetNode("Horizonte").GetChildren().OfType<Node3D>().Where(n => n.Name.ToString().StartsWith("Nube")).ToList();
		_forest = Loop("ambiente_bosque.mp3");
		_cave = Loop("ambiente_cueva.ogg");
		_shore = Loop("orilla.wav");
		_bubbles = Loop("burbujas.wav");
	}

	private AudioStreamPlayer Loop(string file)
	{
		var stream = GD.Load<AudioStream>("res://assets/sonidos/" + file);
		if (stream is AudioStreamMP3 mp3) mp3.Loop = true;
		else if (stream is AudioStreamOggVorbis ogg) ogg.Loop = true;
		else if (stream is AudioStreamWav wav)
		{
			wav.LoopMode = AudioStreamWav.LoopModeEnum.Forward;
			wav.LoopEnd = (int)(wav.GetLength() * wav.MixRate);
		}
		var p = new AudioStreamPlayer { Stream = stream, VolumeDb = -80, Bus = Sfx.Background };
		AddChild(p);
		return p;
	}

	public override void _Ready()
	{
		if (DisplayServer.GetName() == "headless") return;
		foreach (var p in new[] { _forest, _cave, _shore, _bubbles }) p.Play();
	}

	public void Update(Vector3 camera, float delta)
	{
		float inside = Cave.DepthAt(camera);
		bool under = WaterVolume.DepthAt(camera) > 0;
		_dark = Mathf.Lerp(_dark, inside, 1 - Mathf.Exp(-3 * delta));

		// En la cueva se apaga la luz del cielo y mandan las antorchas.
		_env.AmbientLightEnergy = Mathf.Lerp(_ambientLight, 0.16f, _dark);
		_env.FogLightColor = _fogColor.Lerp(new Color("191624"), _dark);
		_env.FogDensity = Mathf.Lerp(_fogDensity, 0.012f, _dark);

		float shore = Terrain.Smooth(50, 32, new Vector2(camera.X, camera.Z).DistanceTo(Terrain.Lake)) * Terrain.Smooth(25, 6, camera.Y);
		// El archivo del bosque esta grabado muy bajo, de ahi la ganancia.
		Fade(_forest, (1 - _dark) * (under ? 0.35f : 1), 17, delta);
		Fade(_shore, (1 - _dark) * (under ? 0 : shore), -15, delta);
		Fade(_cave, _dark, -5, delta);
		Fade(_bubbles, under ? 1 : 0, -10, delta);
		Sfx.SetPlace(under, _dark > 0.3f);

		foreach (var c in _clouds)
		{
			var p = c.Position + new Vector3(1.1f * delta, 0, 0.35f * delta);
			if (p.X > 160) p.X = -160;
			if (p.Z > 140) p.Z = -140;
			c.Position = p;
		}
		if ((_roosterIn -= delta) > 0) return;
		_roosterIn = 45 + GD.Randf() * 80;
		Sfx.Play("gallo", new Vector3(-49, 6, 18), 0, 1, 60);
	}

	private static void Fade(AudioStreamPlayer p, float amount, float db, float delta)
	{
		float now = Mathf.DbToLinear(p.VolumeDb), to = amount * Mathf.DbToLinear(db);
		p.VolumeDb = Mathf.LinearToDb(Math.Max(0.0001f, Mathf.Lerp(now, to, 1 - Mathf.Exp(-2.5f * delta))));
	}
}
