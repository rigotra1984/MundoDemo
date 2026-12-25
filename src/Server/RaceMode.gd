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
		_net.send_race_state(p.id, track.id, RaceTrack.State.FREE, 0)
	if state == State.RESULT:
		_send_table()
	elif state == State.PLAYING and not _runs.is_empty() and _all_done():
		finish()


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
	for p in people():
		_net.send_race_state(p.id, track.id, s, players.size())


func moved(p: ServerPlayer) -> void:
	var r := _runs[p.id]
	if state != State.PLAYING or r.ticks > 0 or not track.points[r.next].contains(p.motor.global_position):
		return
	r.next += 1
	if r.next == track.points.size():
		_arrive(p, r)
	elif p.is_bot():
		p.brain.next = r.next
	else:
		_net.send_race_point(p.id, r.next, _tick - _started)


func _arrive(p: ServerPlayer, r: Run) -> void:
	r.ticks = maxi(1, _tick - _started)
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
		if not order[i].is_bot() and r.ticks == 0 and r.place != i + 1:
			r.place = i + 1
			_net.send_race_place(order[i].id, i + 1, order.size())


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
	for p in people():
		if _runs[p.id].ticks == 0:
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
	for p in people():
		if final or _runs[p.id].ticks > 0:
			_net.send_race_table(p.id, rows, left(), final)


## Vuelve al ultimo punto sin parar el reloj.
func rescue(p: ServerPlayer) -> void:
	var r := _runs[p.id]
	if state != State.PLAYING or r.ticks > 0 or _tick - r.returned_at < RETURN_TICKS:
		return
	r.returned_at = _tick
	p.place(track.points[r.next - 1].respawn() if r.next > 0 else _grid(r))
	if not p.is_bot():
		_net.send_turned(p.id, p.motor.yaw)


func make_brain() -> RaceBrain:
	return RaceBrain.new()
