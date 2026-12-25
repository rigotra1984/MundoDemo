class_name RaceBrain
extends BotBrain
## Bot que corre el circuito del valle una y otra vez (--race). Si cae al agua, sube por la rampa y sigue.
## Con --race=viajera se queda montado en la balsa y con --race=tronco se deja golpear: sirven para
## comprobar que los obstaculos se predicen sin correcciones.

## Lleva demasiado sin avanzar: pide volver al punto de control, como haria una persona.
signal lost

enum Step { WAIT_START, RUN, JUMP, RIDE, CROSS, STAY }

const PATIENCE := 8 * Protocol.TICK_RATE
const START := Vector3(-24, 2.4, 9)
const DOCK_RAMP := Vector3(18, -0.5, 14)
const DECK_RAMP := Vector3(34.5, -0.5, 15.5)

var view: RaceView
var _steps: Array = []
var _at := 0
var _dock := 0  # paso por el que seguir tras subir por la rampa del muelle
var _deck := 0  # y por la de la plataforma
var _climbing := Vector3.INF
var _crossing := false
var _resume: Array[int] = [] # por que paso seguir desde cada punto de control
var _since_step := 0
var _last_step := 0
var _detour := Vector3.INF # para no volver a la primera caja a traves de las demas
var _obstacles := {} # tipo -> Obstacle


func _init(race_view: RaceView, stay: String) -> void:
	view = race_view
	_delay = 0
	_steps = [[Step.WAIT_START, START], [Step.RUN, Vector3(-21.2, 2.3, 3)]]
	var top := 3.08
	for p: Vector2 in [Vector2(-19, 3), Vector2(-16.1, 4.43), Vector2(-13.2, 4.29), Vector2(-10.3, 2.75), Vector2(-7.4, 1.48), Vector2(-4.5, 1.87)]:
		_steps.append([Step.JUMP, Vector3(p.x, top, p.y)])
		top += 1.2
	_resume = [1, _steps.size()]
	_steps.append([Step.JUMP, Vector3(2.5, 1.03, 8.6)])
	_steps.append([Step.RUN, Vector3(3.4, 1.03, 8.5)]) # pasa entre la caja y los postes
	_dock = _steps.size()
	_steps.append([Step.RUN, Vector3(15, 1.03, 8.6)])
	_resume.append_array([_steps.size(), _steps.size()])
	_steps.append([Step.RUN, Vector3(19.4, 1.03, 8)])
	_steps.append([Step.RIDE, Vector3(29.6, 1.03, 6.2)])
	if stay == "viajera":
		_steps[-1] = [Step.STAY, Vector3.INF]
	_deck = _steps.size()
	if stay == "tronco":
		_steps.append([Step.STAY, Vector3(32.6, 1.03, 8)])
	_steps.append([Step.RUN, Vector3(29.7, 1.03, 5.2)])
	_steps.append([Step.RUN, Vector3(35.4, 1.03, 5.7)])
	_resume.append(_steps.size())
	_steps.append([Step.CROSS, Vector3(40.8, 1.03, 4.1)])
	_resume.append(_steps.size())
	_steps.append([Step.RUN, Vector3(43, 1.7, 2.6)])
	_steps.append([Step.RUN, Vector3(45.5, 1.9, 0)])


func think(m: PlayerMotor) -> PlayerInput:
	var input := PlayerInput.new()
	input.yaw = _yaw
	if _obstacles.is_empty():
		for n in view.track.get_children() if view.track else []:
			if n is Obstacle:
				_obstacles[n.type] = n
	if view.state == RaceTrack.State.FINISHED:
		_at = 0
		return input
	_since_step = _since_step + 1 if _at == _last_step else 0
	_last_step = _at
	if _since_step > PATIENCE and view.state == RaceTrack.State.RUNNING and _steps[_at][0] != Step.STAY:
		_since_step = 0
		_climbing = Vector3.INF
		_detour = Vector3.INF
		_crossing = false
		_at = _resume[view.next]
		lost.emit()
		return input
	var here := m.global_position
	if m.swimming and _climbing == Vector3.INF:
		_crossing = false
		_climbing = DOCK_RAMP if here.x < 27 else DECK_RAMP
	if _climbing != Vector3.INF:
		_climb(input, m)
		return input

	var target: Vector3 = _steps[_at][1]
	match _steps[_at][0]:
		Step.WAIT_START:
			if view.state == RaceTrack.State.RUNNING:
				_at += 1
			elif _flat(target - here).length() > 0.5:
				_go(input, here, target)
		Step.RUN:
			if _detour != Vector3.INF:
				target = _detour
				if _flat(target - here).length() < 1:
					_detour = Vector3.INF
			_go(input, here, target)
			if _bar_coming(m):
				input.buttons |= PlayerInput.JUMP
			if _detour == Vector3.INF and _flat(target - here).length() < 0.7 and m.grounded:
				_at += 1
		Step.JUMP:
			_leap(input, m, target)
			if m.grounded and _flat(target - here).length() < 0.8 and absf(here.y - target.y) < 0.4:
				_at += 1
			elif m.grounded and here.y < target.y - 1.6: # se cayo de las cajas
				_detour = Vector3(-17, 2, 0)
				_at = 1
		Step.RIDE, Step.STAY:
			_ride(input, m, target)
		Step.CROSS:
			if _flat(target - here).length() < 0.8:
				_at += 1
				_crossing = false
			elif _crossing or m.velocity.length() < 0.5 and _way_is_clear(m, target):
				_crossing = true # ya lanzado, no se para a medias
				_go(input, here, target)
	return input


func _ride(input: PlayerInput, m: PlayerMotor, target: Vector3) -> void:
	var here := m.global_position
	if target != Vector3.INF and _steps[_at][0] == Step.STAY: # en medio del tronco, sin saltar
		if _flat(target - here).length() > 0.3:
			_go(input, here, target)
		return
	var boat: Obstacle = _obstacles[Obstacle.Type.TRAVELER]
	var middle := boat.global_position
	var aboard := m.grounded and _flat(middle - here).length() < 1.6 and here.x > 20.7
	if not aboard:
		if target != Vector3.INF and here.x > 27.6: # en pleno salto hacia la plataforma
			_leap(input, m, target)
			if m.grounded:
				_at += 1
		elif not m.grounded:
			_leap(input, m, middle)
		elif middle.x < 23.4:
			_leap(input, m, middle)
	elif target != Vector3.INF and middle.x > 26:
		_leap(input, m, target)
	elif _flat(middle - here).length() > 0.35:
		_go(input, here, middle)
		input.buttons |= PlayerInput.WALK


func _climb(input: PlayerInput, m: PlayerMotor) -> void:
	var here := m.global_position
	var top := Vector3(_climbing.x, 1.03, _climbing.z - 6)
	if WaterVolume.depth_at(here) > PlayerMotor.FLOAT_DEPTH + 0.3:
		input.buttons |= PlayerInput.JUMP
	if here.y > 0.8 and m.grounded:
		_at = _dock if _climbing == DOCK_RAMP else _deck
		_climbing = Vector3.INF
	elif here.z > _climbing.z - 1 and absf(here.x - _climbing.x) < 0.8 or here.y > -1 and m.grounded:
		_go(input, here, top)
	elif here.z < _climbing.z - 1 and absf(here.x - _climbing.x) < 1.6: # al lado de la rampa: rodearla
		_go(input, here, here + Vector3(signf(here.x - _climbing.x + 0.01), 0, 0.4))
	else:
		_go(input, here, _climbing)


func _go(input: PlayerInput, here: Vector3, target: Vector3) -> void:
	var to := target - here
	_yaw = atan2(-to.x, -to.z)
	input.yaw = _yaw
	input.move_z = 1


## Salta hacia un punto y frena o acelera en el aire para caer en el.
func _leap(input: PlayerInput, m: PlayerMotor, target: Vector3) -> void:
	var to := target - m.global_position
	_go(input, m.global_position, target)
	if m.grounded:
		var ahead := _flat(to).normalized()
		if (_flat(m.velocity) - ahead * m.velocity.dot(ahead)).length() > 0.4 or m.velocity.dot(ahead) < -0.4:
			input.move_z = 0 # aun lleva el impulso del salto anterior: se frena antes de coger carrera
		elif _flat(to).length() < 2.75 or to.y < -2:
			input.buttons |= PlayerInput.JUMP
		return
	var v := m.velocity.y
	var left := (v + sqrt(maxf(0, v * v - 2 * PlayerMotor.GRAVITY * to.y))) / PlayerMotor.GRAVITY
	# Se empuja hacia donde falta, contando con lo que ya va a recorrer por inercia.
	_go(input, m.global_position, m.global_position + to - _flat(m.velocity) * left)


func _bar_coming(m: PlayerMotor) -> bool:
	if not m.grounded or not _obstacles.has(Obstacle.Type.SPINNER):
		return false
	for t in range(1, 9):
		if _obstacles[Obstacle.Type.SPINNER].push(m.global_position + m.velocity * Protocol.DT * t, m.clock + t) != Vector3.ZERO:
			return true
	return false


## Ensaya la carrera por la pasarela con la formula del mazo.
func _way_is_clear(m: PlayerMotor, target: Vector3) -> bool:
	var step := (target - m.global_position).normalized() * PlayerMotor.RUN_SPEED * Protocol.DT
	for t in 60:
		if _obstacles[Obstacle.Type.PENDULUM].push(m.global_position + step * maxi(0, t - 5), m.clock + t) != Vector3.ZERO:
			return false
	return true


static func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0, v.z)
