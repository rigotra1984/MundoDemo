class_name MatchMaker
## De pasear por el valle a jugar una partida, y vuelta: puertas, esperas, avisos, bots y mapas aparte.
## No sabe de que va cada modo: eso es cosa de quien extiende Match. De encadenar varias se ocupa Cup. GameServer le avisa de quien entra, se
## mueve y sale.

## Modo escrito en el portal -> la clase que lo juega. Un modo nuevo se añade aqui.
static var MODES := {"carrera": RaceMode, "arena": ArenaMode, "banderas": FlagMode, "gallinero": HenMode, "dominio": DominionMode, "cueva": CaveMode}

const QUEUE_SECONDS := 20  # desde que se apunta el primero
const INVITE_SECONDS := 20 # para aceptar cuando esta lista
const SEAT_SECONDS := 60   # lo que se ve el aviso de volver a tu partida
const LEAP := Vector2(5.0, 6.2) # la velocidad con la que se sale de un portal: hacia fuera y hacia arriba
const LEAP_WAIT := 18              # ticks, desde que el cliente dice que ya se ve el valle
const LEAP_LATEST := 6 * Protocol.TICK_RATE # y si no lo dice
const TOP := 5
const DUMMY_ID := -1 # el bot de la zona de practica; los de las partidas van detras
const BOT_NAMES := ["Alba", "Bruno", "Candela", "Dario", "Elvira", "Fermin", "Greta", "Hugo", "Irene", "Jacinto",
	"Lola", "Martin", "Nieves", "Oriol", "Petra", "Quique", "Rocio", "Simon", "Teo", "Vera"]

## Gente apuntada en una puerta. Pasado el plazo se les avisa, y con quien acepte empieza la partida.
class Group:
	var door: Door
	var people: Array[ServerPlayer] = []
	var accepted: Array[ServerPlayer] = []
	var inviting := false
	var held_up := false # el circuito del valle esta ocupado
	var until := 0
	var bots := 0
	var level := 1
	var teams := false

## Las pruebas no esperan tanto: --espera=5 en el servidor.
var _queue_seconds := Platform.arg("espera", str(QUEUE_SECONDS)).to_int()
var doors: Dictionary[String, Door]
var awards: AwardDesk

var _net: NetApi
var _store: CharacterStore
var _world: Node3D
var _host: GameServer
var _groups: Array[Group] = []
var _matches: Array[Match] = []
var _cups: Array[Cup] = []
var _open_all := Platform.has_flag("abierto") # para las pruebas: ningun portal cerrado
var _tick := 0
var _next_bot := DUMMY_ID - 1


func _init(host: GameServer, net: NetApi, store: CharacterStore, world: Node3D) -> void:
	_host = host
	_net = net
	_store = store
	_world = world
	doors = Door.all_in(world)
	awards = AwardDesk.new(net, store, doors.values().filter(func(d: Door) -> bool: return d.portal != null).map(func(d: Door) -> String: return d.id))
	net.join_received.connect(_on_join)
	net.accept_received.connect(_on_accept)
	net.loaded_received.connect(_on_loaded)
	net.rematch_received.connect(_on_rematch)
	net.quit_received.connect(_on_quit)
	net.bet_received.connect(func(peer: int) -> void:
		var p := _host.player(peer)
		if p and p.cup:
			p.cup.bet(p))
	net.follow_received.connect(func(peer: int) -> void:
		var p := _host.player(peer)
		if p and p.cup:
			p.cup.follow(p))
	net.call_received.connect(func(peer: int, what: int) -> void:
		var p := _host.player(peer)
		if p and p.game:
			p.game.call_out(p, what))
	net.race_return_received.connect(func(peer: int) -> void:
		var p := _host.player(peer)
		if p and p.game:
			p.game.rescue(p))


# ---------- Avisos de GameServer ----------

func entered(p: ServerPlayer) -> void:
	# Si aparece encima de una puerta, que no se abra hasta que vuelva a pisarla.
	for d: Door in doors.values():
		if d.crossed(p.motor.global_position):
			p.door = d.id
		if d.track:
			send_board(p, d.id)
	_net.send_portals(p.id, p.character.portals, "")
	_send_finished(p)
	for g in _groups:
		_send_queue_to(p, g)
	var pending := _pending_door(p)
	if pending != "":
		_net.send_invite(p.id, pending, SEAT_SECONDS)


## La puerta de la partida, o de la Copa, que aun le guarda el sitio, o "".
func _pending_door(p: ServerPlayer) -> String:
	var c := _cup_of(p)
	if c:
		return c.door.id
	var m := _seat_of(p)
	return m.door.id if m else ""


func _cup_of(p: ServerPlayer) -> Cup:
	for c in _cups:
		if c.has_seat(p):
			return c
	return null


## La partida en la que se corto y que aun le guarda el sitio, o null.
func _seat_of(p: ServerPlayer) -> Match:
	for m in _matches:
		if m.has_seat(p):
			return m
	return null


func left(p: ServerPlayer) -> void:
	awards.left(p)
	_leave_groups(p)
	if p.cup:
		p.cup.leave(p, true)
	elif p.game:
		p.game.keep_seat(p)
		p.game.remove(p)


## Tras cada input simulado.
func moved(p: ServerPlayer) -> void:
	if p.game and p.game.state != Match.State.WAITING:
		p.game.moved(p)
		return
	if p.at_match() or p.is_bot():
		return
	awards.moved(p)
	var here := p.motor.global_position
	if p.door != "" and doors[p.door].is_apart(here):
		p.door = ""
	for d: Door in doors.values():
		if d.portal and not p.character.portals.has(d.id) and here.distance_to(d.center()) < Portal.FOUND:
			p.character.portals.append(d.id)
			_store.save()
			_net.send_portals(p.id, p.character.portals, d.id)
			awards.found_portal(p)
		if p.door == "" and d.crossed(here):
			p.door = d.id
			var missing := _missing(p, d)
			if _pending_door(p) == d.id:
				_net.send_invite(p.id, d.id, SEAT_SECONDS)
			elif not missing.is_empty():
				_net.send_error(p.id, "Cerrado. Te falta terminar: %s." % ", ".join(PackedStringArray(missing)))
			else:
				_net.send_door(p.id, d.id)


func step(tick: int) -> void:
	_tick = tick
	for p in _host.people():
		if p.leaps_at > 0 and tick >= p.leaps_at:
			_leap_out(p)
	for g: Group in _groups.duplicate():
		if tick >= g.until or g.people.size() >= g.door.most() and not g.inviting or g.inviting and g.accepted.size() == g.people.size():
			_advance(g)
	for m: Match in _matches.duplicate():
		if m.state != Match.State.CLOSED:
			m.step(tick)
		if m.state == Match.State.CLOSED:
			_close(m)
	for c: Cup in _cups.duplicate():
		if c.state != Cup.State.FREE:
			c.step(tick)
		if c.state == Cup.State.FREE:
			_cups.erase(c)


# ---------- Lo que pide el cliente ----------

func _on_join(peer: int, id: String, kind: int, bots: int, level: int, teams: bool) -> void:
	var p := _host.player(peer)
	# Tiene que estar en la puerta: el panel solo se abre alli.
	if not p or p.at_match() or p.door != id or not doors.has(id):
		return
	var d := doors[id]
	if not _missing(p, d).is_empty():
		return
	bots = clampi(bots, 0, d.most() - 1)
	level = clampi(level, 0, RaceBrain.LEVELS.size() - 1)
	teams = d.always_teams() or teams and d.has_teams()
	if (d.always_teams() or d.is_cup()) and kind == NetApi.Join.SOLO:
		kind = NetApi.Join.BOTS
	match kind:
		NetApi.Join.SOLO:
			_leave_groups(p)
			_start(d, [p], 0, level, false)
		NetApi.Join.BOTS:
			_leave_groups(p)
			if _busy(d):
				_queue(p, d, bots, level, teams) # en el valle solo cabe una carrera: a esperar turno
			else:
				_start(d, [p], maxi(1, bots), level, teams)
		NetApi.Join.SEEK:
			_leave_groups(p)
			_queue(p, d, bots, level, teams)


func _on_accept(peer: int) -> void:
	var p := _host.player(peer)
	var g := _group_of(p) if p else null
	if g and g.inviting and not g.accepted.has(p):
		g.accepted.append(p)
	elif p and not g and not p.at_match():
		var c := _cup_of(p)
		var m := _seat_of(p)
		if c:
			c.rejoin(p)
		elif m:
			_bring(p, m)
		else:
			_net.send_error(peer, "Esa partida ya ha terminado.")


func _on_loaded(peer: int) -> void:
	var p := _host.player(peer)
	if p and p.leaps_at > 0:
		p.leaps_at = mini(p.leaps_at, _tick + LEAP_WAIT)
	elif p:
		_on_loaded_by(p)


func _on_loaded_by(p: ServerPlayer) -> void:
	if p.cup:
		p.cup.loaded(p)
		return
	if not p.game or not p.away or not p.game.awaits(p) or p.game.is_ready(p):
		return
	p.place(p.game.arrival(p), MotorState.FOREVER)
	_net.send_turned(p.id, p.motor.yaw)
	p.game.ready(p)


func _on_rematch(peer: int) -> void:
	var p := _host.player(peer)
	if p and p.cup:
		p.cup.want_again(p)
		return
	if not p or not p.game or p.game.state != Match.State.RESULT:
		return
	# En el valle solo cabe una carrera: si hay gente esperando, le toca a ella.
	if not p.game.map and p.game.players.size() > 1 and _groups.any(func(g: Group) -> bool: return g.door == p.game.door):
		_net.send_error(peer, "Hay gente esperando para correr aquí.")
		return
	p.game.ready(p)


func _on_quit(peer: int) -> void:
	var p := _host.player(peer)
	if not p:
		return
	_leave_groups(p)
	if p.at_match():
		expel(p)


# ---------- Esperas ----------

func _group_of(p: ServerPlayer) -> Group:
	for g in _groups:
		if g.people.has(p):
			return g
	return null


func _queue(p: ServerPlayer, d: Door, bots: int, level: int, teams: bool) -> void:
	var group: Group
	for g in _groups:
		if g.door == d and g.teams == teams and not g.inviting and g.people.size() < d.most():
			group = g
	if not group:
		group = Group.new()
		group.door = d
		group.until = _tick + _queue_seconds * Protocol.TICK_RATE
		group.bots = bots
		group.level = level
		group.teams = teams
		_groups.append(group)
	group.people.append(p)
	_tell_queue(group)


func _leave_groups(p: ServerPlayer) -> void:
	for g: Group in _groups.duplicate():
		if not g.people.has(p):
			continue
		g.people.erase(p)
		g.accepted.erase(p)
		if g.inviting:
			_net.send_invite(p.id, g.door.id, 0)
		if g.people.is_empty():
			_groups.erase(g)
		_net.send_queue(p.id, g.door.id, 0 if g.inviting else g.people.size(), _seconds(g), false)
		_tell_queue(g)


func _seconds(g: Group) -> int:
	return -1 if g.held_up else ceili((g.until - _tick) / float(Protocol.TICK_RATE))


## A todos: los portales enseñan cuanta gente espera.
func _tell_queue(g: Group) -> void:
	for p in _host.people():
		_send_queue_to(p, g)


func _send_queue_to(p: ServerPlayer, g: Group) -> void:
	var own := _group_of(p)
	if own and own != g and own.door == g.door:
		return # espera en la misma puerta a otra cosa: por equipos, o no
	_net.send_queue(p.id, g.door.id, 0 if g.inviting else g.people.size(), _seconds(g), g.people.has(p) and not g.inviting)


## Se acabo el plazo: de esperar gente a avisarla, y de avisarla a jugar.
func _advance(g: Group) -> void:
	if g.inviting:
		_groups.erase(g)
		for p in g.people:
			_net.send_invite(p.id, g.door.id, 0)
		if not g.accepted.is_empty():
			_start(g.door, g.accepted, g.bots, g.level, g.teams)
		return
	if _busy(g.door):
		if not g.held_up:
			g.held_up = true
			_tell_queue(g)
		return
	g.inviting = true
	g.until = _tick + INVITE_SECONDS * Protocol.TICK_RATE
	_tell_queue(g)
	for p in g.people:
		_net.send_invite(p.id, g.door.id, INVITE_SECONDS)


## El circuito del valle ya tiene una carrera, o esta a punto. Las contrarreloj no estorban.
func _busy(d: Door) -> bool:
	if d.portal:
		return false
	return _matches.any(func(m: Match) -> bool: return m.door == d and m.players.size() > 1) \
			or _groups.any(func(g: Group) -> bool: return g.door == d and g.inviting)


# ---------- Partidas ----------

func _start(d: Door, who: Array[ServerPlayer], bots: int, level: int, teams: bool) -> void:
	if d.is_cup():
		var c := Cup.new(self, _net, d, level, _tick)
		if c.start(who):
			_cups.append(c)
			return
		for p in who:
			p.cup = null
			_net.send_error(p.id, "Ahora mismo no se puede abrir esa partida.")
		return
	if teams: # tantos en un lado como en otro
		var wanted := maxi(who.size(), bots + 1) if d.always_teams() else who.size() + bots
		var sizes := d.sizes().filter(func(n: int) -> bool: return n >= wanted)
		bots = (sizes[0] if not sizes.is_empty() else d.most()) - who.size()
	var m := open(d, level, teams)
	if not m:
		for p in who:
			_net.send_error(p.id, "Ahora mismo no se puede abrir esa partida.")
		return
	m.alone = who.size() + bots == 1
	for p in who:
		_bring(p, m)
	for i in mini(bots, d.most() - who.size()):
		add_bot(m)


## Una partida aun vacia, con su mapa si lo tiene. null si no queda sitio para el.
func open(d: Door, level: int, teams: bool) -> Match:
	var map: Node3D
	if d.map != "":
		map = _open_map(d)
		if not map:
			return null
	var m: Match = MODES[d.mode].new()
	m.place = Protocol.place_at(map.position) if map else 0
	m.setup(self, _net, d, map, _tick)
	m.level = level
	m.teams = teams
	_matches.append(m)
	return m


## Lleva a una persona al mapa de una ronda de la Copa, venga de donde venga. Mientras carga, su cuerpo espera delante
## del portal, que siempre existe en los dos lados: el mapa que deja se quita en cada uno a su ritmo.
func travel(p: ServerPlayer, m: Match, plays: bool) -> void:
	p.door = p.cup.door.id
	p.away = true
	p.home = p.cup.door.portal.front()
	p.leaps_at = 0
	p.traveling = true
	p.place(p.home, MotorState.FOREVER)
	if plays:
		m.add(p)
	else:
		m.watch(p)
	_host.show_bots(p)
	_net.send_travel(p.id, m.door.id, m.map.position)


## Mete a una persona en una partida: si tiene mapa propio, de viaje.
func _bring(p: ServerPlayer, m: Match) -> void:
	p.leaps_at = 0
	p.door = m.door.id
	m.add(p)
	if m.map:
		p.away = true
		p.home = m.door.portal.front()
		_host.show_bots(p)
		_net.send_travel(p.id, m.door.id, m.map.position)
	else:
		m.ready(p)


## Una copia del mapa en el primer hueco libre, o null.
func _open_map(d: Door) -> Node3D:
	if not MODES.has(d.mode):
		push_error("El portal «%s» pide el modo «%s», que no existe." % [d.id, d.mode])
		return null
	var used := _matches.map(func(m: Match) -> int: return m.place)
	for place in range(1, Protocol.MAP_SLOTS + 1):
		if used.has(place):
			continue
		var scene := load(d.map) as PackedScene
		if not scene:
			return null
		var map: Node3D = scene.instantiate()
		map.name = "Partida%d" % place
		map.position = Protocol.origin_of(place) # antes de entrar en el arbol: los obstaculos apuntan de donde salen
		var drew := Platform.draws
		Platform.draws = false # jugando sin conexion, este mapa tampoco se ve
		_world.add_child(map)
		Platform.draws = drew
		return map
	return null


## Con character, ese; si no, uno al azar.
func add_bot(m: Match, character: CharacterData = null) -> void:
	var p := _make_bot(m, character if character else bot_character(m.players.map(func(o: ServerPlayer) -> String: return o.character.name)))
	m.add(p)
	_host.add_bot(p, m.arrival(p))


## Uno que va a ocupar el sitio de otro: ver Match.swap.
func new_bot(m: Match, character: CharacterData) -> ServerPlayer:
	var p := _make_bot(m, character)
	p.game = m
	_host.add_bot(p, m.stand())
	return p


func _make_bot(m: Match, character: CharacterData) -> ServerPlayer:
	var p := ServerPlayer.new()
	p.id = _next_bot
	_next_bot -= 1
	p.character = character
	p.brain = m.make_brain()
	return p


func bot_character(taken: Array) -> CharacterData:
	return CharacterData.random(BOT_NAMES.filter(func(n: String) -> bool: return not taken.has(n)).pick_random())


func drop_bot(p: ServerPlayer) -> void:
	_host.remove_bot(p)


## Fuera de la partida, y de vuelta al valle si estaba en otro mapa.
func expel(p: ServerPlayer, reason := "") -> void:
	if p.cup:
		p.cup.leave(p, false)
	else:
		p.game.remove(p)
	if p.is_bot():
		_host.remove_bot(p)
		return
	if p.away:
		p.away = false
		# Espera dentro del portal, sin que nadie lo vea, a que su cliente quite la pantalla de carga.
		p.place(p.home * Transform3D(Basis.IDENTITY, Vector3((p.id % 3 - 1) * 0.6, 0, 2.1)), MotorState.FOREVER)
		p.leaps_at = _tick + LEAP_LATEST
		_net.send_travel(p.id, "", Vector3.ZERO)
		_net.send_turned(p.id, p.motor.yaw)
	elif p.motor.hold != 0:
		p.motor.hold = 0
	awards.tell_news(p) # lo que haya ganado antes de irse
	if reason != "":
		_net.send_error(p.id, reason)


## Sale del portal de un salto. trips cambia: para su cliente no es un fallo de prediccion.
func _leap_out(p: ServerPlayer) -> void:
	p.leaps_at = 0
	var m := p.motor
	m.hold = 0
	m.trips = (m.trips + 1) & 0xFF
	m.grounded = false
	m.velocity = -p.home.basis.z * LEAP.x + Vector3.UP * LEAP.y
	p.soft_until = m.clock + ServerPlayer.SOFT_TICKS


func _close(m: Match) -> void:
	_matches.erase(m)
	for p: ServerPlayer in m.players.duplicate():
		expel(p)
	if m.map:
		m.map.queue_free()


## Quien ve a un bot: en el valle (el de practica no tiene partida), todos; en un mapa aparte, solo los de la partida.
func sees(who: ServerPlayer, bot: ServerPlayer) -> bool:
	return not bot.game or not bot.game.map or bot.game == who.at_match()


# ---------- Records ----------

func send_board(p: ServerPlayer, track: String) -> void:
	_net.send_race_board(p.id, track, p.character.best_times.get(track, 0), _store.best_times(track, TOP))


func record_changed(track: String) -> void:
	_store.save()
	for p in _host.people():
		send_board(p, track)



## Un record que solo ve su dueño, como las oleadas de la arena.
func record_broken() -> void:
	_store.save()


# ---------- Portales cerrados ----------

## Ha terminado una partida en esa puerta: puede que se abra otra.
func completed(p: ServerPlayer, id: String) -> void:
	if p.character.finished.has(id):
		return
	p.character.finished.append(id)
	_store.save()
	_send_finished(p)


func _send_finished(p: ServerPlayer) -> void:
	var list: Array = p.character.finished.duplicate()
	if _open_all:
		list.append_array(doors.keys())
	_net.send_finished(p.id, list)


## Los nombres de lo que le falta para que se le abra.
func _missing(p: ServerPlayer, d: Door) -> Array:
	return [] if _open_all else d.missing(p.character.finished).map(func(id: String) -> String: return doors[id].title)
