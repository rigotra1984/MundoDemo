class_name OnScreenKeyboard
extends Control
## Teclado en pantalla para escribir con el mando. Escribe directamente en el campo.

const LETTERS := ["qwertyuiop", "asdfghjklñ", "zxcvbnmáéíóú"]
const ADDRESS := ["1234567890", "qwertyuiop", "asdfghjkl-", "zxcvbnm.:"]

var _field: LineEdit
var _is_address: bool
var _text := Ui.label("", 24, Ui.GOLD)
var _letters: Array[Button] = []
var _upper := false


func _init(field: LineEdit) -> void:
	_field = field
	_is_address = field.virtual_keyboard_type == LineEdit.KEYBOARD_TYPE_URL


func _ready() -> void:
	Ui.fill_screen(self)
	var shade := ColorRect.new() # tambien tapa el raton
	shade.color = Color(0, 0, 0, 0.55)
	add_child(shade)
	shade.set_anchors_and_offsets_preset(PRESET_FULL_RECT)

	var box := Ui.panel(self, PRESET_CENTER, 620)
	box.add_child(Ui.label(_field.placeholder_text, 15, Ui.MUTED))
	_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_text)

	var rows: Array[HBoxContainer] = []
	for keys: String in ADDRESS if _is_address else LETTERS:
		var row := _row(box, rows)
		for k in keys:
			var b := _key(row, k, Callable())
			b.pressed.connect(func() -> void: _type(b.text))
			_letters.append(b)
	var last := _row(box, rows)
	if not _is_address:
		_key(last, "Mayúsculas", _toggle_case)
	_key(last, "Borrar", _erase)
	_key(last, "Listo", _close)
	_link_focus(rows)

	box.add_child(Ui.label(Gamepad.text("{a} escribir   {x} borrar   %s{start} listo" % ("" if _is_address else "{y} mayúsculas   ")), 14, Ui.MUTED))
	_refresh()
	_letters[0].grab_focus()


static func _row(box: Container, rows: Array[HBoxContainer]) -> HBoxContainer:
	var row := HBoxContainer.new()
	box.add_child(row)
	rows.append(row)
	return row


static func _key(row: Container, text: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = text
	if action.is_valid():
		b.pressed.connect(action)
	b.size_flags_horizontal = SIZE_EXPAND_FILL
	b.custom_minimum_size = Vector2(44, 44)
	row.add_child(b)
	return b


# El foco da la vuelta en los bordes: asi no se escapa a la pantalla de detras.
static func _link_focus(rows: Array[HBoxContainer]) -> void:
	for r in rows.size():
		var count := rows[r].get_child_count()
		for c in count:
			var b: Button = rows[r].get_child(c)
			b.focus_neighbor_left = rows[r].get_child(posmod(c - 1, count)).get_path()
			b.focus_previous = b.focus_neighbor_left
			b.focus_neighbor_right = rows[r].get_child((c + 1) % count).get_path()
			b.focus_next = b.focus_neighbor_right
			b.focus_neighbor_top = _nearest(rows[posmod(r - 1, rows.size())], c, count)
			b.focus_neighbor_bottom = _nearest(rows[(r + 1) % rows.size()], c, count)


static func _nearest(other: HBoxContainer, c: int, count: int) -> NodePath:
	return other.get_child(int((c + 0.5) * other.get_child_count() / count)).get_path()


func _input(e: InputEvent) -> void:
	if e is not InputEventJoypadButton or not e.pressed:
		return
	match e.button_index:
		JOY_BUTTON_X: _erase()
		JOY_BUTTON_Y when not _is_address: _toggle_case()
		JOY_BUTTON_B, JOY_BUTTON_START: _close()
		_: return
	get_viewport().set_input_as_handled()


func _type(key: String) -> void:
	if _field.max_length > 0 and _field.text.length() >= _field.max_length:
		return
	_field.text += key
	_refresh()


func _erase() -> void:
	_field.text = _field.text.left(-1) if _field.text.length() > 0 else ""
	_refresh()


func _toggle_case() -> void:
	_set_case(not _upper)


func _set_case(upper: bool) -> void:
	_upper = upper
	for b in _letters:
		b.text = b.text.to_upper() if upper else b.text.to_lower()


func _refresh() -> void:
	_text.text = _field.text + "_"
	_set_case(not _is_address and _field.text == "") # los nombres empiezan con mayuscula


func _close() -> void:
	_field.caret_column = _field.text.length()
	var next := _field.find_next_valid_focus() # el boton que viene despues del campo
	(next if next else _field).grab_focus()
	queue_free()
