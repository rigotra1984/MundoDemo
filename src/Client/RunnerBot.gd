class_name RunnerBot
extends BotBrain
## El cliente automatico de las pruebas (--race): camina hasta una puerta, GameClient se apunta por el, y corre.
## Es un cliente de verdad: todo lo que hace pasa por los mismos mensajes que los de una persona.

## Del pueblo a cada puerta. El ultimo tramo cruza el portal.
const WAYS := {
	"valle": [Vector2(-24, 9)],
	"circuito": [Vector2(-33, 8), Vector2(-37, -8), Vector2(-31, -27), Vector2(-22.5, -45), Vector2(-21, -53), Vector2(-21, -57.5)],
}

var runner := RaceBrain.new()
var door := "valle"
var kind := NetApi.Join.SOLO
var trips := false

var _view: RaceView
var _was := RaceTrack.State.FREE
var _leg := 0
var _still := 0
var _away := 0


## mode es lo que va tras --race=: nada (contrarreloj), viajera, tronco, bots, gente, grande, grande-gente o
## viajes (entra y sale del mapa aparte sin parar).
func _init(view: RaceView, mode: String) -> void:
	_view = view
	trips = mode == "viajes"
	if trips:
		door = "circuito"
	if mode.begins_with("grande"):
		door = "circuito"
		kind = NetApi.Join.BOTS
	if mode.ends_with("gente"):
		kind = NetApi.Join.SEEK
	match mode:
		"bots": kind = NetApi.Join.BOTS
		"viajera": runner.stay = Obstacle.Type.TRAVELER
		"tronco": runner.stay = Obstacle.Type.SPINNER


func think(m: PlayerMotor) -> PlayerInput:
	var state := _view.state
	if state == RaceTrack.State.COUNTDOWN and _was != state:
		runner.start(_view.track, RaceBrain.Level.PERFECT)
	_was = state
	if state == RaceTrack.State.COUNTDOWN or state == RaceTrack.State.RUNNING:
		runner.next = _view.next
		return runner.think(m)
	var input := PlayerInput.new()
	input.yaw = _yaw
	var here := m.global_position
	if trips and _leg >= WAYS[door].size() and here.distance_to(Vector3(-21, 14, -54.3)) < 0.8: # recien devuelto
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
	if _still > 15 and _still % 30 < 4:
		input.buttons |= PlayerInput.JUMP
	return input


## La puerta se ha abierto: no hay que seguir andando.
func stop_here() -> void:
	_leg = WAYS[door].size()
