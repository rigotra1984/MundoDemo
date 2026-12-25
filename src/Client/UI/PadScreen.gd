class_name PadScreen
extends Control
## Pantalla que se puede recorrer con el mando.


## Donde empieza el foco, o null si ahora no hay nada que enfocar.
func first_focus() -> Control:
	return null


func show_error(_text: String) -> void:
	pass
