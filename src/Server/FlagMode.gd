class_name FlagMode
extends TeamMatch
## Guerra de Banderas: quien lleva cada bandera, donde esta, quien puntua y quien vuelve a su base. A quien alcanza
## cada golpe lo dice Combat. Una bandera esta siempre en un solo sitio: en casa, encima de alguien o en el suelo.

const TOUCH := 1.4          # distancia para cogerla o devolverla
const TOUCH_HEIGHT := 1.9
const SCORE_RANGE := 2.4
const LOOSE_TICKS := 10 * Protocol.TICK_RATE # sola, vuelve a casa
const LET_GO_TICKS := 60    # quien la suelta no la vuelve a coger en el acto
const STRONG := 0.35        # fuerza de empujon con la que se suelta: un toque no basta
const SUDDEN_SECONDS := 120

const F := FlagField.FlagState
const N := FlagField.News

## Lo de cada jugador, ademas de lo de TeamMatch.
class Seat extends TeamMatch.TeamSeat:
	var captures := 0
	var returns := 0
	var side := 0          # orilla en la que se le vio, para saber por donde cruza

class Flag:
	var team := 1
	var state := F.HOME
	var at: Vector3
	var carrier := 0
	var until := 0
	var dropper := 0
	var dropped_at := 0

var field: FlagField
var score := [0, 0, 0]

var _flags: Array[Flag] = [null, Flag.new(), Flag.new()]
# Las pruebas acaban antes: --capturas=1 --minutos=2
var _to_win := maxi(1, Platform.arg("capturas", str(FlagField.TO_WIN)).to_int())
# Para las pruebas.
var _crossed := {}
var _taken := 0
var _returned := 0
var _loose := 0


func _on_setup() -> void:
	super()
	field = FlagField.of_map(map)
	for team: int in [1, 2]:
		_flags[team].team = team
		_flags[team].at = field.stand(team)


func make_brain() -> BotBrain:
	return FlagBrain.new()


func _new_seat() -> TeamSeat: return Seat.new()
func _usual_minutes() -> int: return FlagField.MINUTES
func _extra_seconds() -> int: return SUDDEN_SECONDS
func _calls() -> int: return FlagField.CALL_NAMES.size()
func _spot(team: int, slot: int) -> Transform3D: return field.spot(team, slot)


# ---------- Partida ----------

func _reset() -> void:
	score = [0, 0, 0]
	_crossed.clear()
	_taken = 0
	_returned = 0
	_loose = 0
	_flags_home()


func _flags_home() -> void:
	for team: int in [1, 2]:
		_flags[team].state = F.HOME
		_flags[team].at = field.stand(team)
		_flags[team].carrier = 0


func _enter(p: ServerPlayer, hold: int) -> void:
	(_seats[p.id] as Seat).side = 0
	super(p, hold)


func _enlist(p: ServerPlayer) -> void:
	(p.brain as FlagBrain).enlist(field, level, p.id, _seats[p.id].team)


func moved(p: ServerPlayer) -> void:
	if state != State.PLAYING or not _playing(p):
		return
	var s: Seat = _seats[p.id]
	_combat.add(p)
	if p.motor.let_go:
		_drop_from(p)
	_count_crossing(p, s)
	if _was_shoved(p) and p.motor.swimming: # si salta al agua porque quiere, es cosa suya
		_knock_out(p)
		return
	if p.motor.held() or p.motor.stun > 0:
		return
	var here := p.motor.global_position
	var own := _flags[s.team]
	var prize := _flags[FlagField.rival_of(s.team)]
	if own.state == F.DOWN and _touches(here, own.at):
		s.returns += 1
		_returned += 1
		_send_home(own, p)
	if p.motor.carrying:
		if own.state == F.HOME and _flat_distance(here, own.at) < SCORE_RANGE and absf(here.y - own.at.y) < TOUCH_HEIGHT:
			_capture(p, s, prize)
	elif prize.state != F.CARRIED and _touches(here, prize.at) and (prize.dropper != p.id or _tick - prize.dropped_at > LET_GO_TICKS or prize.state == F.HOME):
		_take(p, prize)


static func _touches(a: Vector3, b: Vector3) -> bool:
	return _flat_distance(a, b) < TOUCH and absf(a.y - b.y) < TOUCH_HEIGHT


static func _flat_distance(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _on_step() -> void:
	for h in _fight():
		if h.blow == Combat.Blow.TRIP or (h.blow == Combat.Blow.PUSH or h.blow == Combat.Blow.SPIN) and h.power >= STRONG:
			_drop_from(h.to)
	for p: ServerPlayer in players:
		if _seats[p.id].loading:
			continue
		if _is_silent(p):
			_drop_from(p) # sin inputs no se le mueve: no puede quedarse con ella
		_come_back(p)
	for team: int in [1, 2]:
		var flag := _flags[team]
		if flag.state == F.DOWN and _tick >= flag.until:
			_send_home(flag, null)
		elif flag.state == F.CARRIED:
			var carrier := _player(flag.carrier)
			if carrier:
				flag.at = carrier.motor.global_position
	if _tick % THINK_TICKS == 0:
		_assign()
	_show_all()
	_watch_clock()


func _on_extra() -> void:
	_announce(N.SUDDEN, 0, null)


## A quien lleva una bandera se le ve siempre, por lejos que este.
func always_seen(p: ServerPlayer) -> bool:
	return p.motor.carrying


func rescue(p: ServerPlayer) -> void:
	if p.motor.global_position.y < field.global_position.y - 20 and _playing(p):
		_drop_from(p)
		_enter(p, p.motor.clock + BACK_TICKS)


func _count_crossing(p: ServerPlayer, s: Seat) -> void:
	var x := p.motor.global_position.x - field.global_position.x
	if absf(x) < 2:
		var zone := field.zone_at(p.motor.global_position)
		if s.side != 0 and zone >= FlagField.Zone.BRIDGE:
			_crossed[zone] = _crossed.get(zone, 0) + 1
		s.side = 0
	elif absf(x) > 12:
		s.side = int(signf(x))


# ---------- Banderas ----------

func _take(p: ServerPlayer, flag: Flag) -> void:
	flag.state = F.CARRIED
	flag.carrier = p.id
	flag.at = p.motor.global_position
	p.motor.load_up(true)
	_taken += 1
	_announce(N.TAKEN, flag.team, p)
	_assign()
	_tell()


## Si lleva alguna, se le cae donde esta.
func _drop_from(p: ServerPlayer) -> void:
	for team: int in [1, 2]:
		var flag := _flags[team]
		if flag.state != F.CARRIED or flag.carrier != p.id:
			continue
		if p.motor.carrying: # si la ha soltado el mismo, ya no
			p.motor.load_up(false)
		_loose += 1
		flag.carrier = 0
		flag.dropper = p.id
		flag.dropped_at = _tick
		flag.at = field.rest(p.motor.global_position)
		if flag.at == Vector3.INF:
			_send_home(flag, null)
			continue
		flag.state = F.DOWN
		flag.until = _tick + LOOSE_TICKS
		_announce(N.DROPPED, team, p)
		_tell()


## by: quien la ha tocado, o null si ha vuelto sola.
func _send_home(flag: Flag, by: ServerPlayer) -> void:
	flag.state = F.HOME
	flag.carrier = 0
	flag.dropper = 0
	flag.at = field.stand(flag.team)
	_announce(N.RETURNED, flag.team, by)
	_tell()


func _capture(p: ServerPlayer, s: Seat, flag: Flag) -> void:
	p.motor.load_up(false)
	flag.state = F.HOME
	flag.carrier = 0
	flag.at = field.stand(flag.team)
	score[s.team] += 1
	s.captures += 1
	_announce(N.CAPTURED, flag.team, p)
	print("[banderas] captura del equipo %s: %d a %d, a los %d s" % [Arena.TEAM_NAMES[s.team], score[1], score[2], _played()])
	if score[s.team] >= _to_win or extra:
		finish()
	else:
		_assign()
		_tell()


func _on_result() -> void:
	var routes := PackedStringArray()
	for name: String in FlagField.ROUTES:
		routes.append("%s %d" % [name.to_lower(), _crossed.get(FlagField.ROUTES[name], 0)])
	print("[banderas] fin: %s, %d a %d en %d s. Cogidas %d, sueltas %d, devueltas %d. Cruces: %s" % ["empate" if winner() == 0 else "gana el equipo " + Arena.TEAM_NAMES[winner()],
		score[1], score[2], _played(), _taken, _loose, _returned, ", ".join(routes)])
	_flags_home()
	_send_all_home()
	_tell()


func _deeds(p: ServerPlayer) -> Dictionary:
	var team := _seats[p.id].team
	return {bandera = _seats[p.id].captures, banderas_cero = int(winner() == team and score[FlagField.rival_of(team)] == 0)}


func winner() -> int:
	return 0 if score[1] == score[2] else 1 if score[1] > score[2] else 2


# ---------- Bots ----------

## Quien ataca, quien defiende y quien escolta. Cuenta con lo que han dicho las personas.
func _assign() -> void:
	for team: int in [1, 2]:
		var bots: Array[ServerPlayer] = []
		var guards := 1 if _count(team) < 5 else 2
		var lead: int = score[team] - score[FlagField.rival_of(team)]
		if lead > 0:
			guards += 1
		elif lead < 0 and guards > 1 or extra and guards > 1:
			guards -= 1
		var callers := []
		for p in players:
			var s := _seats[p.id]
			if s.team != team:
				continue
			if p.is_bot():
				bots.append(p)
			elif _tick - s.call_at < CALL_LASTS:
				if s.call == FlagField.Call.DEFEND:
					guards -= 1
				elif s.call == FlagField.Call.HELP and _playing(p):
					callers.append(p)
		var carrier := _player(_flags[FlagField.rival_of(team)].carrier)
		if carrier:
			callers.append(carrier)
		for p in bots:
			(p.brain as FlagBrain).role = FlagBrain.Role.ATTACK
		for who: ServerPlayer in callers:
			var near: ServerPlayer
			for p in bots:
				if p != who and _playing(p) and (not near or _far(p, who) < _far(near, who)):
					near = p
			if near:
				bots.erase(near)
				(near.brain as FlagBrain).role = FlagBrain.Role.ESCORT
				(near.brain as FlagBrain).leader = who.id
		bots.erase(carrier)
		# Defienden los que estan mas cerca de casa.
		bots.sort_custom(func(a: ServerPlayer, b: ServerPlayer) -> bool:
			return a.motor.global_position.distance_squared_to(field.stand(team)) < b.motor.global_position.distance_squared_to(field.stand(team)))
		for i in mini(maxi(guards, 0), bots.size()):
			(bots[i].brain as FlagBrain).role = FlagBrain.Role.DEFEND


static func _far(a: ServerPlayer, b: ServerPlayer) -> float:
	return a.motor.global_position.distance_to(b.motor.global_position)


func _show_all() -> void:
	var seen := _in_sight()
	var known: Array[FlagBrain.Flag] = [FlagBrain.Flag.new()]
	for team: int in [1, 2]:
		var k := FlagBrain.Flag.new()
		k.state = _flags[team].state
		k.at = _flags[team].at
		k.carrier = _flags[team].carrier
		known.append(k)
	for p in players:
		if p.is_bot():
			var brain := p.brain as FlagBrain
			var team := _seats[p.id].team
			brain.mates = seen[team]
			brain.rivals = seen[FlagField.rival_of(team)]
			brain.flags = known
			brain.traps = _combat.traps_for(p, _side(p))


# ---------- Avisos ----------

func _announce(what: FlagField.News, team: int, who: ServerPlayer) -> void:
	for p in _audience():
		_net.send_flag_news(p.id, what, team, who.character.name if who else "")


func _tell_one(p: ServerPlayer, what: int) -> void:
	var rows := []
	for o in _order():
		var s: Seat = _seats[o.id]
		rows.append([o.id, o.character.name, s.team, s.captures, s.returns, s.knocks])
	var flags := []
	for team: int in [1, 2]:
		var f := _flags[team]
		flags.append([f.state, f.at, f.carrier, maxi(0, f.until - _tick) if f.state == F.DOWN else 0])
	_net.send_flags(p.id, what, [score[1], score[2]], flags, rows, _ticks_left())


func _send_free(peer: int) -> void:
	_net.send_flags(peer, FlagField.State.FREE, [], [], [], 0)


func _worth(s: TeamSeat) -> int:
	return s.captures * 4 + s.returns * 2 + s.knocks
