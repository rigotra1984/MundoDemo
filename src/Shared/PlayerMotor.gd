class_name PlayerMotor
extends CharacterBody3D
## La fisica del personaje: caminar, saltar y nadar. Es EL MISMO codigo en cliente y servidor.
## El servidor lo ejecuta para decidir la verdad; el cliente, para predecirla sin esperar.
## Regla de oro: simulate() solo puede depender del estado, del input y del mapa.

enum Anim { IDLE, WALK, RUN, BACK, STRAFE_LEFT, STRAFE_RIGHT, AIR, SWIM_IDLE, SWIM,
	WAVE, DANCE, SCRATCH, CHEER, SIT, STRETCH, BOW, CLAP,
	CHARGE, PUSH, HIT, DODGE, DODGE_BACK, DODGE_LEFT, DODGE_RIGHT,
	GUARD, PARRY, SPIN_UP, SPIN, BLINK, TRIP, SET_TRAP, DOWN, TRAPPED,
	PICK_UP,
	FLEX, CHICKEN }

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

# Empujar y esquivar. Los tiempos van en ticks y viajan en un byte: 255 como mucho.
const PUSH_EVERY := 60
const CHARGE_TICKS := 55       # a tope
const CHARGE_TAP := 10         # hasta aqui cuenta como un toque, sin carga
const CHARGE_SLOW := 0.45      # cargando se anda mas despacio
const SHOVE_FAR := Vector2(6.0, 13.0) # velocidad con la que sale el empujado: de un toque y a tope
const SHOVE_UP := Vector2(3.5, 5.5)
const STUN_TICKS := Vector2(24, 42)
const SHIELD_TICKS := 75       # desde el golpe, aturdimiento incluido
const STUMBLE_SHIELD := 110    # tras tropezar con una trampa del mapa
const STUN_FRICTION := 16.0    # lo que tarda en pararse quien resbala aturdido
const DODGE_TICKS := 15
const DODGE_SPEED := 16.0      # 4 m en total
const DODGE_EVERY := 180
const PUSH_POSE := 18          # ticks que se le ve golpear
const LOADED_SPEED := 0.9      # con una bandera o una gallina encima, en tierra y en el agua
# Chocar con los demas
const BODIES_APART := BODY_RADIUS * 2
const UNSTICK_SPEED := 2.0     # si dos aparecen en el mismo sitio, se separan a esta velocidad como mucho

const LIFT_TICKS := 18         # lo que se tarda en coger algo en brazos...
const LIFT_SPEED := 0.45       # ...y a que parte de tu velocidad te mueves mientras

# Profundidad medida desde los pies hasta la superficie del agua.
const FLOAT_DEPTH := 1.2       # donde flotas
const SWIM_ENTER_DEPTH := 1.25 # empiezas a nadar
const SWIM_EXIT_DEPTH := 1.05  # vuelves a hacer pie

const BODY_HEIGHT := 1.75
const BODY_RADIUS := 0.38

## Su clase: posicion en CharacterOptions.CLASSES. Se pone al crearlo y no cambia, por eso no va en MotorState.
var kind := 0

var yaw := 0.0
var pitch := 0.0
var grounded := false
var swimming := false
## Avanza uno por input. Los obstaculos moviles se colocan segun este reloj, no segun la hora de cada equipo.
var clock := 0
var hold := 0
var trips := 0
var anim := Anim.IDLE

# Pelea: ver MotorState.
var bout := 0
var charge := 0
var push_wait := 0
var dodge_wait := 0
var dodge := 0
var stun := 0
var shield := 0
var pushes := 0
## Fuerza del empujon que ha salido en este tick, de 0 a 1, o -1. A quien alcanza lo decide el servidor.
var struck := -1.0

# Habilidad: ver MotorState y Abilities.
var ability_wait := 0
var ability := 0
var slow := 0
var parry := 0
var fallen := false
## Ha empezado a usar la habilidad en este tick.
var used := false
## La habilidad (Abilities.Type) que alcanza a otros en este tick, o NONE. A quien, lo decide el servidor.
var cast := Abilities.NONE

# Lo que lleva encima: ver MotorState.
var carrying := false
var full_hands := false
var lift := 0
var loads := 0
## Ha soltado en este tick lo que llevaba, porque ha querido.
var let_go := false

var _jump_held := false
var _drop_held := false
var _dodge_held := false
var _ability_held := false
var _dodge_anim := Anim.DODGE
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
	collision_mask = 1  # ...y la fisica solo los choca con el mundo (capa 1): entre ellos, ver _bump_step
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
	s.bout = bout
	s.charge = charge
	s.push_wait = push_wait
	s.dodge_wait = dodge_wait
	s.dodge = dodge
	s.stun = stun
	s.shield = shield
	s.pushes = pushes
	s.dodge_held = _dodge_held
	s.ability_wait = ability_wait
	s.ability = ability
	s.slow = slow
	s.parry = parry
	s.fallen = fallen
	s.ability_held = _ability_held
	s.carrying = carrying
	s.full_hands = full_hands
	s.lift = lift
	s.loads = loads
	s.drop_held = _drop_held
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
	bout = s.bout
	charge = s.charge
	push_wait = s.push_wait
	dodge_wait = s.dodge_wait
	dodge = s.dodge
	stun = s.stun
	shield = s.shield
	pushes = s.pushes
	_dodge_held = s.dodge_held
	ability_wait = s.ability_wait
	ability = s.ability
	slow = s.slow
	parry = s.parry
	fallen = s.fallen
	_ability_held = s.ability_held
	carrying = s.carrying
	full_hands = s.full_hands
	lift = s.lift
	loads = s.loads
	_drop_held = s.drop_held


## Quieto en la parrilla de salida.
func held() -> bool:
	return clock < hold


## Pone el reloj en hora. Si espera la salida, le sigue faltando lo mismo.
func set_clock(now: int) -> void:
	if held() and hold != MotorState.FOREVER:
		hold += now - clock
	clock = now


## Ticks de ronda, segun tu reloj. Negativo si aun no ha empezado: hold es cuando arranca.
func bout_ticks() -> int:
	return clock - hold if bout > 0 else -1


## Si aqui y ahora se puede pelear: en una ronda de la arena o en la zona de practica del valle.
func can_fight() -> bool:
	return bout > 0 or PracticeZone.contains(global_position)


func can_be_shoved() -> bool:
	return can_fight() and not held() and dodge == 0 and shield == 0 and not swimming


## Derribarle con una zancadilla: en el aire no se puede, y ya en el suelo tampoco.
func can_be_tripped() -> bool:
	return can_be_shoved() and grounded and not fallen


func can_be_trapped() -> bool:
	return can_fight() and not held() and dodge == 0 and slow == 0 and grounded


## Esta usando esa habilidad.
func using(type: Abilities.Type) -> bool:
	return ability > 0 and Abilities.ALL[kind].type == type


# Lo que le hacen los demas. Lo llama solo el servidor; el cliente se entera por MotorState.pushes.

## power, de 0 a 1.
func shove(direction: Vector3, power: float) -> void:
	velocity = direction * lerpf(SHOVE_FAR.x, SHOVE_FAR.y, power) + Vector3.UP * lerpf(SHOVE_UP.x, SHOVE_UP.y, power)
	grounded = false
	stun = roundi(lerpf(STUN_TICKS.x, STUN_TICKS.y, power))
	shield = SHIELD_TICKS
	fallen = false
	_interrupt()


## Al suelo. No le da proteccion: es el momento de empujarle.
func trip() -> void:
	velocity = velocity.limit_length(2)
	stun = Abilities.DOWN_TICKS
	fallen = true
	_interrupt()


func trap() -> void:
	slow = Abilities.SLOW_TICKS
	stun = maxi(stun, Abilities.SNAP_TICKS)
	_interrupt()


## Ha parado un golpe con el escudo.
func parried() -> void:
	parry = Abilities.PARRY_TICKS
	pushes = (pushes + 1) & 0xFF


## El servidor le da algo que llevar, o se lo quita. Como los golpes, el cliente se entera por un contador: loads.
## in_arms: le ocupa las manos, como una gallina; una bandera va a la espalda.
func load_up(now: bool, in_arms := false) -> void:
	carrying = now
	full_hands = now and in_arms
	lift = LIFT_TICKS if full_hands else 0
	if full_hands:
		charge = 0
	loads = (loads + 1) & 0xFF
	if now:
		ability = 0


func _interrupt() -> void:
	charge = 0
	ability = 0
	pushes = (pushes + 1) & 0xFF


## Le ha dado una trampa del mapa: al suelo. A diferencia de lo que hace otro jugador, esto se predice, asi que no toca
## pushes. Queda a salvo un rato: el justo para levantarse y salir de ahi.
func _stumble(hazard: Hazard) -> void:
	velocity = hazard.knock(velocity)
	grounded = false
	stun = Abilities.DOWN_TICKS
	fallen = true
	shield = STUMBLE_SHIELD
	charge = 0
	ability = 0
	lift = 0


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
	_drop_step(input)
	_fight_step(input)
	if stun > 0 or dodge > 0 or using(Abilities.Type.TRIP):
		input = _still(input)
		jump_pressed = false
	var obstacles := Obstacle.near(get_world_3d(), global_position)
	var carried := Vector3.ZERO
	for o in obstacles:
		o.place(clock, bout, clock - hold)
		if grounded:
			carried += o.carry(global_position, clock)
	global_position += carried
	if cast == Abilities.Type.BLINK: # con los obstaculos ya en su sitio: no se puede cruzar ninguno
		_blink(_heading(input))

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
			if o is Hazard:
				if shield == 0 and dodge == 0 and not held() and o.touches(global_position, clock):
					_stumble(o as Hazard)
					jumped = true
				continue
			var push := o.push(global_position, clock)
			if push != Vector3.ZERO:
				velocity = push
				jumped = true # despega: nada de pegarlo al suelo mas abajo

	if not held() and dodge == 0 and not using(Abilities.Type.TRIP): # una esquiva o una zancadilla se cuelan entre la gente
		_bump_step(input.crowd)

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
	anim = _fight_anim()
	if anim == Anim.IDLE:
		anim = _emote if _emote_ticks > 0 else _pick_anim(input)


## Nadie pasa por dentro de nadie: quita de la velocidad lo que en este tick te meteria en otro, y deja lo de rodearlo.
## Quien esta quieto no se mueve porque lo rocen. Las posiciones de los demas vienen con el input, y no de preguntar a la
## fisica: asi, al repetir inputs, sale lo mismo.
func _bump_step(crowd: Array[Crowd.Body]) -> void:
	for again in 2: # entre dos a la vez, lo que arregla uno lo puede estropear el otro
		for b in crowd:
			var way := global_position - b.position
			if absf(way.y) > BODY_HEIGHT - 0.1:
				continue
			way.y = 0
			var far := way.length()
			if far > BODIES_APART + 1:
				continue
			# Justo encima no hay lado por el que salir: el numero del otro da uno distinto a cada cual.
			var out := way / far if far > 0.01 else Vector3.RIGHT.rotated(Vector3.UP, b.id * 2.4)
			var room := far - BODIES_APART
			var least := -room / Protocol.DT if room > 0 else minf(-room * 8, UNSTICK_SPEED)
			var speed := velocity.dot(out)
			if speed < least:
				velocity += out * (least - speed)


## Lo mismo sin moverse: puede mirar alrededor y hacer gestos.
static func _still(input: PlayerInput) -> PlayerInput:
	var i := PlayerInput.new()
	i.yaw = input.yaw
	i.pitch = input.pitch
	i.emote = input.emote
	return i


## Soltar lo que lleva: bucear, pero en tierra.
func _drop_step(input: PlayerInput) -> void:
	var held_now := input.has(PlayerInput.DOWN)
	let_go = carrying and held_now and not _drop_held and not swimming
	_drop_held = held_now
	if let_go:
		carrying = false
		full_hands = false
		lift = 0


## Recargas, empujon, esquiva y habilidad. Solo cuenta lo que haces tu: a quien le das no se predice.
func _fight_step(input: PlayerInput) -> void:
	struck = -1.0
	used = false
	cast = Abilities.NONE
	push_wait = maxi(0, push_wait - 1)
	dodge_wait = maxi(0, dodge_wait - 1)
	shield = maxi(0, shield - 1)
	stun = maxi(0, stun - 1)
	fallen = fallen and stun > 0
	ability_wait = maxi(0, ability_wait - 1)
	slow = maxi(0, slow - 1)
	parry = maxi(0, parry - 1)
	lift = maxi(0, lift - 1)
	if ability > 0:
		_ability_step()
	if dodge > 0:
		dodge -= 1
		if dodge == 0:
			_stop_dash()
	var wants_dodge := input.has(PlayerInput.DODGE) and not _dodge_held
	_dodge_held = input.has(PlayerInput.DODGE)
	var wants_ability := input.has(PlayerInput.ABILITY) and not _ability_held
	_ability_held = input.has(PlayerInput.ABILITY)
	var mine := Abilities.of(kind)
	if swimming:
		ability = 0
	if swimming or stun > 0 or dodge > 0 or ability > 0 and mine.busy or not can_fight():
		charge = 0
		return
	if wants_ability and ability_wait == 0 and slow == 0 and not carrying and (grounded or mine.air):
		_start_ability(mine, input)
		return
	if wants_dodge and dodge_wait == 0 and grounded and slow == 0: # con el cepo en el pie, ni esquivas ni habilidades
		_start_dodge(input)
	elif input.has(PlayerInput.PUSH):
		if push_wait == 0 and not full_hands:
			charge = mini(charge + 1, CHARGE_TICKS)
	elif charge > 0:
		struck = clampf((charge - CHARGE_TAP) / float(CHARGE_TICKS - CHARGE_TAP), 0, 1)
		charge = 0
		push_wait = PUSH_EVERY


func _start_dodge(input: PlayerInput) -> void:
	var side := input.move_x
	var ahead := input.move_z
	_dodge_anim = Anim.DODGE if ahead > 0 or side == 0 and ahead == 0 else Anim.DODGE_BACK if ahead < 0 else Anim.DODGE_LEFT if side < 0 else Anim.DODGE_RIGHT
	velocity = _heading(input) * DODGE_SPEED
	dodge = DODGE_TICKS
	dodge_wait = DODGE_EVERY
	charge = 0


## Hacia donde te mueves o, parado, hacia delante.
func _heading(input: PlayerInput) -> Vector3:
	var way := Vector3(input.move_x, 0, -input.move_z) if input.move_x != 0 or input.move_z != 0 else Vector3.FORWARD
	return Basis(Vector3.UP, yaw) * way.normalized()


## De la esquiva y de la zancadilla se sale corriendo, no patinando.
func _stop_dash() -> void:
	var flat := Vector3(velocity.x, 0, velocity.z).limit_length(RUN_SPEED)
	velocity = Vector3(flat.x, velocity.y, flat.z)


func _start_ability(mine: Dictionary, input: PlayerInput) -> void:
	used = true
	ability = mine.ticks
	ability_wait = mine.wait
	charge = 0
	match mine.type:
		Abilities.Type.BLINK, Abilities.Type.TRAP:
			cast = mine.type
		Abilities.Type.TRIP:
			velocity = _heading(input) * Abilities.TRIP_SPEED


func _ability_step() -> void:
	ability -= 1
	match Abilities.ALL[kind].type:
		Abilities.Type.SPIN:
			if ability == Abilities.ALL[kind].ticks - Abilities.SPIN_WINDUP:
				cast = Abilities.Type.SPIN
		Abilities.Type.TRIP:
			if ability > 0:
				cast = Abilities.Type.TRIP
			else:
				_stop_dash()


## De metro en metro, subiendo y bajando un escalon: sigue las cuestas y se para ante lo que no deja pasar.
func _blink(way: Vector3) -> void:
	const STEP := 0.5
	for i in int(Abilities.BLINK_FAR):
		var lifted := global_position.y
		move_and_collide(Vector3.UP * STEP)
		lifted = global_position.y - lifted
		var wall := move_and_collide(way)
		move_and_collide(Vector3.DOWN * lifted)
		if wall:
			break
	velocity.y = maxf(velocity.y, 0)


## IDLE si no esta haciendo nada de pelea.
func _fight_anim() -> Anim:
	if slow > Abilities.SLOW_TICKS - Abilities.SNAP_TICKS and not fallen:
		return Anim.TRAPPED
	if stun > 0:
		return Anim.DOWN if fallen else Anim.HIT
	if parry > 0:
		return Anim.PARRY
	if ability > 0:
		match Abilities.ALL[kind].type:
			Abilities.Type.GUARD: return Anim.GUARD
			Abilities.Type.SPIN: return Anim.SPIN_UP if ability > Abilities.ALL[kind].ticks - Abilities.SPIN_WINDUP else Anim.SPIN
			Abilities.Type.BLINK: return Anim.BLINK
			Abilities.Type.TRIP: return Anim.TRIP
			Abilities.Type.TRAP: return Anim.SET_TRAP
	if dodge > 0:
		return _dodge_anim
	if lift > 0:
		return Anim.PICK_UP
	if push_wait > PUSH_EVERY - PUSH_POSE:
		return Anim.PUSH
	return Anim.CHARGE if charge > 0 else Anim.IDLE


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
	if charge > 0:
		speed *= CHARGE_SLOW
	if ability > 0:
		speed *= Abilities.ALL[kind].speed
	if slow > 0:
		speed *= Abilities.SLOW_SPEED
	if carrying:
		speed *= LOADED_SPEED
	if lift > 0:
		speed *= LIFT_SPEED

	# En el suelo respondes al instante; en el aire casi conservas la inercia.
	var accel := 70.0 if grounded else 9.0
	var horizontal := Vector3(velocity.x, 0, velocity.z)
	if dodge > 0 or using(Abilities.Type.TRIP):
		pass # lleva la velocidad con la que empezo
	elif stun > 0:
		horizontal = horizontal.move_toward(Vector3.ZERO, STUN_FRICTION * Protocol.DT if grounded else 0.0)
	elif grounded or wish != Vector3.ZERO:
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
	if carrying:
		speed *= LOADED_SPEED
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
