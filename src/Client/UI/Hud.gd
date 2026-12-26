class_name Hud
extends PadScreen
## Lo que se ve mientras juegas.

signal leave
signal resume
signal quit
signal emote(index: int)
signal wheel_toggled(open: bool)
signal volume_changed(volume: float)
signal race_return
signal race_quit
signal rematch
signal queue_left
signal match_chosen(door: String, kind: NetApi.Join, bots: int, level: int, teams: bool)
signal match_cancelled

const Anim := PlayerMotor.Anim

const HELP_MSEC := 10000 # la ayuda se ve al entrar y, despues, solo con el menu abierto
const HELP_PAD := "Stick izquierdo moverse   Stick derecho cámara   {a} saltar o subir   {b} bucear   {y} entrar a tu partida   En la arena: {x} empujar (mantener carga), {y} esquivar, {rb} + {x} habilidad   Con la bandera o una gallina: {b} soltarla   En el gallinero: un toque de {x}, cogerla   {lb} acciones   {lt} {rt} zoom   {rs} centrar cámara   {start} menú"
const HELP_KEYS := "W S caminar   A D girar   Q E de lado   Espacio saltar o subir   X bucear   G entrar a tu partida   En la arena: F empujar (mantener carga), R esquivar, G habilidad   Con la bandera o una gallina: X soltarla   En el gallinero: un toque de F, cogerla   Shift paso lento   Botón derecho girar con el ratón   Rueda zoom   Tab acciones   Esc menú"

var _me: CharacterData
var _state := Ui.label("", 15, Ui.MUTED)
var _net := Ui.label("", 14, Ui.MUTED)
var _help := Ui.paragraph("", 14, Ui.TEXT)
var _underwater := ColorRect.new()
var _menu: Control
var _resume: Button
var _wheel: ActionWheel
var _prizes: Array[Dictionary] = [] # los que faltan por enseñar
var _compass := FlagCompass.new()
var _zones := ZoneIcons.new()
var _fallen := CaveCompass.new()
var _race := VBoxContainer.new()
var _timer := Ui.label("", 34, Ui.GOLD, true)
var _point := Ui.label("", 16, Ui.TEXT)
var _place := Ui.label("", 26, Ui.TEXT, true)
var _hint := Ui.label("", 18, Ui.TEXT)
var _countdown := Ui.label("", 120, Ui.GOLD, true)
var _go_until := 0
var _moves := HBoxContainer.new() # recargas de empujar, esquivar y la habilidad
var _push_bar: ProgressBar
var _dodge_bar: ProgressBar
var _ability: AbilityIcon
var _ability_text: Label
var _race_buttons: Array[Button] = [] # en el menu, solo corriendo
var _result: Control
var _again: Button
var _leave_result: Button
var _cup: CupView          # si estas en una
var _result_lines: Array[Label] = []
var _wait := ""            # texto bajo el resultado; %d son los segundos que quedan
var _wait_until := 0
var _table := GridContainer.new()
var _hens: HenView         # mientras se ve su resultado: el recuento sale poco a poco
var _grabs := false        # empujar tambien coge
var _panel: MatchPanel
var _queue := Ui.label("", 16, Ui.TEXT)
var _queue_text := ""
var _queue_until := 0      # 0: no se sabe cuando
var _leave_queue: Button
var _invite := Ui.label("", 24, Ui.GOLD, true)
var _invite_title := ""
var _invite_until := 0
var _notice := Ui.label("", 22, Ui.TEXT, true)
var _notice_until := 0
var _messages := VBoxContainer.new()
var _portals := Ui.label("", 15, Ui.TEXT)
var _help_until := Time.get_ticks_msec() + HELP_MSEC


func _init(me: CharacterData) -> void:
	_me = me


func first_focus() -> Control:
	if _panel:
		return _panel.first_focus()
	if result_open():
		return _again if not _mid_cup() else null
	return _resume if menu_open() else null


func _ready() -> void:
	Ui.fill_screen(self)
	_underwater.color = Color(0.03, 0.25, 0.36, 0.45)
	_underwater.visible = false
	_underwater.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(_underwater)
	_underwater.set_anchors_and_offsets_preset(PRESET_FULL_RECT)

	var me := Ui.panel(self, PRESET_TOP_LEFT, 210, 18)
	me.add_child(Ui.label(_me.name, 21, Ui.GOLD, true))
	me.add_child(_state)
	Ui.panel(self, PRESET_TOP_RIGHT, 190, 18).add_child(_net)

	_help.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
	_help.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_help.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	add_child(_help)
	_help.set_anchors_preset(PRESET_BOTTOM_WIDE)
	_help.offset_left = 20
	_help.offset_right = -20
	_help.offset_top = -52
	_help.offset_bottom = -10

	_wheel = ActionWheel.new(_actions([]))
	add_child(_compass)
	_compass.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(_zones)
	_zones.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(_fallen)
	_fallen.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_wheel.toggled.connect(wheel_toggled.emit)
	_wheel.chosen.connect(emote.emit)
	add_child(_wheel)

	_build_race()
	var menu := Ui.panel(self, PRESET_CENTER, 280)
	_menu = menu.get_parent()
	_resume = Ui.button("Seguir jugando", resume.emit, true)
	menu.add_child(_resume)
	_leave_queue = Ui.button("Dejar de esperar la partida", queue_left.emit)
	_leave_queue.visible = false
	menu.add_child(_leave_queue)
	_race_buttons = [Ui.button("Volver al punto de control", race_return.emit), Ui.button("Abandonar la partida", race_quit.emit)]
	for b in _race_buttons:
		b.visible = false
		menu.add_child(b)
	menu.add_child(Ui.label("Volumen", 15, Ui.MUTED))
	menu.add_child(Ui.slider(0, 1, 0.05, Sfx.get_volume(), volume_changed.emit))
	menu.add_child(Ui.label("Portales", 15, Ui.MUTED))
	menu.add_child(_portals)
	menu.add_child(Ui.button("Cambiar de personaje", leave.emit))
	menu.add_child(Ui.button("Salir del juego", quit.emit))
	_menu.visible = false
	_show_help()


# ---------- Carrera ----------

func _build_race() -> void:
	add_child(_race)
	_race.mouse_filter = MOUSE_FILTER_IGNORE
	_race.set_anchors_and_offsets_preset(PRESET_CENTER_TOP, PRESET_MODE_MINSIZE, 14)
	_race.grow_horizontal = GROW_DIRECTION_BOTH
	add_child(_countdown)
	_countdown.set_anchors_and_offsets_preset(PRESET_CENTER)
	_countdown.grow_horizontal = GROW_DIRECTION_BOTH
	_countdown.grow_vertical = GROW_DIRECTION_BOTH
	_messages.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(_messages)
	_messages.set_anchors_and_offsets_preset(PRESET_CENTER_TOP, PRESET_MODE_MINSIZE, 150)
	_messages.grow_horizontal = GROW_DIRECTION_BOTH
	for l: Label in [_timer, _point, _place, _hint, _countdown, _queue, _invite, _notice]:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.75))
		l.add_theme_constant_override("outline_size", 8)
		if l in [_timer, _point, _place, _hint]:
			_race.add_child(l)
		elif l != _countdown:
			_messages.add_child(l)
	_race.visible = false
	_countdown.visible = false
	_build_moves()

	var box := Ui.panel(self, PRESET_CENTER, 320)
	_result = box.get_parent()
	for l: Label in [Ui.label("¡Meta!", 26, Ui.GOLD, true), Ui.label("", 40, Ui.TEXT, true), Ui.label("", 17, Ui.TEXT), Ui.label("", 15, Ui.MUTED)]:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		box.add_child(l)
		_result_lines.append(l)
	_table.columns = 3
	_table.add_theme_constant_override("h_separation", 22)
	_table.size_flags_horizontal = SIZE_SHRINK_CENTER
	box.add_child(_table)
	_again = Ui.button("Repetir", rematch.emit, true)
	box.add_child(_again)
	_leave_result = Ui.button("Salir", race_quit.emit)
	box.add_child(_leave_result)
	_result.visible = false


## Lo que hay en la rueda y en los atajos: primero los avisos al equipo, si el modo los tiene.
func _actions(calls: Array) -> Array[String]:
	var names: Array[String] = []
	names.assign(calls)
	for e in _me.emotes.slice(0, Emotes.CARRIED - names.size()):
		names.append(Emotes.ALL[e][0])
	return names


func _build_moves() -> void:
	add_child(_moves)
	_moves.mouse_filter = MOUSE_FILTER_IGNORE
	_moves.add_theme_constant_override("separation", 26)
	_moves.set_anchors_and_offsets_preset(PRESET_CENTER_BOTTOM, PRESET_MODE_MINSIZE, 70)
	_moves.grow_horizontal = GROW_DIRECTION_BOTH
	_moves.grow_vertical = GROW_DIRECTION_BEGIN
	_push_bar = _move_bar()
	_dodge_bar = _move_bar()
	_ability = AbilityIcon.new(_me.kind)
	var box := _move_box()
	box.add_child(_ability)
	box.move_child(_ability, 0)
	_ability_text = box.get_node("Texto")
	_moves.visible = false


func _move_box() -> VBoxContainer:
	var box := VBoxContainer.new()
	box.alignment = BoxContainer.ALIGNMENT_END
	var name_label := Ui.label("", 15, Ui.TEXT)
	name_label.name = "Texto"
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.75))
	name_label.add_theme_constant_override("outline_size", 6)
	box.add_child(name_label)
	_moves.add_child(box)
	return box


func _move_bar() -> ProgressBar:
	var bar := ProgressBar.new()
	bar.custom_minimum_size = Vector2(170, 10)
	bar.show_percentage = false
	bar.max_value = 1
	_move_box().add_child(bar)
	return bar


## La arena usa los mismos rotulos que la carrera. Llamar despues de refresh_race.
func refresh_arena(view: ArenaView, me: int) -> void:
	var counting := view.state == Arena.State.COUNTDOWN
	var fighting := view.state == Arena.State.FIGHT
	if not counting and not view.fighting():
		return
	_race.visible = true
	_countdown.visible = counting
	if counting:
		_countdown.text = str(view.countdown())
	_race_buttons[1].visible = true # se puede abandonar en cualquier momento
	_timer.text = ("Oleada %d" if view.is_survival() else "Ronda %d") % view.bout
	_place.visible = true
	_point.text = _score(view, me)
	_hint.text = ""
	if view.state == Arena.State.OVER:
		if view.is_survival():
			_place.text = "Has caído" if view.is_out(me) else "¡Oleada superada!"
		else:
			_place.text = "Empate: no puntúa" if view.winner == "" else "¡Ganas la ronda!" if view.won(me) and view.row_of(me)[2] == 0 else "¡Tu equipo gana la ronda!" if view.won(me) else "Gana %s" % view.winner
	else:
		_place.text = "Quedan %d" % view.standing() if fighting else "¡Tíralos al agua!"
		var watched := view.watched(me)
		if watched != 0:
			_hint.text = "Miras a %s · %s: cambiar" % [view.name_of(watched), Gamepad.text("{a}") if Gamepad.active else "Espacio"]


## Los avisos de equipo que hay ahora mismo en la rueda.
func set_calls(names: Array) -> void:
	_wheel.set_names(_actions(names))


## La Guerra de Banderas, tambien con los rotulos de la carrera. Llamar despues de refresh_race.
func refresh_flags(view: FlagView, me: int, motor: PlayerMotor) -> void:
	_compass.refresh(view, me)
	var counting := view.state == FlagField.State.COUNTDOWN
	if not counting and not view.playing():
		return
	var team := view.team_of(me)
	var other := FlagField.rival_of(team)
	var back := ceili((motor.hold - motor.clock) / float(Protocol.TICK_RATE)) if motor.held() and motor.hold != MotorState.FOREVER else 0
	_race.visible = true
	_race_buttons[1].visible = true
	_countdown.visible = back > 0
	_countdown.text = str(back)
	var left := view.seconds_left()
	_timer.text = "%d:%02d" % [left / 60, left % 60]
	_place.visible = true
	_place.text = "Azul %d · %d Rojo" % [view.score[0], view.score[1]]
	_point.text = "Tu bandera: %s\nLa rival: %s" % [view.status(team, me), view.status(other, me)]
	if counting:
		_hint.text = "Eres del equipo %s" % Arena.TEAM_NAMES[team]
	elif back > 0:
		_hint.text = "Vuelves a tu base"
	elif motor.carrying:
		_hint.text = "¡A tu base! · %s: soltarla" % (Gamepad.text("{b}") if Gamepad.active else "X") if view.flags[team].state == FlagField.FlagState.HOME else "Sin tu bandera en casa no puntúas: recuperadla"
	elif view.state == FlagField.State.SUDDEN:
		_hint.text = "Muerte súbita: gana la próxima captura"
	else:
		_hint.text = ""


func show_flags_result(view: FlagView, me: int, ticks_left: int, fresh: bool) -> void:
	_wheel.close(false)
	var won := view.winner()
	_result_lines[0].text = "Empate" if won == 0 else "¡Habéis ganado!" if won == view.team_of(me) else "Gana el equipo %s" % Arena.TEAM_NAMES[won]
	_result_lines[1].text = "%d - %d" % [view.score[0], view.score[1]]
	_result_lines[1].visible = true
	_result_lines[2].text = "Mejor jugador: %s" % view.rows[0][1] if not view.rows.is_empty() else ""
	_clear_table()
	_table.columns = 4
	for title: String in ["", "Capturas", "Devueltas", "Derribos"]:
		_table.add_child(Ui.label(title, 14, Ui.MUTED))
	for r: Array in view.rows:
		for text: String in [Arena.TEAM_MARKS[r[2]] + r[1], str(r[3]), str(r[4]), str(r[5])]:
			_table.add_child(Ui.label(text, 16, Ui.GOLD if r[0] == me else Ui.TEXT))
	_wait = "La revancha se puede pedir durante %d s"
	_wait_until = Time.get_ticks_msec() + ticks_left * 1000 / Protocol.TICK_RATE
	if fresh:
		_again.text = "Revancha"
		_again.disabled = false
	_result.visible = true


## El Gran Gallinero, tambien con los rotulos de la carrera. Llamar despues de refresh_race.
func refresh_hens(view: HenView, me: int, motor: PlayerMotor) -> void:
	_grabs = view.playing()
	if result_open() and _hens:
		_refresh_count(me)
	var counting := view.state == HenYard.State.COUNTDOWN
	if not counting and not view.playing():
		return
	var team := view.team_of(me)
	var left := view.seconds_left()
	_race.visible = true
	_race_buttons[1].visible = true
	_countdown.visible = counting and motor.held() and motor.hold != MotorState.FOREVER
	_countdown.text = str(ceili((motor.hold - motor.clock) / float(Protocol.TICK_RATE)))
	_timer.text = "%d:%02d" % [left / 60, left % 60]
	_place.visible = true
	_place.text = "Azul %d · %d Rojo" % [HenYard.worth(view.score, 1), HenYard.worth(view.score, 2)]
	_point.text = "El gallo (vale %d): %s" % [HenYard.ROOSTER_WORTH, view.rooster(me)]
	var pad := Gamepad.active
	if counting:
		_hint.text = "Eres del equipo %s" % Arena.TEAM_NAMES[team]
	elif motor.carrying:
		_hint.text = "%s · %s: soltarla" % ["¡Aquí! Suéltala" if view.yard and view.yard.pen_at(motor.global_position, -0.5) == team else "¡A tu corral!", Gamepad.text("{b}") if pad else "X"]
	elif view.state == HenYard.State.EXTRA:
		_hint.text = "Un minuto más"
	else:
		_hint.text = ""


func show_hens_result(view: HenView, me: int, ticks_left: int, fresh: bool) -> void:
	_wheel.close(false)
	_hens = view
	_result_lines[1].visible = true
	_clear_table()
	_table.columns = 3
	for title: String in ["", "Metidas", "Robadas"]:
		_table.add_child(Ui.label(title, 14, Ui.MUTED))
	for r: Array in view.rows:
		for text: String in [Arena.TEAM_MARKS[r[2]] + r[1], str(r[3]), str(r[4])]:
			_table.add_child(Ui.label(text, 16, Ui.GOLD if r[0] == me else Ui.TEXT))
	_wait = "La revancha se puede pedir durante %d s"
	_wait_until = Time.get_ticks_msec() + ticks_left * 1000 / Protocol.TICK_RATE
	if fresh:
		_again.text = "Revancha"
		_again.disabled = false
	_result.visible = true
	_refresh_count(me)


## Corral por corral, gallina a gallina. Quien ha ganado no se dice hasta el final.
func _refresh_count(me: int) -> void:
	var so_far := _hens.counted()
	var won := _hens.winner()
	_result_lines[1].text = "%d - %d" % [HenYard.worth(so_far, 1), HenYard.worth(so_far, 2)]
	if not _hens.count_done():
		_result_lines[0].text = "Contando…"
		_result_lines[2].text = "Corral azul · Corral rojo"
		return
	_result_lines[0].text = "Empate" if won == 0 else "¡Habéis ganado!" if won == _hens.team_of(me) else "Gana el equipo %s" % Arena.TEAM_NAMES[won]
	var text := "El gallo, %s" % _hens.rooster(me)
	if won != 0 and HenYard.worth(_hens.score, 1) == HenYard.worth(_hens.score, 2):
		text += ", y desempata"
	if not _hens.rows.is_empty():
		text += "\nMejor jugador: %s" % _hens.rows[0][1]
	_result_lines[2].text = text


## Dominio, tambien con los rotulos de la carrera, debajo de los iconos de las zonas. Llamar despues de refresh_race.
func refresh_dominion(view: DominionView, me: int, motor: PlayerMotor) -> void:
	_zones.refresh(view, me)
	_race.position.y = 86 if _zones.visible else 14
	var counting := view.state == DominionField.State.COUNTDOWN
	if not counting and not view.playing():
		return
	var team := view.team_of(me)
	var back := ceili((motor.hold - motor.clock) / float(Protocol.TICK_RATE)) if motor.held() and motor.hold != MotorState.FOREVER else 0
	var left := view.seconds_left()
	_race.visible = true
	_race_buttons[1].visible = true
	_countdown.visible = back > 0
	_countdown.text = str(back)
	_timer.text = "Azul %d · %d Rojo" % [view.points(1), view.points(2)]
	_place.visible = false
	_point.text = "%d:%02d · Gana quien llegue a %d" % [left / 60, left % 60, DominionField.TO_WIN]
	var zone := view.field.zone_at(motor.global_position) if view.field else -1
	if counting:
		_hint.text = "Eres del equipo %s" % Arena.TEAM_NAMES[team]
	elif back > 0:
		_hint.text = "Vuelves a tu base"
	elif zone >= 0 and view.zones[zone].inside == ControlZone.BOTH:
		_hint.text = "En disputa: ¡échalos!"
	elif zone >= 0 and view.zones[zone].owner == 0:
		_hint.text = "Capturando: no salgas del aro"
	elif zone >= 0 and view.zones[zone].owner != team:
		_hint.text = "Quitándosela al rival: no salgas del aro"
	elif zone >= 0:
		_hint.text = "Es vuestra: puedes ir a por otra"
	elif view.state == DominionField.State.SUDDEN:
		_hint.text = "Muerte súbita: gana la próxima zona capturada"
	else:
		_hint.text = ""


func show_dominion_result(view: DominionView, me: int, ticks_left: int, fresh: bool) -> void:
	_wheel.close(false)
	var won := view.winner()
	_result_lines[0].text = "Empate" if won == 0 else "¡Habéis ganado!" if won == view.team_of(me) else "Gana el equipo %s" % Arena.TEAM_NAMES[won]
	_result_lines[1].text = "%d - %d" % [view.points(1), view.points(2)]
	_result_lines[1].visible = true
	_result_lines[2].text = "Mejor jugador: %s" % view.rows[0][1] if not view.rows.is_empty() else ""
	_clear_table()
	_table.columns = 4
	for title: String in ["", "Capturas", "En zona", "Derribos"]:
		_table.add_child(Ui.label(title, 14, Ui.MUTED))
	for r: Array in view.rows:
		for text: String in [Arena.TEAM_MARKS[r[2]] + r[1], str(r[3]), "%d s" % r[4], str(r[5])]:
			_table.add_child(Ui.label(text, 16, Ui.GOLD if r[0] == me else Ui.TEXT))
	_wait = "La revancha se puede pedir durante %d s"
	_wait_until = Time.get_ticks_msec() + ticks_left * 1000 / Protocol.TICK_RATE
	if fresh:
		_again.text = "Revancha"
		_again.disabled = false
	_result.visible = true


# ---------- Asalto a la Cueva ----------

## Tambien con los rotulos de la carrera. Llamar despues de refresh_race.
func refresh_cave(view: CaveView, me: int, motor: PlayerMotor) -> void:
	_fallen.refresh(view, me)
	var counting := view.state == CaveField.State.COUNTDOWN
	if not counting and not view.playing():
		return
	_race.visible = true
	_race_buttons[1].visible = true
	_countdown.visible = counting and motor.held() and motor.hold != MotorState.FOREVER
	_countdown.text = str(ceili((motor.hold - motor.clock) / float(Protocol.TICK_RATE)))
	_timer.text = RaceTrack.format(0 if counting else view.elapsed_ticks()).get_slice(",", 0)
	_place.visible = true
	_place.text = ["1. Las trampas", "2. Los nidos", "3. La araña grande"][view.stage]
	_point.text = "" if view.recoveries < 0 else "Recuperaciones: %d" % view.recoveries
	if view.recoveries < 0 and view.standing() < view.rows.size():
		_point.text = "En pie: %d de %d" % [view.standing(), view.rows.size()]
	if view.is_down(me):
		var friend := view.watched(me)
		if friend != 0:
			var full: int = view.row_of(me)[4]
			_hint.text = "Te están recuperando: %d %%" % full if full > 0 else "Has caído. Un compañero puede recuperarte en tu cristal"
			_hint.text += "\nMiras a %s · %s: cambiar" % [view.name_of(friend), Gamepad.text("{a}") if Gamepad.active else "Espacio"]
		else:
			_hint.text = "Vuelves ahora mismo" if view.recoveries > 0 else "Habéis caído todos: se repite el tramo" if view.rows.size() > 1 else "Sin recuperaciones: se repite el tramo"
		return
	var saving := view.rescuing(me, motor.global_position)
	if counting:
		_hint.text = "Todos en el mismo bando"
	elif not saving.is_empty():
		_hint.text = "Recuperando a %s: %d %%. No te muevas de aquí" % [saving[1], saving[4]]
	elif view.stage == CaveField.Stage.TRAPS:
		_hint.text = "Llegad al otro lado"
	elif view.stage == CaveField.Stage.NESTS:
		_hint.text = "Arañas: %d. Empújalas y, patas arriba, otra vez" % view.nest_left if view.nest_left > 0 else "Nidos limpios: seguid adelante"
	elif view.phase == 0:
		_hint.text = "Hay algo muy grande ahí delante"
	elif view.queen_dazed():
		_hint.text = "¡Está aturdida! Empujadla al pozo"
	elif view.queen_stomps():
		_hint.text = "¡Va a dar un pisotón! Salta la onda"
	else:
		_hint.text = "%s · Que choque con una columna" % ["Fase 1 de 3", "Fase 2 de 3: crías y telas del techo", "Fase 3 de 3: embiste dos veces y el suelo se hunde"][view.phase - 1]


func show_cave_result(view: CaveView, me: int, ticks_left: int, fresh: bool) -> void:
	_wheel.close(false)
	var record := view.won and not view.had_bots and (view.best == 0 or view.ticks < view.best)
	_result_lines[0].text = "Se acabó el tiempo" if not view.won else "¡Nuevo récord!" if record else "¡Cueva conquistada!"
	_result_lines[1].text = RaceTrack.format(view.ticks)
	_result_lines[1].visible = view.won
	var size_text := "solo" if view.crowd == 1 else "entre %d" % view.crowd
	_result_lines[2].text = "" if not view.won else "Con bots de compañeros no cuenta como récord" if view.had_bots else "Tu primera vez, %s" % size_text if view.best == 0 else "Tu récord %s: %s" % ["anterior, " + size_text if record else size_text, RaceTrack.format(view.best)]
	_clear_table()
	_table.columns = 3
	for title: String in ["", "Recuperados", "Caídas"]:
		_table.add_child(Ui.label(title, 14, Ui.MUTED))
	for r: Array in view.rows:
		for text: String in [r[1], str(r[5]), str(r[6])]:
			_table.add_child(Ui.label(text, 16, Ui.GOLD if r[0] == me else Ui.TEXT))
	if fresh:
		_wait = "Se puede repetir durante %d s"
		_wait_until = Time.get_ticks_msec() + ticks_left * 1000 / Protocol.TICK_RATE
		_again.text = "Repetir"
		_again.disabled = false
	_result.visible = true


# ---------- La Copa ----------

func set_cup(view: CupView) -> void:
	_cup = view if view.on() else null


## En una ronda, y no en la tabla final: ni revancha ni prisas por salir.
func _mid_cup() -> bool:
	return _cup != null and _cup.state != CupPlan.State.RESULT


## Lo que la Copa cambia en los rotulos de cada modo. Llamar despues de todos los demas.
func refresh_cup(view: CupView, me: int) -> void:
	_again.visible = not _mid_cup()
	_leave_result.visible = not _mid_cup()
	_race_buttons[1].text = "Abandonar la partida" if not view.on() else "Salir al valle" if view.watching() else "Abandonar la Copa"
	if not view.on():
		return
	_race_buttons[1].visible = true
	if _mid_cup() and result_open() and _wait.begins_with("La revancha"):
		_result_lines[3].text = "Ahora, la entrega de premios" if view.number + 1 == CupPlan.ROUNDS.size() else "Ahora, quién pasa y quién no"
	if view.state == CupPlan.State.PODIUM and view.rows.size() >= 3:
		_race.visible = true
		_countdown.visible = false
		_timer.text = "¡%s la Copa!" % ("Has ganado" if view.rows[0][1] == me else "%s gana" % view.rows[0][2])
		_place.visible = false
		_point.text = "2.º %s  ·  3.º %s" % [view.rows[1][2], view.rows[2][2]]
		_hint.text = "%s: haz un gesto" % (Gamepad.text("{lb}") if Gamepad.active else "Tab") if not view.is_out(me) or view.row_of(me)[3] + 1 == CupPlan.ROUNDS.size() else ""
	elif view.watching():
		_race_buttons[0].visible = false
		_countdown.visible = false
		_hint.text = "Miras a %s · %s: cambiar" % [view.watched_name, Gamepad.text("{a}") if Gamepad.active else "Espacio"]
		if view.bet >= 0:
			_hint.text += "\nApuestas por %s" % view.bet_name()


func show_cup_result(view: CupView, me: int, ticks_left: int, fresh: bool) -> void:
	_wheel.close(false)
	_hens = null
	var mine: bool = view.rows[0][1] == me
	_result_lines[0].text = "¡Has ganado la Copa!" if mine else "Copa del Valle"
	_result_lines[1].text = "Copas ganadas: %d" % view.won if mine else "Gana %s" % view.rows[0][2]
	_result_lines[1].visible = true
	_result_lines[2].text = "Más apuestas acertadas: %s, %d de %d" % view.tips[0] if not view.tips.is_empty() and view.tips[0][1] > 0 else ""
	_clear_table()
	_table.columns = 3
	for i in view.rows.size():
		var r: Array = view.rows[i]
		var reached: String = "Campeón" if r[3] < 0 else "Final" if r[3] + 1 == CupPlan.ROUNDS.size() else "Ronda %d" % (r[3] + 1)
		for text: String in ["%d.º" % (i + 1), r[2], reached]:
			_table.add_child(Ui.label(text, 17, Ui.GOLD if r[1] == me else Ui.TEXT))
	_wait = "Se puede pedir otra Copa durante %d s"
	_wait_until = Time.get_ticks_msec() + ticks_left * 1000 / Protocol.TICK_RATE
	if fresh:
		_again.text = "Otra Copa"
		_again.disabled = false
		_again.visible = true
	_result.visible = true


## Empujar, esquivar y la habilidad, con lo que les falta. En la arena y en la zona de practica.
func refresh_moves(motor: PlayerMotor, active: bool) -> void:
	_messages.position.y = maxf(150, _race.position.y + _race.get_combined_minimum_size().y + 6 if _race.visible else 0.0) # debajo del marcador, tenga las lineas que tenga
	_moves.visible = active
	if not active:
		return
	var pad := Gamepad.active
	_push_bar.get_parent().get_node("Texto").text = (("Empujar o coger · %s" if _grabs else "Empujar · %s") if motor.charge == 0 else "¡Suelta! · %s") % (Gamepad.text("{x}") if pad else "F")
	_push_bar.value = motor.charge / float(PlayerMotor.CHARGE_TICKS) if motor.charge > 0 else 1 - motor.push_wait / float(PlayerMotor.PUSH_EVERY)
	_push_bar.get_parent().modulate = Color(1, 1, 1, 0.35 if motor.full_hands else 1.0)
	_push_bar.modulate = Ui.GOLD if motor.charge > 0 else Color.WHITE if motor.push_wait == 0 else Color(1, 1, 1, 0.5)
	_dodge_bar.get_parent().get_node("Texto").text = "Esquivar · %s" % (Gamepad.text("{y}") if pad else "R")
	_dodge_bar.value = 1 - motor.dodge_wait / float(PlayerMotor.DODGE_EVERY)
	_dodge_bar.modulate = Color.WHITE if motor.dodge_wait == 0 and motor.slow == 0 else Color(1, 1, 1, 0.5)
	var mine := Abilities.of(motor.kind)
	_ability_text.text = "%s · %s" % [mine.name, Gamepad.text("{rb} + {x}") if pad else "G"]
	if motor.ability_wait > 0:
		_ability_text.text += " · %d" % ceili(motor.ability_wait / float(Protocol.TICK_RATE))
	_ability.get_parent().modulate = Color(1, 1, 1, 0.35 if motor.carrying else 1.0)
	_ability.show_state(motor.ability_wait / float(mine.wait), motor.ability > 0)


## Marcador en una linea: por equipos o, si no los hay, cada uno.
func _score(view: ArenaView, me: int) -> String:
	if view.is_survival():
		return "Tu récord: %d" % view.best if view.best > 0 else "Tu primera vez"
	var parts := PackedStringArray()
	var teams := {}
	for r: Array in view.rows:
		if r[2] == 0:
			parts.append("%s %d" % ["Tú" if r[0] == me else r[1], r[3]])
		elif not teams.has(r[2]):
			teams[r[2]] = true
			parts.append("Equipo %s %d" % [Arena.TEAM_NAMES[r[2]], r[3]])
	return "  ·  ".join(parts)


## fresh: se acaba de abrir; si no, solo ha cambiado la tabla porque alguien se ha ido.
func show_arena_result(view: ArenaView, me: int, ticks_left: int, fresh: bool) -> void:
	_wheel.close(false)
	var cleared := view.bout - 1
	if view.is_survival():
		_result_lines[0].text = "¡Nuevo récord!" if cleared > view.best else "Supervivencia"
		_result_lines[1].text = "%d oleada%s" % [cleared, "" if cleared == 1 else "s"]
		_result_lines[2].text = "Récord anterior: %d" % view.best if view.best > 0 else ""
	else:
		var mine := view.won(me)
		_result_lines[0].text = "Empate" if view.winner == "" else "¡Has ganado!" if mine else "Fin del combate"
		_result_lines[1].text = "" if view.winner == "" or mine else "Gana %s" % view.winner
		_result_lines[2].text = "Rondas ganadas y rivales tirados"
	_result_lines[1].visible = _result_lines[1].text != ""
	_clear_table()
	_table.columns = 3
	if not view.is_survival():
		for r: Array in view.rows:
			for text: String in [Arena.TEAM_MARKS[r[2]] + r[1], str(r[3]), str(r[4])]:
				_table.add_child(Ui.label(text, 17, Ui.GOLD if r[0] == me else Ui.TEXT))
	_wait = "La revancha se puede pedir durante %d s"
	_wait_until = Time.get_ticks_msec() + ticks_left * 1000 / Protocol.TICK_RATE
	if fresh:
		_again.text = "Repetir" if view.is_survival() else "Revancha"
		_again.disabled = false
	_result.visible = true


## Llamar una vez por fotograma.
func refresh_race(view: RaceView) -> void:
	var running := view.state == RaceTrack.State.RUNNING
	var counting := view.state == RaceTrack.State.COUNTDOWN
	_race.visible = running or counting
	if running and _countdown.visible and _go_until == 0:
		_go_until = Time.get_ticks_msec() + 800
	elif not running:
		_go_until = 0
	_countdown.visible = counting or Time.get_ticks_msec() < _go_until
	_countdown.text = str(view.countdown()) if counting else "¡Ya!"
	_timer.text = RaceTrack.format(view.elapsed_ticks() if running else 0)
	_place.visible = running and view.place > 0
	_place.text = "%d.º de %d" % [view.place, view.racers]
	if running:
		_point.text = "Punto %d de %d" % [view.next + 1, view.track.points.size()]
		_hint.text = view.track.points[view.next].hint
	elif counting:
		_point.text = "Contrarreloj" if view.racers == 1 else "Carrera de %d" % view.racers
		_hint.text = "" # quieto: ya se suelta solo
	for b in _race_buttons:
		b.visible = running
	_refresh_messages()


func _refresh_messages() -> void:
	var now := Time.get_ticks_msec()
	_queue.visible = _queue_text != ""
	_queue.text = _queue_text + (" · sale en %d s" % maxi(0, (_queue_until - now) / 1000) if _queue_until > 0 else "")
	_invite.visible = now < _invite_until
	_invite.text = "¡%s está lista!  %s para entrar · %d s" % [_invite_title, Gamepad.text("{y}") if Gamepad.active else "G", (_invite_until - now) / 1000 + 1]
	_notice.visible = now < _notice_until
	_leave_queue.visible = _queue.visible or _invite.visible
	if _wait != "":
		_result_lines[3].text = _wait % maxi(0, (_wait_until - now) / 1000)


## Has llegado, o se acabo el tiempo sin que llegaras (0 ticks).
func show_result(ticks: int, previous_best: int, alone: bool) -> void:
	_wheel.close(false)
	var record := ticks > 0 and (previous_best == 0 or ticks < previous_best)
	_result_lines[0].text = "¡Nuevo récord!" if record else "¡Meta!" if ticks > 0 else "Fin de la carrera" if _cup and _cup.watching() else "Se acabó el tiempo"
	_result_lines[1].text = RaceTrack.format(ticks) if ticks > 0 else ""
	_result_lines[1].visible = ticks > 0
	_result_lines[2].text = ""
	_result_lines[3].text = ""
	_wait = ""
	if ticks > 0 and previous_best == 0:
		_result_lines[2].text = "Tu primer tiempo"
	elif ticks > 0:
		_result_lines[2].text = "%s segundos" % ("%+.2f" % ((ticks - previous_best) / float(Protocol.TICK_RATE))).replace(".", ",")
		_result_lines[3].text = "%s: %s" % ["Récord anterior" if record else "Tu récord", RaceTrack.format(previous_best)]
	_again.text = "Repetir" if alone else "Revancha"
	_again.disabled = not alone # hasta que acaben todos
	_clear_table()
	_result.visible = true


## La clasificacion, de primero a ultimo. Hasta que es final va cambiando.
func show_table(rows: Array, me: int, ticks_left: int, final: bool) -> void:
	_clear_table()
	_table.columns = 3
	for i in rows.size():
		var color := Ui.GOLD if rows[i][0] == me else Ui.TEXT
		var time: String = RaceTrack.format(rows[i][2]) if rows[i][2] > 0 else "no llegó" if final else "corriendo…"
		for text: String in ["%d.º" % (i + 1), rows[i][1], time]:
			_table.add_child(Ui.label(text, 17, color))
	_wait = "La revancha se puede pedir durante %d s" if final else "Los demás tienen %d s para llegar"
	_wait_until = Time.get_ticks_msec() + ticks_left * 1000 / Protocol.TICK_RATE
	if final and _again.disabled:
		_again.disabled = false
		if Gamepad.active and not _mid_cup():
			_again.grab_focus()


func rematch_asked() -> void:
	_again.disabled = true
	_again.text = "Esperando a los demás…"


func _clear_table() -> void:
	for n in _table.get_children():
		n.free()


func hide_result() -> void:
	_hens = null
	_result.visible = false


# ---------- Puertas, esperas y avisos ----------

func open_match(door: Door, online: bool) -> void:
	_wheel.close(false)
	close_match()
	_panel = MatchPanel.new(door, online)
	_panel.chosen.connect(func(kind: NetApi.Join, bots: int, level: int, teams: bool) -> void: match_chosen.emit(door.id, kind, bots, level, teams))
	_panel.cancelled.connect(match_cancelled.emit)
	add_child(_panel)


func close_match() -> void:
	if _panel:
		_panel.queue_free()
		_panel = null


func match_open() -> bool:
	return _panel != null


## Estas apuntado: cuanta gente hay y cuanto falta (-1: el circuito esta ocupado). Con title "", ya no lo estas.
func set_queue(title: String, people: int, seconds: int) -> void:
	_queue_until = 0
	_queue_text = ""
	if title == "":
		return
	_queue_text = "%s: %d apuntado%s" % [title, people, "" if people == 1 else "s"]
	if seconds < 0:
		_queue_text += " · esperando a que acabe la carrera"
	else:
		_queue_until = Time.get_ticks_msec() + seconds * 1000


func set_invite(title: String, seconds: int) -> void:
	_invite_title = title
	_invite_until = Time.get_ticks_msec() + seconds * 1000 if seconds > 0 else 0


func invite_open() -> bool:
	return Time.get_ticks_msec() < _invite_until


func notify_player(text: String) -> void:
	_notice.text = text
	_notice_until = Time.get_ticks_msec() + 4500


## Un premio recien ganado. Si son varios, uno detras de otro.
func show_award(a: Dictionary) -> void:
	_prizes.append(a)
	if _prizes.size() == 1:
		_next_award()


func _next_award() -> void:
	if _prizes.is_empty():
		return
	var a: Dictionary = _prizes[0]
	Sfx.play_ui("premio", -5)
	var box := Ui.panel(self, PRESET_CENTER_LEFT, 280)
	box.add_child(Ui.label("¡Premio!", 24, Ui.GOLD, true))
	box.add_child(Ui.paragraph("%s: %s" % [Awards.TYPE_NAMES[a.type], a.name], 19, Ui.TEXT))
	box.add_child(Ui.paragraph(a.goal + ".", 15, Ui.MUTED))
	box.add_child(Ui.paragraph("Póntelo en el vestuario, en la pantalla de personajes.", 14, Ui.MUTED))
	var panel: Control = box.get_parent()
	panel.mouse_filter = MOUSE_FILTER_IGNORE
	panel.modulate.a = 0
	var t := panel.create_tween()
	t.tween_property(panel, "modulate:a", 1.0, 0.25)
	t.tween_interval(4.5)
	t.tween_property(panel, "modulate:a", 0.0, 0.4)
	t.tween_callback(func() -> void:
		panel.queue_free()
		_prizes.pop_front()
		_next_award())


func show_error(text: String) -> void:
	notify_player(text)


## Los que faltan por encontrar salen con interrogantes.
func set_portals(names: PackedStringArray) -> void:
	_portals.text = "\n".join(names)


func result_open() -> bool:
	return _result.visible


func menu_open() -> bool:
	return _menu.visible


func set_menu_open(open: bool) -> void:
	_menu.visible = open
	_show_help()


func open_wheel(with_pad: bool) -> void:
	if not menu_open() and not result_open() and not match_open():
		_wheel.open(with_pad)


func _show_help() -> void:
	_help.visible = menu_open() or Time.get_ticks_msec() < _help_until
	_help.text = Gamepad.text(HELP_PAD) if Gamepad.active else HELP_KEYS


## Un ping negativo significa que se juega sin conexion.
func refresh(anim: int, players: int, ping: int, corrections: int, underwater: bool) -> void:
	var doing := "Corriendo"
	match anim:
		Anim.IDLE: doing = "En pie"
		Anim.WALK, Anim.BACK: doing = "Caminando"
		Anim.AIR: doing = "En el aire"
		Anim.SWIM_IDLE: doing = "Flotando"
		Anim.SWIM: doing = "Nadando"
		Anim.CHARGE: doing = "Cargando"
		Anim.PUSH: doing = "Empujando"
		Anim.HIT: doing = "Aturdido"
		Anim.DODGE, Anim.DODGE_BACK, Anim.DODGE_LEFT, Anim.DODGE_RIGHT: doing = "Esquivando"
		Anim.GUARD, Anim.PARRY, Anim.SPIN_UP, Anim.SPIN, Anim.BLINK, Anim.TRIP, Anim.SET_TRAP: doing = Abilities.of(_me.kind).name
		Anim.DOWN: doing = "En el suelo"
		Anim.TRAPPED: doing = "En una trampa"
		Anim.PICK_UP: doing = "Cogiendo"
		_: if anim >= Anim.WAVE: doing = Emotes.name_of(anim)
	_state.text = "%s · %s" % [CharacterOptions.CLASSES[_me.kind].name, doing]
	var net := "Sin conexión" if ping < 0 else "Jugadores: %d\nPing: %d ms\nCorrecciones: %d" % [players, ping, corrections]
	_net.text = net + "\nFPS: %d" % Engine.get_frames_per_second()
	_underwater.visible = underwater
	_show_help()
