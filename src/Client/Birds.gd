class_name Birds
extends Node3D
## Aves. Son puro decorado, asi que cada cliente tiene las suyas y no gastan red:
## bandadas que cruzan el cielo y pajaritos en el suelo que echan a volar cuando te acercas.

class Bird:
	var body: MeshInstance3D
	var left: MeshInstance3D
	var right: MeshInstance3D
	var size := 1.0
	var offset: Vector3   # su sitio en la bandada
	var from: Vector3
	var to: Vector3
	var phase := 0.0
	var flap := 0.0
	var wait := 0.0
	var air := -1.0       # progreso del vuelo de 0 a 1, o -1 si esta posado
	var duration := 0.0
	var next_hop := 0.0
	var pecking := false

class Flock:
	var members: Array[Bird] = []
	var center: Vector3
	var radius := 0.0
	var speed := 0.0
	var angle := 0.0
	var voice := ""
	var voice_in := 0.0

class Group:
	var members: Array[Bird] = []
	var spot := 0

# Donde se posan los pajaritos: aldea, caminos, prado, orilla e isla.
const SPOTS: Array[Vector2] = [Vector2(-28, 15), Vector2(-37, 25), Vector2(-12, 15), Vector2(-6, 20), Vector2(-20, 9), Vector2(-36, -10),
	Vector2(-24, -20), Vector2(-2, -14), Vector2(-12, 34), Vector2(43, 2), Vector2(-52, 12), Vector2(-17, -20)]

# Cuerpo, por anillos de proa a popa: z, altura, ancho, alto.
const RINGS := [[-0.42, 0.27, 0.02, 0.02], [-0.34, 0.28, 0.09, 0.09], [-0.22, 0.25, 0.1, 0.1], [0.0, 0.17, 0.14, 0.13], [0.22, 0.17, 0.08, 0.07], [0.52, 0.19, 0.11, 0.012]]
const BEAK := Color("e0a23c")

var _flocks: Array[Flock] = []
var _groups: Array[Group] = []
var _meshes := {}


func _ready() -> void:
	var white := Color("f2f0ea")
	var grey := Color("8f979c")
	var black := Color("2f3036")
	_add_flock(Vector3(36, 15, 4), 24, 5.5, 6, 1.5, white, grey, "")
	_add_flock(Vector3(8, 21, 30), 34, 6, 5, 1.3, white, grey, "")
	_add_flock(Vector3(-24, 27, -40), 30, 5, 5, 1.2, black, black, "cuervo")
	_add_flock(Vector3(-50, 24, 40), 26, 5, 4, 1.2, black, black, "cuervo")
	for g in 6:
		var group := Group.new()
		group.spot = g * 2
		for i in 3 + g % 3:
			var b := _make(Color("8a6340"), Color("d9c3a0"), 0.42) if g % 2 == 0 else _make(Color("4f7fae"), Color("e09a3a"), 0.42)
			b.to = _perch(group.spot)
			b.from = b.to
			b.body.position = b.to
			group.members.append(b)
		_groups.append(group)


func _add_flock(center: Vector3, radius: float, speed: float, count: int, size: float, back: Color, wing: Color, voice: String) -> void:
	var f := Flock.new()
	for i in count:
		var b := _make(back, wing, size)
		var row := (i + 1) / 2
		b.offset = Vector3(row * (1.9 if i % 2 == 0 else -1.9), randf_range(-0.6, 0.6), row * 1.8 + randf()) # en V
		f.members.append(b)
	f.center = center
	f.radius = radius
	f.speed = speed
	f.angle = randf() * TAU
	f.voice = voice
	f.voice_in = randf() * 15
	_flocks.append(f)


static func _perch(spot: int) -> Vector3:
	var p := SPOTS[spot] + Vector2.from_angle(randf() * TAU) * (0.4 + randf() * 1.8)
	return Vector3(p.x, Terrain.surface_at(p.x, p.y), p.y)


func update(people: PackedVector3Array, delta: float) -> void:
	for f in _flocks:
		_fly(f, delta)
	for g in _groups:
		if _is_scared(g, people):
			_scatter(g, people)
		for b in g.members:
			_live(b, SPOTS[g.spot], delta)


func _fly(f: Flock, delta: float) -> void:
	f.angle += f.speed / f.radius * delta
	var r := f.radius * (1 + 0.25 * sin(f.angle * 1.7))
	var lead := f.center + Vector3(cos(f.angle) * r, 2.5 * sin(f.angle * 2.3), sin(f.angle) * r)
	var turn := Basis(Vector3.UP, -f.angle - PI) # tangente al circulo
	var banked := turn * Basis(Vector3.BACK, 0.22)
	for b in f.members:
		b.phase += delta
		b.body.transform = Transform3D(banked.scaled_local(Vector3.ONE * b.size), lead + turn * b.offset + Vector3.UP * 0.3 * sin(b.phase * 1.3 + b.offset.x))
		# Aletea un rato y planea otro.
		b.flap += delta * 9
		_wings(b, 0.12 if sin(b.phase * 0.8 + b.offset.z) > 0.35 else 0.65 * sin(b.flap), delta)
	if f.voice == "":
		return
	f.voice_in -= delta
	if f.voice_in <= 0:
		f.voice_in = 7 + randf() * 14
		Sfx.play(f.voice, lead, -4, 1, 75)


func _is_scared(g: Group, people: PackedVector3Array) -> bool:
	for b in g.members:
		if b.air < 0:
			for p in people:
				if p.distance_squared_to(b.body.position) < 5.5 * 5.5:
					return true
	return false


## Uno se asusta y se van todos, a un sitio donde no haya nadie.
func _scatter(g: Group, people: PackedVector3Array) -> void:
	for tries in 8:
		g.spot = randi() % SPOTS.size()
		var there := Vector3(SPOTS[g.spot].x, 2, SPOTS[g.spot].y)
		var free := there.distance_to(g.members[0].body.position) > 9
		for p in people:
			free = free and p.distance_to(there) > 12
		if free:
			break
	for b in g.members:
		if b.air >= 0:
			continue
		b.from = b.body.position
		b.to = _perch(g.spot)
		b.air = 0
		b.wait = randf() * 0.35
		b.duration = b.from.distance_to(b.to) / 7.5 + 1.5
	Sfx.play("salto", g.members[0].body.position, -8, 1.5, 20) # revuelo de alas


func _live(b: Bird, spot: Vector2, delta: float) -> void:
	b.wait -= delta
	if b.wait > 0 and b.air <= 0:
		if b.air < 0:
			_wings(b, -0.3, delta, true)
		return
	if b.air >= 0:
		_travel(b, delta)
		return
	# En el suelo: saltito, picotazo o giro.
	_wings(b, -0.3, delta, true)
	b.phase += delta
	b.next_hop -= delta
	if b.next_hop <= 0:
		b.next_hop = 0.3 + randf() * 1.4
		b.from = b.body.position
		b.to = b.from
		b.phase = 0
		var roll := randf()
		b.pecking = roll > 0.6
		if roll < 0.45:
			var yaw := b.body.rotation.y + randf_range(-1.2, 1.2)
			var next := b.from + Vector3(-sin(yaw), 0, -cos(yaw)) * 0.3
			if Vector2(next.x, next.z).distance_to(spot) > 2.6: # se aleja demasiado: media vuelta
				yaw = atan2(next.x - spot.x, next.z - spot.y)
				next = b.from
			next.y = Terrain.surface_at(next.x, next.z)
			b.to = next
			b.body.rotation = Vector3(0, yaw, 0)
	var hop := minf(b.phase / 0.16, 1)
	b.body.position = b.from.lerp(b.to, hop) + Vector3.UP * (0.35 * hop * (1 - hop) if b.from != b.to else 0.0)
	b.body.rotation = Vector3(-0.6 * maxf(0, sin(b.phase * 14)) if b.pecking else 0.0, b.body.rotation.y, 0)


func _travel(b: Bird, delta: float) -> void:
	b.air += delta / b.duration
	if b.air >= 1:
		b.air = -1
		b.body.position = b.to
		b.body.rotation = Vector3(0, b.body.rotation.y, 0)
		b.from = b.to
		b.wait = 0.5
		return
	var before := b.body.position
	var arc := sin(pow(b.air, 0.75) * PI)
	b.body.position = b.from.lerp(b.to, smoothstep(0, 1, b.air)) + Vector3.UP * arc * (3 + b.duration * 1.1) \
		+ Vector3(sin(b.air * 9 + b.phase), 0, cos(b.air * 7 + b.phase)) * arc * 0.9
	var v := b.body.position - before
	if v.length_squared() > 1e-6:
		b.body.rotation = Vector3(clampf(atan2(v.y, Vector2(v.x, v.z).length()), -0.7, 0.9), atan2(-v.x, -v.z), 0)
	b.flap += delta * 26
	_wings(b, 0.9 * sin(b.flap), delta)


static func _wings(b: Bird, angle: float, delta: float, folded := false) -> void:
	var now := lerpf(b.right.rotation.z, angle, 1 - exp(-25 * delta))
	var back := 1.25 if folded else 0.0
	b.right.rotation = Vector3(0, -back, now)
	b.left.rotation = Vector3(0, back, -now)


# ---------- Modelo: unos pocos triangulos de color plano, como el resto del mundo ----------

func _make(back: Color, wing: Color, size: float) -> Bird:
	if not _meshes.has(back):
		_meshes[back] = [_body_mesh(back, wing), _wing_mesh(back, wing, 1), _wing_mesh(back, wing, -1)]
	var b := Bird.new()
	b.size = size
	b.body = _part(self, _meshes[back][0], Vector3.ZERO)
	b.right = _part(b.body, _meshes[back][1], Vector3(0.05, 0.21, -0.05))
	b.left = _part(b.body, _meshes[back][2], Vector3(-0.05, 0.21, -0.05))
	b.body.scale = Vector3.ONE * size
	b.body.rotation.y = randf() * TAU
	b.phase = randf() * 9
	b.flap = randf() * 6
	b.next_hop = randf()
	return b


static func _part(parent: Node, mesh: Mesh, at: Vector3) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = mesh
	m.position = at
	parent.add_child(m)
	return m


static func _ring_point(ring: Array, i: int) -> Vector3:
	var a := i * TAU / 6
	return Vector3(cos(a) * ring[2], ring[1] + sin(a) * ring[3], ring[0])


static func _body_mesh(back: Color, belly: Color) -> ArrayMesh:
	var points := PackedVector3Array()
	var colors := PackedColorArray()
	for r in range(1, RINGS.size()):
		for k in 6:
			var color := BEAK if r == 1 else belly if k >= 3 else back
			var a := _ring_point(RINGS[r - 1], k)
			var c := _ring_point(RINGS[r], k + 1)
			for t: Array in [[a, _ring_point(RINGS[r - 1], k + 1), c], [a, c, _ring_point(RINGS[r], k)]]:
				var mid: Vector3 = (t[0] + t[1] + t[2]) / 3 - Vector3(0, 0.15, 0)
				if (t[2] - t[0]).cross(t[1] - t[0]).dot(Vector3(mid.x, mid.y, mid.z * 0.2)) < 0:
					t = [t[0], t[2], t[1]]
				points.append_array(t)
				colors.append_array([color, color, color])
	return Terrain.make_mesh(points, colors)


static func _wing_mesh(back: Color, wing: Color, side: int) -> ArrayMesh:
	var a := Vector3(0, 0, -0.1)
	var b := Vector3(0, 0, 0.17)
	var c := Vector3(side * 0.34, 0.02, -0.15)
	var d := Vector3(side * 0.34, 0.02, 0.12)
	var tip := Vector3(side * 0.72, 0, 0.06)
	var colors := PackedColorArray()
	for i in 18:
		colors.append(back if i % 9 < 6 else wing.darkened(0.25))
	return Terrain.make_mesh([a, c, d, a, d, b, c, tip, d, a, d, c, a, b, d, c, d, tip], colors) # las dos caras
