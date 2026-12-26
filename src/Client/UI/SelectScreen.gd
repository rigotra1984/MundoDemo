class_name SelectScreen
extends PadScreen
## Lista de personajes de la cuenta.

signal selected(c: CharacterData)
signal enter(c: CharacterData)
signal delete(c: CharacterData)
signal create
signal wardrobe(c: CharacterData)
signal back

var _list: Array[CharacterData]
var _current: CharacterData
var _confirm_delete := false
var _enter: Button
var _delete: Button
var _ability := Ui.paragraph("", 15, Ui.TEXT)
var _awards: int
var _news: PackedStringArray
var _error := Ui.label("", 16, Ui.DANGER)


## awards: cuantos premios tiene la cuenta; news, los nombres de los que aun no habia visto.
func _init(list: Array[CharacterData], current: CharacterData, awards: int, news: PackedStringArray) -> void:
	_awards = awards
	_news = news
	_list = list
	_current = current


func first_focus() -> Control:
	return _enter


func _ready() -> void:
	Ui.fill_screen(self)
	var box := Ui.panel(self, PRESET_CENTER_RIGHT, 300)
	box.add_child(Ui.label("Personajes", 26, Ui.GOLD, true))
	var group := ButtonGroup.new()
	for c in _list:
		var b := Ui.button("%s\n%s" % [c.name, CharacterOptions.CLASSES[c.kind].name], _select.bind(c))
		b.toggle_mode = true
		b.button_group = group
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.button_pressed = c == _current
		box.add_child(b)
	box.add_child(HSeparator.new())
	box.add_child(Ui.button("Vestuario  ·  %d de %d premios" % [_awards, Awards.ALL.size()], func() -> void: wardrobe.emit(_current)))
	if not _news.is_empty():
		var fresh := Ui.paragraph("¡Nuevo! " + ", ".join(_news), 15, Ui.GOLD)
		fresh.custom_minimum_size = Vector2(260, 0)
		box.add_child(fresh)
	var new_one := Ui.button("Crear personaje", create.emit)
	new_one.disabled = _list.size() >= Protocol.MAX_CHARACTERS_PER_ACCOUNT
	box.add_child(new_one)
	_delete = Ui.button("Borrar", _on_delete)
	box.add_child(_delete)
	box.add_child(Ui.button("Desconectar", back.emit))

	var bottom := VBoxContainer.new()
	add_child(bottom)
	_error.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	bottom.add_child(_error)
	_ability.custom_minimum_size = Vector2(380, 0)
	_ability.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_ability.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.75))
	_ability.add_theme_constant_override("outline_size", 6)
	bottom.add_child(_ability)
	_show_ability()
	_enter = Ui.button("Entrar al mundo", func() -> void: enter.emit(_current), true)
	bottom.add_child(_enter)
	Ui.place_bottom(bottom, 36)


func _select(c: CharacterData) -> void:
	_current = c
	_confirm_delete = false
	_delete.text = "Borrar"
	_show_ability()
	selected.emit(c)


func _show_ability() -> void:
	var a := Abilities.of(_current.kind)
	_ability.text = "%s: %s" % [a.name, a.text]


func _on_delete() -> void:
	if _confirm_delete:
		delete.emit(_current)
		return
	_confirm_delete = true
	_delete.text = "¿Seguro? Pulsa otra vez para borrar"


func show_error(text: String) -> void:
	_error.text = text
