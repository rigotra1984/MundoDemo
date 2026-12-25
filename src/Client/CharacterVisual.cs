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
    private MoveAnim _current = (MoveAnim)255;
    private float _tiltAngle;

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
        SwimAnimations.AddTo(_player, _model.FindChildren("*", "Skeleton3D", true, false).OfType<Skeleton3D>().First());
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
    };

    public void Play(MoveAnim anim)
    {
        if (anim == _current || _player == null) return;
        _current = anim;
        var (name, speed) = Clips[anim];
        _player.GetAnimation(name).LoopMode = Animation.LoopModeEnum.Linear;
        _player.Play(name, 0.18, speed);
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
