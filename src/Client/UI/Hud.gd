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

const Anim := PlayerMotor.Anim

const HELP_MSEC := 10000 # la ayuda se ve al entrar y, despues, solo con el menu abierto
const HELP_PAD := "Stick izquierdo moverse   Stick derecho cámara   Cruz saltar o subir   Círculo bucear   L1 acciones   L2 R2 zoom   R3 centrar cámara   Options menú"
const HELP_KEYS := "W S caminar   A D girar   Q E de lado   Espacio saltar o subir   X bucear   Shift paso lento   Botón derecho girar con el ratón   Rueda zoom   Tab acciones   Esc menú"

var _me: CharacterData
var _state := Ui.label("", 15, Ui.MUTED)
var _net := Ui.label("", 14, Ui.MUTED)
var _help := Ui.paragraph("", 14, Ui.TEXT)
var _underwater := ColorRect.new()
var _menu: Control
var _resume: Button
var _wheel: ActionWheel
var _race := VBoxContainer.new()
var _timer := Ui.label("", 34, Ui.GOLD, true)
var _point := Ui.label("", 16, Ui.TEXT)
var _hint := Ui.label("", 18, Ui.TEXT)
var _countdown := Ui.label("", 120, Ui.GOLD, true)
var _go_until := 0
var _race_buttons: Array[Button] = [] # en el menu, solo corriendo
var _result: Control
var _again: Button
var _result_lines: Array[Label] = []
var _help_until := Time.get_ticks_msec() + HELP_MSEC


func _init(me: CharacterData) -> void:
	_me = me


func first_focus() -> Control:
	if result_open():
		return _again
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

	var names: Array[String] = []
	for e in Emotes.ALL:
		names.append(e[0])
	_wheel = ActionWheel.new(names)
	_wheel.toggled.connect(wheel_toggled.emit)
	_wheel.chosen.connect(emote.emit)
	add_child(_wheel)

	_build_race()
	var menu := Ui.panel(self, PRESET_CENTER, 280)
	_menu = menu.get_parent()
	_resume = Ui.button("Seguir jugando", resume.emit, true)
	menu.add_child(_resume)
	_race_buttons = [Ui.button("Volver al punto de control", race_return.emit), Ui.button("Abandonar la carrera", race_quit.emit)]
	for b in _race_buttons:
		b.visible = false
		menu.add_child(b)
	menu.add_child(Ui.label("Volumen", 15, Ui.MUTED))
	menu.add_child(Ui.slider(0, 1, 0.05, Sfx.get_volume(), volume_changed.emit))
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
	for l: Label in [_timer, _point, _hint, _countdown]:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.75))
		l.add_theme_constant_override("outline_size", 8)
		if l != _countdown:
			_race.add_child(l)
	_race.visible = false
	_countdown.visible = false

	var box := Ui.panel(self, PRESET_CENTER, 320)
	_result = box.get_parent()
	for l: Label in [Ui.label("¡Meta!", 26, Ui.GOLD, true), Ui.label("", 40, Ui.TEXT, true), Ui.label("", 17, Ui.TEXT), Ui.label("", 15, Ui.MUTED)]:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		box.add_child(l)
		_result_lines.append(l)
	_again = Ui.button("Repetir", race_return.emit, true)
	box.add_child(_again)
	box.add_child(Ui.button("Salir", race_quit.emit))
	_result.visible = false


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
	if running:
		_point.text = "Punto %d de %d" % [view.next + 1, view.track.points.size()]
		_hint.text = view.track.points[view.next].hint
	elif counting:
		_point.text = "Carrera contrarreloj"
		_hint.text = view.track.start.hint
	for b in _race_buttons:
		b.visible = running


func show_result(ticks: int, previous_best: int) -> void:
	_wheel.close(false)
	var record := previous_best == 0 or ticks < previous_best
	_result_lines[0].text = "¡Nuevo récord!" if record else "¡Meta!"
	_result_lines[1].text = RaceTrack.format(ticks)
	if previous_best == 0:
		_result_lines[2].text = "Tu primer tiempo"
		_result_lines[3].text = ""
	else:
		_result_lines[2].text = "%s segundos" % ("%+.2f" % ((ticks - previous_best) / float(Protocol.TICK_RATE))).replace(".", ",")
		_result_lines[3].text = "%s: %s" % ["Récord anterior" if record else "Tu récord", RaceTrack.format(previous_best)]
	_result.visible = true


func hide_result() -> void:
	_result.visible = false


func result_open() -> bool:
	return _result.visible


func menu_open() -> bool:
	return _menu.visible


func set_menu_open(open: bool) -> void:
	_menu.visible = open
	_show_help()


func open_wheel(with_pad: bool) -> void:
	if not menu_open() and not result_open():
		_wheel.open(with_pad)


func _show_help() -> void:
	_help.visible = menu_open() or Time.get_ticks_msec() < _help_until
	_help.text = HELP_PAD if Gamepad.active else HELP_KEYS


## Un ping negativo significa que se juega sin conexion.
func refresh(anim: int, players: int, ping: int, corrections: int, underwater: bool) -> void:
	var doing := "Corriendo"
	match anim:
		Anim.IDLE: doing = "En pie"
		Anim.WALK, Anim.BACK: doing = "Caminando"
		Anim.AIR: doing = "En el aire"
		Anim.SWIM_IDLE: doing = "Flotando"
		Anim.SWIM: doing = "Nadando"
		_: if anim >= Anim.WAVE: doing = Emotes.name_of(anim)
	_state.text = "%s · %s" % [CharacterOptions.CLASSES[_me.kind].name, doing]
	var net := "Sin conexión" if ping < 0 else "Jugadores: %d\nPing: %d ms\nCorrecciones: %d" % [players, ping, corrections]
	_net.text = net + "\nFPS: %d" % Engine.get_frames_per_second()
	_underwater.visible = underwater
	_show_help()
