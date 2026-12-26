class_name DominionMode
extends TeamMatch
## Dominio: de quien es cada zona, los puntos que da y quien gana. Los equipos, las caidas y la vuelta a la base son de
## TeamMatch; la cuenta de cada zona, de ControlZone.Status. Todo se lleva en ticks: un punto son 60 ticks de una zona.

const SUDDEN_SECONDS := 120
const TELL_TICKS := 6          # como mucho, un aviso cada tantos: en una pelea se entra y se sale sin parar
const CONTESTED_TICKS := 8 * Protocol.TICK_RATE # entre un aviso de "en disputa" y el siguiente, por zona
const ORDER_TICKS := 4 * Protocol.TICK_RATE     # lo que dura, como poco, lo que se le manda a un bot
const NEAR := 11.0             # a esta distancia del centro de una zona, se cuenta con que va a ella

const N := DominionField.News

## Lo de cada jugador, ademas de lo de TeamMatch.
class Seat extends TeamMatch.TeamSeat:
	var captures := 0
	var all_three := false # su equipo ha tenido las tres zonas a la vez
	var ticks := 0     # dentro de alguna zona
	var zone := -1     # si es un bot, a cual va...
	var until := 0     # ...y hasta cuando no cambia de idea

var field: DominionField
var status: Array[ControlZone.Status] = []
var earned := [0, 0, 0] # ticks de zona de cada equipo

var _dirty := false
var _told_at := 0
var _contested := [0, 0, 0] # cuando se puede volver a avisar
var _nearly := {}
var _to_win := maxi(1, Platform.arg("puntos", str(DominionField.TO_WIN)).to_int()) # las pruebas acaban antes
# Para las pruebas.
var _changes := 0
var _falls := 0


func _on_setup() -> void:
	super()
	field = DominionField.of_map(map)
	_reset()


func make_brain() -> BotBrain:
	return DominionBrain.new()


func _new_seat() -> TeamSeat: return Seat.new()
func _usual_minutes() -> int: return DominionField.MINUTES
func _extra_seconds() -> int: return SUDDEN_SECONDS
func _calls() -> int: return DominionField.CALL_NAMES.size()
func _spot(team: int, slot: int) -> Transform3D: return field.spot(team, slot)


# ---------- Partida ----------

func _reset() -> void:
	status.clear()
	for z in field.zones:
		status.append(ControlZone.Status.new())
	earned = [0, 0, 0]
	_contested = [0, 0, 0]
	_nearly.clear()
	_changes = 0
	_falls = 0


func _enlist(p: ServerPlayer) -> void:
	(p.brain as DominionBrain).enlist(field, level, p.id, _seats[p.id].team)
	(_seats[p.id] as Seat).until = 0 # vuelve a empezar: que le digan donde hace falta


func moved(p: ServerPlayer) -> void:
	if state != State.PLAYING or not _playing(p):
		return
	_combat.add(p)
	_was_shoved(p)
	if field.has_fallen(p.motor.global_position):
		_falls += 1
		_knock_out(p)


## Si ni asi se le ha recogido (se corto a media caida), a su base.
func rescue(p: ServerPlayer) -> void:
	if field.has_fallen(p.motor.global_position) and _playing(p):
		_knock_out(p)


func _on_step() -> void:
	_fight()
	var inside: Array[Array] = [[], [], []]
	for p in players:
		if _seats[p.id].loading:
			continue
		_come_back(p)
		var silent := _is_silent(p) # no se le puede echar: no cuenta
		var zone := field.zone_at(p.motor.global_position) if _playing(p) and not silent else -1
		if zone >= 0:
			(_seats[p.id] as Seat).ticks += 1
			inside[zone].append(p)
	for i in status.size():
		_step_zone(i, inside[i])
		if state != State.PLAYING: # muerte subita: se acabo
			return
	_score()
	if state != State.PLAYING:
		return
	if _tick % THINK_TICKS == 0:
		_assign()
	_show_all()
	_watch_clock()
	if _dirty and _tick - _told_at >= TELL_TICKS and state == State.PLAYING:
		_tell()


func _step_zone(i: int, people_in: Array) -> void:
	var z := status[i]
	var now := ControlZone.NOBODY
	for p: ServerPlayer in people_in:
		now |= _seats[p.id].team
	if now != z.inside:
		z.inside = now
		_dirty = true
		if now == ControlZone.BOTH and z.owner != 0 and _tick >= _contested[i]:
			_contested[i] = _tick + CONTESTED_TICKS
			_announce(N.CONTESTED, i, z.owner, null)
	var before := z.owner
	if not z.step():
		return
	_changes += 1
	if z.owner == 0:
		_announce(N.LOST, i, before, null)
	else:
		for p: ServerPlayer in people_in: # si ha cambiado de manos, todos los de dentro son del mismo equipo
			(_seats[p.id] as Seat).captures += 1
		_announce(N.TAKEN, i, z.owner, people_in[0] if people_in.size() == 1 else null)
		if status.all(func(o: ControlZone.Status) -> bool: return o.owner == z.owner):
			for s: Seat in _seats.values():
				s.all_three = s.all_three or s.team == z.owner
		if extra:
			earned[z.owner] = (points(z.owner) + 1) * Protocol.TICK_RATE
			finish()
			return
	_assign()
	_tell()


## Un punto por segundo y zona. En la prorroga ya no: decide la proxima captura.
func _score() -> void:
	if extra:
		return
	for z in status:
		earned[z.owner] += 1 if z.owner != 0 else 0
	for team: int in [1, 2]:
		if points(team) >= _to_win - DominionField.NEARLY and not _nearly.has(team):
			_nearly[team] = true
			_announce(N.NEARLY, 0, team, null)
	if maxi(points(1), points(2)) < _to_win:
		return
	if winner() != 0:
		finish()
	else: # han llegado a la vez
		_ends_at = _tick


func points(team: int) -> int:
	return mini(earned[team] / Protocol.TICK_RATE, _to_win + (1 if extra else 0))


func winner() -> int:
	return 0 if points(1) == points(2) else 1 if points(1) > points(2) else 2


func _on_extra() -> void:
	_announce(N.SUDDEN, 0, 0, null)


func _deeds(p: ServerPlayer) -> Dictionary:
	return {tres_zonas = int(_seats[p.id].all_three)}


func _on_result() -> void:
	print("[dominio] fin: %s, %d a %d en %d s. Cambios de dueño %d, caídas %d" % ["empate" if winner() == 0 else "gana el equipo " + Arena.TEAM_NAMES[winner()],
		points(1), points(2), _played(), _changes, _falls])
	for z in status:
		z.inside = ControlZone.NOBODY
	_send_all_home()
	_tell()


# ---------- Bots ----------

## Reparte a cada equipo entre las zonas. Lo decide el equipo entero, no cada bot por su cuenta.
func _assign() -> void:
	if state != State.PLAYING:
		return
	for team: int in [1, 2]:
		_assign_team(team)


func _assign_team(team: int) -> void:
	var going := [0, 0, 0]  # los nuestros en cada zona, o de camino
	var against := [0, 0, 0]
	var free: Array[ServerPlayer] = []
	for p in players:
		var s: Seat = _seats[p.id]
		if s.loading:
			continue
		if s.team != team or not p.is_bot():
			var zone := _meant_for(p, s)
			if zone >= 0:
				(going if s.team == team else against)[zone] += 1
			continue
		if s.zone >= 0 and _tick < s.until and not (status[s.zone].owner == team and status[s.zone].inside & FlagField.rival_of(team) == 0):
			going[s.zone] += 1
		else:
			free.append(p)
	while not free.is_empty(): # cada vez, la pareja de bot y zona que mas vale
		var best := -INF
		var who: ServerPlayer
		var where := 0
		for p in free:
			for i in status.size():
				var far: float = field.route(p.motor.global_position, field.zones[i].global_position)[1]
				var worth := _value(team, i, going[i], against[i]) - far / PlayerMotor.RUN_SPEED * 0.05 + randf() * 0.08
				if worth > best:
					best = worth
					who = p
					where = i
		free.erase(who)
		going[where] += 1
		var s: Seat = _seats[who.id]
		s.zone = where
		s.until = _tick + ORDER_TICKS
		(who.brain as DominionBrain).zone = where


## A que zona va alguien, por lo que se ve o por lo que ha dicho; -1 si no se sabe.
func _meant_for(p: ServerPlayer, s: Seat) -> int:
	if s.call >= 0 and _tick - s.call_at < CALL_LASTS:
		return DominionField.seen_by(s.team, s.call)
	if not s.down:
		for i in field.zones.size():
			if p.motor.global_position.distance_to(field.zones[i].global_position) < NEAR:
				return i
	return -1


## Lo que vale mandar a uno mas a una zona, con los que ya van y los rivales que hay.
func _value(team: int, zone: int, going: int, against: int) -> float:
	if status[zone].owner == team:
		if against == 0:
			return 0.35 if going == 0 else 0.0
		return 1.1 if going <= against else 0.2
	if going == 0:
		return 1.2
	return 0.9 if going <= against else 0.4 if going == 1 else 0.1


func _show_all() -> void:
	var seen := _in_sight()
	for p in players:
		if p.is_bot():
			var brain := p.brain as DominionBrain
			var team := _seats[p.id].team
			brain.mates = seen[team]
			brain.rivals = seen[FlagField.rival_of(team)]
			brain.status = status
			brain.traps = _combat.traps_for(p, _side(p))


# ---------- Avisos ----------

## team: de quien es (o era) la zona, o a quien le falta poco. Que hay disputa solo lo oyen sus dueños.
func _announce(what: DominionField.News, zone: int, team: int, who: ServerPlayer) -> void:
	for p in _audience():
		if what != N.CONTESTED or p.game and _seats[p.id].team == team:
			_net.send_zone_news(p.id, what, zone, team, who.character.name if who else "")


func _tell() -> void:
	_dirty = false
	_told_at = _tick
	super()


func _tell_one(p: ServerPlayer, what: int) -> void:
	var rows := []
	for o in _order():
		var s: Seat = _seats[o.id]
		rows.append([o.id, o.character.name, s.team, s.captures, s.ticks / Protocol.TICK_RATE, s.knocks])
	var zones := []
	for z in status:
		zones.append([z.owner, z.tilt, z.inside])
	var score := [earned[1], earned[2]] if state != State.RESULT else [points(1) * Protocol.TICK_RATE, points(2) * Protocol.TICK_RATE]
	_net.send_zones(p.id, what, score, zones, rows, _ticks_left())


func _send_free(peer: int) -> void:
	_net.send_zones(peer, DominionField.State.FREE, [], [], [], 0)


func _worth(s: TeamSeat) -> int:
	return s.captures * 10 + s.ticks / Protocol.TICK_RATE + s.knocks * 5
