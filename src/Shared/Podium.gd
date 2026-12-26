@tool
class_name Podium
extends StaticBody3D
## Tres escalones de piedra para los tres primeros de la Copa, y el trofeo delante. El frente es +Z.

const STEPS := [Vector3(0, 1.1, 0), Vector3(-1.7, 0.7, 0), Vector3(1.7, 0.4, 0)] # x y altura del 1.º, 2.º y 3.º
const COLORS := [Color("e8c46a"), Color("c3c8cf"), Color("c08a55")]
const WIDTH := 1.6


func _ready() -> void:
	collision_layer = 1
	collision_mask = 0
	for i in STEPS.size():
		var size := Vector3(WIDTH, STEPS[i].y, WIDTH)
		var at := Vector3(STEPS[i].x, STEPS[i].y / 2, 0)
		var box := BoxShape3D.new()
		box.size = size
		var body := CollisionShape3D.new()
		body.shape = box
		body.position = at
		add_child(body)
		if Platform.draws:
			_draw(_box(size), at, Portal.STONE)
			_draw(_box(Vector3(WIDTH + 0.04, 0.12, WIDTH + 0.04)), Vector3(at.x, STEPS[i].y - 0.05, 0), COLORS[i])
	if Platform.draws:
		_draw_trophy()


static func of_map(map: Node) -> Podium:
	for n in map.find_children("*", "StaticBody3D", true, false):
		if n is Podium:
			return n
	return null


## Donde se pone cada uno, mirando al frente. place: 0 es el campeon.
func spot(place: int) -> Transform3D:
	return global_transform.orthonormalized() * Transform3D(Basis(Vector3.UP, PI), STEPS[place])


func _draw_trophy() -> void:
	var foot := CylinderMesh.new()
	foot.top_radius = 0.1
	foot.bottom_radius = 0.22
	foot.height = 0.3
	var cup := CylinderMesh.new()
	cup.top_radius = 0.3
	cup.bottom_radius = 0.1
	cup.height = 0.45
	var ring := TorusMesh.new()
	ring.inner_radius = 0.1
	ring.outer_radius = 0.15
	_draw(_box(Vector3(0.6, 0.5, 0.6)), Vector3(0, 0.25, 1.3), Portal.STONE_DARK)
	_draw(foot, Vector3(0, 0.65, 1.3), COLORS[0], true)
	_draw(cup, Vector3(0, 1.0, 1.3), COLORS[0], true)
	for side: float in [-1, 1]:
		_draw(ring, Vector3(side * 0.31, 1.05, 1.3), COLORS[0], true).rotation.x = PI / 2


static func _box(size: Vector3) -> BoxMesh:
	var mesh := BoxMesh.new()
	mesh.size = size
	return mesh


func _draw(mesh: PrimitiveMesh, at: Vector3, color: Color, metal := false) -> MeshInstance3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.3 if metal else 1.0
	material.metallic = 0.6 if metal else 0.0
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material
	node.position = at
	add_child(node)
	return node
