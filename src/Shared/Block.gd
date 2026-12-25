@tool
class_name Block
extends StaticBody3D
## Un trozo de terreno para los mapas aparte: un bloque de hierba, tierra o piedra, o una cuesta. El origen es el
## centro de la cara de arriba. Con drop, el lado +X baja esos metros y queda una rampa.

enum Kind { GRASS, DIRT, STONE, SAND }

const TOPS := [[Color("6fa23f"), Color("8dba4c")], [Color("b08d5b"), Color("a07e4f")], [Color("8b8779"), Color("77746b")], [Color("d9c58c"), Color("cdb478")]]
const SIDES := [[Color("8a6f4a"), Color("77603f")], [Color("8a6f4a"), Color("77603f")], [Color("7b776b"), Color("68655c")], [Color("a99a6a"), Color("978a5e")]]
const PATCH := 3.0 # lado de cada mancha de color, para que no sea un tablero liso

@export var kind := Kind.GRASS
@export var size := Vector3(4, 2, 4)
@export var drop := 0.0
## Falso para lo que solo se ve, como un camino pintado sobre la hierba.
@export var solid := true


func _ready() -> void:
	collision_layer = 1
	collision_mask = 0
	if solid:
		var body := CollisionShape3D.new()
		if drop == 0:
			var box := BoxShape3D.new()
			box.size = size
			body.shape = box
			body.position = Vector3.DOWN * (size.y / 2)
		else:
			var hull := ConvexPolygonShape3D.new()
			var points := PackedVector3Array()
			for x: float in [-0.5, 0.5]:
				for z: float in [-0.5, 0.5]:
					points.append(Vector3(x * size.x, _top(x), z * size.z))
					points.append(Vector3(x * size.x, -size.y, z * size.z))
			hull.points = points
			body.shape = hull
		add_child(body)
	if Platform.draws:
		_draw_faces()


## Altura de la cara de arriba, con x de -0,5 a 0,5.
func _top(x: float) -> float:
	return -drop * (x + 0.5)


func _draw_faces() -> void:
	var points := PackedVector3Array()
	var colors := PackedColorArray()
	var bottom := func(u: float, v: float) -> Vector3: return Vector3(u * size.x, -size.y, v * size.z)
	_face(points, colors, TOPS[kind], Vector2(size.x, size.z), func(u: float, v: float) -> Vector3: return Vector3(u * size.x, _top(u), v * size.z))
	if solid:
		_face(points, colors, SIDES[kind], Vector2(size.z, size.x), func(u: float, v: float) -> Vector3: return bottom.call(v, u))
		for side: float in [-0.5, 0.5]:
			var along := side * 2
			_face(points, colors, SIDES[kind], Vector2(size.x, size.y), func(u: float, v: float) -> Vector3:
				return Vector3(-u * along * size.x, lerpf(_top(-u * along), -size.y, 0.5 + v), -side * size.z))
			_face(points, colors, SIDES[kind], Vector2(size.z, size.y), func(u: float, v: float) -> Vector3:
				return Vector3(side * size.x, lerpf(_top(side), -size.y, 0.5 + v), -u * along * size.z))
	var view := MeshInstance3D.new()
	view.mesh = Terrain.make_mesh(points, colors)
	add_child(view)


## Una cara partida en manchas. at(u, v), de -0,5 a 0,5, da cada punto; se ve por el lado en que u y v van al derecho.
static func _face(points: PackedVector3Array, colors: PackedColorArray, tones: Array, extent: Vector2, at: Callable) -> void:
	var nu := clampi(roundi(extent.x / PATCH), 1, 40)
	var nv := clampi(roundi(extent.y / PATCH), 1, 40)
	for i in nu:
		for j in nv:
			var a: Vector3 = at.call(i / float(nu) - 0.5, j / float(nv) - 0.5)
			var b: Vector3 = at.call((i + 1) / float(nu) - 0.5, j / float(nv) - 0.5)
			var c: Vector3 = at.call((i + 1) / float(nu) - 0.5, (j + 1) / float(nv) - 0.5)
			var d: Vector3 = at.call(i / float(nu) - 0.5, (j + 1) / float(nv) - 0.5)
			var order := [a, b, c, a, c, d] if (i + j) % 2 == 0 else [a, b, d, b, c, d]
			for k in 6:
				points.append(order[k])
				colors.append((tones[0] as Color).lerp(tones[1], 0.5 + 0.5 * Terrain.hash2(i * 2 + k / 3 + int(extent.x), j + int(extent.y) * 7)))
