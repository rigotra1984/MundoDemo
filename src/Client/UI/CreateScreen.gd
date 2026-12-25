class_name CreateScreen
extends PadScreen
## Creador de personajes. Cada cambio avisa con changed para redibujar el modelo.

signal changed(c: CharacterData)
signal create(c: CharacterData)
signal back

const STATES := ["normal", "hover", "pressed"]

var data := CharacterData.new()

var _can_go_back: bool
var _name := LineEdit.new()
var _error := Ui.label("", 16, Ui.DANGER)
var _description := Ui.paragraph("", 14, Ui.MUTED)
var _ability_name := Ui.label("", 17, Ui.GOLD)
var _ability_text := Ui.paragraph("", 14, Ui.TEXT)
var _swatches := {} # campo de CharacterData ("skin", "hair", "cloth") -> estilo de cada muestra
var _gear := CheckButton.new()
var _first_class: Button


func _init(can_go_back: bool) -> void:
	_can_go_back = can_go_back
	_pick_class(randi() % CharacterOptions.CLASSES.size())
	data.skin = randi() % 6


func first_focus() -> Control:
	return _first_class


func _pick_class(i: int) -> void:
	data.kind = i
	data.cloth = CharacterOptions.CLASSES[i].default_cloth
	data.hair = CharacterOptions.CLASSES[i].default_hair


func _ready() -> void:
	Ui.fill_screen(self)

	var left := Ui.panel(self, PRESET_CENTER_LEFT, 270)
	left.add_child(Ui.label("Clase", 26, Ui.GOLD, true))
	var group := ButtonGroup.new()
	for i in CharacterOptions.CLASSES.size():
		var b := Ui.button(CharacterOptions.CLASSES[i].name, func() -> void:
			_pick_class(i)
			_refresh())
		b.toggle_mode = true
		b.button_group = group
		b.button_pressed = data.kind == i
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		left.add_child(b)
		if data.kind == i:
			_first_class = b
	_description.custom_minimum_size = Vector2(230, 64)
	left.add_child(_description)
	left.add_child(_ability_name)
	_ability_text.custom_minimum_size = Vector2(230, 84)
	left.add_child(_ability_text)

	var right := Ui.panel(self, PRESET_CENTER_RIGHT, 300)
	right.add_child(Ui.label("Apariencia", 26, Ui.GOLD, true))
	_add_swatches(right, "Piel", CharacterOptions.SKINS, "skin")
	_add_swatches(right, "Pelo", CharacterOptions.HAIRS, "hair")
	_add_swatches(right, "Ropa", CharacterOptions.CLOTHS, "cloth")
	right.add_child(Ui.label("Altura", 15, Ui.MUTED))
	right.add_child(Ui.slider(0.9, 1.1, 0.01, 1, _set_field.bind("height")))
	var cape := CheckButton.new()
	cape.text = "Capa"
	cape.button_pressed = data.cape
	cape.toggled.connect(_set_field.bind("cape"))
	right.add_child(cape)
	_gear.button_pressed = data.head_gear
	_gear.toggled.connect(_set_field.bind("head_gear"))
	right.add_child(_gear)

	var bottom := VBoxContainer.new()
	bottom.custom_minimum_size = Vector2(300, 0)
	add_child(bottom)
	_error.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	bottom.add_child(_error)
	_name.placeholder_text = "Nombre"
	_name.max_length = 14
	_name.alignment = HORIZONTAL_ALIGNMENT_CENTER
	_name.text_submitted.connect(func(_text: String) -> void: _submit())
	bottom.add_child(_name)
	bottom.add_child(Ui.button("Crear personaje", _submit, true))
	if _can_go_back:
		bottom.add_child(Ui.button("Volver", back.emit))
	Ui.place_bottom(bottom, 30)
	if not Gamepad.active:
		_name.grab_focus()
	_refresh()


func _set_field(value: Variant, field: String) -> void:
	data.set(field, value)
	_refresh()


func _submit() -> void:
	data.name = _name.text.strip_edges()
	var error := CharacterData.validate_name(data.name)
	show_error(error)
	if error == "":
		create.emit(data)


func _add_swatches(parent: Container, title: String, colors: Array[Color], field: String) -> void:
	parent.add_child(Ui.label(title, 15, Ui.MUTED))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 5)
	_swatches[field] = []
	for i in colors.size():
		var b := Button.new()
		b.custom_minimum_size = Vector2(30, 30)
		b.tooltip_text = "%s %d" % [title, i + 1]
		var style := StyleBoxFlat.new()
		style.bg_color = colors[i]
		style.border_color = Color.WHITE
		style.set_corner_radius_all(4)
		for state: String in STATES:
			b.add_theme_stylebox_override(state, style)
		b.pressed.connect(_set_field.bind(i, field))
		row.add_child(b)
		_swatches[field].append(style)
	parent.add_child(row)


func _refresh() -> void:
	var info: Dictionary = CharacterOptions.CLASSES[data.kind]
	_description.text = info.description
	_ability_name.text = Abilities.of(data.kind).name
	_ability_text.text = Abilities.of(data.kind).text
	_gear.visible = info.gear != ""
	_gear.text = info.gear
	for field: String in _swatches:
		for i: int in _swatches[field].size():
			_swatches[field][i].set_border_width_all(3 if data.get(field) == i else 0)
	changed.emit(data)


func show_error(text: String) -> void:
	_error.text = text
