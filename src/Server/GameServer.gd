class_name GameServer
extends Node
## El servidor autoritativo. Recibe teclas, simula a todos los jugadores y reparte el resultado.
## Arranca con:  godot --headless --path . -- --server

class Player:
	var character: CharacterData
	var motor: PlayerMotor
	var pending: Array[PlayerInput] = []
	var last_received := 0
	var last_processed := 0
	var credits := 0

class Session:
	var peer: int
	var account := ""
	var player: Player

const MAX_PENDING := 30
const MAX_CREDITS := 20
const AUTOSAVE_SECONDS := 10.0

var _sessions: Dictionary[int, Session] = {}
var _net: NetApi
var _store: CharacterStore
var _world: Node3D
var _fauna: FaunaSim
var _spawn: Vector3
var _spawn_yaw := 0.0
var _tick := 0
var _autosave := 0.0
var _idle := 0.0
var _auto_exit := false


## Monta un servidor dentro del propio juego, para donde no se puede lanzar otro proceso (PS4).
## Tiene su red y su mundo aparte: el cliente se conecta a el por 127.0.0.1 como a cualquier otro.
static func start_inside(host: Node, port: int, data_dir: String) -> GameServer:
	# La ruta de los RPC se cuenta desde esta raiz, y tiene que acabar en Main/Net como en el cliente.
	var root := SubViewport.new()
	root.name = "ServidorLocal"
	root.own_world_3d = true
	root.render_target_update_mode = SubViewport.UPDATE_DISABLED
	root.disable_3d = false
	var main := Node.new()
	main.name = "Main"
	root.add_child(main)
	var net := NetApi.new()
	net.name = "Net"
	main.add_child(net)
	var server := GameServer.new()
	server.name = "Server"
	main.add_child(server)
	host.add_child(root)
	var api := SceneMultiplayer.new()
	host.get_tree().set_multiplayer(api, root.get_path())
	api.root_path = root.get_path()

	var drew := Platform.draws
	Platform.draws = false
	var ok := server.start(net, port, data_dir)
	Platform.draws = drew
	if ok:
		return server
	server.stop()
	return null


## Para un servidor montado con start_inside.
func stop() -> void:
	_save_all()
	if multiplayer.multiplayer_peer:
		multiplayer.multiplayer_peer.close()
	var root := get_viewport()
	get_tree().set_multiplayer(null, root.get_path())
	root.queue_free()


## Servidor en su propio proceso.
func start_alone(net: NetApi, port: int, data_dir: String, auto_exit: bool) -> void:
	_auto_exit = auto_exit
	get_tree().auto_accept_quit = false
	if not start(net, port, data_dir):
		get_tree().quit(1)


func start(net: NetApi, port: int, data_dir: String) -> bool:
	_net = net
	var peer := ENetMultiplayerPeer.new()
	var error := peer.create_server(port, Protocol.MAX_PEERS)
	if error != OK:
		printerr("[servidor] No se pudo abrir el puerto %d (%s). ¿Ya hay otro servidor en marcha?" % [port, error_string(error)])
		return false
	multiplayer.multiplayer_peer = peer
	multiplayer.peer_connected.connect(_on_connected)
	multiplayer.peer_disconnected.connect(_on_disconnected)

	var file := ProjectSettings.globalize_path(data_dir).path_join("personajes.json")
	_store = CharacterStore.new(file)

	_world = load("res://escenas/Mundo.tscn").instantiate()
	add_child(_world)
	var spawn: Marker3D = _world.get_node("PuntoDeAparicion")
	_spawn = spawn.global_position
	_spawn_yaw = spawn.global_rotation.y
	_fauna = FaunaSim.new(_world)

	net.login_received.connect(_on_login)
	net.create_received.connect(_on_create)
	net.delete_received.connect(_on_delete)
	net.enter_received.connect(_on_enter)
	net.leave_received.connect(_on_leave)
	net.input_received.connect(_on_input)
	print("[servidor] Escuchando en el puerto UDP %d. Personajes en: %s" % [port, file])
	return true


func _on_connected(peer: int) -> void:
	var s := Session.new()
	s.peer = peer
	_sessions[peer] = s


func _on_disconnected(peer: int) -> void:
	_leave_world(peer)
	_sessions.erase(peer)


# ---------- Cuenta y personajes ----------

## La cuenta del jugador, o "" si aun no se ha identificado.
func _account(peer: int) -> String:
	return _sessions[peer].account if _sessions.has(peer) else ""


func _on_login(peer: int, version: int, token: String) -> void:
	if not _sessions.has(peer):
		return
	if version != Protocol.VERSION:
		_net.send_error(peer, "Tu versión del juego no coincide con la del servidor.")
		return
	var s := _sessions[peer]
	if token.length() < 16 or token.length() > 128 or s.player:
		return
	s.account = CharacterStore.account_from_token(token)
	_send_list(peer)


func _send_list(peer: int) -> void:
	var account := _account(peer)
	if account == "":
		return
	var list: Array[Dictionary] = []
	for c in _store.list(account):
		list.append(c.to_dict())
	_net.send_characters(peer, list)


func _on_create(peer: int, c: CharacterData) -> void:
	var account := _account(peer)
	if account == "":
		return
	var error := CharacterData.validate_name(c.name)
	if error == "" and _store.name_taken(c.name):
		error = "Ese nombre ya está en uso."
	if error == "" and _store.list(account).size() >= Protocol.MAX_CHARACTERS_PER_ACCOUNT:
		error = "Ya tienes el máximo de personajes."
	if error != "":
		_net.send_error(peer, error)
		return

	c.id = Platform.random_hex(16)
	c.name = c.name[0].to_upper() + c.name.substr(1).to_lower()
	_store.add(account, c)
	print("[servidor] Personaje creado: %s (%s)" % [c.name, CharacterOptions.CLASSES[c.kind].name])
	_send_list(peer)


func _on_delete(peer: int, id: String) -> void:
	var account := _account(peer)
	if account == "":
		return
	if _in_world(id):
		_net.send_error(peer, "Ese personaje está dentro del mundo.")
		return
	_store.delete(account, id)
	_send_list(peer)


## Las sesiones de quienes estan dentro del mundo.
func _playing() -> Array[Session]:
	var list: Array[Session] = []
	for s: Session in _sessions.values():
		if s.player:
			list.append(s)
	return list


func _in_world(character_id: String) -> bool:
	return _playing().any(func(s: Session) -> bool: return s.player.character.id == character_id)


# ---------- Entrar y salir del mundo ----------

func _on_enter(peer: int, id: String) -> void:
	var account := _account(peer)
	if account == "" or _sessions[peer].player:
		return
	var c: CharacterData
	for x in _store.list(account):
		if x.id == id:
			c = x
	if not c:
		return
	if _in_world(id):
		_net.send_error(peer, "Ese personaje ya está dentro del mundo.")
		return

	var motor := PlayerMotor.new()
	motor.name = "Jugador%d" % peer
	_world.add_child(motor)
	var pos := c.position if c.has_position else _spawn + Vector3(randf_range(-1.5, 1.5), 0, randf_range(-1.5, 1.5))
	motor.restore(MotorState.at(pos + Vector3.UP * 0.05))
	motor.yaw = c.yaw if c.has_position else _spawn_yaw
	var p := Player.new()
	p.character = c
	p.motor = motor

	_net.send_entered(peer, pos, motor.yaw)
	for o in _playing():
		_net.send_player_joined(o.peer, peer, c)
		_net.send_player_joined(peer, o.peer, o.player.character)
	_sessions[peer].player = p
	print("[servidor] %s entra al mundo. Jugadores: %d" % [c.name, _playing().size()])


func _on_leave(peer: int) -> void:
	if _leave_world(peer):
		_net.send_left(peer)
		_send_list(peer)


func _leave_world(peer: int) -> bool:
	if not _sessions.has(peer) or not _sessions[peer].player:
		return false
	var p := _sessions[peer].player
	_store_position(p)
	_store.save()
	print("[servidor] %s sale del mundo." % p.character.name)
	p.motor.queue_free()
	_sessions[peer].player = null
	for o in _playing():
		_net.send_player_left(o.peer, peer)
	return true


func _store_position(p: Player) -> void:
	p.character.position = p.motor.global_position
	p.character.yaw = p.motor.yaw
	p.character.has_position = true


# ---------- Simulacion ----------

func _on_input(peer: int, data: PackedByteArray) -> void:
	if not _sessions.has(peer) or not _sessions[peer].player:
		return
	var p := _sessions[peer].player
	for input in PlayerInput.unpack(data):
		if input.seq <= p.last_received:
			continue # repetido o viejo
		p.last_received = input.seq
		p.pending.append(input)
		if p.pending.size() > MAX_PENDING:
			p.pending.pop_front()


func _physics_process(_delta: float) -> void:
	if not _world:
		return
	_tick += 1
	var playing := _playing()
	for s in playing:
		var p := s.player
		# Anti speed-hack: cada tick ganas permiso para UN movimiento. Quien mande de mas, espera;
		# quien tuvo un tiron de red puede ponerse al dia con los permisos acumulados.
		p.credits = mini(p.credits + 1, MAX_CREDITS)
		while p.credits > 0 and not p.pending.is_empty():
			var input: PlayerInput = p.pending.pop_front()
			p.credits -= 1
			p.motor.simulate(input)
			p.last_processed = input.seq
		if p.motor.global_position.y < -40:
			p.motor.restore(MotorState.at(_spawn)) # red de seguridad
	_step_fauna(playing)
	if _tick % Protocol.TICKS_PER_SNAPSHOT == 0:
		_send_snapshots(playing)
	if _tick % Protocol.TICKS_PER_FAUNA == 0:
		for s in playing:
			_net.send_fauna(s.peer, Fauna.pack(_tick, _fauna.near(s.player.motor.global_position, Protocol.FAUNA_RADIUS)))


func _step_fauna(playing: Array[Session]) -> void:
	if playing.is_empty():
		return # sin nadie mirando, el valle duerme
	var people: Array[FaunaSim.Person] = []
	for s in playing:
		var who := FaunaSim.Person.new()
		who.id = s.peer
		who.position = s.player.motor.global_position
		who.speed = s.player.motor.velocity.length()
		people.append(who)
	_fauna.step(people)


func _send_snapshots(playing: Array[Session]) -> void:
	const R2 := Protocol.INTEREST_RADIUS * Protocol.INTEREST_RADIUS
	# Todos contra todos: perfecto para decenas de jugadores. Para cientos, reparte el mapa en celdas.
	for s in playing:
		var here := s.player.motor.global_position
		var snap := Snapshot.new()
		snap.tick = _tick
		snap.ack_seq = s.player.last_processed
		snap.me = s.player.motor.capture()
		for o in playing:
			var m := o.player.motor
			if o == s or m.global_position.distance_squared_to(here) > R2:
				continue
			var r := Snapshot.Remote.new()
			r.id = o.peer
			r.position = m.global_position
			r.yaw = m.yaw
			r.pitch = m.pitch
			r.anim = m.anim
			snap.others.append(r)
		_net.send_snapshot(s.peer, snap.pack())


# ---------- Guardado y cierre ----------

func _process(delta: float) -> void:
	if not _store:
		return
	_autosave += delta
	if _autosave > AUTOSAVE_SECONDS:
		_autosave = 0
		_save_all()

	# Servidor lanzado desde el menu del juego: se cierra solo cuando ya no queda nadie.
	_idle = _idle + delta if _sessions.is_empty() else 0.0
	if _auto_exit and _idle > 20:
		_shutdown()


func _save_all() -> void:
	var playing := _playing()
	if playing.is_empty():
		return
	for s in playing:
		_store_position(s.player)
	_store.save()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and _store:
		_shutdown()


func _shutdown() -> void:
	_save_all()
	print("[servidor] Guardado y cerrado.")
	get_tree().quit()
