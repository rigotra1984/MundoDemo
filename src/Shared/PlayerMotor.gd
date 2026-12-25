class_name PlayerMotor
extends CharacterBody3D
## La fisica del personaje: caminar, saltar y nadar. Es EL MISMO codigo en cliente y servidor.
## El servidor lo ejecuta para decidir la verdad; el cliente, para predecirla sin esperar.
## Regla de oro: simulate() solo puede depender del estado, del input y del mapa.

enum Anim { IDLE, WALK, RUN, BACK, STRAFE_LEFT, STRAFE_RIGHT, AIR, SWIM_IDLE, SWIM,
	WAVE, DANCE, SCRATCH, CHEER, SIT, STRETCH, BOW, CLAP }

# --- Numeros para ajustar la sensacion del juego ---
const RUN_SPEED := 7.0
const WALK_SPEED := 2.6
const BACK_SPEED := 4.2
const SWIM_SPEED := 4.8
const SWIM_BACK_SPEED := 2.6
const JUMP_SPEED := 8.4
const SURFACE_JUMP_SPEED := 7.0
const GRAVITY := 22.0
const MAX_FALL := 40.0

# Profundidad medida desde los pies hasta la superficie del agua.
const FLOAT_DEPTH := 1.2       # donde flotas
const SWIM_ENTER_DEPTH := 1.25 # empiezas a nadar
const SWIM_EXIT_DEPTH := 1.05  # vuelves a hacer pie

const BODY_HEIGHT := 1.75
const BODY_RADIUS := 0.38

var yaw := 0.0
var pitch := 0.0
var grounded := false
var swimming := false
## Avanza uno por input. Los obstaculos moviles se colocan segun este reloj, no segun la hora de cada equipo.
var clock := 0
var hold := 0
var trips := 0
var anim := Anim.IDLE

var _jump_held := false
var _air_ticks := 0
var _emote := Anim.IDLE
var _emote_ticks := 0 # lo que le queda al gesto; a cero, no hay ninguno


func _ready() -> void:
	var capsule := CapsuleShape3D.new()
	capsule.radius = BODY_RADIUS
	capsule.height = BODY_HEIGHT
	var body := CollisionShape3D.new()
	body.shape = capsule
	body.position = Vector3.UP * (BODY_HEIGHT / 2)
	add_child(body)
	collision_layer = 2 # los jugadores estan en la capa 2...
	collision_mask = 1  # ...y solo chocan con el mundo (capa 1), no entre ellos
	floor_max_angle = deg_to_rad(48)
	floor_snap_length = 0 # el pegado al suelo lo hacemos nosotros, ver el final de simulate


func capture() -> MotorState:
	var s := MotorState.new()
	s.position = global_position
	s.velocity = velocity
	s.grounded = grounded
	s.swimming = swimming
	s.jump_held = _jump_held
	s.clock = clock
	s.hold = hold
	s.trips = trips
	return s


func restore(s: MotorState) -> void:
	global_position = s.position
	velocity = s.velocity
	grounded = s.grounded
	swimming = s.swimming
	_jump_held = s.jump_held
	clock = s.clock
	hold = s.hold
	trips = s.trips


## Quieto en la parrilla de salida.
func held() -> bool:
	return clock < hold


## Pone el reloj en hora. Si espera la salida, le sigue faltando lo mismo.
func set_clock(now: int) -> void:
	if held() and hold != MotorState.FOREVER:
		hold += now - clock
	clock = now


## Avanza un tick. Llamar solo desde _physics_process.
func simulate(input: PlayerInput) -> void:
	yaw = input.yaw
	pitch = input.pitch
	var jump_held := input.has(PlayerInput.JUMP)
	var jump_pressed := jump_held and not _jump_held
	_jump_held = jump_held

	clock += 1
	if held():
		input = _still(input)
		jump_pressed = false
	var obstacles := Obstacle.near(get_world_3d(), global_position)
	var carried := Vector3.ZERO
	for o in obstacles:
		o.place(clock)
		if grounded:
			carried += o.carry(global_position, clock)
	global_position += carried

	var depth := WaterVolume.depth_at(global_position)
	if swimming:
		if depth < SWIM_EXIT_DEPTH:
			swimming = false
	elif depth > SWIM_ENTER_DEPTH and velocity.y <= 0:
		swimming = true

	var jumped := _swim_step(input, depth, jump_pressed) if swimming else _ground_step(input, depth, jump_pressed)
	if jumped:
		velocity += carried / Protocol.DT # al saltar conservas el impulso de la plataforma
	if not swimming:
		for o in obstacles:
			var push := o.push(global_position, clock)
			if push != Vector3.ZERO:
				velocity = push
				jumped = true # despega: nada de pegarlo al suelo mas abajo

	var was_grounded := grounded
	move_and_slide()

	# Al bajar una cuesta, pega los pies al suelo en vez de salir volando.
	if was_grounded and not jumped and not swimming and not is_on_floor():
		floor_snap_length = 0.35
		apply_floor_snap()
		floor_snap_length = 0
	grounded = is_on_floor() and not swimming
	_air_ticks = 0 if grounded or swimming else _air_ticks + 1
	_update_emote(input, jumped)
	anim = _emote if _emote_ticks > 0 else _pick_anim(input)


## Lo mismo sin moverse: puede mirar alrededor y hacer gestos.
static func _still(input: PlayerInput) -> PlayerInput:
	var i := PlayerInput.new()
	i.yaw = input.yaw
	i.pitch = input.pitch
	i.emote = input.emote
	return i


# Un gesto no mueve al personaje: solo cambia como se le ve. Cualquier movimiento lo corta.
func _update_emote(input: PlayerInput, jumped: bool) -> void:
	if _emote_ticks > 0:
		_emote_ticks -= 1
	if input.emote > 0:
		var e: Array = Emotes.ALL[input.emote - 1]
		_emote = e[1]
		_emote_ticks = int(e[2] * Protocol.TICK_RATE) if e[2] > 0 else 0x7FFFFFFF
	if input.move_x != 0 or input.move_z != 0 or jumped or swimming or _air_ticks > 8:
		_emote_ticks = 0


func _ground_step(input: PlayerInput, depth: float, jump_pressed: bool) -> bool:
	var wish := Basis(Vector3.UP, yaw) * Vector3(input.move_x, 0, -input.move_z)
	if wish.length_squared() > 1:
		wish = wish.normalized()

	var speed := WALK_SPEED if input.has(PlayerInput.WALK) else BACK_SPEED if input.move_z < 0 else RUN_SPEED
	if depth > 0.45:
		speed *= 0.7 # vadear es mas lento

	# En el suelo respondes al instante; en el aire casi conservas la inercia.
	var accel := 70.0 if grounded else 9.0
	var horizontal := Vector3(velocity.x, 0, velocity.z)
	if grounded or wish != Vector3.ZERO:
		horizontal = horizontal.move_toward(wish * speed, accel * Protocol.DT)

	var vy := velocity.y
	var jumped := false
	if grounded:
		vy = 0
		if jump_pressed:
			vy = JUMP_SPEED
			jumped = true
	else:
		vy = maxf(vy - GRAVITY * Protocol.DT, -MAX_FALL)

	velocity = Vector3(horizontal.x, vy, horizontal.z)
	return jumped


func _swim_step(input: PlayerInput, depth: float, jump_pressed: bool) -> bool:
	var at_surface := depth < FLOAT_DEPTH + 0.4

	# Espacio en la superficie: salto fuera del agua.
	if jump_pressed and depth < FLOAT_DEPTH + 0.15:
		velocity = Vector3(velocity.x, SURFACE_JUMP_SPEED, velocity.z)
		swimming = false
		return true

	# En la superficie hay que mirar claramente hacia abajo para sumergirse.
	var tilt := 0.0 if at_surface and pitch > -0.45 else pitch
	var wish := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, tilt) * Vector3(input.move_x, 0, -input.move_z)
	if input.has(PlayerInput.JUMP):
		wish.y += 1
	if input.has(PlayerInput.DOWN):
		wish.y -= 1
	if wish.length_squared() > 1:
		wish = wish.normalized()

	var speed := SWIM_BACK_SPEED if input.move_z < 0 else SWIM_SPEED
	var accel := 45.0 if velocity.length_squared() > 49 else 14.0 # el agua frena una caida fuerte
	var v := velocity.move_toward(wish * speed, accel * Protocol.DT)

	# Flotar: cerca de la superficie, el agua te lleva a tu nivel de flotacion.
	if at_surface and absf(wish.y) < 0.05:
		v.y = move_toward(v.y, (depth - FLOAT_DEPTH) * 4, 30 * Protocol.DT)

	# Nadando no puedes subir por encima de la superficie.
	v.y = minf(v.y, maxf((depth - FLOAT_DEPTH) / Protocol.DT, -0.5))
	velocity = v
	return false


func _pick_anim(i: PlayerInput) -> Anim:
	var moving := i.move_x != 0 or i.move_z != 0
	if swimming:
		return Anim.SWIM if moving or i.has(PlayerInput.JUMP | PlayerInput.DOWN) and absf(velocity.y) > 1 else Anim.SWIM_IDLE
	if _air_ticks > 8 or not grounded and velocity.y > 2:
		return Anim.AIR
	if not moving:
		return Anim.IDLE
	if i.move_z < 0:
		return Anim.BACK
	if i.has(PlayerInput.WALK):
		return Anim.WALK
	if i.move_z == 0:
		return Anim.STRAFE_LEFT if i.move_x < 0 else Anim.STRAFE_RIGHT
	return Anim.RUN
