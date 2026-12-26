class_name CupBoard
extends PanelContainer
## La clasificacion de la Copa entre ronda y ronda: quien sigue, quien no y lo que viene. Va dentro de la pantalla de
## carga del mapa siguiente.

var _title := Ui.label("", 26, Ui.GOLD, true)
var _rule := Ui.label("", 17, Ui.TEXT)
var _table := GridContainer.new()
var _foot := Ui.label("", 18, Ui.GOLD)


func _ready() -> void:
	theme = Ui.theme()
	mouse_filter = MOUSE_FILTER_IGNORE
	custom_minimum_size.x = 460
	set_anchors_and_offsets_preset(PRESET_CENTER_TOP, PRESET_MODE_MINSIZE, 40)
	grow_horizontal = GROW_DIRECTION_BOTH
	var box := VBoxContainer.new()
	add_child(box)
	_table.columns = 3
	_table.add_theme_constant_override("h_separation", 26)
	_table.size_flags_horizontal = SIZE_SHRINK_CENTER
	for n: Control in [_title, _rule, _table, _foot]:
		box.add_child(n)
	for l: Label in [_title, _rule, _foot]:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER


func refresh(view: CupView, me: int) -> void:
	var plan: Dictionary = CupPlan.ROUNDS[view.number]
	_title.text = plan.title
	_rule.text = plan.rule
	for n in _table.get_children():
		n.free()
	for r: Array in view.rows:
		var out: bool = r[3] >= 0
		var color := Ui.GOLD if r[1] == me else Ui.MUTED if out else Ui.TEXT
		var fate := "" if view.number == 0 else "Pasa" if not out else "Eliminado" if r[3] == view.number - 1 else "Cayó antes"
		# La marca dice lo mismo que el color.
		for text: String in ["%d.º" % r[4] if r[4] > 0 else "", ("> " if r[0] == view.bet else "") + r[2], fate]:
			_table.add_child(Ui.label(text, 17, color))
	var pad := Gamepad.active
	if view.can_bet(me):
		_foot.text = "%s\n%s: %s · %s: salir al valle" % ["Has caído. Te quedas a mirar: ¿quién quedará primero?" if view.bet < 0 else "Apuestas por %s" % view.bet_name(),
			Gamepad.text("{x}") if pad else "F", "apostar" if view.bet < 0 else "cambiar", Gamepad.text("{b}") if pad else "Esc"]
	elif view.number == 0:
		_foot.text = "Ocho empiezan, uno gana"
	else:
		_foot.text = "¡Sigues en la Copa!"
