class_name PortalView
extends Node3D
## Lo que rodea a un portal en el cliente: luz, motas que entran, zumbido, nombre y cuanta gente espera. Todo se
## apaga de lejos, para no gastar en consola. La piedra y la membrana son de Portal.

const NEAR := 28.0  # luz, motas y zumbido
const CLOSE := 9.0  # nombre y membrana agitada

var portal: Portal
var waiting := 0
var until := 0 # msec en que sale la partida
## Los nombres de lo que falta por terminar para que se abra. Vacio, esta abierto.
var missing := PackedStringArray():
	set(value):
		missing = value
		portal.light_up(missing.is_empty())

var _light := OmniLight3D.new()
var _motes := CPUParticles3D.new()
var _hum := AudioStreamPlayer3D.new()
var _name := Label3D.new()
var _flash := 0.0 # 1 recien salido alguien, y baja a 0
var _ring: MeshInstance3D


func _init(of: Portal) -> void:
	portal = of


func _ready() -> void:
	var middle := Vector3.UP * Portal.INNER.y / 2
	_light.light_color = portal.color
	_light.light_energy = 2.2
	_light.omni_range = 8
	_light.position = middle + Vector3.FORWARD * 1.2
	add_child(_light)

	var dot := QuadMesh.new()
	dot.size = Vector2.ONE * 0.07
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	glow.albedo_color = portal.color.lightened(0.4)
	dot.material = glow
	_motes.mesh = dot
	_motes.amount = 26
	_motes.lifetime = 2.2
	_motes.position = middle + Vector3.FORWARD * 1.7
	_motes.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_motes.emission_box_extents = Vector3(1.6, 1.6, 0.5)
	_motes.direction = Vector3.BACK # hacia dentro
	_motes.spread = 12
	_motes.gravity = Vector3.ZERO
	_motes.initial_velocity_min = 0.4
	_motes.initial_velocity_max = 0.9
	add_child(_motes)

	var stream: AudioStreamWAV = load("res://assets/sonidos/portal_zumbido.wav")
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_end = int(stream.get_length() * stream.mix_rate)
	_hum.stream = stream
	_hum.bus = Sfx.WORLD
	_hum.max_distance = NEAR
	_hum.unit_size = 3
	_hum.volume_db = -8
	_hum.position = middle
	add_child(_hum)

	_name.position = Vector3.UP * (Portal.INNER.y + 1.2)
	_name.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM # crece hacia arriba: que no lo tape el arco
	_name.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_name.font = Ui.title_font()
	_name.font_size = 64
	_name.pixel_size = 0.006
	_name.outline_size = 16
	_name.modulate = portal.color.lightened(0.25)
	add_child(_name)


## Alguien sale de un salto: la membrana lo escupe con un fogonazo, un aro que se abre y un puñado de chispas.
func burst() -> void:
	_flash = 1
	var out := global_transform * Vector3(0, Portal.INNER.y * 0.4, -0.3)
	Sfx.play("portal_cruzar", out, 0, 1.25)
	Sfx.play("impulso", out, -4)
	if not _ring:
		var hoop := TorusMesh.new()
		hoop.inner_radius = 0.9
		hoop.outer_radius = 1.0
		hoop.rings = 32
		hoop.ring_segments = 6
		_ring = AbilityFx._piece(hoop, AbilityFx._shine(portal.color.lightened(0.45), 0.8))
		_ring.rotation.x = PI / 2
		add_child(_ring)
	var sparks := CPUParticles3D.new()
	sparks.mesh = _motes.mesh
	sparks.amount = 40
	sparks.one_shot = true
	sparks.explosiveness = 0.95
	sparks.lifetime = 0.9
	sparks.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	sparks.emission_box_extents = Vector3(0.9, 1.2, 0.1)
	sparks.direction = Vector3(0, 0.35, -1)
	sparks.spread = 35
	sparks.gravity = Vector3.DOWN * 6
	sparks.initial_velocity_min = 2.5
	sparks.initial_velocity_max = 6.5
	sparks.position = Vector3(0, Portal.INNER.y * 0.4, -0.2)
	add_child(sparks)
	sparks.emitting = true
	sparks.finished.connect(sparks.queue_free)


func _process(delta: float) -> void:
	_flash = maxf(0, _flash - delta * 1.5)
	if _ring:
		_ring.visible = _flash > 0
		_ring.position = Vector3(0, Portal.INNER.y * 0.42, -0.2 - 2.4 * (1 - _flash))
		_ring.scale = Vector3.ONE * (0.6 + 1.3 * (1 - _flash))
		_ring.transparency = 1 - _flash
	_light.light_energy = 2.2 + 7 * _flash
	var camera := get_viewport().get_camera_3d()
	if not camera:
		return
	var far := camera.global_position.distance_to(global_position)
	var near := far < NEAR
	var open := missing.is_empty()
	_light.visible = near and open
	_motes.emitting = near and open
	_motes.visible = near and open
	if (near and open) != _hum.playing:
		_hum.playing = near and open
	_name.visible = far < CLOSE * 1.8
	var close := clampf((CLOSE * 1.6 - far) / CLOSE, 0, 1)
	portal.stir(maxf(close, _flash) if open else 0.0)
	_hum.pitch_scale = 0.9 + 0.25 * close
	if _name.visible:
		var line := ""
		if not open:
			line = "\nCerrado. Te falta terminar:\n" + "\n".join(missing)
		elif waiting > 0:
			line = "\n%d esperando" % waiting
			if until > 0:
				line += " · sale en %d s" % maxi(0, (until - Time.get_ticks_msec()) / 1000)
		_name.text = portal.title + line
		_name.font_size = 64 if open else 38
