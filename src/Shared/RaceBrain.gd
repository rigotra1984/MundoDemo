class_name RaceBrain
extends BotBrain
## Corre cualquier circuito siguiendo los pasos de su nodo Ruta. Lo usan los bots del servidor y, en las pruebas,
## el cliente automatico (--race). Decide teclas, como una persona: nunca corre mas ni salta mas que nadie.

## Se ha caido o lleva demasiado sin avanzar: pide volver al punto de control, como haria una persona.
signal lost

enum Level { EASY, MEDIUM, HARD, PERFECT }

const Move := RouteStep.Move

## Lo que cambia con el nivel. react: ticks que tarda en salir; slip: probabilidad de calcular mal un salto;
## doubt: de pararse a pensar antes de saltar; think: ticks que tarda en ver cada hueco;
## nerve: los que duda como mucho ante un mazo; dawdle: ticks que tarda en volver tras caerse; shortcut: de tomar
## cada atajo. PERFECT es para las pruebas y no se ofrece a nadie.
const LEVELS := [
	{name = "fácil", react = Vector2i(25, 80), slip = 0.07, doubt = 0.45, think = Vector2i(4, 24), nerve = 45, dawdle = 150, shortcut = 0.0},
	{name = "medio", react = Vector2i(10, 35), slip = 0.03, doubt = 0.15, think = Vector2i(0, 14), nerve = 30, dawdle = 80, shortcut = 0.35},
	{name = "difícil", react = Vector2i(2, 12), slip = 0.008, doubt = 0.02, think = Vector2i(0, 6), nerve = 18, dawdle = 35, shortcut = 0.8},
]
const PERFECT := {name = "", react = Vector2i(0, 0), slip = 0.0, doubt = 0.0, think = Vector2i(0, 0), nerve = 0, dawdle = 40, shortcut = 0.0}

const PATIENCE := 5 * Protocol.TICK_RATE       # sin acercarse al siguiente paso
const WAIT_PATIENCE := 14 * Protocol.TICK_RATE # esperando una balsa o un mazo

class Step:
	var move := Move.RUN
	var at: Vector3

## Punto de control que toca, segun el servidor.
var next := 0
## Para las pruebas: tipo de Obstacle en el que quedarse, o -1. Comprueba que se predice sin correcciones.
var stay := -1

## Nadie lo va a llevar al punto de control: si se pierde, sigue el mismo desde donde este.
var on_its_own := false

var _track: RaceTrack
var _skill: Dictionary = PERFECT
var _steps: Array[Step] = []
var _resume: Array[int] = [] # por que paso seguir desde cada punto de control
var _at := 0
var _was := -1     # paso del tick anterior, para saber si es nuevo
var _wait := 0     # ticks que se queda quieto
var _best := INF   # lo mas cerca que ha estado del paso actual
var _since := 0    # ticks sin mejorarlo
var _down := 0     # ticks caido
var _trips := -1   # mientras no cambie, espera a que lo lleven al punto de control
var _aim := Vector3.ZERO # lo que falla al apuntar este salto
var _leaving := false    # salta de la viajera a tierra, no al reves
var _crossing := false
var _clear := 0          # ticks que lleva viendo el paso libre
var _nerve := 0          # los que necesita para lanzarse
var _party := false
var _lane := Vector3.ZERO # no todos pisan la misma tabla
var _haste := 0.8        # a cuantos metros de la orilla salta de una balsa


## Prepara una carrera nueva. Llamar con el bot ya en la parrilla.
func start(track: RaceTrack, level: Level) -> void:
	_track = track
	_skill = PERFECT if level == Level.PERFECT else LEVELS[level]
	next = 0
	_party = false
	_trips = -1
	if level != Level.PERFECT:
		_lane = Vector3(randf_range(-0.35, 0.35), 0, randf_range(-0.35, 0.35))
		_haste = randf_range(0.3, 1.1)
	_plan()
	_go_to_step(0)
	_wait = randi_range(_skill.react.x, _skill.react.y)


func celebrate() -> void:
	_party = true
	_wait = 40
	_steps.clear()


## Junta la ruta con los atajos que toque hoy y apunta por donde seguir desde cada punto.
func _plan() -> void:
	_steps.clear()
	var skip_to := ""
	for n: RouteStep in _track.get_node("Ruta").get_children():
		if skip_to != "" and n.name != skip_to:
			continue
		skip_to = ""
		_add_step(n)
		for s in _track.get_children():
			if s is RouteShortcut and s.leaves == n.name and randf() < _skill.shortcut:
				skip_to = s.joins
				for extra: RouteStep in s.get_children():
					_add_step(extra)
	_resume = [0]
	for i in _steps.size():
		# Un punto por el que no pasa ningun paso (el de la balsa) se sigue desde el mismo sitio que el anterior.
		for z in range(_resume.size() - 1, _track.points.size()):
			if _track.points[z].contains(_steps[i].at):
				while _resume.size() <= z:
					_resume.append(_resume[-1])
				_resume.append(i + 1)
				break


func _add_step(n: RouteStep) -> void:
	var s := Step.new()
	s.move = n.move
	s.at = n.global_position
	_steps.append(s)


func _go_to_step(i: int) -> void:
	_at = i
	_was = -1
	_leaving = false
	_crossing = false
	_down = 0


## Sigue por el paso mas cercano de los que quedan por delante. Solo vale en circuitos que avanzan hacia -Z.
func pick_up(here: Vector3) -> void:
	var i := 0
	while i < _steps.size() and _steps[i].at.z > here.z - 0.5:
		i += 1
	_go_to_step(i)


func think(m: PlayerMotor) -> PlayerInput:
	var input := PlayerInput.new()
	if m.held():
		_yaw = m.yaw
	input.yaw = _yaw
	if m.held():
		return input
	if _wait > 0:
		_wait -= 1
		if _party and _wait == 0:
			input.emote = 1 + randi() % Emotes.FREE
		return input
	if _trips >= 0: # ha pedido volver: quieto hasta que lo muevan
		if m.trips == _trips and _since < Protocol.TICK_RATE * 2:
			_since += 1
			return input
		_trips = -1
		_go_to_step(_resume[mini(next, _resume.size() - 1)])
	if _at >= _steps.size():
		return input

	var step := _steps[_at]
	var here := m.global_position
	if _at != _was:
		_was = _at
		_best = INF
		_since = 0
		_leaving = false
		_crossing = false
		_aim = Vector3.ZERO
		_clear = 0
		_nerve = randi_range(0, _skill.nerve)
		if step.move != Move.RUN and m.grounded: # cada uno a su ritmo: si no, llegarian todos a la vez
			_wait = randi_range(_skill.think.x, _skill.think.y)
		if step.move == Move.JUMP and m.grounded:
			if randf() < _skill.slip:
				_aim = Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)).normalized() * 2.2
			if randf() < _skill.doubt:
				_wait += randi_range(15, 45)
		if _wait > 0:
			return input
	if (step.move == Move.JUMP or step.move == Move.RIDE and _leaving) and _landed(m, step.at):
		_at += 1 # antes de decidir nada: si no, al tocar el suelo saltaria otra vez
		return think(m)
	if stay >= 0 and _keep_on(input, m):
		return input
	if _is_lost(m, step):
		if on_its_own:
			pick_up(m.global_position)
			return input
		_trips = m.trips
		_since = 0
		lost.emit()
		return input

	if _since > Protocol.TICK_RATE / 2:
		_lane = Vector3.ZERO # su lado del camino da contra algo: por el medio, que es lo que esta probado
	match step.move:
		Move.RUN:
			if m.grounded:
				_go(input, here, step.at + _lane)
			else:
				_leap(input, m, step.at + _lane) # salto un tronco: que no se pase de largo
			if m.grounded and _bar_coming(m):
				input.buttons |= PlayerInput.JUMP
			if m.grounded and _flat(step.at + _lane - here).length() < _reach(step.at + _lane):
				_at += 1
		Move.JUMP:
			_leap(input, m, step.at + _aim)
		Move.RIDE:
			_ride(input, m, step.at)
		Move.CROSS:
			if _flat(step.at - here).length() < _reach(step.at):
				_at += 1
			elif _crossing or _since > WAIT_PATIENCE / 2 or _dares(m, step.at):
				_crossing = true # ya lanzado, no se para a medias
				_go(input, here, step.at)
	return input


## A que distancia vale haber llegado: si otro ocupa el sitio, a su lado.
func _reach(spot: Vector3) -> float:
	return 1.5 if crowd.any(func(b: Crowd.Body) -> bool: return b.position.distance_to(spot) < 1.0) else 0.6


static func _landed(m: PlayerMotor, target: Vector3) -> bool:
	return m.grounded and _flat(target - m.global_position).length() < 1.2 and absf(m.global_position.y - target.y) < 0.4


func _is_lost(m: PlayerMotor, step: Step) -> bool:
	var here := m.global_position
	var before := _steps[_at - 1].at if _at > 0 else _track.start.global_position
	var fallen := m.swimming or m.grounded and here.y < minf(before.y, step.at.y) - 1
	_down = _down + 1 if fallen else 0
	var d := here.distance_to(step.at)
	if d < _best - 0.3:
		_best = d
		_since = 0
	else:
		_since += 1
	return _down > _skill.dawdle or _since > (WAIT_PATIENCE if step.move == Move.RIDE or step.move == Move.CROSS else PATIENCE)


# ---------- Obstaculos ----------

func _near_path(type: Obstacle.Type, from: Vector3, to: Vector3, reach: float) -> Array[Obstacle]:
	return _track.obstacles(type).filter(func(o: Obstacle) -> bool:
		var middle := o.home() + (o.travel / 2 if type == Obstacle.Type.TRAVELER else Vector3.ZERO)
		return Geometry3D.get_closest_point_to_segment(middle, from, to).distance_to(middle) < reach)


## Espera a la viajera en su orilla, se sube, va al medio y salta a la otra.
func _ride(input: PlayerInput, m: PlayerMotor, target: Vector3) -> void:
	var here := m.global_position
	var boats := _near_path(Obstacle.Type.TRAVELER, _steps[_at - 1].at, target, 4)
	if boats.is_empty():
		_leap(input, m, target)
		return
	var boat := boats[0]
	var middle := boat.spot(m.clock)
	var aboard := m.grounded and absf(here.y - middle.y) < 0.15 and _flat(middle - here).length() < boat.size.length() / 2
	if _leaving and not aboard:
		_leap(input, m, target)
	elif not aboard:
		var near_shore := middle.distance_to(boat.nearest_end(_steps[_at - 1].at)) < 0.9
		if not m.grounded or near_shore:
			_leap(input, m, middle)
	elif middle.distance_to(boat.nearest_end(target)) < _haste:
		_leaving = true
		_leap(input, m, target)
	else:
		_leaving = false
		_step_to(input, here, middle)


## Las pruebas de quedarse montado o dejarse golpear. Falso mientras no haya llegado al obstaculo.
func _keep_on(input: PlayerInput, m: PlayerMotor) -> bool:
	var o := _track.obstacles(stay as Obstacle.Type)[0]
	var middle := o.spot(m.clock)
	var here := m.global_position
	if m.swimming or _flat(middle - here).length() > (1.6 if stay == Obstacle.Type.TRAVELER else 3.7) or absf(here.y - middle.y) > 2:
		return false
	if m.grounded:
		_step_to(input, here, middle)
	return true


func _step_to(input: PlayerInput, here: Vector3, target: Vector3) -> void:
	if _flat(target - here).length() > 0.35:
		_go(input, here, target)
		input.buttons |= PlayerInput.WALK


func _bar_coming(m: PlayerMotor) -> bool:
	for bar in _near_path(Obstacle.Type.SPINNER, m.global_position, m.global_position, 6):
		for t in range(1, 9):
			if bar.push(m.global_position + m.velocity * Protocol.DT * t, m.clock + t) != Vector3.ZERO:
				return true
	return false


## El hueco se abre para todos a la vez: cada uno tarda lo suyo en fiarse, o cruzarian en fila y empatados.
func _dares(m: PlayerMotor, target: Vector3) -> bool:
	if _flat(m.velocity).length() >= 0.5:
		return false
	if not _way_is_clear(m, target):
		if _clear > 0:
			_nerve /= 2 # se le ha cerrado mientras dudaba: a la proxima, mas decidido
		_clear = 0
		return false
	_clear += 1
	return _clear > _nerve


## Ensaya la carrera hasta el siguiente paso con la formula de los mazos.
func _way_is_clear(m: PlayerMotor, target: Vector3) -> bool:
	var to := target - m.global_position
	var step := to.normalized() * PlayerMotor.RUN_SPEED * Protocol.DT
	var hammers := _near_path(Obstacle.Type.PENDULUM, m.global_position, target, 3)
	hammers.append_array(_near_path(Obstacle.Type.HAZARD, m.global_position, target, 3))
	for t in int(to.length() / step.length()) + 8:
		for late: int in [0, 3, 6]: # con margen: no arranca a tope desde el primer tick
			for h in hammers:
				if h.push(m.global_position + step * maxi(0, t - late), m.clock + t) != Vector3.ZERO:
					return false
	return true


# ---------- Moverse ----------

func _go(input: PlayerInput, here: Vector3, target: Vector3) -> void:
	var to := target - here
	_yaw = atan2(-to.x, -to.z)
	input.yaw = _yaw
	input.move_z = 1


## Coge carrera, salta en cuanto llega y frena o acelera en el aire para caer en el sitio.
func _leap(input: PlayerInput, m: PlayerMotor, target: Vector3) -> void:
	const AIR_ACCEL := 9.0 # como en PlayerMotor._ground_step
	var to := target - m.global_position
	_go(input, m.global_position, target)
	var v := PlayerMotor.JUMP_SPEED if m.grounded else m.velocity.y
	var left := (v + sqrt(maxf(0, v * v - 2 * PlayerMotor.GRAVITY * to.y))) / PlayerMotor.GRAVITY
	if not m.grounded:
		# Se empuja hacia donde falta, contando con lo que ya va a recorrer por inercia.
		_go(input, m.global_position, m.global_position + to - _flat(m.velocity) * left)
		return
	var ahead := _flat(to).normalized()
	var speed := m.velocity.dot(ahead)
	if (_flat(m.velocity) - ahead * speed).length() > 0.4 or speed < -0.4:
		input.move_z = 0 # aun lleva el impulso del salto anterior: se frena antes de coger carrera
		return
	var speeding := minf(left, (PlayerMotor.RUN_SPEED - speed) / AIR_ACCEL)
	var reach := speed * left + AIR_ACCEL * speeding * (left - speeding / 2)
	if reach * 0.96 > _flat(to).length():
		input.buttons |= PlayerInput.JUMP


static func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0, v.z)
