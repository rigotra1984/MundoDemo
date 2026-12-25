class_name RaceMode
## Las carreras contrarreloj: quien corre, por donde va y cuanto tarda. GameServer le avisa de quien entra,
## se mueve y sale. El tiempo se mide aqui, con los ticks del servidor: el cliente solo lo enseña.

const RETURN_TICKS := Protocol.TICK_RATE # volver al punto de control, como mucho una vez por segundo
const TOP := 5

class Run:
	var motor: PlayerMotor
	var character: CharacterData
	var state := RaceTrack.State.FREE
	var track: RaceTrack
	var next := 0         # posicion en track.points del siguiente punto
	var since := 0        # tick en que empezo la cuenta atras o la carrera
	var returned_at := -RETURN_TICKS
	var armed := true     # hay que salir del circulo para que vuelva a empezar sola

var _net: NetApi
var _store: CharacterStore
var _tracks: Array[RaceTrack]
var _runs: Dictionary[int, Run] = {}


func _init(net: NetApi, store: CharacterStore, world: Node) -> void:
	_net = net
	_store = store
	_tracks = RaceTrack.all_in(world)
	net.race_return_received.connect(_on_return)
	net.race_quit_received.connect(_on_quit)


func entered(peer: int, c: CharacterData, motor: PlayerMotor) -> void:
	var r := Run.new()
	r.character = c
	r.motor = motor
	_runs[peer] = r
	for t in _tracks:
		_send_board(peer, t)


func left(peer: int) -> void:
	_runs.erase(peer)


## Tras cada input simulado, no una vez por tick: quien se pone al dia de golpe no debe saltarse un punto.
func moved(peer: int, tick: int) -> void:
	var r := _runs[peer]
	var here := r.motor.global_position
	match r.state:
		RaceTrack.State.FREE, RaceTrack.State.FINISHED:
			var at: RaceTrack
			for t in _tracks:
				if t.start.contains(here):
					at = t
			if not at:
				r.armed = true
			elif r.armed:
				r.track = at
				_change(peer, r, RaceTrack.State.COUNTDOWN, tick)
		RaceTrack.State.COUNTDOWN:
			if not r.track.start.contains(here):
				_change(peer, r, RaceTrack.State.FREE, tick)
		RaceTrack.State.RUNNING:
			if r.track.points[r.next].contains(here):
				r.next += 1
				if r.next == r.track.points.size():
					_finish(peer, r, tick)
				else:
					_net.send_race_point(peer, r.next, tick - r.since)


func step(tick: int) -> void:
	for peer in _runs:
		var r := _runs[peer]
		if r.state == RaceTrack.State.COUNTDOWN and tick - r.since >= RaceTrack.COUNTDOWN_SECONDS * Protocol.TICK_RATE:
			r.next = 0
			_change(peer, r, RaceTrack.State.RUNNING, tick)


func _change(peer: int, r: Run, state: RaceTrack.State, tick: int) -> void:
	r.state = state
	r.since = tick
	_net.send_race_state(peer, r.track.id, state)


func _finish(peer: int, r: Run, tick: int) -> void:
	var ticks := tick - r.since
	var id := r.track.id
	var best: int = r.character.best_times.get(id, 0)
	_change(peer, r, RaceTrack.State.FINISHED, tick)
	r.armed = false
	_net.send_race_result(peer, id, ticks, best)
	print("[servidor] %s termina «%s» en %s." % [r.character.name, id, RaceTrack.format(ticks)])
	if best > 0 and ticks >= best:
		return
	r.character.best_times[id] = ticks
	_store.save()
	for p in _runs:
		_send_board(p, r.track)


func _send_board(peer: int, t: RaceTrack) -> void:
	_net.send_race_board(peer, t.id, _runs[peer].character.best_times.get(t.id, 0), _store.best_times(t.id, TOP))


# ---------- Lo unico que puede pedir el cliente ----------

## Corriendo, vuelve al ultimo punto sin parar el reloj. Al terminar, vuelve a la salida para repetir.
func _on_return(peer: int) -> void:
	if not _runs.has(peer):
		return
	var r := _runs[peer]
	if r.motor.clock - r.returned_at < RETURN_TICKS and r.motor.clock >= r.returned_at:
		return
	var zone: RaceZone
	if r.state == RaceTrack.State.RUNNING:
		zone = r.track.points[r.next - 1] if r.next > 0 else r.track.start
	elif r.state == RaceTrack.State.FINISHED:
		zone = r.track.start
		r.armed = true
	else:
		return
	r.returned_at = r.motor.clock
	var spot := zone.respawn()
	r.motor.restore(MotorState.at(spot.origin + Vector3.UP * 0.05, r.motor.clock))
	_net.send_turned(peer, spot.basis.get_euler().y)


func _on_quit(peer: int) -> void:
	if not _runs.has(peer) or _runs[peer].state == RaceTrack.State.FREE:
		return
	var r := _runs[peer]
	r.armed = false
	_change(peer, r, RaceTrack.State.FREE, 0)
