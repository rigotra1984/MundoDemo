class_name Greenery
extends Node3D
## Hierba, flores y arbustos en el suelo; algas y guijarros en el fondo del agua. Es decorado de cada cliente: no choca,
## no viaja y el servidor no sabe que existe. Se reparte solo al cargar cada mapa, mirando con un rayo de que es el suelo
## en cada sitio; por eso no hay que tocar nada al mover una casa o un camino.
## Va en trozos de CHUNK metros, para que de lejos no cueste nada.

const CHUNK := 24.0
const REACH := 48.0
## Lo que se siembra en cada mapa, respecto a su centro. land: la hierba; sea: el fondo.
const MAPS := {
	"Mundo": {land = Rect2(-88, -88, 176, 176), sea = Rect2(-10, -42, 92, 92)},
	"Banderas": {land = Rect2(-86, -48, 172, 96), sea = Rect2(-20, -68, 40, 95)},
	"Gallinero": {land = Rect2(-62, -52, 124, 104)},
	"Ruinas": {land = Rect2(-75, -48, 150, 96)},
	"CircuitoGrande": {sea = Rect2(-90, -52, 190, 108)},
	"ArenaDelLago": {sea = Rect2(-36, -36, 72, 72)},
}
const GRASS: Array[Color] = [Color("7db045"), Color("6a9c3a"), Color("98c256"), Color("5c8f3b")]
const FLOWERS: Array[Color] = [Color("f4e06a"), Color("f2f0ea"), Color("e58fb1"), Color("9d8fe0")]
const BUSHES: Array[Color] = [Color("4f8a3a"), Color("5f9a3f"), Color("3f7a44"), Color("6fa548")]
const WEEDS: Array[Color] = [Color("3f8f5a"), Color("5fa04a"), Color("2f7a63"), Color("9a7a3f"), Color("8a4a5c")]
const PEBBLES: Array[Color] = [Color("8b8779"), Color("a39c88"), Color("6f6c63")]

static var _meshes := {}

## Las siembras: tipo -> trozo -> [[Transform3D, Color]...]
var _beds := {}
var _paths: Array[Block] = []


## Siembra un mapa ya puesto en el mundo. Espera a que la fisica sepa de el: los rayos preguntan a sus colisiones.
static func dress(map: Node3D, kind := "") -> void:
	if not Platform.draws:
		return
	var plan: Dictionary = MAPS.get(kind if kind != "" else map.scene_file_path.get_file().get_basename(), {})
	if plan.is_empty():
		return
	var g := Greenery.new()
	g.name = "Verde"
	map.add_child(g)
	await g.get_tree().physics_frame
	await g.get_tree().physics_frame
	if is_instance_valid(g) and g.is_inside_tree():
		g._sow(plan)


func _sow(plan: Dictionary) -> void:
	for b in get_parent().find_children("*", "StaticBody3D", true, false):
		if b is Block and not b.solid: # un camino pintado
			_paths.append(b)
	var thin := 1.5 if Platform.console else 1.0
	if plan.has("land"):
		_sow_land(plan.land, 1.0 * thin)
	if plan.has("sea"):
		_sow_sea(plan.sea, 2.1 * thin)
	for kind: String in _beds:
		for chunk: Vector2i in _beds[kind]:
			_plant(kind, chunk, _beds[kind][chunk])
	_beds.clear()


# ---------- Donde ----------

func _sow_land(r: Rect2, step: float) -> void:
	for i in int(r.size.x / step):
		for j in int(r.size.y / step):
			var p := Vector3(r.position.x + (i + 0.5 + 0.48 * Terrain.hash2(i, j)) * step, 0, r.position.y + (j + 0.5 + 0.48 * Terrain.hash2(j + 900, i)) * step)
			# Corros: en unos sitios espesa y en otros nada.
			var thick := Terrain._noise(p.x * 0.09 + 40, p.z * 0.09) + 0.35 * Terrain.hash2(i + 77, j)
			if thick < -0.25:
				continue
			var hit := _ground(p, 40, 70)
			if hit.is_empty() or not _is_grass(hit):
				continue
			var luck := Terrain.hash2(i + 31, j + 17)
			var at: Vector3 = hit.position
			_add("hierba", at, lerpf(0.75, 1.35, 0.5 + 0.5 * luck), GRASS[absi(i * 7 + j * 3) % GRASS.size()])
			if luck > 0.86:
				_add("flor", at + Vector3(0.3, 0, 0.2), 1.0, FLOWERS[int(absf(thick) * 40 + i / 6) % FLOWERS.size()])
			elif luck < -0.93 and thick > 0.25 and _has_room(at, 0.9):
				_add_bush(at, i, j)
	# Y al pie de los arboles y las rocas, que es donde crecen.
	for tree in get_parent().find_children("*", "StaticBody3D", true, false):
		if tree is not Prop or not (tree.name.begins_with("Pino") or tree.name.begins_with("Arbol") or tree.name.begins_with("RocaGrande")):
			continue
		var home: Vector3 = to_local(tree.global_position)
		var seed_ := int(home.x * 13 + home.z * 7)
		if not r.has_point(Vector2(home.x, home.z)):
			continue
		for k in 1 + absi(seed_) % 2:
			var turn := Terrain.hash2(seed_, k) * PI
			var out: float = (tree as Prop).footprint * tree.global_basis.get_scale().x + 0.75 + 0.3 * Terrain.hash2(k, seed_)
			var spot := _ground(home + Vector3(cos(turn), 0, sin(turn)) * out, 40, 70)
			if not spot.is_empty() and _is_grass(spot) and _has_room(spot.position, 0.5):
				_add_bush(spot.position, seed_, k)


func _add_bush(at: Vector3, i: int, j: int) -> void:
	_add("arbusto", at + Vector3.DOWN * 0.05, 0.9 + 0.35 * Terrain.hash2(i + 5, j + 5), BUSHES[absi(i + j * 3) % BUSHES.size()])


func _sow_sea(r: Rect2, step: float) -> void:
	for i in int(r.size.x / step):
		for j in int(r.size.y / step):
			var p := Vector3(r.position.x + (i + 0.5 + 0.48 * Terrain.hash2(i, j)) * step, 0, r.position.y + (j + 0.5 + 0.48 * Terrain.hash2(j + 900, i)) * step)
			var thick := Terrain._noise(p.x * 0.13, p.z * 0.13 + 60)
			var luck := Terrain.hash2(i + 31, j + 17)
			if thick < 0.05 and luck < 0.55:
				continue
			var hit := _ground(p, -0.5, 14)
			if hit.is_empty() or hit.position.y > -1.3 or hit.normal.y < 0.7:
				continue
			if hit.collider is Deck or hit.collider is Obstacle:
				continue
			var at: Vector3 = hit.position
			if thick < 0.05:
				_add("guijarro", at, 0.7 + 0.5 * absf(thick), PEBBLES[absi(i + j) % PEBBLES.size()])
				continue
			var tall := minf(lerpf(0.9, 2.6, 0.5 + 0.5 * luck), -at.y - 0.9) # que no asome
			_add("alga", at, tall, WEEDS[absi(int(thick * 9) + i / 5 + j / 7) % WEEDS.size()])


## Lo primero que hay debajo de un punto, en coordenadas del mapa. up y down, desde y hasta donde se mira.
func _ground(p: Vector3, up: float, down: float) -> Dictionary:
	var from := to_global(Vector3(p.x, up, p.z))
	var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * down, 1))
	if not hit.is_empty():
		hit.position = to_local(hit.position)
	return hit


func _is_grass(hit: Dictionary) -> bool:
	var at: Vector3 = hit.position
	if hit.collider is Terrain:
		return Terrain.ground_at(at.x, at.z) == Terrain.Ground.GRASS and Terrain.ground_at(at.x + 0.5, at.z + 0.5) == Terrain.Ground.GRASS
	if hit.collider is not Block or hit.collider.kind != Block.Kind.GRASS or hit.normal.y < 0.7:
		return false
	for b in _paths:
		var q: Vector3 = b.global_transform.affine_inverse() * to_global(at)
		if b.kind != Block.Kind.GRASS and absf(q.x) < b.size.x / 2 + 0.2 and absf(q.z) < b.size.z / 2 + 0.2 and absf(q.y) < 0.5:
			return false
	return true


## Si cabe algo de ese radio sin meterse en una casa ni en un muro.
func _has_room(at: Vector3, radius: float) -> bool:
	var ball := SphereShape3D.new()
	ball.radius = radius
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = ball
	query.transform = Transform3D(Basis.IDENTITY, to_global(at) + Vector3.UP * (radius + 0.25))
	query.collision_mask = 1
	return get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty()


func _add(kind: String, at: Vector3, size: float, color: Color) -> void:
	var turn := Terrain.hash2(int(at.x * 31), int(at.z * 17)) * PI
	var wide := size if kind != "alga" else 1.0
	var place := Transform3D(Basis(Vector3.UP, turn).scaled(Vector3(wide, size, wide)), at)
	var chunk := Vector2i(floori(at.x / CHUNK), floori(at.z / CHUNK))
	_beds.get_or_add(kind, {}).get_or_add(chunk, []).append([place, color.lightened(0.08 * Terrain.hash2(int(at.z * 23), int(at.x * 11)))])


func _plant(kind: String, chunk: Vector2i, plants: Array) -> void:
	var origin := Vector3((chunk.x + 0.5) * CHUNK, 0, (chunk.y + 0.5) * CHUNK)
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.use_colors = true
	many.mesh = _mesh_of(kind)
	many.instance_count = plants.size()
	for i in plants.size():
		var t: Transform3D = plants[i][0]
		t.origin -= origin
		many.set_instance_transform(i, t)
		many.set_instance_color(i, (plants[i][1] as Color).srgb_to_linear())
	var bed := MultiMeshInstance3D.new()
	bed.multimesh = many
	bed.position = origin
	var bulky := kind == "arbusto"
	bed.visibility_range_end = (110.0 if bulky else REACH) + CHUNK
	bed.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if bulky else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(bed)


# ---------- Que forma tienen ----------

static func _mesh_of(kind: String) -> Mesh:
	if not _meshes.has(kind):
		var tool := SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		match kind:
			"hierba": _blades(tool, 7, 0.42, 0.06, 0.16, 0.13)
			"flor":
				_blades(tool, 2, 0.34, 0.025, 0.03, 0.03)
				_petals(tool, 0.36)
			"alga": _blades(tool, 5, 1.0, 0.09, 0.2, 0.16, 4)
			"arbusto": _leaves(tool)
			"guijarro":
				for k in 3:
					_ball(tool, Vector3(cos(k * 2.1) * 0.3, 0.04, sin(k * 2.1) * 0.3), Vector3(0.2, 0.12, 0.16) * (1 + 0.4 * (k % 2)), 6, 3)
		var mesh := tool.commit()
		var m := ShaderMaterial.new()
		m.shader = load("res://shaders/hierba.gdshader")
		m.set_shader_parameter("sway", {"hierba": 0.55, "flor": 0.5, "alga": 0.22, "arbusto": 0.03, "guijarro": 0.0}[kind])
		m.set_shader_parameter("speed", 0.9 if kind == "alga" else 1.6)
		m.set_shader_parameter("reach", 110.0 if kind == "arbusto" else REACH)
		mesh.surface_set_material(0, m)
		_meshes[kind] = mesh
	return _meshes[kind]


static func _point(tool: SurfaceTool, at: Vector3, light: float) -> void:
	tool.set_uv(Vector2(0, light))
	tool.set_color(Color.WHITE)
	tool.set_normal(Vector3.UP)
	tool.add_vertex(at)


## Un puñado de hojas que se abren hacia fuera y acaban en punta. joints: en cuantos tramos se doblan.
static func _blades(tool: SurfaceTool, count: int, height: float, width: float, spread: float, lean: float, joints := 1) -> void:
	for i in count:
		var turn := i * TAU / count + 0.5 * Terrain.hash2(i, 3)
		var out := Vector3(cos(turn), 0, sin(turn))
		var side := Vector3(-out.z, 0, out.x) * width
		var tall := height * (0.8 + 0.2 * Terrain.hash2(i, 8))
		var foot := out * spread * (0.4 + 0.6 * absf(Terrain.hash2(i, 5)))
		var at := func(f: float) -> Vector3: return foot + out * lean * f * f + Vector3.UP * tall * f
		for j in joints:
			var low := j / float(joints)
			var high := (j + 1) / float(joints)
			var a: Vector3 = at.call(low)
			var b: Vector3 = at.call(high)
			var wa := side * (1 - low * 0.5)
			var wb := side * (1 - high * 0.5)
			if j == joints - 1:
				for p: Array in [[a - wa, low], [a + wa, low], [b, high]]:
					_point(tool, p[0], p[1])
				continue
			for p: Array in [[a - wa, low], [a + wa, low], [b + wb, high], [a - wa, low], [b + wb, high], [b - wb, high]]:
				_point(tool, p[0], p[1])


static func _petals(tool: SurfaceTool, y: float) -> void:
	for i in 5:
		var a := i * TAU / 5
		var b := a + 0.9
		_point(tool, Vector3(0, y, 0), 0.7)
		_point(tool, Vector3(cos(a) * 0.09, y + 0.03, sin(a) * 0.09), 1)
		_point(tool, Vector3(cos(b) * 0.09, y + 0.03, sin(b) * 0.09), 1)


static func _leaves(tool: SurfaceTool) -> void:
	for b: Array in [[Vector3(0, 0.42, 0), Vector3(0.55, 0.5, 0.52)], [Vector3(0.42, 0.28, 0.14), Vector3(0.38, 0.34, 0.36)], [Vector3(-0.34, 0.3, 0.24), Vector3(0.4, 0.36, 0.38)], [Vector3(-0.06, 0.26, -0.42), Vector3(0.36, 0.32, 0.34)]]:
		_ball(tool, b[0], b[1], 7, 5)


## Una bola de pocas caras, algo abollada. Mas clara por arriba.
static func _ball(tool: SurfaceTool, at: Vector3, radius: Vector3, around: int, rings: int) -> void:
	var point := func(i: int, j: int) -> Vector3:
		var up := PI * j / rings
		var turn := TAU * (i % around) / around + 0.4 * (j % 2)
		var bump := 1 + 0.1 * Terrain.hash2(i % around + int(at.x * 50), j + int(at.z * 50))
		return at + Vector3(sin(up) * cos(turn), cos(up), sin(up) * sin(turn)) * radius * bump
	for j in rings:
		for i in around:
			var quad := [point.call(i, j), point.call(i + 1, j), point.call(i + 1, j + 1), point.call(i, j + 1)]
			for t: Array in [[0, 1, 2], [0, 2, 3]]:
				var tone := 0.0
				for k: int in t:
					tone += (quad[k].y - at.y) / radius.y
				tone = clampf(0.45 + tone / 6 + 0.12 * Terrain.hash2(i * 3 + t[1], j + int(at.x * 90)), 0, 1)
				for k: int in t:
					_point(tool, quad[k], tone)
