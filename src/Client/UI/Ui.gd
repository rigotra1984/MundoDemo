class_name Ui
## Estilo comun de la interfaz y atajos para construirla.

const GOLD := Color("e8c46a")
const TEXT := Color("ece4d2")
const MUTED := Color("a9a291")
const DANGER := Color("ff9c86")
const EDGE := Color("5d4d2c")

static var _theme: Theme
static var _title: FontFile


static func title_font() -> FontFile:
	if not _title:
		_title = load("res://assets/fuentes/Cinzel.ttf")
	return _title


static func theme() -> Theme:
	if not _theme:
		_theme = _build()
	return _theme


static func _style(bg: Color, border: Color, margin := 10, width := 1) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(width)
	s.set_corner_radius_all(4)
	s.content_margin_left = margin + 4
	s.content_margin_right = margin + 4
	s.content_margin_top = margin
	s.content_margin_bottom = margin
	return s


static func _build() -> Theme:
	var t := Theme.new()
	t.default_font_size = 16
	t.set_stylebox("panel", "PanelContainer", _style(Color(0.055, 0.07, 0.095, 0.86), EDGE, 16))
	t.set_color("font_color", "Label", TEXT)
	t.set_stylebox("normal", "Button", _style(Color("28231a"), EDGE, 7))
	t.set_stylebox("hover", "Button", _style(Color("3d3421"), GOLD, 7))
	t.set_stylebox("pressed", "Button", _style(Color("5a4724"), GOLD, 7))
	t.set_stylebox("hover_pressed", "Button", _style(Color("6a542b"), GOLD, 7))
	t.set_stylebox("disabled", "Button", _style(Color("1d1b18"), Color("35322c"), 7))
	t.set_stylebox("focus", "Button", _style(Color.TRANSPARENT, GOLD, 7, 2))
	t.set_color("font_color", "Button", TEXT)
	t.set_color("font_hover_color", "Button", Color.WHITE)
	t.set_color("font_pressed_color", "Button", Color.WHITE)
	t.set_color("font_disabled_color", "Button", Color("6f6a5f"))
	t.set_stylebox("normal", "LineEdit", _style(Color("12161d"), EDGE, 8))
	t.set_stylebox("focus", "LineEdit", _style(Color.TRANSPARENT, GOLD, 8))
	t.set_color("font_color", "LineEdit", TEXT)
	# Con el mando hay que ver cuando el deslizador tiene el foco.
	var grabbed := StyleBoxFlat.new()
	grabbed.bg_color = GOLD
	grabbed.content_margin_top = 4
	grabbed.content_margin_bottom = 4
	t.set_stylebox("grabber_area_highlight", "HSlider", grabbed)
	t.set_constant("separation", "VBoxContainer", 8)
	t.set_constant("separation", "HBoxContainer", 8)
	return t


static func label(text: String, size := 16, color := TEXT, title := false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	if title:
		l.add_theme_font_override("font", title_font())
	return l


## Texto que ocupa varias lineas si no cabe.
static func paragraph(text: String, size: int, color: Color) -> Label:
	var l := label(text, size, color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


static func button(text: String, on_press: Callable, big := false) -> Button:
	var b := Button.new()
	b.text = text
	if big:
		b.custom_minimum_size = Vector2(240, 52)
		b.add_theme_font_override("font", title_font())
		b.add_theme_font_size_override("font_size", 21)
		b.add_theme_color_override("font_color", GOLD)
	b.pressed.connect(on_press)
	return b


static func slider(from: float, to: float, step: float, value: float, on_change: Callable) -> HSlider:
	var s := HSlider.new()
	s.min_value = from
	s.max_value = to
	s.step = step
	s.value = value
	s.custom_minimum_size = Vector2(0, 24)
	s.value_changed.connect(on_change)
	return s


## Una fila de colores para elegir uno; el elegido lleva borde. on_pick recibe su posicion.
static func swatches(title: String, colors: Array[Color], current: int, on_pick: Callable) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 5)
	for i in colors.size():
		var b := Button.new()
		b.custom_minimum_size = Vector2(30, 30)
		b.tooltip_text = "%s %d" % [title, i + 1]
		var style := StyleBoxFlat.new()
		style.bg_color = colors[i]
		style.border_color = Color.WHITE
		style.set_corner_radius_all(4)
		for state: String in ["normal", "hover", "pressed"]:
			b.add_theme_stylebox_override(state, style)
		b.pressed.connect(func() -> void:
			mark_swatch(row, i)
			on_pick.call(i))
		row.add_child(b)
	mark_swatch(row, current)
	return row


static func mark_swatch(row: HBoxContainer, current: int) -> void:
	for b: Button in row.get_children():
		(b.get_theme_stylebox("normal") as StyleBoxFlat).set_border_width_all(3 if b.get_index() == current else 0)


## Panel con una columna dentro, anclado a un lado de la pantalla.
static func panel(parent: Control, anchor: Control.LayoutPreset, width: float, margin := 28) -> VBoxContainer:
	var p := PanelContainer.new()
	p.custom_minimum_size = Vector2(width, 0)
	parent.add_child(p)
	p.set_anchors_and_offsets_preset(anchor, Control.PRESET_MODE_MINSIZE, margin)
	# Al crecer, que lo haga hacia dentro de la pantalla.
	match anchor:
		Control.PRESET_TOP_RIGHT, Control.PRESET_CENTER_RIGHT: p.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		Control.PRESET_CENTER: p.grow_horizontal = Control.GROW_DIRECTION_BOTH
	match anchor:
		Control.PRESET_CENTER, Control.PRESET_CENTER_LEFT, Control.PRESET_CENTER_RIGHT: p.grow_vertical = Control.GROW_DIRECTION_BOTH
	var box := VBoxContainer.new()
	p.add_child(box)
	return box


## Columna sin fondo en el centro de abajo. Llamar a place_bottom cuando ya tenga todo dentro.
static func place_bottom(c: Control, margin: int) -> void:
	c.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE, margin)
	c.grow_horizontal = Control.GROW_DIRECTION_BOTH
	c.grow_vertical = Control.GROW_DIRECTION_BEGIN


## Capa a pantalla completa que deja pasar el raton al mundo.
static func fill_screen(c: Control) -> void:
	c.theme = theme()
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
