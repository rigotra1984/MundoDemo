class_name FlagMode
extends Match
## Guerra de Banderas: quien lleva cada bandera, donde esta, quien puntua y quien vuelve a su base. A quien alcanza
## cada golpe lo dice Combat. Una bandera esta siempre en un solo sitio: en casa, encima de alguien o en el suelo.

const TOUCH := 1.4          # distancia para cogerla o devolverla
const TOUCH_HEIGHT := 1.9
const SCORE_RANGE := 2.4
const LOOSE_TICKS := 10 * Protocol.TICK_RATE # sola, vuelve a casa
const LET_GO_TICKS := 60    # quien la suelta no la vuelve a coger en el acto
const STRONG := 0.35        # fuerza de empujon con la que se suelta: un toque no basta
const SPLASH_TICKS := 60    # lo que se ve el chapuzon
const BACK_TICKS := 4 * Protocol.TICK_RATE   # y despues, quieto en su base: 5 segundos en total
const SAFE_TICKS := 2 * Protocol.TICK_RATE   # sin que le empujen, al volver
const SUDDEN_SECONDS := 120
const SILENT_TICKS := 2 * Protocol.TICK_RATE
const CALL_TICKS := 60
const CALL_LASTS := 15 * Protocol.TICK_RATE
const THINK_TICKS := 30     # cada cuanto se reparten los papeles

const F := FlagField.FlagState
const N := FlagField.News

## Lo de cada jugador.
class Seat:
	var team := 1
	var captures := 0
	var returns := 0
	var knocks := 0
	var loading := false   # ha vuelto y aun carga el mapa
	var down := false      # derribado, hasta que se pueda mover en su base
	var swept_at := 0      # cuando se le recoge del agua, o 0
	var free_at := 0
	var shoved_by := 0
	var shoved := false    # en el aire o rodando por un golpe: si cae al agua, cuenta
	var shoved_at := 0
	var heard := 0
	var heard_at := 0
	var call_at := -CALL_LASTS
	var call := -1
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
var sudden := false

var _seats: Dictionary[int, Seat] = {}
var _kept := {}     # id del personaje -> Seat de quien se desconecto
var _flags: Array[Flag] = [null, Flag.new(), Flag.new()]
var _combat := Combat.new()
var _ends_at := 0
var _size := FlagField.SIZES[0]
# Las pruebas acaban antes: --capturas=1 --minutos=2
var _to_win := maxi(1, Platform.arg("capturas", str(FlagField.TO_WIN)).to_int())
var _minutes := maxf(0.05, Platform.arg("minutos", str(FlagField.MINUTES)).to_float())
# Para las pruebas.
var _crossed := {}
var _taken := 0
var _returned := 0
var _loose := 0


func _on_setup() -> void:
	field = FlagField.of_map(map)
	for team: int in [1, 2]:
		_flags[team].team = team
		_flags[team].at = field.stand(team)


func make_brain() -> BotBrain:
	return FlagBrain.new()


# ---------- Quien juega ----------

func _on_added(p: ServerPlayer) -> void:
	var s: Seat = _kept.get(p.character.id) if not p.is_bot() else null
	if s: # vuelve: el bot que le guardaba el sitio se va
		_kept.erase(p.character.id)
		_expel_bot(s.team)
		s.loading = true
		s.down = false
		s.swept_at = 0
	else:
		s = Seat.new()
		s.team = 1 if _count(1) < _count(2) or _count(1) == _count(2) and _people_in(1) <= _people_in(2) else 2
	_seats[p.id] = s


func _count(team: int) -> int:
	return _seats.values().filter(func(s: Seat) -> bool: return s.team == team).size()


func _people_in(team: int) -> int:
	return people().filter(func(p: ServerPlayer) -> bool: return _seats.has(p.id) and _seats[p.id].team == team).size()


func _expel_bot(team: int) -> void:
	var chosen: ServerPlayer
	for p in players:
		if p.is_bot() and _seats[p.id].team == team and (not chosen or chosen.motor.carrying):
			chosen = p
	if chosen:
		_maker.expel(chosen)


func _on_removed(p: ServerPlayer) -> void:
	_drop_from(p)
	_combat.leave(p)
	_seats.erase(p.id)
	if p.is_bot():
		return
	_net.send_flags(p.id, FlagField.State.FREE, [], [], [], 0)
	if state == State.COUNTDOWN or state == State.PLAYING:
		_maker.add_bot(self)
		var bot := players[-1]
		var hold := bot.motor.clock + left() if state == State.COUNTDOWN else bot.motor.clock + 1
		_enter(bot, hold)
	if state != State.WAITING and state != State.CLOSED:
		_tell()


## Se le ha cortado la conexion: su sitio le espera mientras dure la partida.
func keep_seat(p: ServerPlayer) -> void:
	if _seats.has(p.id) and (state == State.PLAYING or state == State.COUNTDOWN):
		_kept[p.character.id] = _seats[p.id]


func has_seat(p: ServerPlayer) -> bool:
	return _kept.has(p.character.id) and (state == State.PLAYING or state == State.COUNTDOWN)


func awaits(p: ServerPlayer) -> bool:
	return super(p) or _seats[p.id].loading


func ready(p: ServerPlayer) -> void:
	if state == State.WAITING or not _seats[p.id].loading:
		super(p)
		return
	_seats[p.id].loading = false
	if state == State.RESULT:
		_to_base(p, MotorState.FOREVER, 0)
	else:
		_enter(p, p.motor.clock + (left() if state == State.COUNTDOWN else Protocol.TICK_RATE))
	_tell()


func arrival(p: ServerPlayer) -> Transform3D:
	if not p.is_bot():
		_tell_one(p, FlagField.State.WAITING)
	return field.spot(_seats[p.id].team, _slot(p))


func _slot(p: ServerPlayer) -> int:
	var slot := 0
	for o in players:
		if o == p:
			return slot
		if _seats[o.id].team == _seats[p.id].team:
			slot += 1
	return slot


func _playing(p: ServerPlayer) -> bool:
	return not _seats[p.id].down and not _seats[p.id].loading


## Los equipos, completos y con la misma gente en cada uno.
func _even_up() -> void:
	_size = maxi(_size, players.size() + players.size() % 2)
	while players.size() < _size:
		_maker.add_bot(self)
	while absi(_people_in(1) - _people_in(2)) > 1 or _count(1) != _count(2):
		var full := 1 if (_people_in(1) > _people_in(2) if _count(1) == _count(2) else _count(1) > _count(2)) else 2
		var person: Seat
		var bot: Seat
		for p in players:
			var s := _seats[p.id]
			if s.team == full and (not p.is_bot() or _count(1) != _count(2)):
				person = s
			elif s.team != full and p.is_bot():
				bot = s
		var even := _count(1) == _count(2)
		if not person or even and not bot:
			break
		person.team = FlagField.rival_of(full)
		if even:
			bot.team = full


# ---------- Partida ----------

func _on_countdown() -> void:
	_even_up()
	_kept.clear()
	score = [0, 0, 0]
	sudden = false
	_combat.forget()
	_crossed.clear()
	_taken = 0
	_returned = 0
	_loose = 0
	for team: int in [1, 2]:
		_flags[team].state = F.HOME
		_flags[team].at = field.stand(team)
		_flags[team].carrier = 0
	for p in players:
		var s := _seats[p.id]
		s.captures = 0
		s.returns = 0
		s.knocks = 0
		s.call = -1
		_enter(p, p.motor.clock + COUNTDOWN_SECONDS * Protocol.TICK_RATE)
	_ends_at = _tick + COUNTDOWN_SECONDS * Protocol.TICK_RATE + int(_minutes * 60 * Protocol.TICK_RATE)
	_tell()


func _on_play() -> void:
	_ends_at = _tick + int(_minutes * 60 * Protocol.TICK_RATE)
	for p in players:
		_seats[p.id].heard_at = _tick
	_assign()
	_tell()


## A su base, listo para jugar en el tick hold de su reloj.
func _enter(p: ServerPlayer, hold: int) -> void:
	var s := _seats[p.id]
	s.down = false
	s.swept_at = 0
	s.shoved = false
	s.heard_at = _tick
	s.side = 0
	_to_base(p, hold, 1)
	if p.is_bot():
		(p.brain as FlagBrain).enlist(field, level, p.id, s.team)


func _to_base(p: ServerPlayer, hold: int, bout: int) -> void:
	p.place(field.spot(_seats[p.id].team, _slot(p)), hold, bout)
	if not p.is_bot():
		_net.send_turned(p.id, p.motor.yaw)


func moved(p: ServerPlayer) -> void:
	if state != State.PLAYING or not _playing(p):
		return
	var s := _seats[p.id]
	_combat.add(p)
	if p.motor.let_go:
		_drop_from(p)
	_count_crossing(p, s)
	if s.shoved and p.motor.grounded and p.motor.stun == 0 and _tick - s.shoved_at > 6:
		s.shoved = false # ha vuelto a pisar firme: si ahora salta al agua, es cosa suya
	if s.shoved and p.motor.swimming:
		_knock_out(p, s)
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
	var up: Array[ServerPlayer] = players.filter(_playing)
	for h in _combat.step(_tick, up, _side):
		_landed(h)
	for p: ServerPlayer in players:
		_look_after(p, _seats[p.id])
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
	if _tick >= _ends_at:
		if score[1] == score[2] and not sudden:
			sudden = true
			_ends_at = _tick + SUDDEN_SECONDS * Protocol.TICK_RATE
			_announce(N.SUDDEN, 0, null)
			_tell()
		else:
			finish()


func _player(id: int) -> ServerPlayer:
	for p in players:
		if p.id == id:
			return p
	return null


func _side(p: ServerPlayer) -> String:
	return Arena.TEAM_NAMES[_seats[p.id].team]


func traps_for(p: ServerPlayer) -> Array[Snapshot.Trap]:
	return _combat.traps_for(p, _side(p))


## A quien lleva una bandera se le ve siempre, por lejos que este.
func always_seen(p: ServerPlayer) -> bool:
	return p.motor.carrying


func _landed(h: Combat.Hit) -> void:
	var s := _seats[h.to.id]
	if h.blow != Combat.Blow.TRAP:
		s.shoved = true
		s.shoved_at = _tick
	s.shoved_by = h.by.id
	if h.blow == Combat.Blow.TRIP or (h.blow == Combat.Blow.PUSH or h.blow == Combat.Blow.SPIN) and h.power >= STRONG:
		_drop_from(h.to)
	if not h.by.is_bot():
		_net.send_push_landed(h.by.id, h.power)


## Derribados, recien vueltos y quien ha dejado de responder.
func _look_after(p: ServerPlayer, s: Seat) -> void:
	if s.loading:
		return
	if not p.is_bot():
		if p.last_processed != s.heard:
			s.heard = p.last_processed
			s.heard_at = _tick
		elif _tick - s.heard_at > SILENT_TICKS:
			_drop_from(p) # sin inputs no se le mueve: no puede quedarse con ella
	if s.swept_at > 0 and _tick >= s.swept_at:
		s.swept_at = 0
		s.free_at = _tick + BACK_TICKS
		_to_base(p, p.motor.clock + BACK_TICKS, 1)
		if p.is_bot():
			(p.brain as FlagBrain).again()
	elif s.down and s.swept_at == 0 and _tick >= s.free_at:
		s.down = false
		p.motor.shield = SAFE_TICKS


func _knock_out(p: ServerPlayer, s: Seat) -> void:
	_drop_from(p)
	if _seats.has(s.shoved_by):
		_seats[s.shoved_by].knocks += 1
	s.shoved = false
	s.down = true
	s.swept_at = _tick + SPLASH_TICKS
	_combat.leave(p)
	_tell()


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
	if score[s.team] >= _to_win or sudden:
		finish()
	else:
		_assign()
		_tell()


func _played() -> int:
	return int(_minutes * 60) + (SUDDEN_SECONDS if sudden else 0) - (_ends_at - _tick) / Protocol.TICK_RATE


func _on_result() -> void:
	var routes := PackedStringArray()
	for name: String in FlagField.ROUTES:
		routes.append("%s %d" % [name.to_lower(), _crossed.get(FlagField.ROUTES[name], 0)])
	print("[banderas] fin: %s, %d a %d en %d s. Cogidas %d, sueltas %d, devueltas %d. Cruces: %s" % ["empate" if winner() == 0 else "gana el equipo " + Arena.TEAM_NAMES[winner()],
		score[1], score[2], _played(), _taken, _loose, _returned, ", ".join(routes)])
	_kept.clear()
	_combat.forget()
	for team: int in [1, 2]:
		_flags[team].state = F.HOME
		_flags[team].carrier = 0
		_flags[team].at = field.stand(team)
	for p in players:
		if not _seats[p.id].loading:
			_to_base(p, MotorState.FOREVER, 0)
	_tell()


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
		elif lead < 0 and guards > 1 or sudden and guards > 1:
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
	var seen := {1: [] as Array[FightBrain.Rival], 2: [] as Array[FightBrain.Rival]}
	for p in players:
		if _playing(p):
			seen[_seats[p.id].team].append(FightBrain.Rival.of(p.id, _side(p), p.motor))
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

## Un aviso rapido de una persona a los suyos.
func call_out(p: ServerPlayer, what: int) -> void:
	var s := _seats[p.id]
	if state != State.PLAYING or s.loading or _tick - s.call_at < CALL_TICKS or what < 0 or what >= FlagField.CALL_NAMES.size():
		return
	s.call = what
	s.call_at = _tick
	_assign()
	for o in people():
		if _seats[o.id].team == s.team and not _seats[o.id].loading:
			_net.send_call(o.id, p.id, what)


func _announce(what: FlagField.News, team: int, who: ServerPlayer) -> void:
	for p in people():
		if not _seats[p.id].loading:
			_net.send_flag_news(p.id, what, team, who.character.name if who else "")


func _tell() -> void:
	for p in people():
		if _seats.has(p.id) and not _seats[p.id].loading:
			_tell_one(p, _now())


func _now() -> FlagField.State:
	match state:
		State.WAITING: return FlagField.State.WAITING
		State.COUNTDOWN: return FlagField.State.COUNTDOWN
		State.RESULT: return FlagField.State.RESULT
	return FlagField.State.SUDDEN if sudden else FlagField.State.PLAY


func _tell_one(p: ServerPlayer, what: FlagField.State) -> void:
	var rows := []
	for o in _order():
		var s := _seats[o.id]
		rows.append([o.id, o.character.name, s.team, s.captures, s.returns, s.knocks])
	var flags := []
	for team: int in [1, 2]:
		var f := _flags[team]
		flags.append([f.state, f.at, f.carrier, maxi(0, f.until - _tick) if f.state == F.DOWN else 0])
	_net.send_flags(p.id, what, [score[1], score[2]], flags, rows, left() if state == State.RESULT else maxi(0, _ends_at - _tick))


## El mejor, primero.
func _order() -> Array[ServerPlayer]:
	var order := players.duplicate()
	order.sort_custom(func(a: ServerPlayer, b: ServerPlayer) -> bool:
		var x := _worth(_seats[a.id])
		var y := _worth(_seats[b.id])
		return x > y if x != y else a.id > b.id)
	return order


static func _worth(s: Seat) -> int:
	return s.captures * 4 + s.returns * 2 + s.knocks
