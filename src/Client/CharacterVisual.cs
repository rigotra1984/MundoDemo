using System.Collections.Generic;
using System.Linq;
using Godot;
using Mundo.Shared;

namespace Mundo.Client;

/// <summary>El aspecto de un personaje: modelo, colores, animaciones y nombre flotante. No sabe nada de red.</summary>
public partial class CharacterVisual : Node3D
{
    private const float ModelScale = 0.8f;
    private const float SwimPivot = 0.85f; // altura de la cadera: el cuerpo se tumba girando sobre ella

    private readonly Node3D _tilt = new() { Position = Vector3.Up * SwimPivot };
    private Node3D? _model;
    private AnimationPlayer? _player;
    private Label3D? _label;
    private Skeleton3D _skeleton = null!;
    private MoveAnim _current = (MoveAnim)255;
    private float _tiltAngle;
    private float _busy;       // segundos que le quedan a un gesto suelto (rascarse, aterrizar...)
    private float _nextFidget; // cuando toca el siguiente
    private string _lastFidget = "";

    // Sonido de los pasos
    private readonly int[] _feet = new int[2];
    private readonly bool[] _lifted = new bool[2];
    private float _swimPhase;

    /// <summary>Los personajes del menu no hacen ruido.</summary>
    public bool Audible { get; set; } = true;

    public CharacterVisual() => AddChild(_tilt);

    public void Apply(CharacterData c, bool showName = false)
    {
        _model?.Free();
        var info = CharacterOptions.Classes[c.Class];
        _model = GD.Load<PackedScene>(info.Scene).Instantiate<Node3D>();
        _model.Rotation = new Vector3(0, Mathf.Pi, 0); // KayKit mira a +Z; Godot usa -Z como "adelante"
        _model.Scale = Vector3.One * ModelScale;
        _model.Position = Vector3.Down * SwimPivot;
        _tilt.AddChild(_model);
        Scale = Vector3.One * c.Height;

        var material = MakeMaterial(c, info, FindTexture(_model));
        foreach (var mesh in _model.FindChildren("*", "MeshInstance3D", true, false).OfType<MeshInstance3D>())
        {
            string n = mesh.Name;
            bool inHand = mesh.GetParent() is BoneAttachment3D b && b.BoneName.ToString().StartsWith("handslot");
            if (inHand) mesh.Visible = false;                      // sin armas en esta demo
            else if (n.EndsWith("_Cape")) mesh.Visible = c.Cape;
            else if (n.EndsWith("_Hat") || n.EndsWith("_Helmet")) mesh.Visible = c.HeadGear;
            mesh.MaterialOverride = material;
        }

        _player = _model.GetNode<AnimationPlayer>("AnimationPlayer");
        _skeleton = _model.FindChildren("*", "Skeleton3D", true, false).OfType<Skeleton3D>().First();
        _feet[0] = _skeleton.FindBone("foot.l");
        _feet[1] = _skeleton.FindBone("foot.r");
        SwimAnimations.AddTo(_player, _skeleton);
        GestureAnimations.AddTo(_player, _skeleton, info.Scene);
        _current = (MoveAnim)255;
        Play(MoveAnim.Idle);

        _label?.Free();
        _label = null;
        if (!showName) return;
        _label = new Label3D
        {
            Text = c.Name, Position = Vector3.Up * 2.45f, Billboard = BaseMaterial3D.BillboardModeEnum.Enabled,
            PixelSize = 0.0045f, FontSize = 56, OutlineSize = 16, Modulate = new Color("ffe9a8"), OutlineModulate = new Color(0, 0, 0, 0.85f),
        };
        AddChild(_label);
    }

    private static Texture2D? FindTexture(Node model) => model.FindChildren("*", "MeshInstance3D", true, false)
        .OfType<MeshInstance3D>().Select(m => (m.Mesh.SurfaceGetMaterial(0) as BaseMaterial3D)?.AlbedoTexture).FirstOrDefault(t => t != null);

    private static ShaderMaterial MakeMaterial(CharacterData c, CharacterOptions.ClassInfo info, Texture2D? atlas)
    {
        var cells = new int[32];
        foreach (int i in info.SkinCells) cells[i] = 1;
        foreach (int i in info.HairCells) cells[i] = 2;
        foreach (int i in info.ClothCells) cells[i] = 3;
        var m = new ShaderMaterial { Shader = GD.Load<Shader>("res://shaders/personaje.gdshader") };
        m.SetShaderParameter("atlas", atlas!);
        m.SetShaderParameter("cells", cells);
        m.SetShaderParameter("skin", CharacterOptions.Skins[c.Skin]);
        m.SetShaderParameter("hair", CharacterOptions.Hairs[c.Hair]);
        m.SetShaderParameter("cloth", CharacterOptions.Cloths[c.Cloth]);
        return m;
    }

    private static readonly Dictionary<MoveAnim, (string Name, float Speed)> Clips = new()
    {
        [MoveAnim.Idle] = ("Idle", 1), [MoveAnim.Walk] = ("Walking_A", 1.35f), [MoveAnim.Run] = ("Running_A", 1.25f),
        [MoveAnim.Back] = ("Walking_Backwards", 1.7f), [MoveAnim.StrafeLeft] = ("Running_Strafe_Left", 1.2f),
        [MoveAnim.StrafeRight] = ("Running_Strafe_Right", 1.2f), [MoveAnim.Air] = ("Jump_Idle", 1),
        [MoveAnim.SwimIdle] = ("nado/flotar", 1), [MoveAnim.Swim] = ("nado/nadar", 1),
        [MoveAnim.Wave] = ("gestos/saludar", 1), [MoveAnim.Dance] = ("gestos/bailar", 1), [MoveAnim.Scratch] = ("gestos/rascarse", 1),
        [MoveAnim.Cheer] = ("Cheer", 1), [MoveAnim.Sit] = ("Sit_Floor_Idle", 1), [MoveAnim.Stretch] = ("gestos/estirarse", 1),
        [MoveAnim.Bow] = ("gestos/reverencia", 1), [MoveAnim.Clap] = ("gestos/aplaudir", 1),
    };

    // Lo que hace el personaje por su cuenta cuando esta parado, y con que frecuencia relativa.
    private static readonly (string Clip, float Weight)[] Fidgets =
    {
        ("gestos/mirar", 4), ("gestos/rascarse", 2.5f), ("gestos/estirarse", 2), ("gestos/impaciente", 2),
        ("gestos/barriga", 1.5f), ("gestos/pasito", 1.2f), ("gestos/saludar", 1),
    };

    private const float Blend = 0.18f, SoftBlend = 0.35f;

    private static bool IsStep(MoveAnim a) => a is >= MoveAnim.Walk and <= MoveAnim.StrafeRight;
    private static bool IsSwim(MoveAnim a) => a is MoveAnim.SwimIdle or MoveAnim.Swim;

    public void Play(MoveAnim anim)
    {
        if (anim == _current || _player == null || !Clips.ContainsKey(anim)) return;
        var before = _current;
        _current = anim;
        _busy = 0;
        _nextFidget = (float)GD.RandRange(2.5, 7);
        SoundOfChange(before, anim);

        if (anim == MoveAnim.Idle && before == MoveAnim.Air) { PlayOnce("Jump_Land", 0.08f); return; } // dobla las rodillas al caer
        if (anim == MoveAnim.Sit) { PlayOnce("Sit_Floor_Down", SoftBlend); return; }                    // y al terminar se queda sentado
        // Andar y correr comparten el compas: al cambiar de uno a otro el pie sigue donde iba.
        float phase = IsStep(before) && IsStep(anim) ? (float)(_player.CurrentAnimationPosition / _player.CurrentAnimationLength) : -1;
        PlayLoop(IsStep(anim) || anim == MoveAnim.Air || IsSwim(anim) ? Blend : SoftBlend);
        if (phase >= 0) _player.Seek(phase * _player.CurrentAnimationLength);
    }

    private void PlayLoop(float blend)
    {
        var (name, speed) = Clips[_current];
        // Los gestos con final (saludar, aplaudir) duran lo mismo que su clip; el resto se repite.
        if (!name.StartsWith(GestureAnimations.Library) && _current != MoveAnim.Cheer)
            _player!.GetAnimation(name).LoopMode = Animation.LoopModeEnum.Linear;
        _player!.Play(name, blend, speed);
    }

    private void PlayOnce(string clip, float blend)
    {
        _player!.Play(clip, blend);
        _busy = (float)_player.GetAnimation(clip).Length;
    }

    /// <summary>Gestos espontaneos y sonido de los pasos. Llamar una vez por fotograma.</summary>
    public void Animate(float delta)
    {
        if (_player == null) return;
        if (_busy > 0)
        {
            // Se funde con la animacion base un poco antes de acabar, para que no haya corte.
            if ((_busy -= delta) <= SoftBlend * 0.6f) { _busy = 0; PlayLoop(SoftBlend); }
        }
        else if (_current == MoveAnim.Idle && (_nextFidget -= delta) <= 0)
        {
            _nextFidget = (float)GD.RandRange(3, 9);
            PlayOnce(_lastFidget = PickFidget(), SoftBlend);
        }
        if (Audible) Footsteps();
    }

    private string PickFidget()
    {
        float total = Fidgets.Where(f => f.Clip != _lastFidget).Sum(f => f.Weight), roll = GD.Randf() * total;
        foreach (var (clip, weight) in Fidgets)
            if (clip != _lastFidget && (roll -= weight) <= 0) return clip;
        return Fidgets[0].Clip;
    }

    // ---------- Sonido ----------

    private void SoundOfChange(MoveAnim before, MoveAnim now)
    {
        if (!Audible || before == (MoveAnim)255) return;
        if (IsSwim(now) && !IsSwim(before))
        {
            bool dive = before == MoveAnim.Air;
            Sfx.Play("chapuzon", GlobalPosition, dive ? 0 : -10, dive ? 1 : 1.2f, 45);
            Sfx.Splash(GlobalPosition + Vector3.Up * WaterVolume.DepthAt(GlobalPosition), dive ? 1 : 0.4f);
        }
        else if (now == MoveAnim.Air)
        {
            if (IsSwim(before)) { Sfx.Play("brazada", GlobalPosition, -2); Sfx.Splash(GlobalPosition + Vector3.Up, 0.5f); }
            else Sfx.Play("salto", GlobalPosition, -15);
        }
        else if (before == MoveAnim.Air) Sfx.Play(GroundSound(), GlobalPosition, -1, 0.8f); // caer suena mas grave que pisar
    }

    /// <summary>Suena un paso justo cuando un pie de la animacion baja al suelo.</summary>
    private void Footsteps()
    {
        if (IsStep(_current))
        {
            for (int i = 0; i < 2; i++)
            {
                float y = _skeleton.GetBoneGlobalPose(_feet[i]).Origin.Y;
                if (y > 0.24f) _lifted[i] = true;
                else if (_lifted[i] && y < 0.19f)
                {
                    _lifted[i] = false;
                    Sfx.Play(GroundSound(), GlobalPosition, _current == MoveAnim.Walk ? -15 : -9, 1, 22);
                }
            }
            return;
        }
        if (_current != MoveAnim.Swim) return;
        float phase = (float)(_player!.CurrentAnimationPosition / _player.CurrentAnimationLength) * 2 % 1; // dos brazadas por ciclo
        if (phase < _swimPhase)
        {
            float depth = WaterVolume.DepthAt(GlobalPosition);
            if (depth < PlayerMotor.FloatDepth + 0.5f) Sfx.Play("brazada", GlobalPosition, -9);
            else Sfx.Play("gota_grande", GlobalPosition, -14, 0.6f); // buceando
        }
        _swimPhase = phase;
    }

    private string GroundSound()
    {
        var p = GlobalPosition;
        if (WaterVolume.DepthAt(p) > 0.08f) return "paso_agua";
        if (Cave.DepthAt(p) > 0) return "paso_piedra";
        var hit = GetWorld3D().DirectSpaceState.IntersectRay(PhysicsRayQueryParameters3D.Create(p + Vector3.Up * 0.5f, p + Vector3.Down * 0.6f, 1));
        if (hit.Count == 0 || hit["collider"].AsGodotObject() is Terrain)
            return Terrain.GroundAt(p.X, p.Z) == Terrain.Ground.Stone ? "paso_piedra" : "paso_hierba";
        return hit["collider"].AsGodotObject() is Node n && n.Name.ToString().StartsWith("Roca") ? "paso_piedra" : "paso_madera";
    }

    /// <summary>Tumba el cuerpo al nadar. Llamar una vez por fotograma.</summary>
    public void UpdateTilt(float pitch, float verticalSpeed, float delta)
    {
        float target = 0;
        if (_current == MoveAnim.Swim)
            target = -Mathf.DegToRad(78) + Mathf.Clamp(pitch + verticalSpeed * 0.08f, -0.9f, 0.9f);
        else if (_current == MoveAnim.SwimIdle) target = -Mathf.DegToRad(12);
        _tiltAngle = Mathf.LerpAngle(_tiltAngle, target, 1 - Mathf.Exp(-9 * delta));
        _tilt.Rotation = new Vector3(_tiltAngle, 0, 0);
        _tilt.Position = Vector3.Up * (SwimPivot - 0.22f * _tiltAngle); // tumbado flota un poco mas arriba, con la espalda fuera
    }
}
