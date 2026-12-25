class_name Controls
## Teclas y botones del juego. Las teclas usan codigos fisicos para que WASD funcione en cualquier teclado.
## Los botones del mando van por posicion: A es Cruz, B Circulo, X Cuadrado e Y Triangulo en un DualShock 4.

const STICK_DEADZONE := 0.2
const ANY_DEVICE := -1


static func register() -> void:
	_keys("forward", [KEY_W, KEY_UP])
	_keys("back", [KEY_S, KEY_DOWN])
	_keys("turn_left", [KEY_A, KEY_LEFT])
	_keys("turn_right", [KEY_D, KEY_RIGHT])
	_keys("strafe_left", [KEY_Q])
	_keys("strafe_right", [KEY_E])
	_keys("jump", [KEY_SPACE])
	_keys("dive", [KEY_X, KEY_C])
	_keys("walk", [KEY_SHIFT])
	_keys("menu", [KEY_ESCAPE])
	_keys("wheel", [KEY_TAB])
	_keys("push", [KEY_F])
	_keys("dodge", [KEY_R])
	_keys("ability", [KEY_G]) # con el mando, R1 y Cuadrado a la vez: lo mira LocalPlayer
	_keys("enter_match", [KEY_G]) # la misma, en el valle y solo cuando hay una partida lista
	for i in Emotes.ALL.size():
		_keys("emote_%d" % (i + 1), [KEY_1 + i])

	_pad("jump", JOY_BUTTON_A)
	_pad("dive", JOY_BUTTON_B)
	_pad("wheel", JOY_BUTTON_LEFT_SHOULDER) # caminar despacio: stick izquierdo a medio recorrido
	_pad("push", JOY_BUTTON_X) # Cuadrado
	_pad("dodge", JOY_BUTTON_Y) # Triangulo, en la arena
	_pad("enter_match", JOY_BUTTON_Y) # Triangulo, en el valle y solo cuando hay una partida lista
	_pad("menu", JOY_BUTTON_START) # Options
	# Atajos sin abrir la rueda: la cruceta hace los gestos 1 a 4; con R1 pulsado, los 5 a 8.
	_pad("emote_1", JOY_BUTTON_DPAD_UP)
	_pad("emote_2", JOY_BUTTON_DPAD_RIGHT)
	_pad("emote_3", JOY_BUTTON_DPAD_DOWN)
	_pad("emote_4", JOY_BUTTON_DPAD_LEFT)
	_pad("pad_more_emotes", JOY_BUTTON_RIGHT_SHOULDER)
	_pad("pad_recenter", JOY_BUTTON_RIGHT_STICK)
	_pad("pad_back", JOY_BUTTON_B)
	_pad("ui_accept", JOY_BUTTON_A) # Godot no trae ningun boton de mando para aceptar

	_axis("pad_left", JOY_AXIS_LEFT_X, -1)
	_axis("pad_right", JOY_AXIS_LEFT_X, 1)
	_axis("pad_up", JOY_AXIS_LEFT_Y, -1)
	_axis("pad_down", JOY_AXIS_LEFT_Y, 1)
	_axis("look_left", JOY_AXIS_RIGHT_X, -1)
	_axis("look_right", JOY_AXIS_RIGHT_X, 1)
	_axis("look_up", JOY_AXIS_RIGHT_Y, -1)
	_axis("look_down", JOY_AXIS_RIGHT_Y, 1)
	_axis("zoom_out", JOY_AXIS_TRIGGER_LEFT, 1)
	_axis("zoom_in", JOY_AXIS_TRIGGER_RIGHT, 1)


## Stick izquierdo: X a la derecha, Y hacia delante. Longitud de 0 a 1.
static func move_stick() -> Vector2:
	return Input.get_vector("pad_left", "pad_right", "pad_down", "pad_up", STICK_DEADZONE)


## Stick derecho: X a la derecha, Y hacia arriba. Al cuadrado, para apuntar fino con poco recorrido.
static func look_stick() -> Vector2:
	var v := Input.get_vector("look_left", "look_right", "look_down", "look_up", STICK_DEADZONE)
	return v * v.length()


static func _keys(action: String, keys: Array) -> void:
	for k: Key in keys:
		var e := InputEventKey.new()
		e.physical_keycode = k
		_add(action, e)


static func _pad(action: String, button: JoyButton) -> void:
	var e := InputEventJoypadButton.new()
	e.button_index = button
	_add(action, e)


static func _axis(action: String, axis: JoyAxis, direction: float) -> void:
	var e := InputEventJoypadMotion.new()
	e.axis = axis
	e.axis_value = direction
	_add(action, e)


static func _add(action: String, e: InputEvent) -> void:
	e.device = ANY_DEVICE
	if not InputMap.has_action(action):
		InputMap.add_action(action, STICK_DEADZONE)
	if not InputMap.action_has_event(action, e):
		InputMap.action_add_event(action, e)
