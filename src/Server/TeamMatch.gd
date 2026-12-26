class_name TeamMatch
extends Match
## Lo que tienen en comun los modos por equipos (banderas, gallinero y dominio): dos equipos con la misma gente, bots en
## los huecos, el sitio que se guarda a quien se le corta, volver a la base tras una caida, el reloj con su prorroga y
## los avisos al equipo. De que va cada partida lo dice quien la extiende, en las funciones del final.

const SILENT_TICKS := 2 * Protocol.TICK_RATE # sin inputs: no se le puede mover ni empujar
const THINK_TICKS := 30     # cada cuanto se reparten los papeles los bots
const SPLASH_TICKS := 60    # lo que se ve la caida
const BACK_TICKS := 4 * Protocol.TICK_RATE   # y despues, quieto en su base: 5 segundos en total
const SAFE_TICKS := 2 * Protocol.TICK_RATE   # sin que le empujen, al volver
const CALL_TICKS := 60
const CALL_LASTS := 15 * Protocol.TICK_RATE

## Lo de cada jugador. Cada modo la extiende con lo suyo.
class TeamSeat:
	var team := 1
	var knocks := 0
	var loading := false   # ha vuelto y aun carga el mapa
	var heard := 0
	var heard_at := 0
	var down := false      # derribado, hasta que se pueda mover en su base
	var swept_at := 0      # cuando se le recoge de donde ha caido, o 0
	var free_at := 0
	var shoved_by := 0
	var shoved := false    # en el aire o rodando por un golpe: si cae, cuenta como derribo
	var shoved_at := 0
	var call_at := -CALL_LASTS
	var call := -1

var extra := false # en la prorroga

var _seats: Dictionary[int, TeamSeat] = {}
var _kept := {}     # id del personaje -> TeamSeat de quien se desconecto
var _combat := Combat.new()
var _began := 0
var _ends_at := 0
var _size := 0
var _minutes := 1.0


func _on_setup() -> void:
	_size = door.sizes()[0]
	_minutes = maxf(0.05, Platform.arg("minutos", str(_usual_minutes())).to_float()) # las pruebas acaban antes


# ---------- Quien juega ----------

func _on_added(p: ServerPlayer) -> void:
	var s: TeamSeat = _kept.get(p.character.id) if not p.is_bot() else null
	if s: # vuelve: el bot que le guardaba el sitio se va
		_kept.erase(p.character.id)
		_expel_bot(s.team)
		s.loading = true
		s.down = false
		s.swept_at = 0
	else:
		s = _new_seat()
		s.team = cup.team_of(p) if cup else 1 if _count(1) < _count(2) or _count(1) == _count(2) and _people_in(1) <= _people_in(2) else 2
	_seats[p.id] = s


func _count(team: int) -> int:
	return _seats.values().filter(func(s: TeamSeat) -> bool: return s.team == team).size()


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
	_send_free(p.id)
	if state == State.COUNTDOWN or state == State.PLAYING:
		_maker.add_bot(self)
		var bot := players[-1]
		_enter(bot, bot.motor.clock + (left() if state == State.COUNTDOWN else 1))
	if state != State.WAITING and state != State.CLOSED:
		_tell()


## Sigue desde su base, con el mismo equipo y lo que llevaba hecho.
func _on_swapped(old: ServerPlayer, new: ServerPlayer) -> void:
	_drop_from(old)
	_combat.leave(old)
	_seats[new.id] = _seats[old.id]
	_seats.erase(old.id)
	_seats[new.id].loading = false
	if state == State.WAITING:
		_to_base(new, MotorState.FOREVER, 0)
	else:
		_enter(new, new.motor.clock + (left() if state == State.COUNTDOWN else Protocol.TICK_RATE))
	_tell()


## Primero el equipo que gana. Con empate, el que mas haya hecho entre todos y, si no, el de quien mas haya hecho.
func ranking() -> Array[ServerPlayer]:
	var order := _order()
	var first := winner()
	if first == 0:
		var sum := [0, 0, 0]
		for p in order:
			sum[_seats[p.id].team] += _worth(_seats[p.id])
		first = _seats[order[0].id].team if sum[1] == sum[2] else 1 if sum[1] > sum[2] else 2
	var side := func(p: ServerPlayer) -> bool: return _seats[p.id].team == first
	return order.filter(side) + order.filter(func(p: ServerPlayer) -> bool: return not side.call(p))


func stand() -> Transform3D:
	return _spot(1, 0)


func show_to(p: ServerPlayer) -> void:
	_tell_one(p, _now())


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
	return _spot(_seats[p.id].team, _slot(p))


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


func _player(id: int) -> ServerPlayer:
	for p in players:
		if p.id == id:
			return p
	return null


func _side(p: ServerPlayer) -> String:
	return Arena.TEAM_NAMES[_seats[p.id].team]


## Los equipos, completos y con la misma gente en cada uno.
func _even_up() -> void:
	_size = maxi(_size, players.size() + players.size() % 2)
	while players.size() < _size:
		_maker.add_bot(self)
	while absi(_people_in(1) - _people_in(2)) > 1 or _count(1) != _count(2):
		var full := 1 if (_people_in(1) > _people_in(2) if _count(1) == _count(2) else _count(1) > _count(2)) else 2
		var person: TeamSeat
		var bot: TeamSeat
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
	if not cup: # los suyos ya vienen repartidos
		_even_up()
	_kept.clear()
	extra = false
	_combat.forget()
	_reset()
	for p in players:
		var s := _new_seat() # lo de la partida anterior no cuenta
		s.team = _seats[p.id].team
		s.loading = _seats[p.id].loading
		_seats[p.id] = s
		_enter(p, p.motor.clock + COUNTDOWN_SECONDS * Protocol.TICK_RATE)
	_ends_at = _tick + COUNTDOWN_SECONDS * Protocol.TICK_RATE + int(_minutes * 60 * Protocol.TICK_RATE)
	_tell()


func _on_play() -> void:
	_began = _tick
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
	_to_base(p, hold, 1)
	if p.is_bot():
		_enlist(p)


func _to_base(p: ServerPlayer, hold: int, bout: int) -> void:
	p.place(_spot(_seats[p.id].team, _slot(p)), hold, bout)
	if not p.is_bot():
		_net.send_turned(p.id, p.motor.yaw)


## Los golpes de este tick, ya repartidos.
func _fight() -> Array[Combat.Hit]:
	var up: Array[ServerPlayer] = players.filter(_playing)
	var hits := _combat.step(_tick, up, _side)
	for h in hits:
		var s := _seats[h.to.id]
		if h.blow != Combat.Blow.TRAP:
			s.shoved = true
			s.shoved_at = _tick
		s.shoved_by = h.by.id
		if not h.by.is_bot():
			_net.send_push_landed(h.by.id, h.power)
	return hits


## Si se cae ahora, es por un golpe. Llamar tras cada input: en cuanto vuelve a pisar firme, ya es cosa suya.
func _was_shoved(p: ServerPlayer) -> bool:
	var s := _seats[p.id]
	if s.shoved and p.motor.grounded and p.motor.stun == 0 and _tick - s.shoved_at > 6:
		s.shoved = false
	return s.shoved


## Ha caido: a su base, tras unos segundos. Si ha sido por un golpe, el derribo es de quien se lo dio.
func _knock_out(p: ServerPlayer) -> void:
	var s := _seats[p.id]
	_drop_from(p)
	if s.shoved and _seats.has(s.shoved_by):
		_seats[s.shoved_by].knocks += 1
	s.shoved = false
	s.down = true
	s.swept_at = _tick + SPLASH_TICKS
	_combat.leave(p)
	_tell()


## Una vez por tick: quien ha caido va volviendo.
func _come_back(p: ServerPlayer) -> void:
	var s := _seats[p.id]
	if s.swept_at > 0 and _tick >= s.swept_at:
		s.swept_at = 0
		s.free_at = _tick + BACK_TICKS
		_to_base(p, p.motor.clock + BACK_TICKS, 1)
		if p.is_bot():
			_enlist(p)
	elif s.down and s.swept_at == 0 and _tick >= s.free_at:
		s.down = false
		p.motor.shield = SAFE_TICKS


## Si ha dejado de responder. Un bot, nunca.
func _is_silent(p: ServerPlayer) -> bool:
	if p.is_bot():
		return false
	var s := _seats[p.id]
	if p.last_processed != s.heard:
		s.heard = p.last_processed
		s.heard_at = _tick
	return _tick - s.heard_at > SILENT_TICKS


## Se acaba el tiempo: con empate, una prorroga.
func _watch_clock() -> void:
	if _tick < _ends_at or state != State.PLAYING:
		return
	if winner() == 0 and not extra:
		extra = true
		_ends_at = _tick + _extra_seconds() * Protocol.TICK_RATE
		_on_extra()
		_tell()
	else:
		finish()


## Segundos jugados, prorroga incluida.
func _played() -> int:
	return (_tick - _began) / Protocol.TICK_RATE


## Al acabar: todos quietos en su base.
func _send_all_home() -> void:
	_kept.clear()
	_combat.forget()
	for p in players:
		if not _seats[p.id].loading:
			_to_base(p, MotorState.FOREVER, 0)


func traps_for(p: ServerPlayer) -> Array[Snapshot.Trap]:
	return _combat.traps_for(p, _side(p))


## Los que siguen en juego, por equipos, tal como los ve un bot.
func _in_sight() -> Dictionary:
	var seen := {1: [] as Array[FightBrain.Rival], 2: [] as Array[FightBrain.Rival]}
	for p in players:
		if _playing(p):
			seen[_seats[p.id].team].append(FightBrain.Rival.of(p.id, _side(p), p.motor))
	return seen


# ---------- Avisos ----------

## Las personas que ya estan en el mapa, jugando o mirando.
func _audience() -> Array[ServerPlayer]:
	return audience().filter(func(p: ServerPlayer) -> bool: return p.watched or _seats.has(p.id) and not _seats[p.id].loading)


func _tell() -> void:
	for p in _audience():
		_tell_one(p, _now())


## Todos los modos por equipos tienen los mismos estados y en el mismo orden: FlagField.State, HenYard.State...
func _now() -> int:
	match state:
		State.WAITING: return FlagField.State.WAITING
		State.COUNTDOWN: return FlagField.State.COUNTDOWN
		State.RESULT: return FlagField.State.RESULT
	return FlagField.State.SUDDEN if extra else FlagField.State.PLAY


## Lo que queda del reloj que ve el jugador.
func _ticks_left() -> int:
	return left() if state == State.RESULT else maxi(0, _ends_at - _tick)


## El mejor, primero.
func _order() -> Array[ServerPlayer]:
	var order := players.duplicate()
	order.sort_custom(func(a: ServerPlayer, b: ServerPlayer) -> bool:
		var x := _worth(_seats[a.id])
		var y := _worth(_seats[b.id])
		if x != y:
			return x > y
		return cup.seed_of(a) < cup.seed_of(b) if cup else a.id > b.id)
	return order


## Un aviso rapido de una persona a los suyos.
func call_out(p: ServerPlayer, what: int) -> void:
	var s := _seats[p.id]
	if state != State.PLAYING or s.loading or _tick - s.call_at < CALL_TICKS or what < 0 or what >= _calls():
		return
	s.call = what
	s.call_at = _tick
	_assign()
	for o in _audience():
		if o.game and _seats[o.id].team == s.team:
			_net.send_call(o.id, p.id, what)


# ---------- Lo que rellena cada modo ----------

func _new_seat() -> TeamSeat: return TeamSeat.new()
func _usual_minutes() -> int: return 5
func _extra_seconds() -> int: return 60

## Cuantos avisos de equipo tiene.
func _calls() -> int: return 0

## Donde aparece cada uno de su equipo.
func _spot(_team: int, _slot_: int) -> Transform3D: return Transform3D.IDENTITY

## Todo a su sitio para una partida nueva.
func _reset() -> void: pass

## Un bot empieza, o vuelve de una caida.
func _enlist(_p: ServerPlayer) -> void: pass

## Suelta lo que lleve: se va, ha caido...
func _drop_from(_p: ServerPlayer) -> void: pass

## Que hace cada bot.
func _assign() -> void: pass

func _on_extra() -> void: pass

## 0 con empate.
func winner() -> int: return 0

## Lo que vale lo que ha hecho, para ordenarlos en el resumen.
func _worth(_s: TeamSeat) -> int: return 0

## Todo el estado, a una persona. what es un FlagField.State o su igual.
func _tell_one(_p: ServerPlayer, _what: int) -> void: pass
