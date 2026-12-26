class_name RunnerBot
extends BotBrain
## El cliente automatico de las pruebas (--race): camina hasta una puerta, GameClient se apunta por el, y corre.
## Es un cliente de verdad: todo lo que hace pasa por los mismos mensajes que los de una persona.

## Del pueblo a cada puerta. El ultimo tramo cruza el portal.
const WAYS := {
	"valle": [Vector2(-24, 9)],
	"arena": [Vector2(-20, 18), Vector2(-6, 13), Vector2(1.5, 8), Vector2(19, 8), Vector2(24, 6), Vector2(38, 2), Vector2(45.5, 0.5), Vector2(46, -5)],
	"practica": [Vector2(-35, 18), Vector2(-41.7, 17.5)],
	"banderas": [Vector2(-20, 18), Vector2(-8, 30), Vector2(1, 44), Vector2(5, 53), Vector2(5, 61)],
	"gallinero": [Vector2(-35, 18), Vector2(-42, 22.5), Vector2(-50, 23.5), Vector2(-55, 20), Vector2(-60, 20)],
	"dominio": [Vector2(-24, 9), Vector2(-8, -5), Vector2(-4, -20), Vector2(4, -32), Vector2(15, -42), Vector2(28, -53), Vector2(40, -55), Vector2(49, -58), Vector2(56.5, -58)],
	"copa": [Vector2(-33, 8), Vector2(-36.5, -8), Vector2(-38, -11), Vector2(-43, -11)],
	"cueva": [Vector2(-24, 9), Vector2(-12, -5), Vector2(-12, -20), Vector2(-16.5, -33), Vector2(-17, -40), Vector2(-17.6, -44), Vector2(-19, -47.5), Vector2(-21, -51), Vector2(-23.5, -55),
		Vector2(-26, -58.5), Vector2(-28.5, -61), Vector2(-31.5, -63), Vector2(-38, -64), Vector2(-43, -64.2), Vector2(-47, -64)],
	"circuito": [Vector2(-33, 8), Vector2(-37, -8), Vector2(-31, -27), Vector2(-22.5, -45), Vector2(-21, -53), Vector2(-21, -57.5)],
}

## Ya salio a mitad de una pelea y ha vuelto a entrar: a partir de ahi, solo pasea.
static var came_back := false

var runner := RaceBrain.new()
var fighter := FightBrain.new()
var captain := FlagBrain.new()
var herder := HenBrain.new()
var ruler := DominionBrain.new()
var explorer := CaveBrain.new()
## Devuelve los rivales que se ven. Lo pone GameClient.
var show_rivals: Callable
## Todos los que se ven en una partida por equipos, tambien los del mismo equipo.
var show_players: Callable
var door := "valle"
var kind := NetApi.Join.SOLO
var trips := false
var bots := Platform.arg("bots", "4").to_int()
var level := Platform.arg("nivel", "2").to_int()
var teams := false
var leaves := false
## Ya ha caido de la Copa y solo mira. Lo pone GameClient.
var watching := false
## Se queda en la salida de la carrera, para caer en la primera ronda.
var lazy := false

var _view: RaceView
var _arena: ArenaView
var _flags: FlagView
var _hens: HenView
var _dominion: DominionView
var _cave: CaveView
var _cheats := false
var _was := RaceTrack.State.FREE
var _leg := 0
var _still := 0
var _away := 0


## mode es lo que va tras --race=: nada (contrarreloj), viajera, tronco, trampa, bots, gente, grande, grande-gente,
## viajes (entra y sale del mapa aparte sin parar), arena, arena-gente, arena-equipos, arena-oleadas,
## arena-tramposo (pide empujar y la habilidad en todos los ticks), arena-vuelve (se va en plena pelea y entra otra
## vez), banderas, banderas-gente, banderas-vuelve (se va a mitad y recupera su sitio), lo mismo con gallinero y con dominio, o practica (se pega con el bot quieto de la aldea),
## cueva, cueva-solo, cueva-gente, cueva-vuelve (se va a mitad y recupera su sitio), copa, copa-gente, o copa-mala (no corre: cae en la primera ronda y se queda a mirar).
func _init(view: RaceView, arena: ArenaView, flags: FlagView, hens: HenView, dominion: DominionView, cave: CaveView, mode: String) -> void:
	_view = view
	_arena = arena
	_flags = flags
	_hens = hens
	_dominion = dominion
	_cave = cave
	if Door.TEAM_SIZES.has(mode.get_slice("-", 0)):
		door = mode.get_slice("-", 0)
		kind = NetApi.Join.BOTS
		teams = true
		leaves = mode.ends_with("vuelve")
	if mode.begins_with("arena"):
		door = "arena"
		kind = NetApi.Join.SOLO if mode.ends_with("oleadas") else NetApi.Join.BOTS
		teams = mode.ends_with("equipos")
		_cheats = mode.ends_with("tramposo")
		leaves = mode.ends_with("vuelve")
	if mode.begins_with("copa"):
		door = "copa"
		kind = NetApi.Join.BOTS
		lazy = mode.ends_with("mala")
	if mode.begins_with("cueva"):
		door = "cueva"
		kind = NetApi.Join.SOLO if mode.ends_with("solo") else NetApi.Join.BOTS
		leaves = mode.ends_with("vuelve")
	trips = mode == "viajes"
	if mode == "practica":
		door = mode
	if trips:
		door = "circuito"
	if mode.begins_with("grande"):
		door = "circuito"
		kind = NetApi.Join.BOTS
	if mode.ends_with("gente") or (Door.TEAM_SIZES.has(door) or door == "cueva") and leaves:
		kind = NetApi.Join.SEEK
	match mode:
		"bots": kind = NetApi.Join.BOTS
		"viajera": runner.stay = Obstacle.Type.TRAVELER
		"tronco": runner.stay = Obstacle.Type.SPINNER
		"trampa": runner.stay = Obstacle.Type.HAZARD


## Empieza una ronda.
func fight(me: int) -> void:
	var row := _arena.row_of(me)
	fighter.start(_arena.arena, RaceBrain.Level.MEDIUM, me, Arena.TEAM_NAMES[row[2]] if row[2] > 0 else str(me))


## Empieza una partida de banderas, o vuelve a ella.
func enlist(me: int) -> void:
	captain.enlist(_flags.field, RaceBrain.Level.MEDIUM, me, _flags.team_of(me))


## Empieza una partida del gallinero, o vuelve a ella.
func herd(me: int) -> void:
	herder.enlist(_hens.yard, RaceBrain.Level.MEDIUM, me, _hens.team_of(me))


## Empieza una partida de Dominio, o vuelve a ella.
func rule(me: int) -> void:
	ruler.enlist(_dominion.field, RaceBrain.Level.MEDIUM, me, _dominion.team_of(me))


## Empieza un Asalto a la Cueva, o vuelve a el.
func explore(me: int) -> void:
	explorer.begin(_cave.field, RaceBrain.Level.MEDIUM, me, true)


func _raid_cave(m: PlayerMotor) -> PlayerInput:
	var crystals := []
	for r: Array in _cave.rows:
		if r[2]:
			crystals.append([r[0], r[3]])
	explorer.see(_cave.stage, _cave.nest_left, _cave.seen, show_players.call(), crystals, _cave.broken)
	return explorer.think(m)


func _control(m: PlayerMotor) -> PlayerInput:
	ruler.rivals.clear()
	for r: FightBrain.Rival in show_players.call():
		if r.side != ruler.side:
			ruler.rivals.append(r)
	ruler.status = _dominion.zones
	ruler.choose_alone(m.global_position)
	return ruler.think(m)


func _farm(m: PlayerMotor) -> PlayerInput:
	herder.rivals.clear()
	for r: FightBrain.Rival in show_players.call():
		if r.side != herder.side:
			herder.rivals.append(r)
	herder.hens.clear()
	for s in _hens.seen:
		if not _hens.held.has(s.id):
			herder.hens.append(_known(s.id, s.kind, s.position, 0))
	for id: int in _hens.held:
		herder.hens.append(_known(id, _hens.held[id][0], Vector3.INF, _hens.held[id][1]))
	return herder.think(m)


func _known(id: int, animal: int, at: Vector3, holder: int) -> HenBrain.Hen:
	var h := HenBrain.Hen.new()
	h.id = id
	h.kind = animal
	h.at = at
	h.holder = holder
	h.pen = _hens.yard.pen_at(at) if holder == 0 else 0
	return h


func _raid(m: PlayerMotor) -> PlayerInput:
	captain.rivals.clear()
	captain.mates.clear()
	for r: FightBrain.Rival in show_players.call():
		(captain.mates if r.side == captain.side else captain.rivals).append(r)
	for team: int in [1, 2]:
		captain.flags[team].state = _flags.flags[team].state
		captain.flags[team].at = _flags.flags[team].at
		captain.flags[team].carrier = _flags.flags[team].carrier
	return captain.think(m)


func think(m: PlayerMotor) -> PlayerInput:
	for b: BotBrain in [runner, fighter, captain, herder, ruler, explorer]:
		b.crowd = crowd
	if watching:
		var idle := PlayerInput.new()
		idle.yaw = m.yaw
		return idle
	if _flags.playing() and _flags.field:
		return _raid(m)
	if _hens.playing() and _hens.yard:
		return _farm(m)
	if _dominion.playing() and _dominion.field:
		return _control(m)
	if _cave.playing() and _cave.field:
		return _raid_cave(m)
	if came_back:
		return super(m)
	if _arena.state != Arena.State.FREE:
		fighter.rivals = show_rivals.call()
		var fighting := fighter.think(m)
		_ticks += 1
		if _cheats and not m.held():
			fighting.buttons = PlayerInput.PUSH if _ticks % 2 else PlayerInput.ABILITY
		return fighting
	if door == "practica" and _leg >= WAYS[door].size():
		return _spar(m)
	var state := _view.state
	if state == RaceTrack.State.COUNTDOWN and _was != state:
		runner.start(_view.track, RaceBrain.Level.PERFECT)
	_was = state
	if state == RaceTrack.State.COUNTDOWN or state == RaceTrack.State.RUNNING:
		if lazy:
			return PlayerInput.new()
		runner.next = _view.next
		return runner.think(m)
	var input := PlayerInput.new()
	input.yaw = _yaw
	var here := m.global_position
	if trips and _leg >= WAYS[door].size() and absf(here.x + 21) < 3 and here.z > -54.6 and m.grounded: # recien devuelto: ha salido del portal de un salto
		_away = 60
		_leg = WAYS[door].size() - 1
	if _away > 0: # se aparta para que la puerta vuelva a abrirse
		_away -= 1
		input.yaw = PI
		input.move_z = 1
		return input
	if state != RaceTrack.State.FREE or _leg >= WAYS[door].size():
		return input
	var to: Vector2 = WAYS[door][_leg] - Vector2(here.x, here.z)
	if to.length() < 0.6:
		_leg += 1
		return input
	_yaw = atan2(-to.x, -to.y)
	input.yaw = _yaw
	input.move_z = 1
	_still = _still + 1 if m.velocity.length() < 0.8 else 0
	if _still > 15 and _still % 30 < 4 or m.swimming and here.y < -1.5:
		input.buttons |= PlayerInput.JUMP
	return input


## Vuelve a su sitio, se pone de cara al bot quieto y le hace de todo.
func _spar(m: PlayerMotor) -> PlayerInput:
	var input := PlayerInput.new()
	_ticks += 1
	var spot: Vector2 = WAYS[door][-1]
	var way := spot - Vector2(m.global_position.x, m.global_position.z)
	if way.length() > 0.5:
		_yaw = atan2(-way.x, -way.y)
		input.move_z = 1
	else:
		_yaw = PI / 2
		if _ticks % 100 == 0:
			input.buttons |= PlayerInput.ABILITY
		elif _ticks % 100 > 30 and _ticks % 100 < 60:
			input.buttons |= PlayerInput.PUSH
	input.yaw = _yaw
	return input


## La puerta se ha abierto: no hay que seguir andando.
func stop_here() -> void:
	_leg = WAYS[door].size()
