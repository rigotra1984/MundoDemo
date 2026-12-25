@tool
class_name Pose
extends Node3D
## Un personaje congelado en un instante de una animacion, para componer las imagenes de carga. En el editor se
## ve con los colores del modelo; al ejecutar la escena, con los elegidos.

@export_enum("Caballero", "Bárbaro", "Mago", "Pícara", "Explorador") var kind := 0:
	set(v):
		kind = v
		_refresh()
@export var clip := "Running_A":
	set(v):
		clip = v
		_refresh()
## Momento de la animacion, de 0 a 1.
@export_range(0, 1) var moment := 0.0:
	set(v):
		moment = v
		_refresh()
@export var skin := 0
@export var hair := 0
@export var cloth := 0
## Lo que lleva en brazos (Fauna.Kind), o -1. En el editor no se ve.
@export var pet := -1


func _ready() -> void:
	_refresh()


func _refresh() -> void:
	if not is_inside_tree():
		return
	for n in get_children(true):
		n.free()
	var animation: AnimationPlayer
	if Engine.is_editor_hint():
		var model: Node3D = load(CharacterOptions.CLASSES[kind].scene).instantiate()
		model.rotation.y = PI
		model.scale = Vector3.ONE * 0.8
		add_child(model, false, INTERNAL_MODE_BACK)
		animation = model.get_node("AnimationPlayer")
	else:
		var look := CharacterData.new()
		look.kind = kind
		look.skin = skin
		look.hair = hair
		look.cloth = cloth
		var visual := CharacterVisual.new()
		visual.audible = false
		add_child(visual)
		visual.apply(look)
		if pet >= 0:
			visual.hold(pet)
		animation = visual.find_children("*", "AnimationPlayer", true, false)[0]
	if animation.has_animation(clip):
		animation.play(clip, 0)
		animation.seek(moment * animation.current_animation_length, true)
		animation.pause()
