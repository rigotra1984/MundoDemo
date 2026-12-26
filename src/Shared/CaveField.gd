@tool
class_name CaveField
extends Node3D
## La cueva profunda, leida de los nodos del mapa: por donde hay suelo, en que tramo cae cada sitio, donde se deja el
## cristal de quien cae y como es la sala de la araña grande, con sus columnas y sus trozos que se hunden.
## Avanza hacia -Z y todo el suelo esta a la altura del nodo. Un bloque cuyo nombre empieza por "Peligro" se pisa como
## los demas, pero en el no se deja ningun cristal: habria que quedarse alli tres segundos.

enum State { FREE, WAITING, COUNTDOWN, PLAY, RESULT }
enum Stage { TRAPS, NESTS, QUEEN }
## Para el rotulo y el sonido.
enum News { CHECKPOINT, NEST_CLEAR, SPIDERS_LEFT, DOWN, BACK, REPEAT, QUEEN, PHASE, COLUMNS, WON, RETURN }
## Lo que se marca en el suelo antes de un ataque.
enum Mark { WEB, CHARGE, DROP, STOMP }

const MAX_PLAYERS := 4
const MINUTES := 25
const RESULT_SECONDS := 60  # lo que se puede pedir otra: igual que en Match
const RECOVERIES := 3       # las de quien juega solo
const RESCUE_TICKS := 180
const RESCUE_REACH := 1.8
const OUT_DEPTH := 4.0      # metros por debajo del suelo: ya no se salva
const NORMAL_BOUT := 1
const SINK_BOUT := 2        # con esta "ronda" se hunden los trozos: ver Slab.only
const PHASES := 3

# La sala de la araña grande, medida desde Centro. El nucleo son bloques; la corona, trozos.
const PIT := 4.0
const CORE := 10.0
const RIM := 17.0
const EDGE := 0.6 # apoyado en el mismo filo, el cuerpo sobresale
const QUEEN_RADIUS := 2.1   # lo que golpea y donde se la golpea; las patas pasan por encima del filo del pozo
const QUEEN_FEET := 1.5     # y lo que necesita para andar
# La onda del pisoton: un aro que crece desde ella y tira a quien tenga los pies en el suelo.
const WAVE_SPEED := 9.0
const WAVE_REACH := 13.0
const WAVE_HEIGHT := 0.45
const WEB_RADIUS := 1.7
const COLUMN_RADIUS := 0.9
const COLUMN_BASE := 2.0    # lo que queda en pie de una rota: sigue siendo un obstaculo
const COLUMN_HEIGHT := 9.0
const ROCK := [Color("5d5668"), Color("4b4557")]

class Floor:
	var name := ""
	var rect: Rect2   # x y z del mapa
	var firm := true

class Column:
	var at: Vector3
	var slab: Slab    # el trozo en el que esta, o null
	var top: Node3D   # el dibujo de lo que se rompe

var floors: Array[Floor] = []
var slabs: Array[Slab] = []
var columns: Array[Column] = []
var track: RaceTrack
var center: Vector3


func _ready() -> void:
	center = $Centro.global_position
	track = $Trampas
	for n in get_children():
		if n is Block and n.solid:
			var f := Floor.new()
			f.name = n.name
			f.rect = Rect2(n.global_position.x - n.size.x / 2, n.global_position.z - n.size.z / 2, n.size.x, n.size.z)
			f.firm = not f.name.begins_with("Peligro")
			floors.append(f)
	_build_rim()
	_build_columns()
	if Platform.draws:
		_draw_cavern()


static func of_map(map: Node) -> CaveField:
	for n in map.get_children():
		if n is CaveField:
			return n
	return null


# ---------- Consultas ----------

func _floor_at(p: Vector3) -> Floor:
	var flat := Vector2(p.x, p.z)
	for f in floors:
		if f.rect.has_point(flat):
			return f
	return null


## Si hay suelo bajo ese punto en ese tick de la ronda. Las balsas no cuentan.
func holds(p: Vector3, bout := NORMAL_BOUT, elapsed := 0) -> bool:
	if _floor_at(p):
		return true
	for s in slabs:
		if s.contains(p):
			return elapsed < s.drops_at(bout)
	return false


## Un sitio en el que se puede quedar un cristal: suelo que no se mueve ni se hunde, y sin estar en el borde.
func is_firm(p: Vector3) -> bool:
	var f := _floor_at(p)
	if not f or not f.firm:
		return false
	for side: Vector3 in [Vector3(0.7, 0, 0), Vector3(-0.7, 0, 0), Vector3(0, 0, 0.7), Vector3(0, 0, -0.7)]:
		if not _floor_at(p + side):
			return false
	return true


func is_out(feet: Vector3) -> bool:
	return feet.y < global_position.y - OUT_DEPTH


## Lo que se ha avanzado: crece hacia el fondo.
func progress(p: Vector3) -> float:
	return global_position.z - p.z


func rect_of(name_: String) -> Rect2:
	for f in floors:
		if f.name == name_:
			return f.rect
	return Rect2()


## El nido (0 o 1) en el que cae ese punto, o -1.
func nest_at(p: Vector3) -> int:
	for i: int in [0, 1]:
		if rect_of("Nido%d" % (i + 1)).has_point(Vector2(p.x, p.z)):
			return i
	return -1


func queen_room() -> Rect2:
	return Rect2(center.x - RIM, center.z - RIM, RIM * 2, RIM * 2).grow(EDGE)


## Hasta que tramo ha llegado quien esta ahi.
func stage_at(p: Vector3) -> Stage:
	for s: int in [Stage.QUEEN, Stage.NESTS]:
		var r := rect_of("Control%d" % s)
		if p.y > global_position.y - 0.5 and p.z < r.end.y - 0.8:
			return s as Stage
	return Stage.TRAPS


## Donde se empieza cada tramo, uno al lado de otro y mirando al fondo.
func spot(stage: Stage, slot: int) -> Transform3D:
	var at := global_position
	if stage != Stage.TRAPS:
		var r := rect_of("Control%d" % stage)
		at = Vector3(r.get_center().x, global_position.y, r.get_center().y)
	return Transform3D(Basis.IDENTITY, at + Vector3((slot - (MAX_PLAYERS - 1) / 2.0) * 1.3, 0, 0))


## Donde espera el cuerpo de quien ha caido: fuera de la cueva, para que nadie lo vea.
func seat(slot: int) -> Transform3D:
	return Transform3D(Basis.IDENTITY, $Grada.global_position + Vector3(slot * 1.2, 0, 0))


func chest() -> Vector3:
	return $Cofre.global_position


## Delante del cofre, en semicirculo y mirando a el.
func podium(slot: int) -> Transform3D:
	var angle := (slot - (MAX_PLAYERS - 1) / 2.0) * 0.55
	var way := Vector3(sin(angle), 0, cos(angle))
	return Transform3D(Basis(Vector3.UP, atan2(way.x, way.z)), chest() + way * 2.6)


func column_stands(i: int, bout: int, elapsed: int) -> bool:
	var c := columns[i]
	return not c.slab or elapsed < c.slab.drops_at(bout)


## Hacia donde ir para llegar a to sin caerse: rodea el pozo y pasa por el medio de los puentes. margin, lo que se
## separa del pozo.
func way(from: Vector3, to: Vector3, margin: float) -> Vector3:
	var ahead := signf(to.z - from.z)
	var best: Floor
	for f in floors: # el primer puente que hay por medio
		if not f.name.begins_with("Puente"):
			continue
		var near := f.rect.end.y if ahead < 0 else f.rect.position.y
		var far := f.rect.position.y if ahead < 0 else f.rect.end.y
		if (far - from.z) * ahead > 0 and (to.z - near) * ahead > 0 and (not best or absf(f.rect.get_center().y - from.z) < absf(best.rect.get_center().y - from.z)):
			best = f
	if best:
		var near := best.rect.end.y if ahead < 0 else best.rect.position.y
		var far := best.rect.position.y if ahead < 0 else best.rect.end.y
		var middle := best.rect.get_center().x
		if (from.z - near) * ahead < -0.3 and absf(from.x - middle) > 0.8:
			return around(from, Vector3(middle, from.y, near - ahead * 0.6), margin)
		if to.x != middle or (to.z - far) * ahead > 0:
			return around(from, Vector3(middle, from.y, far + ahead * 0.6), margin)
	return around(from, to, margin)


## Lo mismo, solo con el pozo: la esquina por la que hay que pasar o, si se puede ir recto, to.
func around(from: Vector3, to: Vector3, margin: float) -> Vector3:
	var a := Vector2(from.x - center.x, from.z - center.z)
	var b := Vector2(to.x - center.x, to.z - center.z)
	var half := PIT + margin
	if not _crosses(a, b, half):
		return to
	var best := b
	var least := INF
	for x: float in [-1, 1]:
		for z: float in [-1, 1]:
			var corner := Vector2(x, z) * (half + 0.25)
			if a.distance_to(corner) < 0.3 or _crosses(a, corner, half):
				continue
			var far := a.distance_to(corner) + corner.distance_to(b) + (half * 2 if _crosses(corner, b, half) else 0.0)
			if far < least:
				least = far
				best = corner
	return Vector3(center.x + best.x, from.y, center.z + best.y)


static func _crosses(a: Vector2, b: Vector2, half: float) -> bool:
	var low := 0.0
	var high := 1.0
	var d := b - a
	for i: int in [0, 1]:
		if absf(d[i]) < 0.0001:
			if absf(a[i]) >= half:
				return false
			continue
		var t0 := (-half - a[i]) / d[i]
		var t1 := (half - a[i]) / d[i]
		low = maxf(low, minf(t0, t1))
		high = minf(high, maxf(t0, t1))
	return low < high - 0.0001


# ---------- La sala de la araña grande ----------

func _build_rim() -> void:
	for x: float in [-1, 1]: # cuatro esquinas y, entre ellas, dos trozos por lado
		for z: float in [-1, 1]:
			_add_slab(Rect2(minf(x * CORE, x * RIM), minf(z * CORE, z * RIM), RIM - CORE, RIM - CORE))
			_add_slab(Rect2(minf(0, x * CORE), minf(z * CORE, z * RIM), CORE, RIM - CORE))
			_add_slab(Rect2(minf(x * CORE, x * RIM), minf(0, z * CORE), RIM - CORE, CORE))


func _add_slab(r: Rect2) -> void:
	var s := Slab.new()
	# En el sentido de las agujas del reloj visto desde arriba.
	s.outline = PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)])
	s.index = slabs.size()
	s.count = 12
	s.first = 5
	s.every = 3.5
	s.only = SINK_BOUT
	s.tones = ROCK
	s.name = "Trozo%d" % slabs.size()
	s.position = $Centro.position
	slabs.append(s)
	add_child(s)


## Cuatro en el nucleo, que duran siempre, y cuatro en la corona, que se van con su trozo.
func _build_columns() -> void:
	for at: Vector2 in [Vector2(-8, -8), Vector2(8, -8), Vector2(8, 8), Vector2(-8, 8), Vector2(13.5, -5), Vector2(5, 13.5), Vector2(-13.5, 5), Vector2(-5, -13.5)]:
		var c := Column.new()
		c.at = center + Vector3(at.x, 0, at.y)
		for s in slabs:
			if s.contains(c.at):
				c.slab = s
		var shape := CylinderShape3D.new()
		shape.radius = COLUMN_RADIUS
		shape.height = COLUMN_BASE + 0.6 # entra en el suelo: sin rendija
		var body := CollisionShape3D.new()
		body.shape = shape
		body.position = Vector3.UP * (COLUMN_BASE - 0.6) / 2
		if c.slab: # la colision es del propio trozo: asi se hunde con el sin mover dos cuerpos
			body.position += Vector3(at.x, 0, at.y)
			c.slab.add_child(body)
		else:
			var base := StaticBody3D.new()
			base.collision_layer = 1
			base.collision_mask = 0
			base.position = to_local(c.at) # antes de entrar: si no, por un instante estorba en el origen
			add_child(base)
			base.add_child(body)
		if Platform.draws:
			_draw_column(c, at)
		columns.append(c)


# ---------- Dibujo ----------

func _draw_column(c: Column, at: Vector2) -> void:
	var whole := Node3D.new()
	if c.slab:
		whole.position = Vector3(at.x, 0, at.y)
		c.slab.ride(whole)
	else:
		add_child(whole)
		whole.global_position = c.at
	var stone := Color("9a93a6")
	Obstacle._add_cylinder(whole, COLUMN_RADIUS + 0.25, 0.5, stone.darkened(0.25), Vector3.UP * 0.25)
	Obstacle._add_cylinder(whole, COLUMN_RADIUS, COLUMN_BASE, stone.darkened(0.1), Vector3.UP * COLUMN_BASE / 2)
	c.top = Node3D.new()
	whole.add_child(c.top)
	Obstacle._add_cylinder(c.top, COLUMN_RADIUS * 0.92, COLUMN_HEIGHT - COLUMN_BASE, stone, Vector3.UP * (COLUMN_HEIGHT + COLUMN_BASE) / 2)
	Obstacle._add_cylinder(c.top, COLUMN_RADIUS + 0.3, 0.6, stone.darkened(0.2), Vector3.UP * COLUMN_HEIGHT)


## La caverna que lo envuelve todo: un tubo de roca con el fondo muy abajo. Solo se ve; nadie llega a tocarla.
func _draw_cavern() -> void:
	const RING := 14
	const STEP := 6.0
	var from := 16.0
	var rings := 40
	var points := PackedVector3Array()
	var colors := PackedColorArray()
	var at := func(r: int, k: int) -> Vector3:
		var z := from - r * STEP
		var big := Terrain.smooth(-140, -160, z) # la ultima sala es mas grande
		var angle := (k % RING) * TAU / RING
		var rough := 1 + 0.16 * Terrain.hash2(r * 13 + k % RING, k % RING * 29 + r)
		var wide := lerpf(19 + 3 * Terrain.hash2(r, 77), 29, big) * rough
		var y := sin(angle) * (lerpf(15, 21, big) if sin(angle) > 0 else 24.0) * rough
		if r == 0 or r == rings:
			return Vector3(0, -2, z + (6 if r == 0 else -6))
		return Vector3(cos(angle) * wide, y, z)
	for r in rings:
		for k in RING:
			var quad := [at.call(r, k), at.call(r, k + 1), at.call(r + 1, k + 1), at.call(r + 1, k)]
			for i: int in [0, 1, 2, 0, 2, 3]:
				points.append(quad[i])
				var deep := clampf(-(quad[i] as Vector3).y / 20, 0, 1) # abajo se pierde en lo oscuro
				var tone: Color = (ROCK[0] as Color).lerp(ROCK[1], 0.5 + 0.5 * Terrain.hash2(r * 7 + i / 3, k * 11))
				colors.append(tone.lerp(Color("0c0913"), deep))
	var shell := MeshInstance3D.new()
	shell.mesh = Terrain.make_mesh(points, colors)
	shell.name = "Caverna"
	(shell.mesh.surface_get_material(0) as StandardMaterial3D).cull_mode = BaseMaterial3D.CULL_DISABLED # y ademas tapa el sol
	add_child(shell)
