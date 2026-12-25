@tool
class_name Fence
extends StaticBody3D
## Una valla de madera, a lo largo del eje X del nodo. Una persona la salta; un animal no la cruza (FaunaSim la lee
## con ends). La construye igual en cliente y servidor.

const HEIGHT := 1.05
const THICK := 0.16
const POST_EVERY := 2.0
const SUNK := 0.6 # lo que baja el poste, para que no flote en una cuesta

@export var length := 4.0


func _ready() -> void:
	collision_layer = 1
	collision_mask = 0
	var box := BoxShape3D.new()
	box.size = Vector3(length, HEIGHT, THICK)
	var body := CollisionShape3D.new()
	body.shape = box
	body.position.y = HEIGHT / 2
	add_child(body)
	if Platform.draws:
		_draw_wood()


## Sus dos extremos, en (x, z) del mundo.
func ends() -> PackedVector2Array:
	var half := global_basis.x.normalized() * (length / 2)
	var a := global_position - half
	var b := global_position + half
	return PackedVector2Array([Vector2(a.x, a.z), Vector2(b.x, b.z)])


func _draw_wood() -> void:
	var gaps := maxi(1, roundi(length / POST_EVERY))
	var posts: Array[Transform3D] = []
	for i in gaps + 1:
		posts.append(Transform3D(Basis(Vector3.UP, 0.12 * Terrain.hash2(i, int(length))), Vector3(-length / 2 + i * length / gaps, (HEIGHT + 0.08 - SUNK) / 2, 0)))
	_many(Vector3(0.17, HEIGHT + 0.08 + SUNK, 0.17), posts, Deck.DARK)
	var rails: Array[Transform3D] = []
	for i in gaps:
		for y: float in [0.34, 0.6, 0.86]: # cada tabla un poco torcida
			rails.append(Transform3D(Basis(Vector3.BACK, 0.012 * Terrain.hash2(i, int(y * 10))), Vector3(-length / 2 + (i + 0.5) * length / gaps, y, 0)))
	_many(Vector3(length / gaps + 0.08, 0.13, 0.06), rails, Deck.LIGHT)


func _many(size: Vector3, spots: Array[Transform3D], color: Color) -> void:
	var box := BoxMesh.new()
	box.size = size
	var wood := StandardMaterial3D.new()
	wood.albedo_color = color
	wood.roughness = 1
	box.material = wood
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.mesh = box
	many.instance_count = spots.size()
	for i in spots.size():
		many.set_instance_transform(i, spots[i])
	var node := MultiMeshInstance3D.new()
	node.multimesh = many
	add_child(node)
