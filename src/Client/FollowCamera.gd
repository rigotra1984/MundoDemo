class_name FollowCamera
extends Camera3D
## Camara en tercera persona: con el raton como en los MMO clasicos, o con el stick derecho del mando.

const SENSITIVITY := 0.0042
const STICK_YAW_SPEED := 3.2 # radianes por segundo
const STICK_PITCH_SPEED := 2.0
const MIN_PITCH := -1.35
const MAX_PITCH := 0.9
const MIN_DISTANCE := 2.2
const MAX_DISTANCE := 16.0

var yaw := 0.0        # hacia donde mira la camara, en radianes
var pitch := -0.3
var steering := false # boton derecho: el personaje gira contigo
var orbiting := false # boton izquierdo: solo giras la camara
var enabled := false
## Con la rueda de acciones abierta, el stick derecho y el raton apuntan en ella y no mueven la camara.
var look_blocked := false:
	set(value):
		look_blocked = value
		_wait_center = true
		if value:
			steering = false
			orbiting = false
			_release()

var _distance := 7.5
var _shown := 7.5
var _restore: Vector2
var _wait_center := false # el stick que apuntaba en la rueda no debe girar la camara al cerrarla
var _swing := 0.0     # cuanto se aparta de la espalda del personaje, para verlo llegar
var _swing_held := false
var _recenter := NAN  # rumbo al que esta volviendo la camara


func _unhandled_input(e: InputEvent) -> void:
	if not enabled or look_blocked:
		return
	if e is InputEventMouseButton and e.pressed:
		match e.button_index:
			MOUSE_BUTTON_WHEEL_UP:
				_distance = maxf(MIN_DISTANCE, _distance * 0.89)
			MOUSE_BUTTON_WHEEL_DOWN:
				_distance = minf(MAX_DISTANCE, _distance * 1.12)
			MOUSE_BUTTON_RIGHT:
				_capture()
				steering = true
			MOUSE_BUTTON_LEFT:
				_capture()
				orbiting = true
	elif e is InputEventMouseMotion and (steering or orbiting):
		_turn(-e.relative.x * SENSITIVITY, -e.relative.y * SENSITIVITY)


func _turn(by_yaw: float, by_pitch: float) -> void:
	yaw = wrapf(yaw + by_yaw, -PI, PI)
	pitch = clampf(pitch + by_pitch, MIN_PITCH, MAX_PITCH)
	_recenter = NAN


func _process(delta: float) -> void:
	if not enabled:
		_recenter = NAN
		return
	var look := Controls.look_stick()
	if look == Vector2.ZERO:
		_wait_center = false
	elif not look_blocked and not _wait_center:
		_turn(-look.x * STICK_YAW_SPEED * delta, look.y * STICK_PITCH_SPEED * delta)
	var zoom := Input.get_axis("zoom_in", "zoom_out")
	if zoom != 0:
		_distance = clampf(_distance * exp(zoom * 1.5 * delta), MIN_DISTANCE, MAX_DISTANCE)

	if is_nan(_recenter):
		return
	yaw = wrapf(lerp_angle(yaw, _recenter, 1 - exp(-12 * delta)), -PI, PI)
	if absf(angle_difference(yaw, _recenter)) < 0.01:
		_recenter = NAN


## Vuelve con suavidad a la espalda del personaje.
func recenter(to_yaw: float) -> void:
	_recenter = to_yaw


# La suelta se mira en _input: debe llegar aunque el cursor este sobre la interfaz.
func _input(e: InputEvent) -> void:
	if e is not InputEventMouseButton or e.pressed:
		return
	if e.button_index == MOUSE_BUTTON_RIGHT:
		steering = false
	if e.button_index == MOUSE_BUTTON_LEFT:
		orbiting = false
	_release()


func _capture() -> void:
	if steering or orbiting:
		return
	_restore = get_viewport().get_mouse_position()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _release() -> void:
	if steering or orbiting or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_viewport().warp_mouse(_restore)


func disable() -> void:
	_swing = 0
	_swing_held = false
	enabled = false
	look_blocked = false
	steering = false
	orbiting = false
	_release()


## Empieza de cara al personaje, para verlo salir de un portal. Con release_swing vuelve a su espalda dando la vuelta.
func swing() -> void:
	_swing = 2.65
	_swing_held = true


func release_swing() -> void:
	_swing_held = false


## Coloca la camara detras del personaje, acercandola si hay una pared en medio.
func follow(feet: Vector3, delta: float) -> void:
	if not _swing_held:
		_swing *= exp(-2.6 * delta)
		if absf(_swing) < 0.005:
			_swing = 0
	var target := feet + Vector3.UP * 1.55
	var back := Basis(Vector3.UP, yaw + _swing) * Basis(Vector3.RIGHT, pitch) * Vector3.BACK
	var query := PhysicsRayQueryParameters3D.create(target, target + back * (_distance + 0.3), 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	var free := _distance if hit.is_empty() else maxf(0.6, target.distance_to(hit.position) - 0.3)
	# Acercarse es instantaneo (nunca atravesar una pared); alejarse, suave.
	_shown = free if free < _shown else lerpf(_shown, free, 1 - exp(-6 * delta))
	global_position = target + back * _shown
	look_at(target, Vector3.UP)
