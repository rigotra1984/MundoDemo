class_name LocalPlayer
extends Node3D
## Tu personaje. Predice el movimiento al instante y, cuando llega la respuesta del servidor,
## comprueba si acerto. Si no, vuelve al estado del servidor y repite los inputs pendientes.

## Un tick mas simulado.
signal stepped
## Te han empujado.
signal shoved

const ERROR_TOLERANCE := 0.02 # metros
const TURN_SPEED := 3.1
const PAD_TURN_SPEED := 14.0  # con el mando el personaje se gira hacia donde apunta el stick
const INPUTS_PER_PACKET := 4

var motor := PlayerMotor.new()
var visual := CharacterVisual.new()
var corrections := 0
var shoves := 0 # veces que otro te ha hecho algo: tampoco se pueden predecir, y no son fallos
## Tick del servidor en el que se esta viendo a los demas. Lo pone GameClient.
var seen := 0
## Si se asigna, la camara sigue a este en vez de a ti.
var watching: Node3D
## La camara no se mueve: el servidor ya te ha llevado a otro sitio, pero la pantalla de carga aun no lo tapa.
var still_camera := false
## Si se asigna (modo --bot), decide los inputs en lugar del teclado o el mando.
var brain: BotBrain

var _net: NetApi
var _others := Crowd.new() # donde se ha visto a los demas: se choca con ellos
var _camera: FollowCamera
var _pending: Array[PlayerInput] = []
var _predicted: Array[MotorState] = [] # estado tras cada input pendiente
var _snapshot: Snapshot
var _seq := 0
var _emote := 0            # gesto pedido que aun no ha salido en un input
var _celebrating := false
var abilities := 0         # las que has usado, para las pruebas
var _push_held := false
var _push_is_ability := false # Cuadrado se pulso con R1: es la habilidad hasta que lo sueltes
var _yaw := 0.0
var _pad_walk := false     # stick a medio recorrido: caminar despacio
var _wait_release := false # el boton que cerro un menu o la rueda no debe hacer saltar ni bucear
var _previous: Vector3
var _smooth_error: Vector3


func _init(net: NetApi, camera: FollowCamera) -> void:
	_net = net
	_camera = camera
	motor.top_level = true


func spawn(c: CharacterData, at: Vector3, yaw: float, tick: int) -> void:
	add_child(motor)
	add_child(visual)
	visual.apply(c, true)
	motor.restore(MotorState.at(at + Vector3.UP * 0.05, tick))
	_seq = tick
	motor.yaw = yaw
	motor.kind = c.kind
	_yaw = yaw
	_camera.yaw = yaw
	_previous = motor.global_position


## Pide un gesto: posicion en Emotes.ALL.
func emote(index: int) -> void:
	_emote = index + 1


## El personaje celebra en cuanto pise el suelo: en el aire, el gesto se cortaria.
func celebrate() -> void:
	_celebrating = true


## El servidor te ha recolocado y dice hacia donde mirar.
func face(yaw: float) -> void:
	_yaw = yaw
	_camera.yaw = yaw


## Reloj de lo que se esta dibujando, entre dos ticks: sirve para poner los obstaculos donde los pisas.
func drawn_clock() -> float:
	return motor.clock - 1 + Engine.get_physics_interpolation_fraction()


## Lo que este pulsado ahora no cuenta hasta soltarlo.
func ignore_held_buttons() -> void:
	_wait_release = true


func receive(s: Snapshot) -> void:
	_snapshot = s
	_others.record(s.tick, s.others)


func _physics_process(_delta: float) -> void:
	_reconcile()

	var sight := _others.pick(seen)
	var input: PlayerInput
	if brain:
		brain.crowd = _others.around(sight, motor.global_position)
		input = brain.think(motor)
		brain.steer_clear(input, motor)
	else:
		input = _read_controls()
	input.sight = sight
	_seq += 1
	input.seq = _seq
	input.round_as_sent()
	if _celebrating and motor.grounded and motor.velocity.length() < 0.5:
		_celebrating = false
		_emote = 1 + Emotes.index_of(PlayerMotor.Anim.CHEER)
	if _emote > 0:
		input.emote = _emote
		_emote = 0
	_yaw = input.yaw

	_previous = motor.global_position
	_simulate(input)
	if motor.used:
		abilities += 1
	if motor.cast == Abilities.Type.BLINK:
		_previous = motor.global_position # aparece alli: no se ve el camino
	_pending.append(input)
	_predicted.append(motor.capture())
	if _pending.size() > 240:
		_pending.pop_front()
		_predicted.pop_front()

	_net.send_input(PlayerInput.pack(_pending, INPUTS_PER_PACKET, seen))
	stepped.emit()


## Tambien al repetir: segun donde este el, los que tiene cerca son otros.
func _simulate(input: PlayerInput) -> void:
	if input.sight > 0:
		input.crowd = _others.around(input.sight, motor.global_position)
	motor.simulate(input)


func _reconcile() -> void:
	if not _snapshot:
		return
	var s := _snapshot
	_snapshot = null

	var mine: MotorState
	while not _pending.is_empty() and _pending[0].seq <= s.ack_seq:
		_pending.pop_front()
		mine = _predicted.pop_front()
	if not mine:
		return # nada nuevo confirmado
	var hit := mine.position.distance_to(s.me.position) < ERROR_TOLERANCE and mine.swimming == s.me.swimming \
			and mine.velocity.distance_to(s.me.velocity) < 0.2
	var moved := mine.trips != s.me.trips # el servidor lo ha llevado a otro sitio: la prediccion no habia fallado
	var pushed := mine.pushes != s.me.pushes and not moved
	var loaded := mine.loads != s.me.loads # le han dado o quitado la bandera, y con ella cambia su velocidad
	if hit and not moved and not pushed and not loaded and mine.bout == s.me.bout and mine.clock == s.me.clock and mine.hold == s.me.hold:
		return

	# El servidor manda: volver a su estado y rehacer lo que aun no ha visto.
	# Que cambie solo el reloj o la espera de la salida tampoco es un fallo.
	if pushed:
		shoves += 1
		shoved.emit()
	elif not hit and not moved and not loaded:
		corrections += 1
		if brain: # en las pruebas, para saber donde
			print("[correccion] en %.2v, segun el servidor %.2v, velocidad %.2v y %.2v, reloj %d" % [mine.position, s.me.position, mine.velocity, s.me.velocity, s.me.clock])
	var before := motor.global_position
	motor.restore(s.me)
	for i in _pending.size():
		_simulate(_pending[i])
		_predicted[i] = motor.capture()
	# El salto se reparte en unas decimas de segundo para que no se note.
	_smooth_error += before - motor.global_position
	if moved or _smooth_error.length() > 4:
		_smooth_error = Vector3.ZERO
		_previous = motor.global_position


func _read_controls() -> PlayerInput:
	var input := PlayerInput.new()
	input.yaw = _yaw
	if not _camera.enabled:
		_wait_release = true
		return input

	var jump := Input.is_action_pressed("jump")
	var dive := Input.is_action_pressed("dive")
	var push := Input.is_action_pressed("push")
	var dodge := Input.is_action_pressed("dodge")
	if push and not _push_held:
		_push_is_ability = Input.is_action_pressed("pad_more_emotes")
	_push_held = push
	var ability := Input.is_action_pressed("ability") or push and _push_is_ability
	push = push and not _push_is_ability
	if not jump and not dive and not push and not dodge and not ability:
		_wait_release = false
	if jump and not _wait_release:
		input.buttons |= PlayerInput.JUMP
	if dive and not _wait_release:
		input.buttons |= PlayerInput.DOWN
	if push and not _wait_release:
		input.buttons |= PlayerInput.PUSH
	if dodge and not _wait_release:
		input.buttons |= PlayerInput.DODGE
	if ability and not _wait_release:
		input.buttons |= PlayerInput.ABILITY
	if Input.is_action_pressed("walk"):
		input.buttons |= PlayerInput.WALK

	var stick := Controls.move_stick()
	if stick != Vector2.ZERO:
		_read_stick(input, stick)
	else:
		_read_keys(input)
	return input


## Mando: el personaje mira hacia donde apunta el stick, visto desde la camara, y avanza.
## El servidor recibe lo mismo que con teclado: un rumbo y "adelante".
func _read_stick(input: PlayerInput, stick: Vector2) -> void:
	var angle := atan2(-stick.x, stick.y) # 0 = adelante, positivo = izquierda
	input.yaw = wrapf(rotate_toward(_yaw, _camera.yaw + angle, PAD_TURN_SPEED * Protocol.DT), -PI, PI)
	input.pitch = _camera.pitch * cos(angle) # al nadar, adelante es hacia donde mira la camara
	input.move_z = 1
	# Dos umbrales, para que no alterne entre andar y correr con el stick justo en medio.
	_pad_walk = stick.length() < (0.65 if _pad_walk else 0.5)
	if _pad_walk:
		input.buttons |= PlayerInput.WALK


func _read_keys(input: PlayerInput) -> void:
	var turn := int(Input.is_action_pressed("turn_right")) - int(Input.is_action_pressed("turn_left"))
	var side := int(Input.is_action_pressed("strafe_right")) - int(Input.is_action_pressed("strafe_left"))
	var ahead := int(Input.is_action_pressed("forward")) - int(Input.is_action_pressed("back"))
	if _camera.steering and _camera.orbiting:
		ahead = 1 # los dos botones del raton: avanzar

	if _camera.steering:
		side = clampi(side + turn, -1, 1) # con el raton girando, A y D pasan a ser paso lateral
		input.yaw = _camera.yaw
		input.pitch = _camera.pitch
	else:
		var step := -turn * TURN_SPEED * Protocol.DT
		input.yaw = wrapf(_yaw + step, -PI, PI)
		if not _camera.orbiting:
			_camera.yaw = wrapf(_camera.yaw + step, -PI, PI)
			if ahead != 0 or side != 0:
				_camera.yaw = lerp_angle(_camera.yaw, input.yaw, 0.05) # la camara vuelve a tu espalda
	input.move_x = side
	input.move_z = ahead


func _process(delta: float) -> void:
	_smooth_error *= exp(-12 * delta)
	# La fisica va a 60 por segundo; el dibujo, a lo que de tu monitor. Se interpola entre ambos.
	global_position = _previous.lerp(motor.global_position, Engine.get_physics_interpolation_fraction()) + _smooth_error
	visual.rotation = Vector3(0, lerp_angle(visual.rotation.y, motor.yaw, 1 - exp(-25 * delta)), 0)
	visual.arm(motor.can_fight())
	visual.play(motor.anim)
	visual.animate(delta)
	visual.update_tilt(motor.velocity.y, delta)
	if brain and not watching:
		_camera.yaw = lerp_angle(_camera.yaw, motor.yaw, 1 - exp(-3 * delta))
	if not still_camera:
		_camera.follow(watching.global_position if watching else global_position, delta)
