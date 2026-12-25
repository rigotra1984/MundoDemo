class_name LoadingArt
extends Node3D
## Hace la imagen de una pantalla de carga: ejecuta su escena (F6) y guarda lo que ve su camara, a 1920 x 1080.
## Asi las ilustraciones tienen los modelos y la luz del juego.

const SIZE := Vector2i(1920, 1080)
const QUALITY := 0.86

## Donde se guarda, dentro del proyecto. Un portal la elige en su campo Image.
@export var output := "res://assets/cargas/nueva.webp"
## En que instante se congelan balsas, troncos y mazos, en segundos.
@export var instant := 0.0
## En una arena, la ronda: con ella e instant sale que trozos se han hundido ya. Con 0, el suelo esta entero.
@export var bout := 0


func _ready() -> void:
	var camera: Camera3D = $Camara
	var studio := SubViewport.new()
	studio.size = SIZE
	studio.msaa_3d = Viewport.MSAA_4X
	studio.world_3d = get_world_3d()
	studio.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(studio)
	var lens: Camera3D = camera.duplicate()
	studio.add_child(lens)
	lens.global_transform = camera.global_transform
	lens.make_current()
	for i in 20: # unos fotogramas, para que se asienten sombras y shaders
		Obstacle.draw_all(instant * Protocol.TICK_RATE, bout, instant * Protocol.TICK_RATE)
		await get_tree().process_frame
	var error := studio.get_texture().get_image().save_webp(output, true, QUALITY)
	print("Imagen guardada en ", output if error == OK else error_string(error))
	if DisplayServer.get_name() != "headless" and Platform.has_flag("salir"):
		get_tree().quit()
