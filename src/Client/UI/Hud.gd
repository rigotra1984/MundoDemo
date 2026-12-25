class_name Hud
extends PadScreen
## Lo que se ve mientras juegas.

signal leave
signal resume
signal quit
signal emote(index: int)
signal volume_changed(volume: float)

const Anim := PlayerMotor.Anim

const HELP_PAD := "Stick izquierdo moverse   Stick derecho cámara   Cruz saltar o subir   Círculo bucear   L1 paso lento   L2 R2 zoom   R3 centrar cámara   Cruceta gestos   Options menú"
const HELP_KEYS := "W S caminar   A D girar   Q E de lado   Espacio saltar o subir   X bucear   Shift paso lento   Botón derecho girar con el ratón   Rueda zoom   1-8 gestos   Esc menú"

var _me: CharacterData
var _state := Ui.label("", 15, Ui.MUTED)
var _net := Ui.label("", 14, Ui.MUTED)
var _help := Ui.paragraph("", 14, Ui.TEXT)
var _underwater := ColorRect.new()
var _menu: Control
var _resume: Button
var _emotes: Array[Button] = []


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

	var emotes := HBoxContainer.new()
	emotes.mouse_filter = MOUSE_FILTER_IGNORE
	emotes.add_theme_constant_override("separation", 4)
	for i in Emotes.ALL.size():
		var b := Ui.button("", emote.emit.bind(i))
		b.add_theme_font_size_override("font_size", 13)
		b.focus_mode = FOCUS_NONE # si no, el espacio volveria a pulsar el boton al saltar
		emotes.add_child(b)
		_emotes.append(b)
	_show_help()
	add_child(emotes)
	Ui.place_bottom(emotes, 0)
	emotes.offset_top = -92
	emotes.offset_bottom = -58

	var menu := Ui.panel(self, PRESET_CENTER, 280)
	_menu = menu.get_parent()
	_resume = Ui.button("Seguir jugando", resume.emit, true)
	menu.add_child(_resume)
	menu.add_child(Ui.label("Volumen", 15, Ui.MUTED))
	menu.add_child(Ui.slider(0, 1, 0.05, Sfx.get_volume(), volume_changed.emit))
	menu.add_child(Ui.button("Cambiar de personaje", leave.emit))
	menu.add_child(Ui.button("Salir del juego", quit.emit))
	_menu.visible = false


func menu_open() -> bool:
	return _menu.visible


func set_menu_open(open: bool) -> void:
	_menu.visible = open


func _show_help() -> void:
	var help := HELP_PAD if Gamepad.active else HELP_KEYS
	if _help.text == help:
		return
	_help.text = help
	for i in _emotes.size():
		var key := ("" if i < 4 else "R1 ") + "↑→↓←"[i % 4] if Gamepad.active else str(i + 1)
		_emotes[i].text = "%s %s" % [key, Emotes.ALL[i][0]]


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
