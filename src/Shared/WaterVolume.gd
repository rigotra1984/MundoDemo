@tool
class_name WaterVolume
extends Node3D
## Una zona de agua. El origen del nodo esta en la SUPERFICIE. Para otro lago, duplica este nodo
## en Mundo.tscn, muevelo y cambia size.

static var _all: Array[WaterVolume] = []

## Ancho (X), profundidad (Y) y largo (Z) en metros.
@export var size := Vector3(40, 10, 40)
## Lado de las casillas del dibujo. En un mar abierto, mas grandes: se ven menos y cuestan mucho menos.
@export var cell := 1.5


func _enter_tree() -> void:
	_all.append(self)


func _exit_tree() -> void:
	_all.erase(self)


func _ready() -> void:
	if not Platform.draws:
		return
	var material := ShaderMaterial.new()
	material.shader = load("res://shaders/agua.gdshader")
	var plane := PlaneMesh.new()
	plane.size = Vector2(size.x, size.z)
	plane.subdivide_width = int(size.x / cell)
	plane.subdivide_depth = int(size.z / cell)
	plane.material = material
	var surface := MeshInstance3D.new()
	surface.mesh = plane
	surface.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(surface)


## Metros de agua por encima de un punto. Negativo o -999 si esta fuera del agua.
static func depth_at(p: Vector3) -> float:
	for w in _all:
		var d := p - w.global_position
		if absf(d.x) <= w.size.x / 2 and absf(d.z) <= w.size.z / 2 and d.y > -w.size.y:
			return -d.y
	return -999.0
