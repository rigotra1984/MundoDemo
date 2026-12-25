@tool
class_name Deck
extends StaticBody3D
## Una tarima de tablas: plataformas, pasarelas y rampas de los circuitos. El origen del nodo es el centro de
## la superficie que se pisa. Las tablas van a lo ancho del lado mas largo.

const PLANK := 0.6
const LIGHT := Color("8a6238")
const DARK := Color("6d4b2a")

@export var size := Vector3(4, 0.24, 4)
## Largo de las patas. Son solo un dibujo: nadando se pasa por debajo sin chocar.
@export var legs := 0.0


func _ready() -> void:
	collision_layer = 1
	var box := BoxShape3D.new()
	box.size = size
	var body := CollisionShape3D.new()
	body.shape = box
	body.position = Vector3.DOWN * (size.y / 2)
	add_child(body)
	if not Platform.draws:
		return
	add_child(planks(size))
	if legs <= 0:
		return
	var leg := BoxMesh.new()
	leg.size = Vector3(0.28, legs, 0.28)
	leg.material = _material(DARK)
	for x: float in [-1, 1]:
		for z: float in [-1, 1]:
			var node := MeshInstance3D.new()
			node.mesh = leg
			node.position = Vector3(x * (size.x / 2 - 0.3), -legs / 2 - 0.02, z * (size.z / 2 - 0.3))
			add_child(node)


## El dibujo de las tablas, en una sola pieza para que sea barato.
static func planks(of: Vector3) -> MultiMeshInstance3D:
	var lengthwise := of.x >= of.z
	var length := of.x if lengthwise else of.z
	var count := maxi(1, roundi(length / PLANK))
	var step := length / count
	var plank := BoxMesh.new()
	plank.size = Vector3(step - 0.05, of.y, of.z) if lengthwise else Vector3(of.x, of.y, step - 0.05)
	var material := _material(Color.WHITE)
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	plank.material = material
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.use_colors = true
	many.mesh = plank
	many.instance_count = count
	for i in count:
		var along := -length / 2 + (i + 0.5) * step
		many.set_instance_transform(i, Transform3D(Basis.IDENTITY, Vector3(along if lengthwise else 0.0, -of.y / 2, 0.0 if lengthwise else along)))
		many.set_instance_color(i, LIGHT if i % 3 else DARK)
	var node := MultiMeshInstance3D.new()
	node.multimesh = many
	return node


static func _material(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 1
	return m
