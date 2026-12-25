@tool
class_name Terrain
extends StaticBody3D
## El suelo del valle, generado por una formula. Cliente y servidor ejecutan la misma formula,
## asi que siempre pisan exactamente el mismo terreno. Se ve en el editor porque es @tool.

enum Ground { GRASS, DIRT, SAND, STONE }

const SIZE := 200.0
const CELLS := 140
const CELL := SIZE / CELLS

const VILLAGE := Vector2(-36, 14)
const LAKE := Vector2(36, 4)
const ISLAND := Vector2(46, 0)
const HILL := Vector2(-22, -52)
const PATH: Array[Vector2] = [Vector2(-36, 14), Vector2(-20, 18), Vector2(-6, 13), Vector2(6, 9)]
const CAVE_PATH: Array[Vector2] = [Vector2(-31, -28), Vector2(-23, -25), Vector2(-17.1, -28), Vector2(-17.1, -35.5)]
const HILL_PATH: Array[Vector2] = [Vector2(-36, 14), Vector2(-38, -8), Vector2(-31, -28), Vector2(-22, -46)]

const GRASS_A := Color("6fa23f")
const GRASS_B := Color("8dba4c")
const GRASS_HIGH := Color("a8b56a")
const SAND_A := Color("d9c58c")
const SAND_B := Color("cdb478")
const ROCK_A := Color("8b8779")
const ROCK_B := Color("77746b")
const DIRT_A := Color("b08d5b")
const DIRT_B := Color("a07e4f")
const LAKE_BED := Color("6e7f5c")

# Se calculan una sola vez, aunque haya dos mapas cargados (servidor dentro del propio juego).
static var _heights: PackedFloat32Array
static var _points: PackedVector3Array
static var _mesh: ArrayMesh


func _ready() -> void:
	collision_layer = 1
	if _points.is_empty():
		_points = _build()
	var ground := ConcavePolygonShape3D.new()
	ground.set_faces(_points)
	_add_shape(ground, Vector3.ZERO)

	# Muros invisibles en el borde del mapa.
	for dir: Vector3 in [Vector3.RIGHT, Vector3.LEFT, Vector3.BACK, Vector3.FORWARD]:
		var wall := BoxShape3D.new()
		wall.size = Vector3(2.0 if dir.x != 0 else SIZE, 120, 2.0 if dir.z != 0 else SIZE)
		_add_shape(wall, dir * (SIZE / 2 - 6) + Vector3.UP * 20)

	if not Platform.draws:
		return
	if not _mesh:
		_mesh = make_mesh(_points, _colors(_points))
	var view := MeshInstance3D.new()
	view.mesh = _mesh
	add_child(view)


func _add_shape(shape: Shape3D, at: Vector3) -> void:
	var c := CollisionShape3D.new()
	c.shape = shape
	c.position = at
	add_child(c)


## Malla de triangulos sueltos con caras planas, estilo low-poly.
static func make_mesh(points: PackedVector3Array, colors: PackedColorArray) -> ArrayMesh:
	var normals := PackedVector3Array()
	normals.resize(points.size())
	for i in range(0, points.size(), 3):
		var n := (points[i + 2] - points[i]).cross(points[i + 1] - points[i]).normalized()
		normals[i] = n
		normals[i + 1] = n
		normals[i + 2] = n
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.roughness = 1
	m.metallic_specular = 0.1
	mesh.surface_set_material(0, m)
	return mesh


static func _build() -> PackedVector3Array:
	var points := PackedVector3Array()
	for x in CELLS:
		for z in CELLS:
			if _is_cave_mouth(x, z):
				continue
			var a := _vertex(x, z)
			var b := _vertex(x + 1, z)
			var c := _vertex(x + 1, z + 1)
			var d := _vertex(x, z + 1)
			if (x + z) % 2 == 0:
				points.append_array([a, b, c, a, c, d])
			else:
				points.append_array([a, b, d, b, c, d])
	return points


static func _colors(points: PackedVector3Array) -> PackedColorArray:
	var colors := PackedColorArray()
	colors.resize(points.size())
	for i in range(0, points.size(), 3):
		var a := points[i]
		var b := points[i + 1]
		var c := points[i + 2]
		var color := _color_of((a + b + c) / 3, (c - a).cross(b - a).normalized().y)
		colors[i] = color
		colors[i + 1] = color
		colors[i + 2] = color
	return colors


static func _vertex(x: int, z: int) -> Vector3:
	return Vector3(x * CELL - SIZE / 2, _height(x, z), z * CELL - SIZE / 2)


## Altura de un vertice de la malla.
static func _height(x: int, z: int) -> float:
	if _heights.is_empty():
		_heights.resize((CELLS + 1) * (CELLS + 1))
		for i in CELLS + 1:
			for j in CELLS + 1:
				_heights[i * (CELLS + 1) + j] = height_at(i * CELL - SIZE / 2, j * CELL - SIZE / 2)
	return _heights[x * (CELLS + 1) + z]


## Las celdas que faltan en la ladera para poder entrar en la cueva. El borde lo tapa Cave.
static func _is_cave_mouth(x: int, z: int) -> bool:
	var cx := (x + 0.5) * CELL - SIZE / 2
	var cz := (z + 0.5) * CELL - SIZE / 2
	return absf(cx - Cave.MOUTH_X) < 2.9 and absf(cz - Cave.MOUTH_Z) < 0.72


## Si un punto esta en el valle, y no en un mapa aparte.
static func contains(p: Vector3) -> bool:
	return absf(p.x) < SIZE and absf(p.z) < SIZE


## Altura exacta de la malla que se pisa, y mucho mas barata que height_at: solo interpola entre vertices.
static func surface_at(x: float, z: float) -> float:
	var gx := (x + SIZE / 2) / CELL
	var gz := (z + SIZE / 2) / CELL
	var i := clampi(int(gx), 0, CELLS - 1)
	var j := clampi(int(gz), 0, CELLS - 1)
	var u := gx - i
	var v := gz - j
	if (i + j) % 2 == 0:
		if u >= v:
			return _height(i, j) * (1 - u) + _height(i + 1, j) * (u - v) + _height(i + 1, j + 1) * v
		return _height(i, j) * (1 - v) + _height(i + 1, j + 1) * u + _height(i, j + 1) * (v - u)
	if u + v <= 1:
		return _height(i, j) * (1 - u - v) + _height(i + 1, j) * u + _height(i, j + 1) * v
	return _height(i + 1, j + 1) * (u + v - 1) + _height(i + 1, j) * (1 - v) + _height(i, j + 1) * (1 - u)


## La formula: altura del suelo en metros. El agua del lago esta en 0.
static func height_at(x: float, z: float) -> float:
	var p := Vector2(x, z)
	var h := 2.8 + 1.7 * _noise(x * 0.028, z * 0.028) + 0.45 * _noise(x * 0.1 + 7, z * 0.1)

	h = lerpf(h, 2.4, smooth(30, 14, p.distance_to(VILLAGE)))        # aldea: suelo llano
	h += 11 * pow(smooth(34, 3, p.distance_to(HILL)), 1.3)           # colina del mirador
	var shore := p.distance_to(LAKE) + 3.5 * _noise(x * 0.07, z * 0.07 + 3)
	h = lerpf(h, -7.5, smooth(39, 16, shore))                        # lago
	h += 9.4 * smooth(17, 3, p.distance_to(ISLAND))                  # isla

	# Trinchera llana que entra en la ladera hasta la boca de la cueva.
	if z > Cave.MOUTH_Z:
		h = lerpf(h, minf(h, Cave.MOUTH_FLOOR), smooth(5.6, 3, absf(x - Cave.MOUTH_X)) * smooth(-21, -26, z))

	var edge := maxf(absf(x), absf(z))
	return h + (20 + 7 * _noise(x * 0.06, z * 0.06)) * pow(smooth(76, 100, edge), 1.4) # montañas del borde


static func _color_of(p: Vector3, up: float) -> Color:
	var tint := 0.5 + 0.5 * _noise(p.x * 0.35, p.z * 0.35)
	if p.y < 0.75:
		var sand := SAND_A.lerp(SAND_B, tint)
		return sand.lerp(LAKE_BED, clampf(-p.y / 7, 0, 1)) if p.y < -1.2 else sand
	if up < 0.76:
		return ROCK_A.lerp(ROCK_B, tint)
	if _on_path(Vector2(p.x, p.z)):
		return DIRT_A.lerp(DIRT_B, tint)
	var grass := GRASS_A.lerp(GRASS_B, tint)
	return grass.lerp(GRASS_HIGH, 0.5) if p.y > 13 else grass


static func _on_path(p: Vector2) -> bool:
	return p.distance_to(VILLAGE) < 7 or distance(p, PATH) < 1.9 or distance(p, HILL_PATH) < 1.5 or distance(p, CAVE_PATH) < 1.4


## De que es el suelo en un punto; se usa para el sonido de los pasos.
static func ground_at(x: float, z: float) -> Ground:
	if surface_at(x, z) < 0.75:
		return Ground.SAND
	var slope := Vector2(surface_at(x + 0.7, z) - surface_at(x - 0.7, z), surface_at(x, z + 0.7) - surface_at(x, z - 0.7)).length() / 1.4
	if slope > 0.85:
		return Ground.STONE
	return Ground.DIRT if _on_path(Vector2(x, z)) else Ground.GRASS


## Distancia a un camino.
static func distance(p: Vector2, line: Array[Vector2]) -> float:
	var best := INF
	for i in range(1, line.size()):
		best = minf(best, p.distance_to(Geometry2D.get_closest_point_to_segment(p, line[i - 1], line[i])))
	return best


static func smooth(from: float, to: float, v: float) -> float:
	var t := clampf((v - from) / (to - from), 0, 1)
	return t * t * (3 - 2 * t)


# Ruido de valor clasico, de -1 a 1.
static func _noise(x: float, z: float) -> float:
	var xi := floori(x)
	var zi := floori(z)
	var fx := x - xi
	var fz := z - zi
	fx = fx * fx * (3 - 2 * fx)
	fz = fz * fz * (3 - 2 * fz)
	return lerpf(lerpf(hash2(xi, zi), hash2(xi + 1, zi), fx), lerpf(hash2(xi, zi + 1), hash2(xi + 1, zi + 1), fx), fz)


## Azar fijo para un par de enteros, de -1 a 1. Las mascaras imitan enteros de 32 bits.
static func hash2(x: int, z: int) -> float:
	var h := (x * 374761393 + z * 668265263) & 0xFFFFFFFF
	h = ((h ^ (h >> 13)) * 1274126177) & 0xFFFFFFFF
	return ((h ^ (h >> 16)) & 0xFFFF) / 32767.5 - 1
