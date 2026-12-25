class_name ConnectScreen
extends PadScreen
## Primera pantalla: jugar aqui o conectarse a un servidor.

signal join(address: String)
signal host

var _address := LineEdit.new()
var _status := Ui.paragraph("", 15, Ui.DANGER)
var _buttons: Array[Button] = []


func _init(address: String) -> void:
	_address.text = address
	_address.placeholder_text = "IP del servidor"
	_address.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_URL


func first_focus() -> Control:
	return _buttons[0]


func _ready() -> void:
	Ui.fill_screen(self)
	var box := Ui.panel(self, PRESET_CENTER, 420)
	var title := Ui.label("Valle del Lago", 40, Ui.GOLD, true)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)
	_buttons.append(Ui.button("Jugar en este equipo", host.emit, true))
	box.add_child(_buttons[0])
	box.add_child(Ui.paragraph("Arranca un servidor local y entra. Otros en tu red pueden unirse con tu IP.", 14, Ui.MUTED))
	box.add_child(HSeparator.new())
	box.add_child(Ui.label("Unirse a un servidor"))
	var row := HBoxContainer.new()
	_address.size_flags_horizontal = SIZE_EXPAND_FILL
	_address.text_submitted.connect(join.emit)
	row.add_child(_address)
	_buttons.append(Ui.button("Conectar", func() -> void: join.emit(_address.text)))
	row.add_child(_buttons[1])
	box.add_child(row)
	box.add_child(_status)


func set_status(text: String, busy: bool) -> void:
	_status.text = text
	_status.add_theme_color_override("font_color", Ui.MUTED if busy else Ui.DANGER)
	for b in _buttons:
		b.disabled = busy
