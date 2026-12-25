extends Node3D
## Comprueba de un vistazo lo que MundoDemo necesita de la consola: graficos, mando, sonido y guardado.

const FILE := "user://prueba.cfg"
const BUTTONS := {
	JOY_BUTTON_A: "Cruz", JOY_BUTTON_B: "Círculo", JOY_BUTTON_X: "Cuadrado", JOY_BUTTON_Y: "Triángulo",
	JOY_BUTTON_LEFT_SHOULDER: "L1", JOY_BUTTON_RIGHT_SHOULDER: "R1", JOY_BUTTON_LEFT_STICK: "L3",
	JOY_BUTTON_RIGHT_STICK: "R3", JOY_BUTTON_START: "Options", JOY_BUTTON_DPAD_UP: "Arriba",
	JOY_BUTTON_DPAD_DOWN: "Abajo", JOY_BUTTON_DPAD_LEFT: "Izquierda", JOY_BUTTON_DPAD_RIGHT: "Derecha",
}

var cube := MeshInstance3D.new()
var label := Label.new()
var beep := AudioStreamPlayer.new()
var saved := ""
var beeps := 0


func _ready() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("24405c")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color.WHITE
	env.ambient_light_energy = 0.4
	var world := WorldEnvironment.new()
	world.environment = env
	add_child(world)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, -35, 0)
	sun.shadow_enabled = true
	add_child(sun)

	var camera := Camera3D.new()
	add_child(camera)
	camera.look_at_from_position(Vector3(0, 2.6, 6), Vector3(0, 0.6, 0))

	add_child(_box(Vector3(12, 0.2, 12), Color("5c9a45")))
	cube = _box(Vector3.ONE * 1.5, Color("e8c46a"))
	cube.position = Vector3(0, 1.5, 0)
	add_child(cube)

	label.position = Vector2(80, 60)
	label.add_theme_font_size_override("font_size", 34)
	label.add_theme_color_override("font_shadow_color", Color.BLACK)
	add_child(label)

	beep.stream = _tone()
	add_child(beep)
	saved = _count_start()


func _process(delta: float) -> void:
	var left := Vector2(Input.get_joy_axis(0, JOY_AXIS_LEFT_X), Input.get_joy_axis(0, JOY_AXIS_LEFT_Y))
	cube.rotate_y((0.6 + left.x * 3) * delta)
	cube.position.y = clampf(cube.position.y - left.y * 2 * delta, 1.0, 3.0)

	var pressed := PackedStringArray()
	for b in BUTTONS:
		if Input.is_joy_button_pressed(0, b):
			pressed.append(BUTTONS[b])
	var pads := Input.get_connected_joypads()
	label.text = "\n".join([
		"PRUEBA DE GODOT EN PS4",
		"",
		"Motor: %s   Etiqueta ps4: %s" % [Engine.get_version_info().string, "sí" if OS.has_feature("ps4") else "no"],
		"GPU: %s   (%s)" % [RenderingServer.get_video_adapter_name(), RenderingServer.get_current_rendering_method()],
		"FPS: %d" % Engine.get_frames_per_second(),
		"Memoria: %d MB" % (OS.get_static_memory_usage() / 1048576),
		"Mando: %s" % (Input.get_joy_name(pads[0]) if pads else "no detectado"),
		"Stick izquierdo: %.2f, %.2f   (mueve el cubo)" % [left.x, left.y],
		"Botones: %s" % (", ".join(pressed) if pressed else "ninguno"),
		"Sonido: Cruz hace un pitido (%d)" % beeps,
		saved,
	])


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_A:
		beeps += 1
		beep.play()


func _box(size: Vector3, color: Color) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	mesh.material = material
	var node := MeshInstance3D.new()
	node.mesh = mesh
	return node


## Un pitido de 0,2 s a 660 Hz, hecho a mano para no depender de archivos.
func _tone() -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(9600 * 2)
	for i in 9600:
		var fade := 1.0 - i / 9600.0
		data.encode_s16(i * 2, int(sin(TAU * 660 * i / 48000.0) * 12000 * fade))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = 48000
	wav.data = data
	return wav


## Cuenta los arranques: si el numero sube al volver a abrir, el guardado funciona.
func _count_start() -> String:
	var cfg := ConfigFile.new()
	cfg.load(FILE)
	var n: int = cfg.get_value("prueba", "arranques", 0) + 1
	cfg.set_value("prueba", "arranques", n)
	var error := cfg.save(FILE)
	if error != OK:
		return "Guardado: FALLA (%s)" % error_string(error)
	return "Guardado: arranque número %d" % n
