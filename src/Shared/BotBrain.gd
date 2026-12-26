class_name BotBrain
## Jugador automatico (--bot): aldea, muelle, chapuzon, nado hasta la isla y vuelta.
## Sirve para ver gente en el mundo y para medir cuantos jugadores aguanta el servidor.

const ROUTE: Array[Vector2] = [Vector2(-20, 18), Vector2(-6, 13), Vector2(1.5, 8), Vector2(19, 8), Vector2(24, 6), Vector2(38, 2), Vector2(45, 1),
	Vector2(36, 20), Vector2(22, 26), Vector2(2, 27), Vector2(-8, 22), Vector2(-20, 18), Vector2(-31, 17)]

## Los que tiene cerca. Lo pone quien lo mueve.
var crowd: Array[Crowd.Body] = []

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
			input.emote = 1 + randi() % Emotes.FREE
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


## Si alguien le cierra el paso, lo rodea en vez de empujar contra el. Se llama despues de think, con cualquier cerebro.
func steer_clear(input: PlayerInput, m: PlayerMotor) -> void:
	if input.move_z <= 0 or input.move_x != 0 or m.charge > 0 or not m.grounded and not m.swimming:
		return
	var ahead := Basis(Vector3.UP, input.yaw) * Vector3.FORWARD
	var right := ahead.cross(Vector3.UP)
	for b in crowd:
		var way := b.position - m.global_position
		if absf(way.y) > 1.2:
			continue
		way.y = 0
		if way.length() > 1.3 or way.length() < 0.05 or ahead.dot(way.normalized()) < 0.75:
			continue
		var side := -1 if way.dot(right) > 0.02 else 1 # por donde haya mas hueco; de frente, cada uno por su derecha
		for s: int in [side, -side]:
			if m.swimming or _has_ground(m, m.global_position + right * s * 0.8 + ahead * 0.4):
				input.move_x = s
				return
		return


static func _has_ground(m: PlayerMotor, p: Vector3) -> bool:
	var ray := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 0.5, p + Vector3.DOWN * 0.8, 1)
	return not m.get_world_3d().direct_space_state.intersect_ray(ray).is_empty()


## Si, siguiendo por ahi, le va a dar una trampa del mapa: que espere un momento. Si ya la tiene encima, que salga.
static func _hazard_ahead(m: PlayerMotor, way: Vector3) -> bool:
	const LOOK := 44 # ticks
	if not m.grounded or m.shield > LOOK or m.swimming:
		return false
	for o in Obstacle.near(m.get_world_3d(), m.global_position):
		if o is not Hazard or o.touches(m.global_position, m.clock + 2):
			continue
		for t in range(2, LOOK, 2):
			if o.touches(m.global_position + way * PlayerMotor.RUN_SPEED * Protocol.DT * t, m.clock + t):
				return true
	return false
