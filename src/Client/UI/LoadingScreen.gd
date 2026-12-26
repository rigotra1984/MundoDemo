class_name LoadingScreen
extends Control
## La pantalla entre mapas: fundido del color del portal, ilustracion con lo que hay que hacer, barra de carga y
## fundido de salida. No sabe de red ni carga nada: Journey le dice por donde va.

const FADE := 0.35

var _color: Color
var _curtain := ColorRect.new()
var _art := Control.new()
var _bar := ProgressBar.new()
var _status := Ui.label("", 16, Ui.TEXT)
var _skip := Ui.label("", 15, Ui.MUTED)


func _init(title: String, goal: String, tip: String, image: Texture2D, color: Color) -> void:
	_color = color
	theme = Ui.theme()
	mouse_filter = MOUSE_FILTER_STOP # nada de lo de debajo se puede pulsar
	_art.visible = false
	add_child(_art)
	add_child(_curtain)
	for layer: Control in [_art, _curtain]:
		layer.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
		layer.mouse_filter = MOUSE_FILTER_IGNORE

	var back := ColorRect.new()
	back.color = Color("10141b")
	_art.add_child(back)
	var picture := TextureRect.new()
	picture.texture = image
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED # llena cualquier formato sin deformarse
	_art.add_child(picture)
	# Sombra abajo, para que el texto se lea sobre cualquier imagen.
	var gradient := Gradient.new()
	gradient.colors = PackedColorArray([Color(0, 0, 0, 0), Color(0, 0, 0, 0.55), Color(0, 0, 0, 0.88)])
	gradient.offsets = PackedFloat32Array([0.45, 0.7, 1.0])
	var shade := GradientTexture2D.new()
	shade.gradient = gradient
	shade.fill_to = Vector2(0, 1)
	shade.width = 4
	var shadow := TextureRect.new()
	shadow.texture = shade
	shadow.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_art.add_child(shadow)
	for layer: Control in [back, picture, shadow]:
		layer.set_anchors_and_offsets_preset(PRESET_FULL_RECT)

	var box := VBoxContainer.new()
	_art.add_child(box)
	box.set_anchors_and_offsets_preset(PRESET_BOTTOM_WIDE)
	box.grow_vertical = GROW_DIRECTION_BEGIN
	box.offset_left = 70
	box.offset_right = -70
	box.offset_top = -44
	box.offset_bottom = -44
	box.add_child(Ui.label(title, 44, Ui.GOLD, true))
	box.add_child(Ui.paragraph(goal, 22, Ui.TEXT))
	if tip != "":
		box.add_child(Ui.paragraph("Consejo: " + tip, 17, Ui.MUTED))
	_bar.custom_minimum_size.y = 10
	_bar.show_percentage = false
	_bar.max_value = 1
	box.add_child(_bar)
	var line := HBoxContainer.new()
	_status.size_flags_horizontal = SIZE_EXPAND_FILL
	line.add_child(_status)
	line.add_child(_skip)
	box.add_child(line)


## Encima de la imagen, y debajo del telon.
func add_board(board: Control) -> void:
	_art.add_child(board)


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_curtain.color = Color(_color, 0)


## Tapa el mundo y enseña la ilustracion. Con await, vuelve cuando ya no se ve nada de debajo.
func open() -> void:
	await _fade_to(1)
	_art.visible = true
	_fade_to(0)


## Descubre el mundo y se borra.
func close() -> void:
	await _fade_to(1)
	_art.visible = false
	mouse_filter = MOUSE_FILTER_IGNORE
	await _fade_to(0)
	queue_free()


func show_progress(amount: float, text: String, can_skip: bool) -> void:
	_bar.value = amount
	_status.text = text
	_skip.text = "" if not can_skip else Gamepad.text("{a}: continuar") if Gamepad.active else "Espacio: continuar"


func _fade_to(alpha: float) -> void:
	var tween := create_tween()
	tween.tween_property(_curtain, "color:a", alpha, FADE)
	await tween.finished
