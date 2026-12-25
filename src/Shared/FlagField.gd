@tool
class_name FlagField
extends Node3D
## El campo de la Guerra de Banderas: las dos bases, donde se reaparece y las rutas para cruzar. Va en la raiz de
## su mapa y todo se lee de sus hijos. Tambien sabe por donde se va de un sitio a otro: lo usan los bots.

## Lo que vive cada jugador. SUDDEN: empate al acabar el tiempo, y gana la proxima captura.
enum State { FREE, WAITING, COUNTDOWN, PLAY, SUDDEN, RESULT }
enum FlagState { HOME, CARRIED, DOWN }
## Lo que se anuncia a todos.
enum News { TAKEN, DROPPED, RETURNED, CAPTURED, SUDDEN }
## Avisos rapidos a tu equipo. En el orden de la rueda.
enum Call { ATTACK, DEFEND, HELP }

const CALL_NAMES := ["Ataco", "Defiendo", "¡Ayuda!"]
const SIZES := [6, 8, 10] # de 3 contra 3 a 5 contra 5
const TO_WIN := 3
const MINUTES := 8

## Zonas del mapa. BLUE y RED son las orillas; las otras, las tres formas de cruzar.
enum Zone { BLUE, RED, BRIDGE, CAVE, WATER }
const ROUTES := {"Puente": Zone.BRIDGE, "Cueva": Zone.CAVE, "Agua": Zone.WATER}
const DETOUR := 3.0 # lo que se encarecen, al buscar camino, las rutas que no se han elegido

## Las medidas del mapa, desde su centro. Si mueves el rio, el tunel o el agua, cambialas.
@export var river := 20.0     # media anchura
@export var bridge := 2.5     # media anchura
@export var tunnel_z := 27.0  # desde aqui, entre las dos orillas, es roca
@export var tunnel_x := 28.0  # medio largo
@export var shore := 0.9      # por debajo de esta altura se esta en el agua o en su rampa
@export var limit := Vector2(84, 46) # hasta donde se puede llegar

class Hop:
	var at: Vector3
	var zone := Zone.BLUE
	var touches := {} # zonas a las que da
	var links: Array[Hop] = []

var _hops: Array[Hop] = []
var _edges := {}     # Vector2i -> [segundos, Zone por la que cruza o -1]
var _seconds: Array[PackedFloat32Array] = [] # uno por preferencia: ninguna, puente, cueva y agua
var _next: Array[PackedInt32Array] = []


func _ready() -> void:
	if not Engine.is_editor_hint():
		_read_routes()


static func of_map(map: Node) -> FlagField:
	return map as FlagField


# ---------- Bases ----------

## Donde esta en casa la bandera de un equipo.
func stand(team: int) -> Vector3:
	return (get_node("Azul" if team == 1 else "Rojo") as Node3D).global_position


## Donde aparece cada uno de su equipo.
func spot(team: int, slot: int) -> Transform3D:
	var base: Node3D = get_node("SalidaAzul" if team == 1 else "SalidaRoja")
	return base.global_transform.orthonormalized() * Transform3D(Basis.IDENTITY, Vector3((slot % 5 - 2) * 1.6, 0, 0))


static func rival_of(team: int) -> int:
	return 3 - team


# ---------- Que hay en cada sitio ----------

func zone_at(p: Vector3) -> Zone:
	var q := p - global_position
	if q.y < shore:
		return Zone.WATER
	if q.z > tunnel_z and absf(q.x) < tunnel_x:
		return Zone.CAVE
	if absf(q.x) < river:
		return Zone.BRIDGE
	return Zone.BLUE if q.x < 0 else Zone.RED


## Si hay suelo seco: para no pelear con un pie en el aire.
func is_dry(p: Vector3) -> bool:
	var q := p - global_position
	if absf(q.x) > river + 0.4 or q.z > tunnel_z:
		return q.y > shore
	return absf(q.z) < bridge - 0.35


## Lo mas a salvo de una caida que hay cerca: el eje del puente, o tierra adentro.
func inland(p: Vector3) -> Vector3:
	var q := p - global_position
	match zone_at(p):
		Zone.BRIDGE: return Vector3(p.x, p.y, global_position.z)
		Zone.BLUE, Zone.RED:
			if absf(q.x) < river + 6:
				return Vector3(global_position.x + signf(q.x) * (river + 12), p.y, p.z)
	return p


## Donde se queda una bandera que se suelta ahi: cae al suelo o flota. Vector3.INF si alli no la alcanza nadie.
func rest(p: Vector3) -> Vector3:
	var q := p - global_position
	if absf(q.x) > limit.x or absf(q.z) > limit.y:
		return Vector3.INF
	var ray := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 0.5, p + Vector3.DOWN * 40, 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	var ground: Vector3 = hit.position if not hit.is_empty() else p + Vector3.DOWN * 40
	var depth := WaterVolume.depth_at(ground)
	if depth > PlayerMotor.FLOAT_DEPTH:
		return ground + Vector3.UP * (depth - 0.9) # al alcance de quien nada por la superficie
	if hit.is_empty() or ground.y - global_position.y > 5: # en un tejado, no
		return Vector3.INF
	return ground


# ---------- Caminos ----------

func _read_routes() -> void:
	for team: int in [1, 2]:
		_add_hop(stand(team))
	for route in $Rutas.get_children():
		var zone := -1
		for start: String in ROUTES:
			if route.name.begins_with(start):
				zone = ROUTES[start]
		var before := -1
		for n: Node3D in route.get_children():
			var i := _add_hop(n.global_position)
			if before >= 0:
				_link(before, i, zone)
			before = i
	for i in _hops.size():
		for j in i:
			if _hops[i].zone == _hops[j].zone and _hops[i].zone in [Zone.BLUE, Zone.RED, Zone.WATER] and not _edges.has(Vector2i(j, i)):
				_link(j, i, Zone.WATER if _hops[i].zone == Zone.WATER else -1)
	for prefer: int in [-1, Zone.BRIDGE, Zone.CAVE, Zone.WATER]:
		_solve(prefer)


func _add_hop(at: Vector3) -> int:
	var h := Hop.new()
	h.at = at
	h.zone = zone_at(at)
	h.touches[h.zone] = true
	_hops.append(h)
	return _hops.size() - 1


func _link(a: int, b: int, zone: int) -> void:
	var speed := PlayerMotor.SWIM_SPEED if _hops[a].zone == Zone.WATER and _hops[b].zone == Zone.WATER else PlayerMotor.RUN_SPEED
	_edges[Vector2i(mini(a, b), maxi(a, b))] = [_hops[a].at.distance_to(_hops[b].at) / speed, zone]
	_hops[a].touches[_hops[b].zone] = true
	_hops[a].links.append(_hops[b])
	_hops[b].links.append(_hops[a])
	_hops[b].touches[_hops[a].zone] = true


## Todos los caminos mas cortos, una sola vez: son pocos puntos.
func _solve(prefer: int) -> void:
	var n := _hops.size()
	var far := PackedFloat32Array()
	var next := PackedInt32Array()
	far.resize(n * n)
	next.resize(n * n)
	far.fill(1e6)
	next.fill(-1)
	for i in n:
		far[i * n + i] = 0
		next[i * n + i] = i
	for e: Vector2i in _edges:
		var cost: float = _edges[e][0]
		if prefer >= 0 and _edges[e][1] >= 0 and _edges[e][1] != prefer:
			cost *= DETOUR
		far[e.x * n + e.y] = cost
		far[e.y * n + e.x] = cost
		next[e.x * n + e.y] = e.y
		next[e.y * n + e.x] = e.x
	for k in n:
		for i in n:
			for j in n:
				var through := far[i * n + k] + far[k * n + j]
				if through < far[i * n + j]:
					far[i * n + j] = through
					next[i * n + j] = next[i * n + k]
	_seconds.append(far)
	_next.append(next)


## Hacia donde hay que ir ahora mismo para llegar de un sitio a otro. prefer: una de las tres rutas, o -1.
func way(from: Vector3, to: Vector3, prefer := -1) -> Vector3:
	var start := zone_at(from)
	var end := zone_at(to)
	if start == end and start != Zone.CAVE or from.distance_to(to) < 12 and _sees(from, to) and start == end:
		return to
	var p := 0 if prefer < 0 else prefer - Zone.BRIDGE + 1
	var n := _hops.size()
	var options := []
	for i in n:
		if not _leads(_hops[i], start, from):
			continue
		var first := _walk(from, _hops[i].at, start)
		for j in n:
			if _leads(_hops[j], end, to) and _seconds[p][i * n + j] < 1e5:
				options.append([first + _seconds[p][i * n + j] + _walk(_hops[j].at, to, end), i, j])
	options.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var tried := {}
	for o: Array in options:
		var at := _hops[o[1]].at
		if tried.has(o[1]):
			continue
		tried[o[1]] = true
		if _flat(at - from).length() < 1.3 and absf(at.y - from.y) < 2.5: # ya esta aqui: el siguiente
			return to if o[1] == o[2] else _hops[_next[p][o[1] * n + o[2]]].at
		if _sees(from, at) or tried.size() > 5:
			return at
	return to


## Si desde ahi se puede ir derecho a ese punto. De la orilla al puente, la cueva o el agua, solo desde su entrada.
static func _leads(h: Hop, zone: Zone, p: Vector3) -> bool:
	if h.zone == zone or zone >= Zone.BRIDGE and h.touches.has(zone):
		return true
	return h.links.any(func(l: Hop) -> bool: return l.zone == zone and _flat(l.at - p).length() < 2.2)


static func _walk(a: Vector3, b: Vector3, zone: Zone) -> float:
	return a.distance_to(b) / (PlayerMotor.SWIM_SPEED if zone == Zone.WATER else PlayerMotor.RUN_SPEED)


func _sees(from: Vector3, to: Vector3) -> bool:
	var up := Vector3.UP * 0.8
	return get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from + up, to + up, 1)).is_empty()


static func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0, v.z)
