class_name BotBrain
## Jugador automatico (--bot): aldea, muelle, chapuzon, nado hasta la isla y vuelta.
## Sirve para ver gente en el mundo y para medir cuantos jugadores aguanta el servidor.

const ROUTE: Array[Vector2] = [Vector2(-20, 18), Vector2(-6, 13), Vector2(1.5, 8), Vector2(19, 8), Vector2(24, 6), Vector2(38, 2), Vector2(45, 1),
	Vector2(36, 20), Vector2(22, 26), Vector2(2, 27), Vector2(-8, 22), Vector2(-20, 18), Vector2(-31, 17)]

var _target := 0
var _ticks := 0
var _stuck := 0
var _pause := 0
var _yaw := -PI / 2
var _delay := randi() % 240


func think(m: PlayerMotor) -> PlayerInput:
	var input := PlayerInput.new()
	input.yaw = _yaw
	_ticks += 1
	if _ticks <= _delay:
		return input
	if _pause > 0:
		_pause -= 1
		return input

	var here := m.global_position
	var to := ROUTE[_target] - Vector2(here.x, here.z)
	if to.length() < 1.3:
		_target = (_target + 1) % ROUTE.size()
		if m.grounded and randf() < 0.4: # se para un momento y hace algun gesto
			_pause = 240 + randi() % 360
			input.emote = 1 + randi() % Emotes.ALL.size()
		return input

	_yaw = rotate_toward(_yaw, atan2(-to.x, -to.y), 4 * Protocol.DT)
	input.yaw = _yaw
	input.move_z = 1
	_stuck = _stuck + 1 if Vector2(m.velocity.x, m.velocity.z).length() < 0.8 else 0
	if not m.swimming and (_ticks % 170 < 4 or _stuck > 20 and _stuck % 30 < 4):
		input.buttons |= PlayerInput.JUMP
	if _stuck > 90:
		input.move_x = 1
		if _stuck > 150:
			_stuck = 0
	if m.swimming: # bucea un rato y vuelve a subir
		if Terrain.surface_at(here.x, here.z) < -5 and _ticks % 420 < 200:
			input.buttons |= PlayerInput.DOWN
		elif WaterVolume.depth_at(here) > PlayerMotor.FLOAT_DEPTH + 0.3:
			input.buttons |= PlayerInput.JUMP
	return input
