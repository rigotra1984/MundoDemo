class_name Sfx
## Sonidos sueltos. play("paso_hierba", ...) elige al azar entre assets/sonidos/paso_hierba_1.wav, _2, _3...
## Para cambiar un sonido basta con cambiar los archivos; para tener mas variedad, añadir numeros.

## Canal de los efectos (con eco en la cueva) y canal del ambiente. Los dos se apagan bajo el agua.
const WORLD := "Mundo"
const BACKGROUND := "Ambiente"
const MAX_VOICES := 40

static var _cache := {}
static var _root: Node
static var _voices := 0
static var _drop: SphereMesh
static var _puff: SphereMesh


static func setup(root: Node) -> void:
	_root = root
	_voices = 0
	if AudioServer.get_bus_index(WORLD) >= 0:
		return
	for name: String in [WORLD, BACKGROUND]:
		var bus := AudioServer.bus_count
		AudioServer.add_bus()
		AudioServer.set_bus_name(bus, name)
		var muffle := AudioEffectLowPassFilter.new()
		muffle.cutoff_hz = 550
		AudioServer.add_bus_effect(bus, muffle)
		var echo := AudioEffectReverb.new()
		echo.room_size = 0.75
		echo.damping = 0.55
		echo.wet = 0.28
		echo.dry = 0.9
		AudioServer.add_bus_effect(bus, echo)
		AudioServer.set_bus_effect_enabled(bus, 0, false)
		AudioServer.set_bus_effect_enabled(bus, 1, false)


static func set_place(underwater: bool, cave: bool) -> void:
	for name: String in [WORLD, BACKGROUND]:
		AudioServer.set_bus_effect_enabled(AudioServer.get_bus_index(name), 0, underwater)
	AudioServer.set_bus_effect_enabled(AudioServer.get_bus_index(WORLD), 1, cave)


## Volumen general, de 0 a 1.
static func get_volume() -> float:
	return 0.0 if AudioServer.is_bus_mute(0) else db_to_linear(AudioServer.get_bus_volume_db(0))


static func set_volume(value: float) -> void:
	AudioServer.set_bus_mute(0, value < 0.01)
	AudioServer.set_bus_volume_db(0, linear_to_db(clampf(value, 0.01, 1)))


static func _load(name: String) -> Array:
	if not _cache.has(name):
		var found := []
		while ResourceLoader.exists("res://assets/sonidos/%s_%d.wav" % [name, found.size() + 1]):
			found.append(load("res://assets/sonidos/%s_%d.wav" % [name, found.size() + 1]))
		if found.is_empty():
			push_warning("No hay sonidos llamados %s_1.wav" % name)
		_cache[name] = found
	return _cache[name]


static func play(name: String, at: Vector3, db := 0.0, pitch := 1.0, reach := 28.0) -> void:
	if not Platform.draws or not _root or _voices >= MAX_VOICES:
		return
	var cam := _root.get_viewport().get_camera_3d()
	if cam and cam.global_position.distance_to(at) > reach:
		return
	var options := _load(name)
	if options.is_empty():
		return
	var player := AudioStreamPlayer3D.new()
	player.stream = options.pick_random()
	player.volume_db = db
	player.pitch_scale = pitch * randf_range(0.92, 1.08)
	player.unit_size = 7
	player.max_distance = reach
	player.bus = WORLD
	_voices += 1
	player.tree_exited.connect(func() -> void: _voices -= 1)
	player.finished.connect(player.queue_free)
	_root.add_child(player)
	player.global_position = at
	player.play()


## Sonido de la interfaz: suena igual en cualquier sitio, tambien bajo el agua.
static func play_ui(name: String, db := 0.0, pitch := 1.0) -> void:
	if not Platform.draws or not _root:
		return
	var options := _load(name)
	if options.is_empty():
		return
	var player := AudioStreamPlayer.new()
	player.stream = options.pick_random()
	player.volume_db = db
	player.pitch_scale = pitch
	player.finished.connect(player.queue_free)
	_root.add_child(player)
	player.play()


## Gotas al entrar o salir del agua.
static func splash(at: Vector3, size: float) -> void:
	if not Platform.draws or not _root:
		return
	if not _drop:
		var water := StandardMaterial3D.new()
		water.albedo_color = Color(0.85, 0.96, 1)
		water.roughness = 0.3
		_drop = SphereMesh.new()
		_drop.radius = 0.05
		_drop.height = 0.1
		_drop.radial_segments = 5
		_drop.rings = 2
		_drop.material = water
	var drops := CPUParticles3D.new()
	drops.amount = int(10 + 22 * size)
	drops.lifetime = 0.75
	drops.one_shot = true
	drops.explosiveness = 0.95
	drops.mesh = _drop
	drops.direction = Vector3.UP
	drops.spread = 38
	drops.initial_velocity_min = 1.6 + size
	drops.initial_velocity_max = 2.6 + 2.4 * size
	drops.gravity = Vector3.DOWN * 11
	drops.scale_amount_min = 0.4 + 0.3 * size
	drops.scale_amount_max = 0.7 + 0.8 * size
	drops.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	drops.emission_sphere_radius = 0.08 + 0.3 * size
	drops.emitting = true
	_root.add_child(drops)
	drops.global_position = at
	drops.finished.connect(drops.queue_free)


## Nubecilla de polvo de un golpe o de una esquiva.
static func dust(at: Vector3, size: float) -> void:
	if not Platform.draws or not _root:
		return
	if not _puff:
		var smoke := StandardMaterial3D.new()
		smoke.albedo_color = Color(0.93, 0.88, 0.78)
		smoke.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_puff = SphereMesh.new()
		_puff.radius = 0.09
		_puff.height = 0.18
		_puff.radial_segments = 6
		_puff.rings = 3
		_puff.material = smoke
	var fade := Curve.new() # se encoge hasta desaparecer: mas barato que la transparencia
	fade.add_point(Vector2(0, 1))
	fade.add_point(Vector2(1, 0))
	var puffs := CPUParticles3D.new()
	puffs.amount = int(6 + 10 * size)
	puffs.lifetime = 0.45
	puffs.one_shot = true
	puffs.explosiveness = 1
	puffs.mesh = _puff
	puffs.direction = Vector3.UP
	puffs.spread = 90
	puffs.initial_velocity_min = 1.0 + size
	puffs.initial_velocity_max = 2.0 + 2.5 * size
	puffs.gravity = Vector3.DOWN * 2
	puffs.damping_min = 4
	puffs.damping_max = 6
	puffs.scale_amount_min = 0.6
	puffs.scale_amount_max = 1.0 + size
	puffs.scale_amount_curve = fade
	puffs.emitting = true
	_root.add_child(puffs)
	puffs.global_position = at
	puffs.finished.connect(puffs.queue_free)
