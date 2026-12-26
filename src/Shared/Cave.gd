@tool
class_name Cave
extends StaticBody3D
## La cueva bajo la colina del mirador. Es un tubo que sigue una lista de estaciones (STATIONS):
## cada una dice por donde pasa, a que altura esta el suelo y como es de ancha y alta.
## Igual que Terrain, es una formula: cliente y servidor obtienen exactamente la misma cueva.
## El hueco de la entrada lo deja Terrain, asi que este nodo tiene que quedarse en el origen.

const MOUTH_X := -17.143
const MOUTH_Z := -37.8
const MOUTH_FLOOR := 3.4

# Cada estacion: x, z, altura del suelo, media anchura y altura del techo.
# Entrada, bajada, sala grande, paso estrecho, sala de la laguna y el rincon del portal.
const STATIONS := [
	[MOUTH_X, -36.4, MOUTH_FLOOR + 0.08, 2.0, 3.6], [-17.2, -40.0, 3.35, 2.2, 3.8], [-17.6, -44.0, 2.5, 2.5, 3.8],
	[-19.0, -47.5, 1.6, 3.2, 4.2], [-21.0, -51.0, 1.0, 6.5, 6.5], [-23.5, -55.0, 0.8, 7.5, 7.5],
	[-26.0, -58.5, 0.3, 4.5, 5.0], [-28.5, -61.0, -0.8, 2.4, 3.6], [-31.5, -63.0, -2.0, 3.0, 4.2],
	[-35.0, -64.5, -2.6, 6.0, 5.5], [-39.0, -65.0, -2.6, 6.0, 5.3], [-43.0, -64.5, -2.4, 3.0, 3.2],
	[-47.0, -63.9, -2.9, 3.6, 4.9], # tras el cofre: aqui esta el portal de la cueva profunda
]

## Superficie de la laguna. El nodo "Laguna" de Mundo.tscn debe estar a esta altura.
const POOL_SURFACE := -2.75
const BIG_ROOM := Vector3(-23.5, 0.8, -55)
const POOL_ROOM := Vector3(-37, -2.6, -64.8)

const STEPS := 3
const FLOOR_CELLS := 10
const ARCH_CELLS := 11

class Ring:
	var t: float
	var center: Vector3
	var right: Vector3
	var half: float
	var height: float

## Un sitio de la cueva: t avanza de la entrada (0) al fondo; u va de pared (-1) a pared (1).
class Spot:
	var t := 0.0
	var u := 99.0
	var half := 1.0

static var _from: PackedVector2Array # tramos entre anillos vistos desde arriba: donde empiezan...
static var _line: PackedVector2Array # ...y hasta donde llegan. Los llena _make_rings.
static var _rings := _make_rings()
static var _points: PackedVector3Array
static var _colors: PackedColorArray


func _ready() -> void:
	collision_layer = 1
	if _points.is_empty():
		_build()
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(_points)
	var body := CollisionShape3D.new()
	body.shape = shape
	add_child(body)
	if Platform.draws:
		var view := MeshInstance3D.new()
		view.mesh = Terrain.make_mesh(_points, _colors)
		add_child(view)


# ---------- Consultas ----------

## Busca el punto de la cueva mas cercano.
static func locate(x: float, z: float) -> Spot:
	var p := Vector2(x, z)
	var best := INF
	var i := 0
	for k in _from.size():
		var d := p.distance_squared_to(Geometry2D.get_closest_point_to_segment(p, _from[k], _from[k] + _line[k]))
		if d < best:
			best = d
			i = k
	var a := _rings[i]
	var b := _rings[i + 1]
	var raw := (p - _from[i]).dot(_line[i]) / _line[i].length_squared()
	var f := clampf(raw, 0, 1)
	var spot := Spot.new()
	spot.t = lerpf(a.t, b.t, f)
	spot.half = lerpf(a.half, b.half, f)
	if i == 0 and raw < -0.05 or i == _from.size() - 1 and raw > 1.05:
		return spot # antes de la entrada o detras del fondo: fuera
	var right := a.right.lerp(b.right, f)
	spot.u = Vector2(right.x, right.z).dot(p - _from[i] - _line[i] * f) / spot.half
	return spot


## 0 fuera; dentro crece de 0 (entrada) a 1 (donde ya no llega la luz del dia).
static func depth_at(p: Vector3) -> float:
	if p.x < -52 or p.x > -10 or p.z < -78 or p.z > -36:
		return 0
	var spot := locate(p.x, p.z)
	if absf(spot.u) > 1.15:
		return 0
	var s := _at(spot.t)
	return 0.0 if p.y < s[2] - 3 or p.y > s[2] + s[4] + 0.5 else clampf(spot.t / 3.5, 0.02, 1)


## Altura del suelo de la cueva (solo tiene sentido si |u| es menor que 1).
static func floor_at(x: float, z: float) -> float:
	return floor_in(locate(x, z))


static func floor_in(spot: Spot) -> float:
	return _floor(spot.t, spot.u)


static func _floor(t: float, u: float) -> float:
	var a := absf(u)
	var pool := Terrain.smooth(8.7, 9.6, t) * Terrain.smooth(10.8, 9.9, t) * Terrain.smooth(0.8, 0.2, a)
	return _at(t)[2] - 1.9 * pool + 0.25 * a * a * a + 0.05 * Terrain.hash2(int(t * STEPS), int(u * 7))


## Estacion intermedia, con curva suave entre las de la lista.
static func _at(t: float) -> PackedFloat64Array:
	var i := clampi(int(t), 0, STATIONS.size() - 2)
	var f := clampf(t - i, 0, 1)
	var before: Array = STATIONS[maxi(i - 1, 0)]
	var a: Array = STATIONS[i]
	var b: Array = STATIONS[i + 1]
	var after: Array = STATIONS[mini(i + 2, STATIONS.size() - 1)]
	var s := PackedFloat64Array()
	for k in 5:
		s.append(cubic_interpolate(a[k], b[k], before[k], after[k], f))
	return s


# ---------- Construccion ----------

static func _make_rings() -> Array[Ring]:
	var rings: Array[Ring] = []
	for i in (STATIONS.size() - 1) * STEPS + 1:
		var t := i / float(STEPS)
		var s := _at(t)
		var a := _at(maxf(t - 0.1, 0))
		var b := _at(minf(t + 0.1, STATIONS.size() - 1))
		var r := Ring.new()
		r.t = t
		r.center = Vector3(s[0], s[2], s[1])
		r.right = Vector3(b[0] - a[0], 0, b[1] - a[1]).normalized().cross(Vector3.UP)
		r.half = s[3]
		r.height = s[4]
		rings.append(r)
	_from.clear()
	_line.clear()
	for i in rings.size() - 1:
		var here := Vector2(rings[i].center.x, rings[i].center.z)
		_from.append(here)
		_line.append(Vector2(rings[i + 1].center.x, rings[i + 1].center.z) - here)
	return rings


static func _floor_point(r: int, k: int) -> Vector3:
	var ring := _rings[r]
	var u := k * 2.0 / FLOOR_CELLS - 1
	var p := ring.center + ring.right * (u * ring.half)
	return Vector3(p.x, _floor(ring.t, u), p.z)


# El arco va de la pared derecha (k = 0) a la izquierda pasando por el techo.
static func _arch_point(r: int, k: int) -> Vector3:
	if k == 0:
		return _floor_point(r, FLOOR_CELLS)
	if k == ARCH_CELLS:
		return _floor_point(r, 0)
	var ring := _rings[r]
	var angle := k * PI / ARCH_CELLS
	var rough := 1 + (0.04 if r == 0 else 0.1) * Terrain.hash2(r * 31 + k, k * 17 + r)
	return ring.center + ring.right * (cos(angle) * ring.half * rough) \
		+ Vector3.UP * (pow(sin(angle), 0.75) * ring.height * rough)


# "toward" es un punto del lado desde el que se ve la cara: decide el orden de los vertices.
static func _tri(a: Vector3, b: Vector3, c: Vector3, toward: Vector3, color: Color) -> void:
	var mid := (a + b + c) / 3
	color *= 1 + 0.12 * Terrain.hash2(int(mid.x * 9), int(mid.z * 9 + mid.y * 5))
	color.a = 1
	_points.append(a)
	if (c - a).cross(b - a).dot(toward - mid) < 0:
		_points.append(c)
		_points.append(b)
	else:
		_points.append(b)
		_points.append(c)
	for i in 3:
		_colors.append(color)


static func _quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, toward: Vector3, color: Color) -> void:
	_tri(a, b, c, toward, color)
	_tri(a, c, d, toward, color)


static func _cone(foot: Vector3, radius: float, height: float, color: Color) -> void:
	for k in 5:
		var a := foot + Vector3(radius, 0, 0).rotated(Vector3.UP, k * TAU / 5)
		var b := foot + Vector3(radius, 0, 0).rotated(Vector3.UP, (k + 1) * TAU / 5)
		_tri(a, b, foot + Vector3.UP * height, ((a + b) / 2 - foot) * 9 + foot, color)


static func _bulge(p: Vector3, back: Vector3, k: int) -> Vector3:
	return p.lerp(back, 0.5) + Vector3(-0.5 + 0.45 * Terrain.hash2(k, 41), 0.35 * Terrain.hash2(k, 42), 0.35 * Terrain.hash2(k, 43))


## Portal de roca: une el arco de la entrada con el hueco del terreno. Su borde queda enterrado en la ladera.
static func _portal(k: int, layer: int) -> Vector3:
	var arch := _arch_point(0, k)
	if layer == 0:
		return arch
	var angle := k * PI / ARCH_CELLS
	var side := signf(cos(angle))
	# El borde asoma por encima de la ladera (capa 2) y luego se entierra en ella (capa 3).
	var y := MOUTH_FLOOR - 0.4 + 7.2 * pow(maxf(sin(angle), 0), 0.35)
	var rim := Vector3(MOUTH_X + 4.4 * side * pow(absf(cos(angle)), 0.35), y, -37.4 - (y - MOUTH_FLOOR) * 0.15)
	if layer == 2:
		return rim
	if layer == 3:
		return rim + Vector3(0.5 * side, -1.1, -1.7)
	var n := Terrain.hash2(k * 7, 3)
	return arch.lerp(rim, 0.45) + Vector3(0, 0.25 * n, 0.55 + 0.35 * n)


static func _build() -> void:
	var rock := Color("8b8779")
	var wall := Color("6d6672")
	var ground := Color("7b6c5c")
	var last := _rings.size() - 1
	for r in last:
		var ring := _rings[r]
		var inside := (ring.center + _rings[r + 1].center) / 2 + Vector3.UP * ring.height * 0.45
		var tint := rock.lerp(wall, clampf(ring.t / 2, 0, 1))
		for k in FLOOR_CELLS:
			_quad(_floor_point(r, k), _floor_point(r, k + 1), _floor_point(r + 1, k + 1), _floor_point(r + 1, k), inside + Vector3.UP * 9, ground)
		for k in ARCH_CELLS:
			_quad(_arch_point(r, k), _arch_point(r, k + 1), _arch_point(r + 1, k + 1), _arch_point(r + 1, k), inside, tint)

	# Pared del fondo.
	var end := _rings[last]
	var back := end.center + end.right.cross(Vector3.UP) * 0.8 + Vector3.UP * end.height * 0.4
	var room := _rings[last - 3].center + Vector3.UP
	for k in ARCH_CELLS:
		var a := _arch_point(last, k)
		var b := _arch_point(last, k + 1)
		var c := _bulge(b, back, k + 1)
		var d := _bulge(a, back, k)
		_quad(a, b, c, d, room, wall)
		_tri(d, c, back, room, wall)
	var right := _bulge(_arch_point(last, 0), back, 0)
	var left := _bulge(_arch_point(last, ARCH_CELLS), back, ARCH_CELLS)
	var low := (right + left) / 2 + Vector3(0, -0.25, 0)
	for k in FLOOR_CELLS:
		_tri(_floor_point(last, k), _floor_point(last, k + 1), low, room, wall)
	_tri(_arch_point(last, 0), right, low, room, wall)
	_tri(_arch_point(last, ARCH_CELLS), left, low, room, wall)
	_tri(right, back, low, room, wall)
	_tri(left, back, low, room, wall)

	for layer in 3:
		var toward := Vector3(MOUTH_X, 6, -20) if layer < 2 else Vector3(MOUTH_X, 40, -30)
		for k in ARCH_CELLS:
			_quad(_portal(k, layer), _portal(k + 1, layer), _portal(k + 1, layer + 1), _portal(k, layer + 1), toward, rock)

	# Estalactitas por el techo y estalagmitas junto a las paredes.
	for i in 46:
		var a := 0.5 + 0.5 * Terrain.hash2(i, 71)
		var b := Terrain.hash2(i, 72)
		var c := 0.5 + 0.5 * Terrain.hash2(i, 73)
		var t := lerpf(3.4, 6.2, a) if i % 5 < 3 else lerpf(8.4, 10.7, a)
		var hanging := i % 3 != 0
		var u := b * 0.75 if hanging else signf(b) * lerpf(0.76, 0.9, c)
		var s := _at(t)
		var ring := _rings[clampi(int(t * STEPS), 0, last)]
		var foot := Vector3(s[0], 0, s[1]) + ring.right * (u * s[3])
		if hanging:
			foot.y = s[2] + s[4] * pow(1 - u * u, 0.375) + 0.25
			_cone(foot, 0.22 + 0.25 * c, -(0.8 + 1.3 * c), wall)
		else:
			foot.y = _floor(t, u) - 0.1
			_cone(foot, 0.25 + 0.2 * c, 0.6 + 1.0 * a, wall)
