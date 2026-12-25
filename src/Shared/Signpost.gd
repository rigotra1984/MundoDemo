@tool
class_name Signpost
extends StaticBody3D
## Poste de madera de un cruce: una flecha con el dibujo de un portal. La flecha apunta hacia -Z del nodo.
## No dice nombre ni distancia: solo que por ahi hay algo.

const HEIGHT := 2.1

@export var color := Color("ffd35a")


func _ready() -> void:
	collision_layer = 1
	collision_mask = 0
	var post := CylinderShape3D.new()
	post.radius = 0.1
	post.height = HEIGHT + 1
	var body := CollisionShape3D.new()
	body.shape = post
	body.position.y = HEIGHT / 2 - 0.5
	add_child(body)
	if not Platform.draws:
		return
	_box(Vector3(0.16, HEIGHT + 1, 0.16), Vector3(0, HEIGHT / 2 - 0.5, 0), Deck.DARK)
	_box(Vector3(0.07, 0.46, 1.1), Vector3(0, HEIGHT - 0.35, -0.35), Deck.LIGHT)
	var tip := PrismMesh.new()
	tip.size = Vector3(0.46, 0.34, 0.07)
	_mesh(tip, Vector3(0, HEIGHT - 0.35, -1.07), Deck.LIGHT).rotation = Vector3(-PI / 2, 0, PI / 2)
	for side: float in [-0.045, 0.045]: # el arquito, por las dos caras
		for leg: float in [-0.13, 0.13]:
			_box(Vector3(0.02, 0.28, 0.07), Vector3(side, HEIGHT - 0.38, -0.4 + leg), Portal.STONE)
		_box(Vector3(0.02, 0.07, 0.36), Vector3(side, HEIGHT - 0.21, -0.4), Portal.STONE)
		_box(Vector3(0.015, 0.27, 0.2), Vector3(side, HEIGHT - 0.38, -0.4), color)


func _box(size: Vector3, at: Vector3, tint: Color) -> void:
	var box := BoxMesh.new()
	box.size = size
	_mesh(box, at, tint)


func _mesh(mesh: PrimitiveMesh, at: Vector3, tint: Color) -> MeshInstance3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = tint
	material.roughness = 1
	mesh.material = material
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.position = at
	add_child(node)
	return node
