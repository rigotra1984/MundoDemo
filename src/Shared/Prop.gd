@tool
class_name Prop
extends StaticBody3D
## Un objeto del escenario: modelo + colision. Para agregar uno al mapa, arrastra cualquier escena
## de escenas/props a Mundo.tscn. La colision se crea sola segun el tamaño del modelo.

enum Shape { NONE, TRUNK, BOX, MESH }

@export var model: PackedScene
@export var model_scale := 1.0
@export var collision := Shape.MESH
@export var trunk_radius := 0.4
## Cambia lo azul del modelo por rojo.
@export var red := false

## Radio en metros que ocupa en el suelo. Los animales lo usan para rodearlo.
var footprint := 0.0


func _ready() -> void:
	collision_layer = 1
	if not model:
		return
	var node: Node3D = model.instantiate()
	node.scale = Vector3.ONE * model_scale

	var meshes := node.find_children("*", "MeshInstance3D", true, false)
	if node is MeshInstance3D:
		meshes.append(node)
	for mesh: MeshInstance3D in meshes:
		if mesh.mesh and collision != Shape.NONE:
			_add_shape(mesh)
	if Platform.draws:
		if red:
			for mesh: MeshInstance3D in meshes:
				_paint_red(mesh)
		add_child(node)
	else:
		node.free() # el servidor solo necesita la colision


static func _paint_red(mesh: MeshInstance3D) -> void:
	var original := mesh.mesh.surface_get_material(0) as BaseMaterial3D
	if not original:
		return
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/tenir.gdshader")
	m.set_shader_parameter("atlas", original.albedo_texture)
	mesh.material_override = m


func _add_shape(mesh: MeshInstance3D) -> void:
	var t := Transform3D.IDENTITY
	var n: Node = mesh
	while n is Node3D:
		t = n.transform * t
		n = n.get_parent()
	var box := t * mesh.mesh.get_aabb()
	footprint = maxf(footprint, trunk_radius if collision == Shape.TRUNK else maxf(box.size.x, box.size.z) / 2)
	var body := CollisionShape3D.new()
	match collision:
		Shape.BOX:
			var b := BoxShape3D.new()
			b.size = box.size
			body.shape = b
			body.position = box.get_center()
		Shape.TRUNK:
			var c := CylinderShape3D.new()
			c.radius = trunk_radius
			c.height = box.size.y
			body.shape = c
			body.position = Vector3(0, box.get_center().y, 0)
		_:
			var c := ConcavePolygonShape3D.new()
			c.set_faces(t * mesh.mesh.get_faces())
			body.shape = c
	add_child(body)
