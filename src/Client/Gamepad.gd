class_name Gamepad
extends Node
## Detecta si se juega con mando o con teclado y raton, y hace que los menus se puedan recorrer con el mando:
## siempre hay un control enfocado, y aceptar en un campo de texto abre el teclado en pantalla.

## Lo ultimo que se toco fue un mando. En consola se empieza ya con el.
static var active := Platform.console

static var _device := 0 # el ultimo mando que se ha tocado

## Pantalla visible, para saber que enfocar.
var screen: PadScreen


func _input(e: InputEvent) -> void:
	if e is InputEventJoypadButton and e.pressed or e is InputEventJoypadMotion and absf(e.axis_value) > 0.5:
		_device = e.device
		_set_active(true)
	elif e is InputEventKey or e is InputEventMouseButton or e is InputEventMouseMotion and e.relative.length() > 2:
		_set_active(false)
		return
	else:
		return

	var focus := get_viewport().gui_get_focus_owner()
	if not focus:
		# La primera pulsacion en un menu solo ensena donde estas.
		if focus_screen() and not e.is_action_pressed("menu") and not e.is_action_pressed("pad_back"):
			get_viewport().set_input_as_handled()
	elif focus is LineEdit and focus.editable and screen and e.is_action_pressed("ui_accept"):
		screen.add_child(OnScreenKeyboard.new(focus))
		get_viewport().set_input_as_handled()


## Enfoca el control inicial de la pantalla. Devuelve false si no hay ninguno, como al jugar.
func focus_screen() -> bool:
	var first := screen.first_focus() if active and screen else null
	if not first:
		return false
	first.grab_focus()
	return true


## Vibra, si se esta jugando con mando. light y strong, de 0 a 1: los dos motores.
static func rumble(light: float, strong: float, seconds: float) -> void:
	if active:
		Input.start_joy_vibration(_device, light, strong, seconds)


static func _set_active(now: bool) -> void:
	active = now
	# Con mando el cursor estorba. Si la camara lo tiene capturado, no se toca.
	if active and Input.mouse_mode == Input.MOUSE_MODE_VISIBLE:
		Input.mouse_mode = Input.MOUSE_MODE_HIDDEN
	elif not active and Input.mouse_mode == Input.MOUSE_MODE_HIDDEN:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
