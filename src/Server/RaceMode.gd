class_name RaceMode
extends Match
## Una carrera en un circuito: por donde va cada uno, cuanto tarda y en que puesto llega. La contrarreloj es
## una carrera de uno. El tiempo se mide aqui, con los ticks del servidor: el cliente solo lo enseña.

const RETURN_TICKS := Protocol.TICK_RATE # volver al punto de control, como mucho una vez por segundo
const PLACE_TICKS := 12   # cada cuanto se repasan los puestos
const LAST_CALL := 45     # segundos para los demas desde que llega el primero

class Run:
	var slot := 0     # sitio en la parrilla
	var next := 0     # posicion en track.points del siguiente punto
	var ticks := 0    # su tiempo, o 0 si aun corre
	var place := 0    # el ultimo puesto que se le dijo
	var returned_at := -RETURN_TICKS

var track: RaceTrack

var _runs: Dictionary[int, Run] = {}
var _started := 0


func _on_setup() -> void:
	track = RaceTrack.all_in(map)[0] if map else door.track


func _on_added(p: ServerPlayer) -> void:
	var r := Run.new()
	r.slot = _runs.size()
	_runs[p.id] = r
	if p.is_bot():
		p.brain.lost.connect(rescue.bind(p))


func _on_removed(p: ServerPlayer) -> void:
	_runs.erase(p.id)
	if not p.is_bot():
		_send_free(p.id)
	if state == State.RESULT:
		_send_table()
	elif state == State.PLAYING and not _runs.is_empty() and _all_done():
		finish()


func _send_free(peer: int) -> void:
	_net.send_race_state(peer, track.id, RaceTrack.State.FREE, 0)


## Sigue desde el ultimo punto, con el mismo tiempo.
func _on_swapped(old: ServerPlayer, new: ServerPlayer) -> void:
	var r := _runs[old.id]
	_runs.erase(old.id)
	_runs[new.id] = r
	r.place = 0
	var hold := MotorState.FOREVER if state == State.WAITING else new.motor.clock + left() if state == State.COUNTDOWN else 0
	new.place(_last_spot(r), hold)
	if new.is_bot():
		new.brain.lost.connect(rescue.bind(new))
		if state != State.WAITING:
			new.brain.start(track, level as RaceBrain.Level)
			new.brain.next = r.next
		if r.ticks > 0:
			new.brain.celebrate()
	else:
		_net.send_turned(new.id, new.motor.yaw)
		_show_run(new, r)


func _last_spot(r: Run) -> Transform3D:
	return track.points[r.next - 1].respawn() if r.next > 0 else _grid(r)


func _show_run(to: ServerPlayer, r: Run) -> void:
	_net.send_race_state(to.id, track.id, _now(), players.size())
	if state == State.PLAYING and r.next < track.points.size():
		_net.send_race_point(to.id, r.next, _tick - _started)


func _now() -> RaceTrack.State:
	match state:
		State.WAITING: return RaceTrack.State.WAITING
		State.COUNTDOWN: return RaceTrack.State.COUNTDOWN
		State.PLAYING: return RaceTrack.State.RUNNING
	return RaceTrack.State.FINISHED


func ranking() -> Array[ServerPlayer]:
	return _order()


## Llegar a la meta. Se apunta al cruzarla, por si se va sin esperar a los demas.
func _completed(p: ServerPlayer) -> bool:
	return _runs[p.id].ticks > 0


func _deeds(p: ServerPlayer) -> Dictionary:
	if _runs[p.id].ticks == 0:
		return {}
	var first := not alone and players.size() > 1 and _order()[0] == p
	var hard := level == RaceBrain.LEVELS.size() - 1 and players.any(func(o: ServerPlayer) -> bool: return o.is_bot())
	return {"circuito_grande" if map else "circuito_valle": 1, "carrera_ganada": int(first), "carrera_dificil": int(first and hard)}


## Ya habia llegado: lo suyo cuenta aunque no espere a los demas.
func _on_leaving(p: ServerPlayer) -> void:
	if state == State.PLAYING and _runs.has(p.id) and _runs[p.id].ticks > 0:
		report(p)


func stand() -> Transform3D:
	return track.start.global_transform


func show_to(p: ServerPlayer) -> void:
	_net.send_race_state(p.id, track.id, _now(), players.size())


func can_follow(p: ServerPlayer) -> bool:
	return _runs[p.id].ticks == 0


func followed(p: ServerPlayer) -> void:
	var r := _runs[p.follows.id]
	if state == State.PLAYING and r.ticks == 0:
		_net.send_race_point(p.id, r.next, _tick - _started)
		_net.send_race_place(p.id, _order().find(p.follows) + 1, players.size())


func arrival(p: ServerPlayer) -> Transform3D:
	if not p.is_bot():
		_net.send_race_state(p.id, track.id, RaceTrack.State.WAITING, players.size())
		_maker.send_board(p, track.id)
	return _grid(_runs[p.id])


func _grid(r: Run) -> Transform3D:
	return track.start.global_transform if alone else track.grid(r.slot)


## Cada uno en su sitio y quieto. El bloqueo va con el reloj de cada jugador, para que su cliente lo prediga:
## se cuenta desde donde va su reloj ahora, asi todos salen en el mismo tick del servidor.
func _on_countdown() -> void:
	var slot := 0
	for p in players:
		var r := _runs[p.id]
		r.slot = slot
		r.next = 0
		r.ticks = 0
		r.place = 0
		slot += 1
		p.place(_grid(r), p.motor.clock + COUNTDOWN_SECONDS * Protocol.TICK_RATE)
		if p.is_bot():
			p.brain.start(track, level as RaceBrain.Level)
		else:
			_net.send_turned(p.id, p.motor.yaw)
	_tell_state(RaceTrack.State.COUNTDOWN)


func _on_play() -> void:
	_started = _tick
	_tell_state(RaceTrack.State.RUNNING)


func _tell_state(s: RaceTrack.State) -> void:
	for p in audience():
		_net.send_race_state(p.id, track.id, s, players.size())


func moved(p: ServerPlayer) -> void:
	var r := _runs[p.id]
	if state != State.PLAYING or r.ticks > 0 or not track.points[r.next].contains(p.motor.global_position):
		return
	r.next += 1
	if r.next == track.points.size():
		_arrive(p, r)
		return
	if p.is_bot():
		p.brain.next = r.next
	for v in viewers(p):
		_net.send_race_point(v.id, r.next, _tick - _started)


func _arrive(p: ServerPlayer, r: Run) -> void:
	r.ticks = maxi(1, _tick - _started)
	p.soft_until = MotorState.FOREVER # celebra encima de la meta: que no la tape
	if p.is_bot():
		p.brain.celebrate()
	else:
		var best: int = p.character.best_times.get(track.id, 0)
		_net.send_race_state(p.id, track.id, RaceTrack.State.FINISHED, players.size())
		_net.send_race_result(p.id, track.id, r.ticks, best)
		print("[servidor] %s termina «%s» en %s." % [p.character.name, track.id, RaceTrack.format(r.ticks)])
		if best == 0 or r.ticks < best:
			p.character.best_times[track.id] = r.ticks
			_maker.record_changed(track.id)
		_maker.completed(p, door.id)
	if _all_done():
		finish()
		return
	hurry(LAST_CALL)
	_send_table()


## Nadie mas puede llegar. Los bots no hacen esperar a las personas mas de lo normal, pero tambien cuentan.
func _all_done() -> bool:
	return _runs.values().all(func(r: Run) -> bool: return r.ticks > 0)


func _on_step() -> void:
	if alone or _tick % PLACE_TICKS != 0:
		return
	var order := _order()
	for i in order.size():
		var r := _runs[order[i].id]
		if r.ticks == 0 and r.place != i + 1:
			r.place = i + 1
			for v in viewers(order[i]):
				_net.send_race_place(v.id, i + 1, order.size())


## De primero a ultimo: quien ha llegado, por tiempo; el resto, por puntos y por lo que le falta al siguiente.
func _order() -> Array[ServerPlayer]:
	var order := players.duplicate()
	var far := {}
	for p in order:
		var r := _runs[p.id]
		far[p.id] = p.motor.global_position.distance_to(track.points[r.next].global_position) if r.ticks == 0 else 0.0
	order.sort_custom(func(a: ServerPlayer, b: ServerPlayer) -> bool:
		var x := _runs[a.id]
		var y := _runs[b.id]
		if x.ticks > 0 and y.ticks > 0:
			return x.ticks < y.ticks if x.ticks != y.ticks else x.slot < y.slot
		if x.next != y.next:
			return x.next > y.next
		return far[a.id] < far[b.id] if far[a.id] != far[b.id] else x.slot < y.slot)
	return order


func _on_result() -> void:
	for p in audience():
		if p.watched or _runs[p.id].ticks == 0:
			_net.send_race_state(p.id, track.id, RaceTrack.State.FINISHED, players.size())
	_send_table()


## La clasificacion. Mientras quede gente corriendo solo la ve quien ya ha llegado.
func _send_table() -> void:
	if alone:
		return
	var rows := []
	for p in _order():
		rows.append([p.id, p.character.name, _runs[p.id].ticks])
	var final := state == State.RESULT
	for p in audience():
		if final or p.game and _runs[p.id].ticks > 0:
			_net.send_race_table(p.id, rows, left(), final)


## Vuelve al ultimo punto sin parar el reloj.
func rescue(p: ServerPlayer) -> void:
	var r := _runs[p.id]
	if state != State.PLAYING or r.ticks > 0 or _tick - r.returned_at < RETURN_TICKS:
		return
	r.returned_at = _tick
	p.place(_last_spot(r))
	if not p.is_bot():
		_net.send_turned(p.id, p.motor.yaw)


func make_brain() -> BotBrain:
	return RaceBrain.new()
