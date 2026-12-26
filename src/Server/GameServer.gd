class_name GameServer
extends Node
## El servidor autoritativo. Recibe teclas, simula a todos los jugadores y reparte el resultado.
## Arranca con:  godot --headless --path . -- --server

## Una conexion. Lo que hay en el mundo es su ServerPlayer; los bots tienen uno, pero no Session.
class Session:
	var peer: int
	var account := ""
	var player: ServerPlayer # null fuera del mundo

const MAX_PENDING := 30
const MAX_CREDITS := 20
const SIGHT_GRACE := 3 * Protocol.TICK_RATE
const AUTOSAVE_SECONDS := 10.0

var _sessions: Dictionary[int, Session] = {}
var _net: NetApi
var _store: CharacterStore
var _world: Node3D
var _fauna: FaunaSim
var _matches: MatchMaker
var _practice: Practice
var _bots: Array[ServerPlayer] = []
var _spawn: Vector3
var _spawn_yaw := 0.0
var _tick := 0
var _autosave := 0.0


## Partida sin conexion: la misma simulacion dentro del juego, para un solo jugador y sin abrir la red.
## Tiene su mundo aparte, asi que el cliente no nota la diferencia.
static func start_offline(host: Node, client_net: NetApi, data_dir: String) -> GameServer:
	var root := SubViewport.new()
	root.name = "SinConexion"
	root.size = Vector2i(2, 2)
	root.own_world_3d = true
	root.render_target_update_mode = SubViewport.UPDATE_DISABLED
	var net := NetApi.new()
	var server := GameServer.new()
	root.add_child(net)
	root.add_child(server)
	host.add_child(root)
	client_net.link(net)

	var drew := Platform.draws
	Platform.draws = false
	server._begin(net, data_dir)
	Platform.draws = drew
	server._on_connected(1)
	return server


## Termina una partida sin conexion.
func stop_offline() -> void:
	_save_all()
	_net.unlink()
	get_viewport().queue_free()


## Servidor de verdad, en su propio proceso.
func start_alone(net: NetApi, port: int, data_dir: String) -> void:
	get_tree().auto_accept_quit = false
	var peer := ENetMultiplayerPeer.new()
	var error := peer.create_server(port, Protocol.MAX_PEERS)
	if error != OK:
		printerr("[servidor] No se pudo abrir el puerto %d (%s). ¿Ya hay otro servidor en marcha?" % [port, error_string(error)])
		get_tree().quit(1)
		return
	multiplayer.multiplayer_peer = peer
	multiplayer.peer_connected.connect(_on_connected)
	multiplayer.peer_disconnected.connect(_on_disconnected)
	_begin(net, data_dir)
	print("[servidor] Escuchando en el puerto UDP %d." % port)


func _begin(net: NetApi, data_dir: String) -> void:
	_net = net
	var file := ProjectSettings.globalize_path(data_dir).path_join("personajes.json")
	_store = CharacterStore.new(file)

	_world = load("res://escenas/Mundo.tscn").instantiate()
	add_child(_world)
	var spawn: Marker3D = _world.get_node("PuntoDeAparicion")
	_spawn = spawn.global_position
	_spawn_yaw = spawn.global_rotation.y
	_fauna = FaunaSim.new(_world, ValleyHabitat.new())
	_matches = MatchMaker.new(self, net, _store, _world)
	_practice = Practice.new(self, net, _world)

	net.login_received.connect(_on_login)
	net.create_received.connect(_on_create)
	net.delete_received.connect(_on_delete)
	net.restyle_received.connect(_on_restyle)
	net.enter_received.connect(_on_enter)
	net.leave_received.connect(_on_leave)
	net.input_received.connect(_on_input)
	print("[servidor] Personajes en: ", file)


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
	_matches.awards.look_back(s.account)
	_send_list(peer)


func _send_list(peer: int) -> void:
	var account := _account(peer)
	if account == "":
		return
	var list: Array[Dictionary] = []
	for c in _store.list(account):
		list.append(c.to_dict())
	_matches.awards.tell(peer, account)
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

	Awards.strip(c, CharacterData.new(), _store.awards(account))
	c.id = Platform.random_hex(16)
	c.name = c.name[0].to_upper() + c.name.substr(1).to_lower()
	_store.add(account, c)
	print("[servidor] Personaje creado: %s (%s)" % [c.name, CharacterOptions.CLASSES[c.kind].name])
	_send_list(peer)


## Cambiar el aspecto de un personaje. Lo que no sea de su cuenta se queda como estaba.
func _on_restyle(peer: int, wanted: CharacterData) -> void:
	var account := _account(peer)
	if account == "":
		return
	if _in_world(wanted.id):
		_net.send_error(peer, "Ese personaje está dentro del mundo.")
		return
	for c in _store.list(account):
		if c.id != wanted.id:
			continue
		var refused := Awards.strip(wanted, c, _store.awards(account))
		for field: String in ["skin", "hair", "cloth", "cape", "cape_style", "head_gear", "height", "title", "emotes"]:
			c.set(field, wanted.get(field))
		_store.save()
		_send_list(peer)
		if refused:
			_net.send_error(peer, "Eso aún no lo has ganado.")
		return


func _on_delete(peer: int, id: String) -> void:
	var account := _account(peer)
	if account == "":
		return
	if _in_world(id):
		_net.send_error(peer, "Ese personaje está dentro del mundo.")
		return
	_store.delete(account, id)
	_send_list(peer)


## Las personas que estan dentro del mundo, sin los bots.
func people() -> Array[ServerPlayer]:
	var list: Array[ServerPlayer] = []
	for s: Session in _sessions.values():
		if s.player:
			list.append(s.player)
	return list


## La persona de esa conexion, o null si no esta dentro del mundo.
func player(peer: int) -> ServerPlayer:
	return _sessions[peer].player if _sessions.has(peer) else null


func _in_world(character_id: String) -> bool:
	return people().any(func(p: ServerPlayer) -> bool: return p.character.id == character_id)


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

	var p := ServerPlayer.new()
	p.id = peer
	p.character = c
	p.account = account
	var pos := c.position if c.has_position else _spawn + Vector3(randf_range(-1.5, 1.5), 0, randf_range(-1.5, 1.5))
	_add_motor(p, Transform3D(Basis(Vector3.UP, c.yaw if c.has_position else _spawn_yaw), pos))

	# Los inputs se numeran desde el tick de entrada, tambien en el cliente. Asi, uno de su visita anterior que
	# llegue tarde es siempre mas viejo y no hace descartar los nuevos.
	p.last_received = _tick
	p.entered = _tick
	p.last_processed = _tick
	_net.send_entered(peer, pos, p.motor.yaw, _tick)
	for o in people():
		_net.send_player_joined(o.id, peer, c)
		_net.send_player_joined(peer, o.id, o.character)
	for b in _bots:
		if _matches.sees(p, b):
			_net.send_player_joined(peer, b.id, b.character)
	_sessions[peer].player = p
	_matches.entered(p)
	print("[servidor] %s entra al mundo. Jugadores: %d" % [c.name, people().size()])


func _add_motor(p: ServerPlayer, spot: Transform3D) -> void:
	p.motor = PlayerMotor.new()
	p.motor.name = "Jugador%d" % p.id
	p.motor.kind = p.character.kind
	_world.add_child(p.motor)
	p.motor.clock = _tick
	p.place(spot)
	p.motor.trips = 0


## Lo llama MatchMaker. Un bot no tiene conexion ni se guarda; los demas lo ven como a cualquiera.
func add_bot(p: ServerPlayer, spot: Transform3D) -> void:
	_add_motor(p, spot)
	p.motor.hold = MotorState.FOREVER # quieto hasta que empiece la partida
	_bots.append(p)
	for o in people():
		if _matches.sees(o, p):
			_net.send_player_joined(o.id, p.id, p.character)


## Al llegar a una partida que ya tenia bots.
func show_bots(p: ServerPlayer) -> void:
	for b in _bots:
		if b.game and b.game == p.at_match():
			_net.send_player_joined(p.id, b.id, b.character)


func remove_bot(p: ServerPlayer) -> void:
	_bots.erase(p)
	p.motor.queue_free()
	for o in people():
		_net.send_player_left(o.id, p.id)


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
	_sessions[peer].player = null
	_matches.left(p)
	_practice.left(p)
	p.motor.queue_free()
	for o in people():
		_net.send_player_left(o.id, peer)
	return true


## De una partida en otro mapa no se guarda el sitio: si se corta, vuelves delante del portal.
func _store_position(p: ServerPlayer) -> void:
	var back := p.away or p.leaps_at > 0
	p.character.position = p.home.origin if back else p.motor.global_position
	p.character.yaw = p.home.basis.get_euler().y if back else p.motor.yaw
	p.character.has_position = true


# ---------- Simulacion ----------

func _on_input(peer: int, data: PackedByteArray) -> void:
	if not _sessions.has(peer) or not _sessions[peer].player:
		return
	var p := _sessions[peer].player
	p.seen = maxi(p.seen, PlayerInput.seen_in(data)) # los paquetes pueden llegar desordenados
	for input in PlayerInput.unpack(data):
		if input.seq <= p.last_received:
			continue # repetido o viejo
		p.last_received = input.seq
		if input.emote > 0 and not Awards.can_use(Awards.Type.EMOTE, input.emote - 1, _store.awards(p.account)):
			input.emote = 0 # un cliente manipulado
		p.pending.append(input)
		if p.pending.size() > MAX_PENDING:
			p.pending.pop_front()


func _physics_process(_delta: float) -> void:
	if not _world:
		return
	_tick += 1
	var humans := people()
	var bodies := _bodies(humans)
	for p in humans:
		# Anti speed-hack: cada tick ganas permiso para UN movimiento. Quien mande de mas, espera;
		# quien tuvo un tiron de red puede ponerse al dia con los permisos acumulados.
		p.credits = mini(p.credits + 1, MAX_CREDITS)
		while p.credits > 0 and not p.pending.is_empty():
			var input: PlayerInput = p.pending.pop_front()
			p.credits -= 1
			input.crowd = _crowd_of(p, input)
			p.motor.simulate(input)
			p.last_processed = input.seq
			_matches.moved(p)
			_practice.moved(p)
			# Cada jugador lleva su reloj. Si se separa mucho (perdio inputs, se quedo colgado), en hora.
			if p.pending.is_empty() and absi(p.motor.clock - _tick) > Protocol.MAX_CLOCK_DRIFT:
				p.motor.set_clock(_tick)
		_catch(p)
	for b in _bots:
		think_and_move(b, bodies)
		_matches.moved(b)
		_catch(b)
	_matches.step(_tick)
	_practice.step(_tick)
	humans = people()
	_step_fauna(humans)
	if _tick % Protocol.TICKS_PER_SNAPSHOT == 0:
		_send_snapshots(humans)
		for p in humans:
			var fight := p.at_match()
			if p.away and fight and fight.has_enemies():
				_net.send_fauna(p.id, Fauna.pack(_tick, fight.place, fight.enemies_shown()))
	if _tick % Protocol.TICKS_PER_FAUNA == 0:
		for p in humans:
			# Solo los de su sitio: el valle o, si los hay, los de su partida.
			var match_ := p.at_match()
			var sim := match_.fauna() if p.away and match_ else null if p.away else _fauna
			if sim:
				_net.send_fauna(p.id, Fauna.pack(_tick, match_.place if p.away else 0, sim.near(_eyes(p).motor.global_position, Protocol.FAUNA_RADIUS)))


## Quien ocupa sitio ahora mismo, para los bots, que no ven con retraso.
func _bodies(humans: Array[ServerPlayer]) -> Array[Crowd.Body]:
	var list: Array[Crowd.Body] = []
	for p: ServerPlayer in humans + _bots:
		if p.is_there() and not p.is_soft():
			list.append(Crowd.Body.at(p.id, p.motor.global_position))
	return list


## Con quien puede chocar una persona en ese input: con los demas tal como los estaba viendo.
func _crowd_of(p: ServerPlayer, input: PlayerInput) -> Array[Crowd.Body]:
	if input.sight == 0 and _tick - p.entered < SIGHT_GRACE:
		return [] # acaba de entrar y aun no le ha llegado ninguna foto. Mas tarde, seria una trampa para atravesar gente
	return p.sent.around(input.sight, p.motor.global_position)


## Un tick de un bot, sin atravesar a nadie.
static func think_and_move(b: ServerPlayer, bodies: Array[Crowd.Body]) -> void:
	b.brain.crowd = Crowd.close_to(bodies, b.id, b.motor.global_position)
	var input := b.brain.think(b.motor)
	b.brain.steer_clear(input, b.motor)
	input.crowd = b.brain.crowd
	b.motor.simulate(input)


## Red de seguridad para quien se cae fuera del mapa.
func _catch(p: ServerPlayer) -> void:
	if p.motor.global_position.y > -40:
		return
	if p.game and p.game.state == Match.State.PLAYING:
		p.game.rescue(p)
	else:
		p.place(p.home if p.away else Transform3D(Basis(Vector3.UP, _spawn_yaw), _spawn))


func _step_fauna(humans: Array[ServerPlayer]) -> void:
	if humans.all(func(p: ServerPlayer) -> bool: return p.away):
		return # sin nadie mirando, el valle duerme
	var list: Array[FaunaSim.Person] = []
	for p: ServerPlayer in humans + _bots:
		if p.away or p.is_bot() and (not p.game or p.game.map): # el de practica no espanta a nadie
			continue
		var who := FaunaSim.Person.new()
		who.id = p.id
		who.position = p.motor.global_position
		who.speed = p.motor.velocity.length()
		list.append(who)
	_fauna.step(list)


## Desde donde ve el mundo: el mismo o, si esta mirando una partida, a quien sigue.
static func _eyes(p: ServerPlayer) -> ServerPlayer:
	return p.follows if p.follows else p


func _send_snapshots(humans: Array[ServerPlayer]) -> void:
	const R2 := Protocol.INTEREST_RADIUS * Protocol.INTEREST_RADIUS
	var everyone := humans + _bots
	# Todos contra todos: perfecto para decenas de jugadores. Para cientos, reparte el mapa en celdas.
	for p in humans:
		var here := _eyes(p).motor.global_position
		var in_match := p.at_match()
		var snap := Snapshot.new()
		snap.tick = _tick
		snap.ack_seq = p.last_processed
		snap.me = p.motor.capture()
		for o: ServerPlayer in everyone:
			var m := o.motor
			if o == p or not o.is_there():
				continue
			if m.global_position.distance_squared_to(here) > R2 and not (o.game and o.game == in_match and o.game.always_seen(o)):
				continue
			var r := Snapshot.Remote.new()
			r.id = o.id
			r.position = m.global_position
			r.yaw = m.yaw
			r.pitch = m.pitch
			r.anim = m.anim
			r.soft = o.is_soft()
			snap.others.append(r)
		p.sent.record(_tick, snap.others)
		snap.traps = in_match.traps_for(_eyes(p)) if p.game or p.follows else _practice.traps_for(p)
		_net.send_snapshot(p.id, snap.pack())


# ---------- Guardado y cierre ----------

func _process(delta: float) -> void:
	if not _store:
		return
	_autosave += delta
	if _autosave > AUTOSAVE_SECONDS:
		_autosave = 0
		_save_all()


func _save_all() -> void:
	var humans := people()
	if humans.is_empty():
		return
	for p in humans:
		_store_position(p)
	_store.save()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and _store:
		_shutdown()


func _shutdown() -> void:
	_save_all()
	print("[servidor] Guardado y cerrado.")
	get_tree().quit()
