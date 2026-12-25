class_name AnimalPose
extends Node3D
## Un animal corriendo, congelado en un instante, para componer las imagenes de carga. Solo se ve al ejecutar.

@export var kind := 0 # Fauna.Kind
## Momento de la carrera, de 0 a 1.
@export_range(0, 1) var moment := 0.35


func _ready() -> void:
	var model := AnimalVisual.make_model(kind)
	add_child(model)
	var player: AnimationPlayer = model.find_children("*", "AnimationPlayer", true, false)[0]
	for clip in player.get_animation_list():
		if clip.ends_with("|Run") or clip.ends_with("|Walk"):
			player.play(clip, 0)
			player.seek(moment * player.current_animation_length, true)
			player.pause()
			return
