class_name CaveMode
extends Match
## Asalto a la Cueva: todos en el mismo bando, contra el mapa. Tres tramos con un punto de control entre ellos. Quien
## cae deja un cristal, y un compañero lo recupera quedandose tres segundos en el; si no, vuelve en el siguiente punto
## de control. Si caen todos, se repite el tramo. Lo que hacen las arañas lo dice EnemySim, y a quien alcanza cada
## golpe, Combat.

const SILENT_TICKS := 2 * Protocol.TICK_RATE # sin inputs no se le puede mover: seria intocable
const FALL_TICKS := 45        # lo que se le ve caer
const ALONE_BACK := 80        # solo, de caer a volver
const REPEAT_TICKS := 150     # de caer todos a empezar el tramo otra vez
const SAFE_TICKS := 150       # sin que le empujen, al volver
const HINT_EVERY := 6 * Protocol.TICK_RATE
const SIDE := "grupo"

const N := CaveField.News
const E := EnemySim.Event

class Seat:
	var down := false
	var down_at := 0
	var seated := false
	var firm: Vector3        # el ultimo suelo firme que piso: alli queda su cristal
	var crystal: Vector3
	var progress := 0        # ticks de recuperacion
	var rescues := 0
	var falls := 0
	var beaten := 0          # arañas
	var loading := false     # ha vuelto y aun carga el mapa
	var best := 0            # su record antes de esta partida; se apunta al acabar
	var heard := 0
	var heard_at := 0

var field: CaveField
var enemies: EnemySim
var stage := CaveField.Stage.TRAPS
var won := false

var _seats: Dictionary[int, Seat] = {}
var _kept := {}          # personaje -> Seat de quien se desconecto
var _combat := Combat.new()
var _started := 0
var _time := 0           # lo que se ha tardado, al acabar
var _recoveries := CaveField.RECOVERIES
var _repeat_at := 0
var _hint_at := 0
var _had_bots := false
var _most := 1           # cuantos han llegado a jugar a la vez: es el record que cuenta
# Para las pruebas.
var _repeats := 0
var _repeats_by := [0, 0, 0]
var _reached := {}       # tramo -> tick


func _on_setup() -> void:
	field = CaveField.of_map(map)
	enemies = EnemySim.new(field)
	enemies.reset(stage, 1)


func has_enemies() -> bool:
	return true


func enemies_shown() -> Array:
	return enemies.shown()


func make_brain() -> BotBrain:
	return CaveBrain.new()


# ---------- Quien juega ----------

func _on_added(p: ServerPlayer) -> void:
	var s: Seat = _kept.get(p.character.id) if not p.is_bot() else null
	if s:
		_kept.erase(p.character.id)
		s.loading = true
	else:
		s = Seat.new()
	_seats[p.id] = s


func _on_removed(p: ServerPlayer) -> void:
	_combat.leave(p)
	_seats.erase(p.id)
	if not p.is_bot():
		_send_free(p.id)
	if state == State.COUNTDOWN or state == State.PLAYING or state == State.RESULT:
		_tell()


func _send_free(peer: int) -> void:
	_net.send_cave(peer, CaveField.State.FREE, 0, [], [], 0)


func keep_seat(p: ServerPlayer) -> void:
	if _seats.has(p.id) and (state == State.PLAYING or state == State.COUNTDOWN):
		_kept[p.character.id] = _seats[p.id]


func has_seat(p: ServerPlayer) -> bool:
	return _kept.has(p.character.id) and (state == State.PLAYING or state == State.COUNTDOWN) and players.size() < CaveField.MAX_PLAYERS


func awaits(p: ServerPlayer) -> bool:
	return super(p) or _seats[p.id].loading


## Quien vuelve a mitad sigue en el ultimo punto de control.
func ready(p: ServerPlayer) -> void:
	if state == State.WAITING or not _seats[p.id].loading:
		super(p)
		return
	_seats[p.id].loading = false
	if state == State.RESULT:
		p.place(field.podium(players.find(p)), MotorState.FOREVER)
	else:
		_put(p, field.spot(stage, players.find(p)))
	_tell()


func arrival(p: ServerPlayer) -> Transform3D:
	if not p.is_bot():
		_tell_one(p, CaveField.State.WAITING)
	return field.spot(CaveField.Stage.TRAPS, players.find(p))


func stand() -> Transform3D:
	return field.seat(0)


func always_seen(_p: ServerPlayer) -> bool:
	return true


func _completed(_p: ServerPlayer) -> bool:
	return won


func _deeds(_p: ServerPlayer) -> Dictionary:
	return {cueva = int(won), cueva_solo = int(won and _most == 1)}


func _playing(p: ServerPlayer) -> bool:
	return not _seats[p.id].down and not _seats[p.id].loading


func _up() -> Array[ServerPlayer]:
	return players.filter(_playing)


func _side(_p: ServerPlayer) -> String:
	return SIDE


# ---------- Partida ----------

func _on_countdown() -> void:
	stage = CaveField.Stage.TRAPS
	won = false
	_recoveries = CaveField.RECOVERIES
	_repeat_at = 0
	_repeats = 0
	_repeats_by = [0, 0, 0]
	_reached.clear()
	_had_bots = false
	_most = players.size()
	_kept.clear()
	_combat.forget()
	enemies.reset(stage, players.size(), mini(enemies.phase, CaveField.PHASES - 1)) # lo ganado a la araña no se pierde entero
	for i in players.size():
		var p := players[i]
		var loading := _seats[p.id].loading
		_seats[p.id] = Seat.new()
		_seats[p.id].loading = loading
		_had_bots = _had_bots or p.is_bot()
		_put(p, field.spot(stage, i), COUNTDOWN_SECONDS * Protocol.TICK_RATE)
	_tell()


func _on_play() -> void:
	_started = _tick
	_until = _tick + CaveField.MINUTES * 60 * Protocol.TICK_RATE
	for p in players:
		_seats[p.id].heard_at = _tick
	_tell()


## De pie y listo. El suelo de la sala se hunde segun hold: tiene que ser el mismo para todos.
func _put(p: ServerPlayer, at: Transform3D, wait := 0) -> void:
	var s := _seats[p.id]
	s.down = false
	s.seated = false
	s.progress = 0
	s.firm = at.origin
	s.heard = p.last_processed
	s.heard_at = _tick
	var sinking := enemies.bout == CaveField.SINK_BOUT
	p.place(at, p.motor.clock - (_tick - enemies.sunk_from) if sinking else p.motor.clock + wait, enemies.bout)
	p.motor.shield = SAFE_TICKS if wait == 0 else 0
	if p.is_bot():
		(p.brain as CaveBrain).begin(field, level, p.id, false)
	else:
		_net.send_turned(p.id, p.motor.yaw)


func moved(p: ServerPlayer) -> void:
	if state != State.PLAYING or not _playing(p):
		return
	_combat.add(p)
	if p.motor.grounded and field.is_firm(p.motor.global_position):
		_seats[p.id].firm = p.motor.global_position


func _on_step() -> void:
	_most = maxi(_most, players.size())
	_had_bots = _had_bots or players.any(func(p: ServerPlayer) -> bool: return p.is_bot())
	var up := _up()
	_combat.step(_tick, up, _side, enemies.foes())
	for h: Array in _combat.foe_hits:
		_seats[h[0].id].beaten += 1
		if not h[0].is_bot():
			_net.send_push_landed(h[0].id, h[1])
	enemies.step(_tick, up)
	for event: Array in enemies.happened:
		_on_event(event)
		if state != State.PLAYING:
			return
	for p in up:
		_check(p)
	_seat_fallen()
	_watch_stage()
	_rescue_step()
	if _up().is_empty() and _repeat_at == 0 and not (_alone() and _recoveries > 0):
		_repeat_at = _tick + REPEAT_TICKS
		_announce(N.REPEAT, "")
	if _repeat_at > 0 and _tick >= _repeat_at:
		_repeat()
	_show_bots()
	if _tick % 30 == 0: # el reloj del recuento, y por si algo ha cambiado sin aviso
		_tell()


## Una sola persona y nadie mas. No es Match.alone: puede haberse quedado sola a mitad.
func _alone() -> bool:
	return players.size() == 1


func _on_event(event: Array) -> void:
	match event[0]:
		E.MARK:
			for p in _informed():
				_net.send_cave_mark(p.id, event[1], event[2], event[3], event[4])
		E.NEST_CLEAR:
			_announce(N.NEST_CLEAR, "")
			_tell()
		E.QUEEN_LANDS:
			_announce(N.QUEEN, "")
		E.COLUMN:
			_tell()
		E.COLUMNS_BACK:
			_announce(N.COLUMNS, "")
			_tell()
		E.PHASE:
			if event[1] == CaveField.PHASES:
				enemies.sink()
				for p in _up(): # nadie se mueve de donde esta: solo cambia con que reloj se hunde el suelo
					p.motor.bout = CaveField.SINK_BOUT
					p.motor.hold = p.motor.clock
			_announce(N.PHASE, "")
			_tell()
		E.QUEEN_DEAD:
			won = true
			finish()


## Si ha caido, o si ha dejado de responder.
func _check(p: ServerPlayer) -> void:
	var s := _seats[p.id]
	if p.last_processed != s.heard or p.is_bot():
		s.heard = p.last_processed
		s.heard_at = _tick
	if p.motor.held() and _tick - _started > Protocol.MAX_CLOCK_DRIFT: # se quedo colgado en la cuenta atras
		p.motor.hold = p.motor.clock
	if field.is_out(p.motor.global_position) or _tick - s.heard_at > SILENT_TICKS:
		_fall(p)


func _fall(p: ServerPlayer) -> void:
	var s := _seats[p.id]
	s.down = true
	s.down_at = _tick
	s.falls += 1
	s.progress = 0
	s.crystal = s.firm
	_combat.leave(p)
	_announce(N.DOWN, p.character.name)
	_tell()


## El cuerpo del que ha caido espera donde nadie lo ve.
func _seat_fallen() -> void:
	for i in players.size():
		var s := _seats[players[i].id]
		if s.down and not s.seated and _tick - s.down_at >= FALL_TICKS:
			s.seated = true
			players[i].place(field.seat(i), MotorState.FOREVER)


## Puntos de control, y la sala de la araña grande.
func _watch_stage() -> void:
	for p in _up():
		var at := p.motor.global_position
		var reached := field.stage_at(at)
		if stage == CaveField.Stage.QUEEN:
			if not enemies.queen() and field.queen_room().grow(-1).has_point(Vector2(at.x, at.z)) and p.motor.grounded:
				enemies.wake_queen()
			continue
		if reached <= stage or not p.motor.grounded:
			continue
		if stage == CaveField.Stage.NESTS and enemies.left_in_nests() > 0:
			if _tick >= _hint_at:
				_hint_at = _tick + HINT_EVERY
				_announce(N.SPIDERS_LEFT, "")
			continue
		stage = (stage + 1) as CaveField.Stage # de uno en uno: nadie se salta los nidos
		_reached[stage] = _tick
		if _repeat_at > 0:
			_repeat_at = 0
		_announce(N.CHECKPOINT, p.character.name)
		for i in players.size():
			if _seats[players[i].id].down:
				_put(players[i], field.spot(stage, i))
		_tell()


func _rescue_step() -> void:
	var up := _up()
	for p in players:
		var s := _seats[p.id]
		if not s.down:
			continue
		if _alone():
			if _recoveries > 0 and _tick - s.down_at >= ALONE_BACK:
				_recoveries -= 1
				_put(p, _back_to(s.crystal))
				_announce(N.RETURN, p.character.name)
				_tell()
			continue
		var helper: ServerPlayer
		for o in up:
			if o.motor.global_position.distance_to(s.crystal) < CaveField.RESCUE_REACH and o.motor.stun == 0:
				helper = o
		var before := s.progress
		s.progress = mini(s.progress + 1, CaveField.RESCUE_TICKS) if helper else maxi(0, s.progress - 2)
		if s.progress >= CaveField.RESCUE_TICKS:
			_seats[helper.id].rescues += 1
			_put(p, _back_to(s.crystal))
			_announce(N.BACK, p.character.name)
			_tell()
		elif s.progress != before and (_tick % 10 == 0 or before == 0):
			_tell()


func _back_to(at: Vector3) -> Transform3D:
	return Transform3D(Basis.IDENTITY, Vector3(at.x, field.global_position.y, at.z))


## Han caido todos: el tramo, desde el principio.
func _repeat() -> void:
	_repeat_at = 0
	_repeats += 1
	_repeats_by[stage] += 1
	_combat.forget()
	enemies.reset(stage, players.size())
	for i in players.size():
		if not _seats[players[i].id].loading:
			_put(players[i], field.spot(stage, i))
	_tell()


func rescue(p: ServerPlayer) -> void:
	if state == State.PLAYING and p.motor.global_position.y < field.global_position.y - 20 and _seats[p.id].down:
		_seats[p.id].seated = true
		p.place(field.seat(players.find(p)), MotorState.FOREVER)


func traps_for(p: ServerPlayer) -> Array[Snapshot.Trap]:
	return _combat.traps_for(p, SIDE)


func can_follow(p: ServerPlayer) -> bool:
	return _playing(p)


# ---------- Final ----------

## Con que nombre se guarda: el numero no cambia nunca de significado.
static func record_key(size: int) -> String:
	return "cueva%d" % size


func _on_result() -> void:
	_time = _tick - _started
	_repeat_at = 0
	_combat.forget()
	enemies.reset(CaveField.Stage.QUEEN, players.size()) # se van todas
	for i in players.size():
		var p := players[i]
		p.place(field.podium(i) if won else field.spot(stage, i), MotorState.FOREVER)
		if p.is_bot():
			(p.brain as CaveBrain).celebrate()
		else:
			_net.send_turned(p.id, p.motor.yaw)
		_seats[p.id].best = p.character.best_times.get(record_key(_most), 0)
	print("[cueva] fin: %s en %s, con %d%s. Repeticiones %d %s, recuperados %d, caídas %d" % ["conquistada" if won else "sin terminar", RaceTrack.format(_time), _most,
		" (hay bots)" if _had_bots else "", _repeats, _repeats_by, _sum("rescues"), _sum("falls")])
	_tell()
	if not won or _had_bots:
		return
	for p in people():
		var key := record_key(_most)
		if not p.character.best_times.has(key) or _time < p.character.best_times[key]:
			p.character.best_times[key] = _time
			_maker.record_broken()


func _sum(what: String) -> int:
	var total := 0
	for s: Seat in _seats.values():
		total += s.get(what)
	return total


func ranking() -> Array[ServerPlayer]:
	return players.duplicate()


# ---------- Bots ----------

func _show_bots() -> void:
	if _tick % 2 != 0 or not players.any(func(p: ServerPlayer) -> bool: return p.is_bot()):
		return
	var mates: Array[FightBrain.Rival] = []
	var crystals := []
	for p in players:
		if _seats[p.id].down:
			crystals.append([p.id, _seats[p.id].crystal])
		elif not _seats[p.id].loading:
			mates.append(FightBrain.Rival.of(p.id, CaveBrain.BOT if p.is_bot() else CaveBrain.PERSON, p.motor))
	var foes := enemies.shown()
	for p in players:
		if p.is_bot():
			(p.brain as CaveBrain).see(stage, enemies.left_in_nests(), foes, mates, crystals, enemies.broken)


# ---------- Avisos ----------

func _announce(what: CaveField.News, who: String) -> void:
	for p in _informed():
		_net.send_cave_news(p.id, what, who)


func _now() -> CaveField.State:
	match state:
		State.WAITING: return CaveField.State.WAITING
		State.COUNTDOWN: return CaveField.State.COUNTDOWN
		State.RESULT: return CaveField.State.RESULT
	return CaveField.State.PLAY


## A quien aun carga el mapa, nada: se lo dira ready.
func _informed() -> Array[ServerPlayer]:
	return audience().filter(func(p: ServerPlayer) -> bool: return not _seats.has(p.id) or not _seats[p.id].loading)


func _tell() -> void:
	for p in _informed():
		_tell_one(p, _now())


func show_to(p: ServerPlayer) -> void:
	_tell_one(p, _now())


func _tell_one(p: ServerPlayer, what: CaveField.State) -> void:
	var rows := []
	for o in players:
		var s := _seats[o.id]
		rows.append([o.id, o.character.name, s.down, s.crystal, s.progress * 100 / CaveField.RESCUE_TICKS, s.rescues, s.falls])
	var bits := 0
	for i in enemies.broken.size():
		if enemies.broken[i]:
			bits |= 1 << i
	var sinking := _tick - enemies.sunk_from if enemies.bout == CaveField.SINK_BOUT else -1
	var best: int = 0 if _had_bots or not _seats.has(p.id) else _seats[p.id].best if state == State.RESULT else p.character.best_times.get(record_key(_most), 0)
	var info := [enemies.phase, enemies.left_in_nests(), bits, _recoveries if _alone() else -1, sinking, won, best, _had_bots, _most]
	_net.send_cave(p.id, what, stage, info, rows, _tick - _started if what == CaveField.State.PLAY else _time if what == CaveField.State.RESULT else left())
