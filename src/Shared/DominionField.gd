@tool
class_name DominionField
extends Node3D
## Las ruinas de Dominio: dos bases, tres zonas y las pasarelas que las unen, con el mar debajo. Va en la raiz de su
## mapa. Por donde se puede andar sale solo de los Block que cuelgan de Suelo, asi que mover o añadir una pasarela no
## obliga a tocar nada mas: los bots buscan camino por donde dos suelos se tocan.

## Lo que vive cada jugador. SUDDEN: empate, y gana la proxima zona capturada. El mismo orden que FlagField.State.
enum State { FREE, WAITING, COUNTDOWN, PLAY, SUDDEN, RESULT }
## Lo que se anuncia. LOST: queda neutral. CONTESTED: hay gente de los dos equipos. NEARLY: a un equipo le falta poco.
enum News { TAKEN, LOST, CONTESTED, NEARLY, SUDDEN }

const SIZES := [6, 8, 10] # de 3 contra 3 a 5 contra 5
const TO_WIN := 200
const NEARLY := 20        # los que faltan cuando se avisa
const MINUTES := 6
const ZONES := ["ZonaAzul", "ZonaCentro", "ZonaRoja"]
## En la rueda: a cual vas, contada desde tu lado (ver seen_by).
const CALL_NAMES := ["Nuestra zona", "Al centro", "Su zona"]
const CALL_LINES := ["Voy a nuestra zona", "Voy al centro", "Voy a su zona"]
const FALL := 3.0         # por debajo del suelo: ya no se salva

const TOUCH := 0.1        # dos suelos separados menos que esto se tocan

var zones: Array[ControlZone] = []

var _floors: Array[Rect2] = []      # en (x, z) del mundo
var _hops := PackedVector2Array()   # donde se pasa de un suelo a otro
var _on: Array[PackedInt32Array] = [] # suelo -> pasos que hay en su borde
var _far := PackedFloat32Array()    # metros entre cada dos pasos
var _next := PackedInt32Array()


func _ready() -> void:
	if Engine.is_editor_hint():
		return
	for n: String in ZONES:
		zones.append(get_node(n))
	for b: Block in $Suelo.get_children():
		var half := b.global_basis * Vector3(b.size.x / 2, 0, b.size.z / 2)
		var size := Vector2(absf(half.x), absf(half.z)) * 2
		_floors.append(Rect2(Vector2(b.global_position.x, b.global_position.z) - size / 2, size))
	_find_hops()


static func of_map(map: Node) -> DominionField:
	return map as DominionField


## Donde aparece cada uno de su equipo.
func spot(team: int, slot: int) -> Transform3D:
	var base: Node3D = get_node("SalidaAzul" if team == 1 else "SalidaRoja")
	return base.global_transform.orthonormalized() * Transform3D(Basis.IDENTITY, Vector3((slot % 5 - 2) * 1.6, 0, 0))


## La zona que ese equipo cuenta como la 0 (la suya), 1 (el centro) o 2 (la rival). Vale tambien al reves.
static func seen_by(team: int, zone: int) -> int:
	return 2 - zone if team == 2 else zone


## En que zona esta, o -1.
func zone_at(feet: Vector3) -> int:
	for i in zones.size():
		if zones[i].contains(feet):
			return i
	return -1


func has_fallen(feet: Vector3) -> bool:
	return feet.y < global_position.y - FALL


# ---------- El suelo ----------

## Si hay suelo ahi y a esos metros alrededor.
func is_firm(p: Vector3, margin := 0.0) -> bool:
	var q := Vector2(p.x, p.z)
	if margin <= 0:
		return _floor_at(q) >= 0
	for way: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
		if _floor_at(q + way * margin) < 0:
			return false
	return true


func _floor_at(q: Vector2) -> int:
	for i in _floors.size():
		if _floors[i].grow(TOUCH).has_point(q):
			return i
	return -1


## Lo mas lejos de una caida que hay cerca: el centro de una plataforma o el eje de una pasarela.
func inland(p: Vector3) -> Vector3:
	var q := Vector2(p.x, p.z)
	var best := q
	var nearest := INF
	for f in _floors:
		var edge := Vector2.ONE * minf(f.size.x, f.size.y) / 2
		var axis := Rect2(f.position + edge, f.size - edge * 2)
		var at := q.clamp(axis.position, axis.end)
		var out := q.distance_to(q.clamp(f.position, f.end)) * 100 + q.distance_to(at)
		if out < nearest:
			nearest = out
			best = at
	return Vector3(best.x, p.y, best.y)


# ---------- Caminos ----------

func _find_hops() -> void:
	_on.resize(_floors.size())
	for i in _floors.size():
		for j in i:
			var shared := _floors[i].grow(TOUCH).intersection(_floors[j].grow(TOUCH))
			if maxf(shared.size.x, shared.size.y) < 1.5: # se tocan solo por una esquina, o ni eso
				continue
			_on[i].append(_hops.size())
			_on[j].append(_hops.size())
			_hops.append(shared.get_center())
	var n := _hops.size()
	_far.resize(n * n)
	_next.resize(n * n)
	_far.fill(1e6)
	_next.fill(-1)
	for f in _on:
		for a in f:
			for b in f:
				_far[a * n + b] = _hops[a].distance_to(_hops[b])
				_next[a * n + b] = b
	for k in n: # todos los caminos mas cortos, una sola vez: son pocos pasos
		for a in n:
			for b in n:
				if _far[a * n + k] + _far[k * n + b] < _far[a * n + b]:
					_far[a * n + b] = _far[a * n + k] + _far[k * n + b]
					_next[a * n + b] = _next[a * n + k]


## Hacia donde hay que ir ahora mismo para llegar, y cuantos metros quedan: [Vector3, float].
func route(from: Vector3, to: Vector3) -> Array:
	var a := Vector2(from.x, from.z)
	var b := Vector2(to.x, to.z)
	var starts := PackedInt32Array()
	var ends := PackedInt32Array()
	for i in _floors.size():
		var here := _floors[i].grow(TOUCH).has_point(a)
		var there := _floors[i].grow(TOUCH).has_point(b)
		if here and there:
			return [to, a.distance_to(b)]
		if here:
			starts.append_array(_on[i])
		if there:
			ends.append_array(_on[i])
	var n := _hops.size()
	var best := INF
	var step := b
	for i in starts:
		for j in ends:
			var cost := a.distance_to(_hops[i]) + _far[i * n + j] + _hops[j].distance_to(b)
			if cost < best:
				best = cost
				step = _hops[i]
				if a.distance_to(step) < 1.2: # ya esta en el paso: el siguiente
					step = b if i == j else _hops[_next[i * n + j]]
	return [Vector3(step.x, to.y, step.y), best if best < INF else a.distance_to(b)]
