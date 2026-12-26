class_name Shoals
extends Node3D
## Bancos de peces de adorno: cada cliente tiene los suyos y no gastan red, como las aves (Birds). Dan vueltas a media
## agua y se apartan si te acercas. Los del lago que se asustan de verdad y se ven igual en todas partes son de FaunaSim.

const NEAR := 42.0  # mas lejos no se mueven ni se ven
const SHY := 4.0
## Cuantos en cada mapa y donde buscarles sitio, respecto a su centro.
const MAPS := {
	"Mundo": [Rect2(4, -30, 66, 66), 7],
	"Laguna": [Rect2(-5, -5, 10, 10), 1],
	"Banderas": [Rect2(-14, -44, 28, 66), 5],
	"CircuitoGrande": [Rect2(-85, -48, 180, 100), 16],
	"ArenaDelLago": [Rect2(-30, -30, 60, 60), 6],
}
const COLORS: Array[Color] = [Color("ff9a3c"), Color("5fb4e8"), Color("f2d24a"), Color("d6dde4"), Color("e8708a")]

class Shoal:
	var center: Vector3
	var radius := 4.0
	var speed := 1.0
	var turn := 0.0
	var tall := 1.0  # lo que suben y bajan
	var scare := Vector3.ZERO
	var fish: MultiMeshInstance3D
	var offsets: Array[Vector3] = []

static var _mesh: ArrayMesh

var _shoals: Array[Shoal] = []


## Igual que Greenery.dress: hay que esperar a la fisica para saber donde esta el fondo.
static func dress(map: Node3D, kind := "", at := Vector3.ZERO) -> void:
	if not Platform.draws:
		return
	var plan: Array = MAPS.get(kind if kind != "" else map.scene_file_path.get_file().get_basename(), [])
	if plan.is_empty():
		return
	var s := Shoals.new()
	s.position = at
	map.add_child(s)
	await s.get_tree().physics_frame
	await s.get_tree().physics_frame
	if is_instance_valid(s) and s.is_inside_tree():
		s._fill(plan[0], plan[1] / 2 if Platform.console else plan[1])


func _fill(area: Rect2, count: int) -> void:
	for tries in count * 12:
		if _shoals.size() >= maxi(1, count):
			return
		var at := Vector3(randf_range(area.position.x, area.end.x), 0, randf_range(area.position.y, area.end.y))
		var radius := randf_range(2.5, 6.0) if area.size.x > 20 else 2.2
		var deep := INF
		for d: Vector3 in [Vector3.ZERO, Vector3(1, 0, 0), Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 0, -1)]:
			deep = minf(deep, _depth(at + d * (radius + 1)))
		if deep < 1.7:
			continue
		var s := Shoal.new()
		s.radius = radius
		s.center = at + Vector3.DOWN * randf_range(minf(1.1, deep * 0.6), deep * 0.75)
		s.tall = minf(0.5, deep * 0.12)
		s.speed = randf_range(0.7, 1.3) * (1 if randf() < 0.5 else -1)
		s.turn = randf() * TAU
		var many := MultiMesh.new()
		many.transform_format = MultiMesh.TRANSFORM_3D
		many.use_colors = true
		many.mesh = _fish()
		many.instance_count = randi_range(7, 13) if area.size.x > 20 else 6
		var color := COLORS[_shoals.size() % COLORS.size()]
		for i in many.instance_count:
			s.offsets.append(Vector3(randf_range(-0.9, 0.9), randf_range(-0.5, 0.5), randf_range(-1.6, 1.6)))
			many.set_instance_color(i, color.lightened(randf() * 0.25).srgb_to_linear())
		s.fish = MultiMeshInstance3D.new()
		s.fish.multimesh = many
		s.fish.custom_aabb = AABB(s.center - Vector3(12, 6, 12), Vector3(24, 12, 24))
		s.fish.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(s.fish)
		_shoals.append(s)


## Metros de agua libre bajo la superficie, o 0 si ahi no hay agua.
func _depth(p: Vector3) -> float:
	var from := to_global(p) + Vector3.DOWN * 0.3
	if WaterVolume.depth_at(from) <= 0:
		return 0
	var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 14, 1))
	return 0.3 + from.y - hit.position.y if not hit.is_empty() else 12.0


func _process(delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if not camera:
		return
	var eye := to_local(camera.global_position)
	for s in _shoals:
		var far := eye.distance_to(s.center)
		s.fish.visible = far < NEAR
		if far >= NEAR:
			continue
		s.turn += delta * s.speed / s.radius
		var middle := s.center + Vector3(cos(s.turn) * s.radius, sin(s.turn * 2) * s.tall, sin(s.turn) * s.radius)
		var away := middle - eye
		var shy := away.normalized() * (SHY - away.length()) if away.length() < SHY else Vector3.ZERO
		shy.y = 0 # que no salten fuera ni se entierren
		s.scare = s.scare.lerp(shy, 1 - exp(-3 * delta))
		var t := Time.get_ticks_msec() * 0.001
		for i in s.offsets.size():
			var o := s.offsets[i]
			var a := s.turn + o.z / s.radius
			var r := s.radius + o.x
			var at := s.center + Vector3(cos(a) * r, sin(a * 2) * s.tall + o.y + 0.08 * sin(t * 1.3 + i), sin(a) * r) + s.scare
			var ahead := Vector3(-sin(a), 0, cos(a)) * signf(s.speed)
			var yaw := atan2(-ahead.x, -ahead.z) + 0.22 * sin(t * 9 + i * 1.7) # colea
			s.fish.multimesh.set_instance_transform(i, Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * (0.8 + 0.35 * absf(o.y))), at))


## Un pez de pocas caras que mira a -Z: un rombo alargado y la cola.
static func _fish() -> ArrayMesh:
	if _mesh:
		return _mesh
	var nose := Vector3(0, 0, -0.28)
	var back := Vector3(0, 0.01, 0.2)
	var top := Vector3(0, 0.12, -0.04)
	var low := Vector3(0, -0.11, -0.02)
	var left := Vector3(-0.055, 0, -0.06)
	var right := Vector3(0.055, 0, -0.06)
	var points := PackedVector3Array()
	for t: Array in [[nose, top, left], [nose, left, low], [nose, right, top], [nose, low, right], [back, left, top], [back, low, left], [back, top, right], [back, right, low]]:
		points.append_array(t)
	var tail := [back, Vector3(0, 0.11, 0.34), Vector3(0, -0.1, 0.34)]
	points.append_array(tail)
	points.append_array([tail[0], tail[2], tail[1]])
	var colors := PackedColorArray()
	for i in points.size():
		colors.append(Color(0.7, 0.75, 0.8) if points[i].y > 0.1 else Color.WHITE)
	_mesh = Terrain.make_mesh(points, colors)
	(_mesh.surface_get_material(0) as StandardMaterial3D).cull_mode = BaseMaterial3D.CULL_DISABLED
	return _mesh
