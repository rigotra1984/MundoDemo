@tool
class_name Slab
extends Obstacle
## Un trozo del suelo de la arena. Avisa temblando y se hunde en un momento de la ronda que sale de una formula:
## depende del numero de ronda y de los ticks que lleva, asi que cliente y servidor coinciden sin mandar nada.

const TREMBLE := 90        # ticks de aviso
const FALL := 12.0         # aceleracion al hundirse
const BOTTOM := 9.0        # lo que baja, y ahi se queda
const NEVER := 1 << 30
const THICK := 0.7
const TONES := [Color("a58a63"), Color("93784f")]
const SIDE := Color("5e4a30")
const WARNING := Color("d9604a")

## Contorno visto desde arriba, convexo, respecto al nodo.
var outline: PackedVector2Array
## Su anillo cae en este orden: el primero a los first segundos y los demas cada every.
var index := 0
var count := 1
var first := 20.0
var every := 1.0
## Si no es 0, solo se hunde en esa ronda.
var only := 0
var tones := TONES

var _sunk := 0.0
var _material: StandardMaterial3D
var _tone := Color.WHITE
var _shaking := false


func _init() -> void:
	type = Type.SLAB


func _ready() -> void:
	super()
	var points := PackedVector3Array()
	for p in outline:
		points.append(Vector3(p.x, 0, p.y))
		points.append(Vector3(p.x, -THICK, p.y))
	var hull := ConvexPolygonShape3D.new()
	hull.points = points
	var body := CollisionShape3D.new()
	body.shape = hull
	add_child(body)


## Tick de la ronda en el que cede. El orden cambia de una ronda a otra.
func drops_at(bout: int) -> int:
	if bout <= 0 or only > 0 and bout != only:
		return NEVER
	return roundi((first + every * ((index * 5 + bout * 3) % count)) * Protocol.TICK_RATE) # 5 no divide a 6 ni a 12


func contains(p: Vector3) -> bool:
	return Geometry2D.is_point_in_polygon(Vector2(p.x - _home.origin.x, p.z - _home.origin.z), outline)


func _depth(bout: int, elapsed: float) -> float:
	var t := (elapsed - drops_at(bout)) * Protocol.DT
	return minf(BOTTOM, FALL / 2 * t * t) if t > 0 else 0.0


func place(_clock: int, bout := 0, elapsed := 0) -> void:
	var depth := _depth(bout, elapsed)
	if depth == _sunk:
		return
	_sunk = depth
	global_position = _home.origin + Vector3.DOWN * depth
	force_update_transform()


func _draw_at(_clock: float, bout := 0, elapsed := 0.0) -> void:
	var left := drops_at(bout) - elapsed
	_view.global_position = _home.origin + Vector3.DOWN * _depth(bout, elapsed)
	var shaking := left > 0 and left < TREMBLE
	if shaking:
		var fear := 1 - left / TREMBLE
		_view.global_position += Vector3(sin(elapsed * 1.9 + index), 0.6 * sin(elapsed * 2.7), cos(elapsed * 2.3 + index)) * (0.015 + 0.035 * fear)
		_material.albedo_color = _tone.lerp(WARNING, 0.25 + 0.45 * fear * (0.5 + 0.5 * sin(elapsed * 0.35)))
	elif _shaking:
		_material.albedo_color = _tone
	_shaking = shaking


## Segundos de aviso que le quedan en lo que se esta viendo, o -1: ArenaView le pone el crujido.
func is_shaking() -> bool:
	return _shaking


func middle() -> Vector3:
	var sum := Vector2.ZERO
	for p in outline:
		sum += p
	sum /= outline.size()
	return _home.origin + Vector3(sum.x, 0, sum.y)


func _build_view() -> void:
	_tone = tones[index % 2]
	_material = StandardMaterial3D.new()
	_material.albedo_color = _tone
	_material.roughness = 1
	var wall := StandardMaterial3D.new()
	wall.albedo_color = SIDE
	wall.roughness = 1
	var center := Vector2.ZERO
	for p in outline:
		center += p / outline.size()
	# Un pelin mas pequeño que la colision: la junta se ve y no se nota al pisarla.
	var rim := PackedVector2Array()
	for p in outline:
		rim.append(p.move_toward(center, 0.05))
	var top := PackedVector3Array()
	var sides := PackedVector3Array()
	for i in rim.size():
		var a := Vector3(rim[i].x, 0, rim[i].y)
		var b := Vector3(rim[(i + 1) % rim.size()].x, 0, rim[(i + 1) % rim.size()].y)
		var down := Vector3.DOWN * THICK
		top.append_array([Vector3(center.x, 0, center.y), a, b])
		sides.append_array([a, a + down, b, b, a + down, b + down])
	var mesh := ArrayMesh.new()
	_add_surface(mesh, top, _material)
	_add_surface(mesh, sides, wall)
	_view = Node3D.new()
	add_child(_view)
	_view.top_level = true
	_view.global_transform = _home
	var node := MeshInstance3D.new()
	node.mesh = mesh
	_view.add_child(node)


## Caras planas. El contorno va en el sentido de las agujas visto desde arriba, que es como Godot las quiere.
static func _add_surface(mesh: ArrayMesh, points: PackedVector3Array, material: Material) -> void:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for p in points:
		tool.add_vertex(p)
	tool.generate_normals()
	tool.commit(mesh)
	mesh.surface_set_material(mesh.get_surface_count() - 1, material)
