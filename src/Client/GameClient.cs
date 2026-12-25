using System;
using System.Collections.Generic;
using System.Linq;
using Godot;
using Mundo.Client.UI;
using Mundo.Shared;

namespace Mundo.Client;

/// <summary>Coordina el cliente: conexion, pantallas y jugadores del mundo.</summary>
public partial class GameClient : Node
{
    private const double InterpolationDelay = 0.1; // segundos que los demas van "en el pasado"
    private const double FaunaDelay = 0.1;         // los animales llegan mas espaciados: un poco mas de margen
    private const string SettingsPath = "user://cliente.cfg";

    private NetApi _net = null!;
    private int _port;
    private string _token = "", _address = "127.0.0.1";
    private bool _bot, _connected;
    private double _connectTimeout;

    private Node3D _world = null!;
    private readonly FollowCamera _camera = new() { Name = "Camara", Fov = 65, Near = 0.1f, Far = 600 };
    private readonly CharacterVisual _preview = new() { Visible = false, Audible = false };
    private Ambience _ambience = null!;
    private readonly Birds _birds = new() { Name = "Aves" };
    private readonly Dictionary<int, AnimalVisual> _animals = new();
    private readonly List<Vector3> _people = new();
    private readonly CanvasLayer _ui = new();
    private readonly Gamepad _pad = new() { Name = "Mando" };
    private Control? _screen;
    private List<CharacterData> _characters = new();
    private string _lastCharacter = "";

    private LocalPlayer? _local;
    private CharacterData? _entering;
    private readonly Dictionary<int, RemotePlayer> _remotes = new();
    private uint _lastTick;
    private double _clock, _pingTimer;
    private int _ping, _botSeconds;

    public void Start(NetApi net, int port, bool bot, string address)
    {
        _net = net; _port = port; _bot = bot;
        Controls.Register();
        Platform.Apply(GetViewport());
        LoadSettings();
        if (Main.Arg("connect") != null) _address = address;

        _world = GD.Load<PackedScene>("res://escenas/Mundo.tscn").Instantiate<Node3D>();
        AddChild(_world);
        AddChild(_camera);
        AddChild(_ui);
        AddChild(_pad);
        _world.AddChild(_preview);
        Sfx.Setup(_world);
        _world.AddChild(_birds);
        AddChild(_ambience = new Ambience(_world) { Name = "Ambientacion" });
        _camera.MakeCurrent();

        net.CharactersReceived += OnCharacters;
        net.ErrorReceived += OnError;
        net.EnteredWorld += OnEntered;
        net.LeftWorld += () => { ClearWorld(); };
        net.PlayerJoined += (id, c) =>
        {
            if (_remotes.Remove(id, out var old)) old.QueueFree();
            var r = new RemotePlayer { Name = $"Remoto{id}" };
            _world.AddChild(r);
            r.Setup(c);
            _remotes[id] = r;
        };
        net.PlayerLeft += id => { if (_remotes.Remove(id, out var r)) r.QueueFree(); };
        net.SnapshotReceived += OnSnapshot;
        net.FaunaReceived += OnFauna;
        net.PongReceived += ms => _ping = _ping == 0 ? ms : (_ping * 3 + ms) / 4;

        Multiplayer.ConnectedToServer += () => { _connected = true; _net.SendLogin(_token); };
        Multiplayer.ConnectionFailed += () => Disconnect("No se pudo conectar con el servidor.");
        Multiplayer.ServerDisconnected += () => Disconnect("Se perdió la conexión con el servidor.");

        ShowConnect("");
        if (_bot) Join(_address, 15);
    }

    // ---------- Conexion ----------

    /// <summary>Tu "cuenta" en esta demo es una clave aleatoria guardada en este equipo. Aqui iria un login de verdad.</summary>
    private void LoadSettings()
    {
        var cfg = new ConfigFile();
        cfg.Load(SettingsPath);
        Sfx.Volume = cfg.GetValue("cliente", "volumen", 0.8f).AsSingle();
        _token = _bot ? Guid.NewGuid().ToString("N") : cfg.GetValue("cuenta", "clave", "").AsString();
        _address = cfg.GetValue("cliente", "servidor", "127.0.0.1").AsString();
        if (_token != "") return;
        _token = Convert.ToHexString(System.Security.Cryptography.RandomNumberGenerator.GetBytes(24));
        cfg.SetValue("cuenta", "clave", _token);
        Save(cfg);
    }

    /// <summary>Sin permiso de escritura se puede jugar, pero la clave (y con ella tus personajes) se pierde al salir.</summary>
    private static void Save(ConfigFile cfg)
    {
        var error = cfg.Save(SettingsPath);
        if (error != Error.Ok) GD.PushWarning($"No se pudo guardar {ProjectSettings.GlobalizePath(SettingsPath)}: {error}");
    }

    private void SaveVolume(float volume)
    {
        Sfx.Volume = volume;
        var cfg = new ConfigFile();
        cfg.Load(SettingsPath);
        cfg.SetValue("cliente", "volumen", volume);
        Save(cfg);
    }

    private void Join(string address, double timeout)
    {
        address = address.Trim();
        int port = _port;
        if (address.Count(ch => ch == ':') == 1 && int.TryParse(address.Split(':')[1], out int p)) { port = p; address = address.Split(':')[0]; }
        var peer = new ENetMultiplayerPeer();
        if (address == "" || peer.CreateClient(address, port) != Error.Ok)
        {
            (_screen as ConnectScreen)?.SetStatus("Esa dirección no es válida.", false);
            return;
        }
        Multiplayer.MultiplayerPeer = peer;
        _connectTimeout = timeout;
        (_screen as ConnectScreen)?.SetStatus("Conectando…", true);
        if (_bot) return;
        var cfg = new ConfigFile();
        cfg.Load(SettingsPath);
        cfg.SetValue("cliente", "servidor", _address = address + (port == _port ? "" : $":{port}"));
        Save(cfg);
    }

    /// <summary>Lanza otra copia del juego como servidor. Se cierra sola cuando todos se van.</summary>
    private void HostLocal()
    {
        var args = new List<string> { "--headless" };
        if (OS.HasFeature("editor")) { args.Add("--path"); args.Add(ProjectSettings.GlobalizePath("res://")); }
        args.AddRange(new[] { "--", "--server", "--auto-exit", $"--port={_port}" });
        if (OS.CreateProcess(OS.GetExecutablePath(), args.ToArray()) < 0)
        {
            (_screen as ConnectScreen)?.SetStatus("No se pudo arrancar el servidor en este equipo.", false);
            return;
        }
        Join("127.0.0.1", 20);
    }

    private void Disconnect(string reason)
    {
        _connected = false;
        _connectTimeout = 0;
        _characters.Clear();
        ClearWorld();
        Multiplayer.MultiplayerPeer?.Close();
        Multiplayer.MultiplayerPeer = null;
        if (reason != "") GD.Print($"[cliente] {reason}");
        ShowConnect(reason);
    }

    // ---------- Pantallas ----------

    private void SetScreen(Control? next)
    {
        _screen?.QueueFree();
        _screen = next;
        if (next != null) _ui.AddChild(next);
        _pad.Screen = next;
        _pad.FocusScreen();
    }

    private void ShowConnect(string status)
    {
        _preview.Visible = false;
        var s = new ConnectScreen(_address);
        s.Join += a => Join(a, 8);
        s.Host += HostLocal;
        SetScreen(s);
        s.SetStatus(status, false);
    }

    private void OnCharacters(Godot.Collections.Array<Godot.Collections.Dictionary> list)
    {
        _connectTimeout = 0;
        bool created = _characters.Count > 0 || _screen is CreateScreen;
        var old = _characters.Select(c => c.Id).ToHashSet();
        _characters = list.Select(CharacterData.FromDict).ToList();
        if (created && _characters.FirstOrDefault(c => !old.Contains(c.Id)) is { } fresh) _lastCharacter = fresh.Id;

        if (_bot && _characters.Count == 0)
        {
            string name = "Bot";
            for (int i = 0; i < 6; i++) name += (char)('a' + GD.Randi() % 26);
            _net.SendCreate(new CharacterData
            {
                Name = name, Class = (int)(GD.Randi() % 5), Skin = (int)(GD.Randi() % 6), Hair = (int)(GD.Randi() % 8),
                Cloth = (int)(GD.Randi() % 8), Cape = GD.Randi() % 2 == 0, HeadGear = GD.Randi() % 2 == 0,
            });
        }
        else if (_bot) Enter(_characters[0]);
        else if (_characters.Count == 0) ShowCreate();
        else ShowSelect();
    }

    private void ShowSelect()
    {
        var current = _characters.FirstOrDefault(c => c.Id == _lastCharacter) ?? _characters[0];
        var s = new SelectScreen(_characters, current);
        s.Selected += c => { _lastCharacter = c.Id; ShowPreview(c); };
        s.Enter += Enter;
        s.Delete += c => _net.SendDelete(c.Id);
        s.Create += ShowCreate;
        s.Back += () => Disconnect("");
        SetScreen(s);
        ShowPreview(current);
    }

    private void ShowCreate()
    {
        var s = new CreateScreen(_characters.Count > 0);
        s.Changed += ShowPreview;
        s.Create += _net.SendCreate;
        s.Back += ShowSelect;
        SetScreen(s);
    }

    private void ShowPreview(CharacterData c)
    {
        _preview.Visible = true;
        _preview.Apply(c);
    }

    private void OnError(string message)
    {
        GD.Print($"[cliente] {message}");
        if (_screen is CreateScreen c) c.ShowError(message);
        else if (_screen is SelectScreen s) s.ShowError(message);
        else if (_screen is ConnectScreen) Disconnect(message);
    }

    // ---------- Mundo ----------

    private void Enter(CharacterData c)
    {
        _entering = c;
        _lastCharacter = c.Id;
        _net.SendEnter(c.Id);
    }

    private void OnEntered(int id, Vector3 position, float yaw)
    {
        if (_entering == null) return;
        _preview.Visible = false;
        _lastTick = 0;
        _local = new LocalPlayer(_net, _camera) { Name = "Yo" };
        if (_bot) _local.Brain = new BotBrain().Think;
        _world.AddChild(_local);
        _local.Spawn(_entering, position, yaw);
        _camera.Enabled = true;

        var hud = new Hud(_entering);
        hud.Leave += _net.SendLeave;
        hud.Resume += ToggleMenu;
        hud.Emote += i => _local?.Emote(i);
        hud.VolumeChanged += SaveVolume;
        SetScreen(hud);
    }

    private void ClearWorld()
    {
        _camera.Disable();
        _local?.QueueFree();
        _local = null;
        _entering = null;
        foreach (var r in _remotes.Values) r.QueueFree();
        _remotes.Clear();
        foreach (var a in _animals.Values) a.QueueFree();
        _animals.Clear();
    }

    private void ToggleMenu()
    {
        if (_screen is not Hud hud) return;
        hud.MenuOpen = !hud.MenuOpen;
        if (hud.MenuOpen) _camera.Disable(); else _camera.Enabled = true;
        _pad.FocusScreen();
    }

    private void OnSnapshot(byte[] data)
    {
        if (_local == null) return;
        var s = Snapshot.Unpack(data);
        if (s.Tick <= _lastTick) return; // UDP puede desordenar: ignora fotos viejas
        _lastTick = s.Tick;
        _local.Receive(s);
        double time = s.Tick / (double)Protocol.TickRate;
        // Reloj suave que persigue al del servidor; si se separa mucho, salta.
        double target = time - InterpolationDelay;
        _clock = Math.Abs(target - _clock) > 0.5 ? target : Mathf.Lerp(_clock, target, 0.1);
        foreach (var o in s.Others)
            if (_remotes.TryGetValue(o.Id, out var r)) r.Push(time, o);
    }

    private void OnFauna(byte[] data)
    {
        if (_local == null || DisplayServer.GetName() == "headless") return;
        var (tick, animals) = FaunaPacket.Unpack(data);
        double time = tick / (double)Protocol.TickRate;
        foreach (var s in animals)
        {
            if (!_animals.TryGetValue(s.Id, out var a))
            {
                _animals[s.Id] = a = new AnimalVisual { Name = $"{s.Kind}{s.Id}" };
                _world.AddChild(a);
                a.Setup(s);
            }
            if (time > a.LastSeen) a.Push(time, s);
        }
    }

    public override void _UnhandledInput(InputEvent e)
    {
        if (_camera.Enabled)
        {
            int extra = e is InputEventJoypadButton && Input.IsActionPressed("pad_more_emotes") ? 4 : 0;
            for (int i = 0; i < Emotes.All.Length; i++)
                if (e.IsActionPressed($"emote_{i + 1}")) _local?.Emote(i + extra);
            if (_local != null && e.IsActionPressed("pad_recenter")) _camera.Recenter(_local.Motor.Yaw);
        }
        if (e.IsActionPressed("menu")) ToggleMenu();
        else if (e.IsActionPressed("pad_back"))
        {
            if (_screen is Hud { MenuOpen: true }) ToggleMenu();
            else if (_screen is CreateScreen && _characters.Count > 0) ShowSelect();
            else if (_screen is SelectScreen) Disconnect("");
        }
        // Girar el personaje en las pantallas de seleccion y creacion.
        if (_preview.Visible && e is InputEventMouseMotion { ButtonMask: not 0 } m) _preview.RotateY(m.Relative.X * 0.01f);
    }

    public override void _Process(double delta)
    {
        if (_connectTimeout > 0 && (_connectTimeout -= delta) <= 0)
            Disconnect("El servidor no responde. Revisa la dirección y que esté encendido.");

        _people.Clear();
        if (_local != null) _people.Add(_local.GlobalPosition);
        foreach (var r in _remotes.Values) if (r.Visible) _people.Add(r.GlobalPosition);
        _birds.Update(_people, (float)delta);
        _ambience.Update(_camera.GlobalPosition, (float)delta);

        if (_local == null) { MenuCamera(); _preview.RotateY(Controls.LookStick.X * 3 * (float)delta); _preview.Animate((float)delta); return; }

        _clock += delta;
        foreach (var r in _remotes.Values) r.Render(_clock, (float)delta);
        foreach (var a in _animals.Values) a.Render(_clock - FaunaDelay, (float)delta);

        _pingTimer -= delta;
        if (_connected && _pingTimer <= 0)
        {
            _pingTimer = 1;
            _net.SendPing();
            if (_bot && ++_botSeconds % 10 == 0)
                GD.Print($"[bot] {_botSeconds} s, ping {_ping} ms, correcciones {_local.Corrections}, ve a {_remotes.Values.Count(r => r.Visible)}, {_local.Motor.Anim} en {_local.Motor.GlobalPosition:F1}");
        }
        (_screen as Hud)?.Refresh(_local.Motor, _remotes.Count + 1, _ping, _local.Corrections, WaterVolume.DepthAt(_camera.GlobalPosition) > 0);
    }

    /// <summary>Camara de los menus: panoramica del lago, o primer plano del personaje.</summary>
    private void MenuCamera()
    {
        if (_preview.Visible)
        {
            var spot = _world.GetNode<Marker3D>("EscenarioDePersonaje");
            _preview.Position = spot.Position;
            var front = spot.GlobalTransform.Basis;
            _camera.GlobalPosition = spot.GlobalPosition + front * new Vector3(0, 1.25f, -4.3f);
            _camera.LookAt(spot.GlobalPosition + Vector3.Up * 0.95f, Vector3.Up);
            if (!_preview.HasMeta("listo")) { _preview.SetMeta("listo", true); _preview.Rotation = spot.Rotation; }
            return;
        }
        float a = Time.GetTicksMsec() * 0.00004f + 2.5f;
        _camera.GlobalPosition = new Vector3(20 + Mathf.Cos(a) * 46, 15, 6 + Mathf.Sin(a) * 40);
        _camera.LookAt(new Vector3(14, 1, 6), Vector3.Up);
    }
}
