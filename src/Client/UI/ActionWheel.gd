class_name ActionWheel
extends Control
## Rueda de acciones: se abre al mantener L1 (o Tab), se apunta con el stick derecho (o el raton) y, al soltar,
## se hace la accion senalada. Con el stick, la ultima senalada se conserva aunque vuelva al centro.

signal toggled(open: bool)
signal chosen(index: int)

const INNER := 60.0
const OUTER := 160.0
const MARGIN := Vector2(40, 84) # hasta el borde de la pantalla; debajo van las instrucciones y la ayuda
const BLUR := 13.0         # radio del desenfoque del fondo
const POP := 8.0           # lo que sobresale la accion senalada
const GAP := 0.015         # separacion entre porciones, en radianes
const STICK_MIN := 0.25    # look_stick va al cuadrado: medio recorrido
const MOUSE_MIN := 30.0
const BACK := Color(0.055, 0.07, 0.095, 0.3)
const PICKED := Color(0.62, 0.47, 0.18, 0.6)
const SHADOW := Color(0, 0, 0, 0.7) # el fondo se transparenta: el texto necesita borde

var _names: Array[String] = []
var _selected := -1
var _with_pad := false
var _glass := ColorRect.new()


func _init(names: Array[String]) -> void:
	_names = names


## Otras acciones, por ejemplo en una partida por equipos.
func set_names(names: Array[String]) -> void:
	if names != _names:
		close(false)
		_names = names


func _ready() -> void:
	Ui.fill_screen(self)
	var glass := ShaderMaterial.new()
	glass.shader = load("res://shaders/desenfoque.gdshader")
	_glass.material = glass
	_glass.show_behind_parent = true
	_glass.mouse_filter = MOUSE_FILTER_IGNORE
	_glass.size = Vector2.ONE * OUTER * 2
	add_child(_glass)
	resized.connect(_place_glass)
	_place_glass()
	visible = false


## Abajo a la derecha, para no tapar al personaje.
func _center() -> Vector2:
	return size - MARGIN - Vector2.ONE * OUTER


func _place_glass() -> void:
	_glass.position = _center() - Vector2.ONE * OUTER
	_glass.material.set_shader_parameter("spread", Vector2.ONE * BLUR / size.max(Vector2.ONE))


func open(with_pad: bool) -> void:
	if visible:
		return
	_with_pad = with_pad
	_selected = -1
	visible = true
	toggled.emit(true) # antes de mover el cursor: la camara puede tenerlo capturado
	if not with_pad:
		warp_mouse(_center())
	queue_redraw()


func close(run: bool) -> void:
	if not visible:
		return
	visible = false
	toggled.emit(false)
	if run and _selected >= 0:
		Sfx.play_ui("rueda_elegir", -8)
		chosen.emit(_selected)


func _notification(what: int) -> void:
	# Sin foco no llegaria el aviso de que se solto el boton.
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		close(false)


func _input(e: InputEvent) -> void:
	if not visible:
		return
	if e.is_action_released("wheel"):
		close(true)
	elif e.is_action_pressed("pad_back") or e.is_action_pressed("menu"):
		close(false)
	elif e.is_action_pressed("pad_recenter"):
		pass # es facil apretar el stick sin querer al apuntar
	else:
		return
	get_viewport().set_input_as_handled()


func _process(_delta: float) -> void:
	if not visible:
		return
	if _with_pad:
		var stick := Controls.look_stick()
		if stick.length() > STICK_MIN:
			_point(Vector2(stick.x, -stick.y))
	else:
		var mouse := get_local_mouse_position() - _center()
		if mouse.length() > MOUSE_MIN:
			_point(mouse)
		else:
			_select(-1)


## Direccion en pantalla (Y hacia abajo). La primera accion esta arriba y siguen en el sentido del reloj.
func _point(direction: Vector2) -> void:
	var angle := Vector2.UP.angle_to(direction)
	var step := TAU / _names.size()
	# Un poco de margen, para que no parpadee entre dos acciones justo en el borde.
	if _selected >= 0 and absf(angle_difference(angle, _selected * step)) < step * 0.56:
		return
	_select(posmod(roundi(angle / step), _names.size()))


func _select(index: int) -> void:
	if index != _selected:
		_selected = index
		if index >= 0:
			Sfx.play_ui("rueda_mover", -8)
		queue_redraw()


func _draw() -> void:
	var center := _center()
	var step := TAU / _names.size()
	for i in _names.size():
		var on := i == _selected
		var middle := i * step - PI / 2
		var outer := OUTER + (POP if on else 0.0)
		var shape := _slice(center, middle - step / 2 + GAP, middle + step / 2 - GAP, outer)
		draw_colored_polygon(shape, PICKED if on else BACK)
		if on:
			shape.append(shape[0])
			draw_polyline(shape, Ui.GOLD, 2.0, true)
		var at := center + Vector2.from_angle(middle) * (INNER + outer + 6) / 2
		_text(at, _names[i], 14, Color.WHITE if on else Ui.TEXT)
		if not _with_pad:
			_text(at + Vector2(0, 16), str(i + 1), 11, Ui.TEXT)

	draw_circle(center, INNER - 5, BACK)
	_text(center, _names[_selected] if _selected >= 0 else "Acciones", 15, Ui.GOLD, Ui.title_font())
	var how := "Suelta para hacerlo" if _selected >= 0 else ("Stick derecho para elegir" if _with_pad else "Mueve el ratón para elegir")
	_text(center + Vector2(0, OUTER + 20), "%s · %s cancelar" % [how, Gamepad.text("{b}") if _with_pad else "Esc"], 13, Ui.TEXT)


static func _slice(center: Vector2, from: float, to: float, outer: float) -> PackedVector2Array:
	const STEPS := 12
	var points := PackedVector2Array()
	for i in STEPS + 1:
		points.append(center + Vector2.from_angle(lerpf(from, to, i / float(STEPS))) * outer)
	for i in STEPS + 1:
		points.append(center + Vector2.from_angle(lerpf(to, from, i / float(STEPS))) * INNER)
	return points


## Texto centrado en un punto.
func _text(at: Vector2, text: String, font_size: int, color: Color, font := get_theme_default_font()) -> void:
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var baseline := (font.get_ascent(font_size) - font.get_descent(font_size)) / 2
	var start := at + Vector2(-width / 2, baseline)
	draw_string_outline(font, start, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 4, SHADOW)
	draw_string(font, start, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)
