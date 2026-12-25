@tool
class_name HenYard
extends Node3D
## La granja del Gran Gallinero: los dos corrales, donde se aparece y por donde se va de un sitio a otro. Va en la
## raiz de su mapa y es simetrica. El suelo es llano, a la altura del nodo.

## Lo que vive cada jugador. EXTRA: empate y nadie tiene el gallo, un minuto mas.
enum State { FREE, WAITING, COUNTDOWN, PLAY, EXTRA, RESULT }
## Lo que se anuncia. IN: entra una en el corral de team. OUT: se la llevan de alli. SLIPPED: el gallo se escapa de unos
## brazos. LAST: ultimo minuto.
enum News { IN, OUT, SLIPPED, LAST, EXTRA }

const SIZES := [4, 6, 8] # de 2 contra 2 a 4 contra 4
const MINUTES := 4
const HENS := 12
const ROOSTER_WORTH := 3
const GRAB := 1.5 # distancia para coger una

## Las medidas del mapa, desde su centro. Las vallas (Fence) tienen que coincidir.
@export var limit := Vector2(28, 17)
@export var mouth_x := 19.0   # donde empieza cada corral, a un lado y a otro
@export var pen_z := 5.5      # media anchura del corral
@export var mouth_z := 3.5    # media anchura de su entrada

var fences: Array[PackedVector2Array] = []
var obstacles: Array[Vector3] = [] # x, z y radio


func _ready() -> void:
	if Engine.is_editor_hint():
		return
	for n in find_children("*", "StaticBody3D", true, false):
		if n is Fence:
			fences.append(n.ends())
		elif n is Prop and n.footprint > 0 and _inside(n.global_position):
			obstacles.append(Vector3(n.global_position.x, n.global_position.z, n.footprint * n.global_basis.get_scale().x))


static func of_map(map: Node) -> HenYard:
	return map as HenYard


func _inside(p: Vector3) -> bool:
	var q := p - global_position
	return absf(q.x) < limit.x and absf(q.z) < limit.y


## Donde aparece cada uno de su equipo: delante de su corral.
func spot(team: int, slot: int) -> Transform3D:
	var base: Node3D = get_node("SalidaAzul" if team == 1 else "SalidaRoja")
	return base.global_transform.orthonormalized() * Transform3D(Basis.IDENTITY, Vector3((slot % 4 - 1.5) * 1.6, 0, 0))


# ---------- Corrales ----------

## Hacia fuera del corral de un equipo, en X.
static func outward(team: int) -> float:
	return 1.0 if team == 1 else -1.0


func pen_center(team: int) -> Vector3:
	return global_position + Vector3(-outward(team) * (mouth_x + limit.x) / 2, 0, 0)


func mouth(team: int) -> Vector3:
	return global_position + Vector3(-outward(team) * mouth_x, 0, 0)


## Cuanto hay desde la entrada hacia fuera (negativo, dentro) y a que lado, visto desde un corral.
func _from_mouth(team: int, p: Vector3) -> Vector2:
	var q := p - mouth(team)
	return Vector2(q.x * outward(team), q.z)


## El corral en el que esta un punto, o 0. margin: metros de mas alla de la entrada que tambien cuentan.
func pen_at(p: Vector3, margin := 0.0) -> int:
	for team: int in [1, 2]:
		var q := _from_mouth(team, p)
		if q.x < margin and absf(q.y) < pen_z:
			return team
	return 0


# ---------- Caminos ----------

## Hacia donde hay que ir ahora mismo para llegar de un sitio a otro: a los corrales se entra por delante.
func way(from: Vector3, to: Vector3) -> Vector3:
	var start := pen_at(from)
	var end := pen_at(to)
	if start != end and start != 0:
		return _through(start, from, to, 0.8)
	if start != end and end != 0:
		var q := _from_mouth(end, from)
		if q.x < 0.4 and absf(q.y) > mouth_z: # al lado: primero, rodear la esquina
			return _at(end, Vector2(1.6, signf(q.y) * (pen_z + 0.6)))
		return _through(end, from, to, 0.0)
	if start == 0: # a los lados de un corral se entra y se sale rodeando su esquina
		for team: int in [1, 2]:
			var a := _from_mouth(team, from)
			var b := _from_mouth(team, to)
			if a.x < 0.4 and (b.x >= 0.4 or a.y * b.y < 0):
				return _at(team, Vector2(1.6, signf(a.y) * (pen_z + 0.6)))
			if b.x < 0.4 and a.x >= 0.4 and a.y * signf(b.y) < pen_z + 0.3:
				return _at(team, Vector2(1.6, signf(b.y) * (pen_z + 0.6)))
	return to


## Por la entrada de ese corral: derecho si se puede, o hacia el hueco. reach: cuanto hay que pasarse.
func _through(team: int, from: Vector3, to: Vector3, reach: float) -> Vector3:
	var a := _from_mouth(team, from)
	var b := _from_mouth(team, to)
	var cross := lerpf(a.y, b.y, clampf(a.x / (a.x - b.x), 0, 1)) if a.x != b.x else a.y
	var room := mouth_z - 0.7
	if absf(cross) < room:
		return to
	return _at(team, Vector2(reach, clampf(cross, -room, room)))


func _at(team: int, q: Vector2) -> Vector3:
	return mouth(team) + Vector3(q.x * outward(team), 0, q.y)


## Lo mismo, apartandose de lo que haya en medio.
func steer(from: Vector3, to: Vector3) -> Vector3:
	var here := Vector2(from.x, from.z)
	var way_to := Vector2(to.x, to.z) - here
	var far := way_to.length()
	if far < 0.5:
		return to
	var dir := way_to / far
	for o in obstacles:
		var off := Vector2(o.x, o.y) - here
		var along := off.dot(dir)
		var across := dir.orthogonal().dot(off)
		var room := o.z + 0.6
		if along > 0 and along < minf(far, 3 + o.z) and absf(across) < room:
			var side := dir.orthogonal() * (-1 if across > 0 else 1)
			var past := Vector2(o.x, o.y) + side * (room + 0.3)
			return Vector3(past.x, to.y, past.y)
	return to


# ---------- Cuentas ----------

## Lo que valen las de un equipo. count: [gallinas del azul, del rojo, en que corral esta el gallo].
static func worth(count: Array, team: int) -> int:
	return count[team - 1] + (ROOSTER_WORTH if count[2] == team else 0)


## Con empate, quien tenga el gallo; 0 si no lo tiene nadie.
static func winner_of(count: Array) -> int:
	var blue := worth(count, 1)
	var red := worth(count, 2)
	return count[2] if blue == red else 1 if blue > red else 2
