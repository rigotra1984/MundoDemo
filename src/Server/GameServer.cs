using System;
using System.Collections.Generic;
using System.Linq;
using System.Runtime.InteropServices;
using Godot;
using Mundo.Shared;

namespace Mundo.Server;

/// <summary>
/// El servidor autoritativo. Recibe teclas, simula a todos los jugadores y reparte el resultado.
/// Arranca con:  godot --headless --path . -- --server
/// </summary>
public partial class GameServer : Node
{
	private class Session
	{
		public int Peer;
		public string? Account;
		public ServerPlayer? Player;
	}

	private class ServerPlayer
	{
		public required CharacterData Character;
		public required PlayerMotor Motor;
		public readonly Queue<PlayerInput> Pending = new();
		public uint LastReceived, LastProcessed;
		public float Credits;
	}

	private const int MaxPending = 30;
	private const float MaxCredits = 20;
	private const double AutosaveSeconds = 30;

	private readonly Dictionary<int, Session> _sessions = new();
	private NetApi _net = null!;
	private ICharacterStore _store = null!;
	private Node3D _world = null!;
	private FaunaSim _fauna = null!;
	private readonly List<FaunaSim.Person> _people = new();
	private Vector3 _spawn;
	private float _spawnYaw;
	private uint _tick;
	private double _autosave, _idle;
	private bool _autoExit;
	private PosixSignalRegistration? _ctrlC;

	public void Start(NetApi net, int port, string dataDir, bool autoExit)
	{
		_net = net;
		_autoExit = autoExit;
		GetTree().AutoAcceptQuit = false;

		var peer = new ENetMultiplayerPeer();
		var err = peer.CreateServer(port, Protocol.MaxPeers);
		if (err != Error.Ok)
		{
			GD.PrintErr($"[servidor] No se pudo abrir el puerto {port} ({err}). ¿Ya hay otro servidor en marcha?");
			GetTree().Quit(1);
			return;
		}
		Multiplayer.MultiplayerPeer = peer;
		Multiplayer.PeerConnected += id => _sessions[(int)id] = new Session { Peer = (int)id };
		Multiplayer.PeerDisconnected += id => { LeaveWorld((int)id); _sessions.Remove((int)id); };

		string file = System.IO.Path.Combine(ProjectSettings.GlobalizePath(dataDir), "personajes.json");
		_store = new JsonCharacterStore(file);

		_world = GD.Load<PackedScene>("res://escenas/Mundo.tscn").Instantiate<Node3D>();
		AddChild(_world);
		var spawn = _world.GetNode<Marker3D>("PuntoDeAparicion");
		_spawn = spawn.GlobalPosition;
		_spawnYaw = spawn.GlobalRotation.Y;

		_fauna = new FaunaSim(_world);

		net.LoginReceived += OnLogin;
		net.CreateReceived += OnCreate;
		net.DeleteReceived += OnDelete;
		net.EnterReceived += OnEnter;
		net.LeaveReceived += p => { if (LeaveWorld(p)) { _net.SendLeft(p); SendList(p); } };
		net.InputReceived += OnInput;

		_ctrlC = PosixSignalRegistration.Create(PosixSignal.SIGINT, ctx =>
		{
			ctx.Cancel = true; // Ctrl+C: guardar antes de cerrar
			Callable.From(Shutdown).CallDeferred();
		});

		GD.Print($"[servidor] Escuchando en el puerto UDP {port}. Personajes en: {file}");
	}

	// ---------- Cuenta y personajes ----------

	private bool TryAccount(int peer, out Session s, out string account)
	{
		account = "";
		if (!_sessions.TryGetValue(peer, out s!) || s.Account == null) return false;
		account = s.Account;
		return true;
	}

	private void OnLogin(int peer, int version, string token)
	{
		if (!_sessions.TryGetValue(peer, out var s)) return;
		if (version != Protocol.Version) { _net.SendError(peer, "Tu versión del juego no coincide con la del servidor."); return; }
		if (token.Length is < 16 or > 128 || s.Player != null) return;
		s.Account = JsonCharacterStore.AccountFromToken(token);
		SendList(peer);
	}

	private void SendList(int peer)
	{
		if (!TryAccount(peer, out _, out var account)) return;
		var list = new Godot.Collections.Array<Godot.Collections.Dictionary>();
		foreach (var c in _store.List(account)) list.Add(c.ToDict());
		_net.SendCharacters(peer, list);
	}

	private void OnCreate(int peer, CharacterData c)
	{
		if (!TryAccount(peer, out _, out var account)) return;
		string? error = CharacterData.ValidateName(c.Name);
		if (error == null && _store.NameTaken(c.Name)) error = "Ese nombre ya está en uso.";
		if (error == null && _store.List(account).Count >= Protocol.MaxCharactersPerAccount) error = "Ya tienes el máximo de personajes.";
		if (error != null) { _net.SendError(peer, error); return; }

		c.Id = Guid.NewGuid().ToString("N");
		c.Name = char.ToUpper(c.Name[0]) + c.Name[1..].ToLower();
		_store.Add(account, c);
		GD.Print($"[servidor] Personaje creado: {c.Name} ({CharacterOptions.Classes[c.Class].Name})");
		SendList(peer);
	}

	private void OnDelete(int peer, string id)
	{
		if (!TryAccount(peer, out _, out var account)) return;
		if (InWorld(id)) { _net.SendError(peer, "Ese personaje está dentro del mundo."); return; }
		_store.Delete(account, id);
		SendList(peer);
	}

	private bool InWorld(string characterId) => _sessions.Values.Any(s => s.Player?.Character.Id == characterId);

	// ---------- Entrar y salir del mundo ----------

	private void OnEnter(int peer, string id)
	{
		if (!TryAccount(peer, out var s, out var account) || s.Player != null) return;
		var c = _store.List(account).FirstOrDefault(x => x.Id == id);
		if (c == null) return;
		if (InWorld(id)) { _net.SendError(peer, "Ese personaje ya está dentro del mundo."); return; }

		var motor = new PlayerMotor { Name = $"Jugador{peer}" };
		_world.AddChild(motor);
		var pos = c.HasPosition ? new Vector3(c.X, c.Y, c.Z) : _spawn + new Vector3(GD.Randf() * 3 - 1.5f, 0, GD.Randf() * 3 - 1.5f);
		motor.Restore(new MotorState { Position = pos + Vector3.Up * 0.05f });
		motor.Face(c.HasPosition ? c.Yaw : _spawnYaw);
		s.Player = new ServerPlayer { Character = c, Motor = motor };

		_net.SendEntered(peer, pos, motor.Yaw);
		foreach (var o in _sessions.Values.Where(o => o.Player != null && o.Peer != peer))
		{
			_net.SendPlayerJoined(o.Peer, peer, c);
			_net.SendPlayerJoined(peer, o.Peer, o.Player!.Character);
		}
		GD.Print($"[servidor] {c.Name} entra al mundo. Jugadores: {_sessions.Values.Count(x => x.Player != null)}");
	}

	private bool LeaveWorld(int peer)
	{
		if (!_sessions.TryGetValue(peer, out var s) || s.Player == null) return false;
		StorePosition(s.Player);
		_store.Save();
		GD.Print($"[servidor] {s.Player.Character.Name} sale del mundo.");
		s.Player.Motor.QueueFree();
		s.Player = null;
		foreach (var o in _sessions.Values.Where(o => o.Player != null)) _net.SendPlayerLeft(o.Peer, peer);
		return true;
	}

	private static void StorePosition(ServerPlayer p)
	{
		var pos = p.Motor.GlobalPosition;
		(p.Character.X, p.Character.Y, p.Character.Z) = (pos.X, pos.Y, pos.Z);
		p.Character.Yaw = p.Motor.Yaw;
		p.Character.HasPosition = true;
	}

	// ---------- Simulacion ----------

	private void OnInput(int peer, byte[] data)
	{
		if (!_sessions.TryGetValue(peer, out var s) || s.Player is not { } p) return;
		foreach (var input in PlayerInput.Unpack(data))
		{
			if (input.Seq <= p.LastReceived) continue; // repetido o viejo
			p.LastReceived = input.Seq;
			p.Pending.Enqueue(input);
			if (p.Pending.Count > MaxPending) p.Pending.Dequeue();
		}
	}

	public override void _PhysicsProcess(double delta)
	{
		if (_world == null) return;
		_tick++;
		foreach (var s in _sessions.Values)
		{
			if (s.Player is not { } p) continue;

			// Anti speed-hack: cada tick ganas permiso para UN movimiento. Quien mande de mas, espera;
			// quien tuvo un tiron de red puede ponerse al dia con los permisos acumulados.
			p.Credits = Mathf.Min(p.Credits + 1, MaxCredits);
			while (p.Pending.Count > 0 && p.Credits >= 1)
			{
				var input = p.Pending.Dequeue();
				p.Credits -= 1;
				p.Motor.Simulate(input);
				p.LastProcessed = input.Seq;
			}
			if (p.Motor.GlobalPosition.Y < -40) p.Motor.Restore(new MotorState { Position = _spawn }); // red de seguridad
		}
		if (_tick % Protocol.TicksPerSnapshot == 0) { StepFauna(); SendSnapshots(); }
		if (_tick % Protocol.TicksPerFauna == 0) SendFauna();
	}

	private void StepFauna()
	{
		_people.Clear();
		foreach (var s in _sessions.Values)
			if (s.Player is { } p) _people.Add(new FaunaSim.Person(s.Peer, p.Motor.GlobalPosition, p.Motor.Velocity.Length()));
		if (_people.Count > 0) _fauna.Step(_people); // sin nadie mirando, el valle duerme
	}

	private void SendFauna()
	{
		foreach (var s in _sessions.Values)
			if (s.Player is { } p) _net.SendFauna(s.Peer, FaunaPacket.Pack(_tick, _fauna.Near(p.Motor.GlobalPosition, Protocol.FaunaRadius)));
	}

	private void SendSnapshots()
	{
		const float r2 = Protocol.InterestRadius * Protocol.InterestRadius;
		// Todos contra todos: perfecto para decenas de jugadores. Para cientos, reparte el mapa en celdas.
		foreach (var s in _sessions.Values)
		{
			if (s.Player is not { } me) continue;
			var snap = new Snapshot { Tick = _tick, AckSeq = me.LastProcessed, Self = me.Motor.Capture() };
			foreach (var o in _sessions.Values)
			{
				if (o == s || o.Player is not { } p) continue;
				if (p.Motor.GlobalPosition.DistanceSquaredTo(me.Motor.GlobalPosition) > r2) continue;
				snap.Others.Add(new RemoteState
				{
					Id = o.Peer, Position = p.Motor.GlobalPosition,
					Yaw = p.Motor.Yaw, Pitch = p.Motor.Pitch, Anim = p.Motor.Anim,
				});
			}
			_net.SendSnapshot(s.Peer, snap.Pack());
		}
	}

	// ---------- Guardado y cierre ----------

	public override void _Process(double delta)
	{
		if (_store == null) return;
		_autosave += delta;
		if (_autosave > AutosaveSeconds) { _autosave = 0; SaveAll(); }

		// Servidor lanzado desde el menu del juego: se cierra solo cuando ya no queda nadie.
		_idle = _sessions.Count == 0 ? _idle + delta : 0;
		if (_autoExit && _idle > 20) Shutdown();
	}

	private void SaveAll()
	{
		var players = _sessions.Values.Where(s => s.Player != null).Select(s => s.Player!).ToList();
		if (players.Count == 0) return;
		players.ForEach(StorePosition);
		_store.Save();
	}

	public override void _Notification(int what)
	{
		if (what == NotificationWMCloseRequest && _store != null) Shutdown();
	}

	private void Shutdown()
	{
		SaveAll();
		GD.Print("[servidor] Guardado y cerrado.");
		GetTree().Quit();
	}
}
