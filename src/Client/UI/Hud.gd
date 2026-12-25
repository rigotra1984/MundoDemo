class_name Hud
extends PadScreen
## Lo que se ve mientras juegas.

signal leave
signal resume
signal quit
signal emote(index: int)
signal wheel_toggled(open: bool)
signal volume_changed(volume: float)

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
var _help_until := Time.get_ticks_msec() + HELP_MSEC


func _init(me: CharacterData) -> void:
	_me = me


func first_focus() -> Control:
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

	var menu := Ui.panel(self, PRESET_CENTER, 280)
	_menu = menu.get_parent()
	_resume = Ui.button("Seguir jugando", resume.emit, true)
	menu.add_child(_resume)
	menu.add_child(Ui.label("Volumen", 15, Ui.MUTED))
	menu.add_child(Ui.slider(0, 1, 0.05, Sfx.get_volume(), volume_changed.emit))
	menu.add_child(Ui.button("Cambiar de personaje", leave.emit))
	menu.add_child(Ui.button("Salir del juego", quit.emit))
	_menu.visible = false
	_show_help()


func menu_open() -> bool:
	return _menu.visible


func set_menu_open(open: bool) -> void:
	_menu.visible = open
	_show_help()


func open_wheel(with_pad: bool) -> void:
	if not menu_open():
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
