class_name Ambience
extends Node
## Lo que da ambiente segun donde estes: sonido de fondo, luz dentro de la cueva y nubes que se mueven.

const CAVE_FOG := Color("191624")

## En la cueva profunda, donde nunca llega el sol. Lo pone GameClient.
var deep := false

var _env: Environment
var _sun: DirectionalLight3D
var _sun_light: float
var _ambient_light: float
var _fog_density: float
var _fog_color: Color
var _clouds: Array[Node3D] = []
var _forest: AudioStreamPlayer
var _cave: AudioStreamPlayer
var _shore: AudioStreamPlayer
var _bubbles: AudioStreamPlayer
var _dark := 0.0
var _rooster_in := 12.0


func _init(world: Node3D) -> void:
	_env = world.get_node("Ambiente").environment
	# Compatibility suma el sol ya en sRGB y lo quema todo; con esto queda con el brillo de Forward+.
	if Platform.is_compatibility():
		world.get_node("Sol").light_energy *= 0.45
	_sun = world.get_node("Sol")
	_sun_light = _sun.light_energy
	_ambient_light = _env.ambient_light_energy
	_fog_density = _env.fog_density
	_fog_color = _env.fog_light_color
	for n in world.get_node("Horizonte").get_children():
		if n.name.begins_with("Nube"):
			_clouds.append(n)
	_forest = _loop("ambiente_bosque.mp3")
	_cave = _loop("ambiente_cueva.ogg")
	_shore = _loop("orilla.wav")
	_bubbles = _loop("burbujas.wav")


func _loop(file: String) -> AudioStreamPlayer:
	var stream: AudioStream = load("res://assets/sonidos/" + file)
	if stream is AudioStreamWAV:
		stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
		stream.loop_end = int(stream.get_length() * stream.mix_rate)
	else:
		stream.loop = true
	var p := AudioStreamPlayer.new()
	p.stream = stream
	p.volume_db = -80
	p.bus = Sfx.BACKGROUND
	add_child(p)
	return p


func _ready() -> void:
	if Platform.draws:
		for p: AudioStreamPlayer in get_children():
			p.play()


func update(camera: Vector3, delta: float) -> void:
	var under := WaterVolume.depth_at(camera) > 0
	_dark = 1.0 if deep else lerpf(_dark, Cave.depth_at(camera), 1 - exp(-3 * delta))

	# En la cueva se apaga la luz del cielo y mandan las antorchas.
	_env.ambient_light_energy = lerpf(_ambient_light, 0.42 if deep else 0.16, _dark)
	_sun.light_energy = 0.0 if deep else _sun_light
	_sun.visible = not deep
	_env.fog_light_color = _fog_color.lerp(CAVE_FOG, _dark)
	_env.fog_density = lerpf(_fog_density, 0.012, _dark)

	var away := not Terrain.contains(camera) # en un mapa aparte: mar abierto y sin bosque
	var shore := Terrain.smooth(30, 4, camera.y) if away else Terrain.smooth(50, 32, Vector2(camera.x, camera.z).distance_to(Terrain.LAKE)) * Terrain.smooth(25, 6, camera.y)
	# El archivo del bosque esta grabado muy bajo, de ahi la ganancia.
	_fade(_forest, (1 - _dark) * (0.35 if under else 0.15 if away else 1.0), 17, delta)
	_fade(_shore, (1 - _dark) * (0.0 if under else shore), -15, delta)
	_fade(_cave, _dark, -5, delta)
	_fade(_bubbles, 1.0 if under else 0.0, -10, delta)
	Sfx.set_place(under, _dark > 0.3)

	for c in _clouds:
		var p := c.position + Vector3(1.1 * delta, 0, 0.35 * delta)
		if p.x > 160:
			p.x = -160
		if p.z > 140:
			p.z = -140
		c.position = p
	_rooster_in -= delta
	if _rooster_in <= 0:
		_rooster_in = 45 + randf() * 80
		Sfx.play("gallo", Vector3(-49, 6, 18), 0, 1, 60)


static func _fade(p: AudioStreamPlayer, amount: float, db: float, delta: float) -> void:
	var now := db_to_linear(p.volume_db)
	p.volume_db = linear_to_db(maxf(0.0001, lerpf(now, amount * db_to_linear(db), 1 - exp(-2.5 * delta))))
