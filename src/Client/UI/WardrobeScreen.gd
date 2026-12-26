class_name WardrobeScreen
extends PadScreen
## El vestuario: cambia el aspecto de un personaje que ya existe. Lo que aun no se ha ganado tambien se ve, se prueba en
## el muñeco y dice como se consigue, pero no se guarda. Lo que es de cada uno lo decide el servidor.

signal changed(c: CharacterData)
signal gesture(anim: int)
## Que se vea la espalda, donde va la capa, o la cara.
signal turned(back: bool)
signal save(c: CharacterData)
signal back

const TABS := ["Aspecto", "Colores", "Capas", "Gestos", "Títulos"]
const LOCKED := Color("8d8778")

var _before: CharacterData # como esta guardado
var _data: CharacterData   # como se ve en el muñeco
var _owned: Array
var _counts: Dictionary
var _tab := 0
var _picked := -1          # el gesto de fuera de la rueda que se esta mirando
var _tabs: Array[Button] = []
var _save: Button
var _content := VBoxContainer.new()
var _about := Ui.paragraph("", 16, Ui.TEXT)
var _error := Ui.label("", 16, Ui.DANGER)


func _init(c: CharacterData, owned: Array, counts: Dictionary) -> void:
	_before = c
	_data = CharacterData.from_dict(c.to_dict())
	_owned = owned
	_counts = counts


func first_focus() -> Control:
	return _tabs[_tab]


func _ready() -> void:
	Ui.fill_screen(self)
	var left := Ui.panel(self, PRESET_CENTER_LEFT, 240)
	left.add_child(Ui.label("Vestuario", 26, Ui.GOLD, true))
	left.add_child(Ui.label("%s · %s" % [_before.name, CharacterOptions.CLASSES[_before.kind].name], 16, Ui.MUTED))
	left.add_child(Ui.label("Premios: %d de %d" % [Awards.ALL.filter(func(a: Dictionary) -> bool: return _owned.has(a.id)).size(), Awards.ALL.size()], 16))
	var group := ButtonGroup.new()
	for i in TABS.size():
		var b := Ui.button(TABS[i], func() -> void:
			_tab = i
			_picked = -1
			_about.text = ""
			_fill()
			turned.emit(TABS[i] == "Capas"))
		b.toggle_mode = true
		b.button_group = group
		b.button_pressed = i == _tab
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		left.add_child(b)
		_tabs.append(b)
	Ui.panel(self, PRESET_CENTER_RIGHT, 330).add_child(_content)

	var bottom := VBoxContainer.new()
	bottom.custom_minimum_size = Vector2(380, 0)
	add_child(bottom)
	for l: Label in [_error, _about]:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.75))
		l.add_theme_constant_override("outline_size", 6)
		bottom.add_child(l)
	_about.custom_minimum_size = Vector2(380, 66)
	_save = Ui.button("Guardar", func() -> void: save.emit(wearable()), true)
	bottom.add_child(_save)
	bottom.add_child(Ui.button("Volver", back.emit))
	Ui.place_bottom(bottom, 30)
	_fill()
	changed.emit(_data)


## Lo que se ve, sin lo que aun no es tuyo.
func wearable() -> CharacterData:
	var c := CharacterData.from_dict(_data.to_dict())
	Awards.strip(c, _before, _owned)
	return c


func show_error(text: String) -> void:
	_error.text = text


func _set_field(value: Variant, field: String) -> void:
	_data.set(field, value)
	_error.text = ""
	changed.emit(_data)


# ---------- Pestañas ----------

func _fill() -> void:
	for n in _content.get_children():
		_content.remove_child(n)
		n.queue_free()
	_content.add_child(Ui.label(TABS[_tab], 24, Ui.GOLD, true))
	match _tab:
		0: _fill_look()
		1: _fill_colors()
		2: _fill_capes()
		3: _fill_emotes()
		4: _fill_titles()
	_link_focus()


## Con el mando, de las pestañas a la columna de la derecha y vuelta: solo, Godot se iria a los botones de abajo.
func _link_focus() -> void:
	var rows: Array[Control] = []
	for n in _content.get_children():
		if n is Container:
			for c: Control in n.get_children():
				if c.get_index() % (n.columns if n is GridContainer else 99) == 0:
					rows.append(c)
		elif n is Control and n.focus_mode == FOCUS_ALL:
			rows.append(n)
	for t in _tabs:
		t.focus_neighbor_right = t.get_path_to(rows[0])
	for r in rows:
		if r is not HSlider: # a este, izquierda y derecha lo mueven
			r.focus_neighbor_left = r.get_path_to(_tabs[_tab])
	rows[-1].focus_neighbor_bottom = rows[-1].get_path_to(_save)


func _fill_look() -> void:
	_add_swatches("Piel", CharacterOptions.SKINS, "skin")
	_add_swatches("Pelo", CharacterOptions.HAIRS, "hair")
	_content.add_child(Ui.label("Altura", 15, Ui.MUTED))
	_content.add_child(Ui.slider(0.9, 1.1, 0.01, _data.height, _set_field.bind("height")))
	var gear: String = CharacterOptions.CLASSES[_data.kind].gear
	if gear != "":
		_content.add_child(_switch(gear, _data.head_gear, "head_gear"))
	_content.add_child(_switch("Capa", _data.cape, "cape"))


func _fill_colors() -> void:
	_add_swatches("De todos", CharacterOptions.CLOTHS.slice(0, CharacterOptions.FREE_CLOTHS), "cloth")
	_content.add_child(Ui.label("Premios", 15, Ui.MUTED))
	var group := ButtonGroup.new()
	for a in Awards.of_type(Awards.Type.COLOR):
		var b := _award_button(a, group, _data.cloth == a.look, _set_field.bind(a.look, "cloth"))
		b.icon = _swatch_icon(CharacterOptions.CLOTHS[a.look])


func _fill_capes() -> void:
	var group := ButtonGroup.new()
	var wear := func(style: int) -> void:
		_data.cape = style >= 0
		_set_field(maxi(0, style), "cape_style")
	_plain_button("Sin capa", group, not _data.cape, wear.bind(-1))
	_plain_button("Del color de la ropa", group, _data.cape and _data.cape_style == 0, wear.bind(0))
	for a in Awards.of_type(Awards.Type.CAPE):
		_award_button(a, group, _data.cape and _data.cape_style == a.look, wear.bind(a.look))


func _fill_titles() -> void:
	var group := ButtonGroup.new()
	_plain_button("Sin título", group, _data.title == "", _set_field.bind("", "title"))
	for a in Awards.of_type(Awards.Type.TITLE):
		# Un secreto no se puede probar: su nombre ya lo diria.
		var hidden: bool = a.get("secret", false) and not _owned.has(a.id)
		_award_button(a, group, _data.title == a.id, _set_field.bind("" if hidden else a.id, "title"))


## Los ocho de la rueda y, debajo, los que se han quedado fuera. Se elige uno de fuera y despues su sitio.
func _fill_emotes() -> void:
	_content.add_child(Ui.label("En la rueda", 15, Ui.MUTED))
	var grid := GridContainer.new()
	grid.columns = 2
	for i in Emotes.CARRIED:
		var e: Array = Emotes.ALL[_data.emotes[i]]
		var b := Ui.button("%d. %s" % [i + 1, e[0]], _on_slot.bind(i))
		b.custom_minimum_size = Vector2(160, 0)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		grid.add_child(b)
	_content.add_child(grid)
	_content.add_child(Ui.label("Fuera de la rueda", 15, Ui.MUTED))
	var group := ButtonGroup.new()
	for i in Emotes.ALL.size():
		if _data.emotes.has(i):
			continue
		var look := func() -> void:
			_picked = i
			gesture.emit(Emotes.ALL[i][1])
		var id := Awards.needed(Awards.Type.EMOTE, i)
		if id == "":
			_plain_button(Emotes.ALL[i][0], group, _picked == i, func() -> void:
				look.call()
				_about.text = "Elige qué número de la rueda le das.")
		else:
			var b := _award_button(Awards.find(id), group, _picked == i, look)
			if _owned.has(id):
				b.pressed.connect(func() -> void: _about.text = "Elige qué número de la rueda le das.")


func _on_slot(i: int) -> void:
	if _picked < 0 or not Awards.can_use(Awards.Type.EMOTE, _picked, _owned):
		gesture.emit(Emotes.ALL[_data.emotes[i]][1])
		return
	_data.emotes[i] = _picked
	_picked = -1
	_about.text = ""
	_error.text = ""
	gesture.emit(Emotes.ALL[_data.emotes[i]][1])
	_fill()
	_first_slot(i)


## Se han vuelto a crear los botones: el mando sigue en el mismo sitio.
func _first_slot(i: int) -> void:
	for n in _content.get_children():
		if n is GridContainer:
			n.get_child(i).grab_focus()


# ---------- Piezas ----------

func _plain_button(text: String, group: ButtonGroup, on: bool, action: Callable) -> Button:
	var b := Ui.button(text, func() -> void:
		_about.text = ""
		action.call())
	b.toggle_mode = true
	b.button_group = group
	b.button_pressed = on
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_content.add_child(b)
	return b


func _award_button(a: Dictionary, group: ButtonGroup, on: bool, action: Callable) -> Button:
	var mine := _owned.has(a.id)
	var b := _plain_button(Awards.shown_name(a, _owned) + ("" if mine else "  ·  por ganar"), group, on, func() -> void:
		action.call()
		_about.text = Awards.shown_goal(a, _owned, _counts) + ("" if mine else "\nPuedes probarlo, pero no guardarlo hasta ganarlo." if not a.get("secret", false) else ""))
	if not mine:
		for state: String in ["font_color", "font_hover_color", "font_pressed_color"]:
			b.add_theme_color_override(state, LOCKED)
	return b


func _switch(text: String, on: bool, field: String) -> CheckButton:
	var b := CheckButton.new()
	b.text = text
	b.button_pressed = on
	b.toggled.connect(_set_field.bind(field))
	return b


func _add_swatches(title: String, colors: Array[Color], field: String) -> void:
	_content.add_child(Ui.label(title, 15, Ui.MUTED))
	_content.add_child(Ui.swatches(title, colors, _data.get(field), _set_field.bind(field)))


static func _swatch_icon(color: Color) -> Texture2D:
	var image := Image.create(20, 20, false, Image.FORMAT_RGB8)
	image.fill(color)
	return ImageTexture.create_from_image(image)
