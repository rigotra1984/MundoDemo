class_name HenFlock
extends FaunaSim
## Las gallinas y el gallo de una partida del Gran Gallinero. Huyen de quien se acerca, a la vez y mas o menos juntas,
## y resbalan por las vallas en vez de quedarse contra ellas. Las de un corral solo temen al equipo contrario.
## Quien lleva una en brazos y cuantas cuentan lo decide HenMode.

const FEAR := {Fauna.Kind.HEN: 3.0, Fauna.Kind.ROOSTER: 3.6} # metros, si vienes corriendo; despacio, menos
const CALM := 1.5          # hasta que no te alejas tanto mas, sigue corriendo
const TOGETHER := 6.0      # las que estan a menos de esto tiran unas de otras
const APART := 0.8
const DASH := 0.9          # segundos que corre hacia delante recien soltada
const CORNERED := 2.0      # segundos sin moverse, asustada, hasta que se escapa por donde puede
const BLAME := 5.0         # segundos que se recuerda quien la asusto
const REWIND := 30         # ticks de posiciones que se guardan

class Hen extends Animal:
	var pen := 0           # en que corral esta, o 0
	var holder := 0        # quien la lleva, o 0
	var side := 1.0        # hacia donde resbala
	var dash: Vector3
	var dash_until := 0.0
	var moved_at := 0.0    # cuando avanzo de verdad por ultima vez...
	var moved_from: Vector3 # ...y desde donde
	var by := 0            # el ultimo que la asusto o la solto
	var by_at := -BLAME
	var trail := PackedVector3Array()

## Uno de los que la espantan, con su equipo.
class Herder extends Person:
	var team := 0

class Farm extends Habitat:
	var yard: HenYard

	func populate(sim: FaunaSim, _world: Node3D) -> void:
		var middle := Vector2(yard.global_position.x, yard.global_position.z)
		for i in HenYard.HENS:
			sim.add(Fauna.Kind.HEN, middle, 5)
		sim.add(Fauna.Kind.ROOSTER, middle, 3)

	func height_at(_kind: int, _p: Vector3) -> float:
		return yard.global_position.y

	func allows(_kind: int, body: float, _from: Vector2, to: Vector2) -> bool:
		return absf(to.x - yard.global_position.x) < yard.limit.x - body - 0.2 and absf(to.y - yard.global_position.z) < yard.limit.y - body - 0.2

var _yard: HenYard
var _ticks := 0


func _init(yard: HenYard) -> void:
	_yard = yard
	var farm := Farm.new()
	farm.yard = yard
	super(yard, farm)
	for h: Hen in _animals:
		h.trail.resize(REWIND)
		h.trail.fill(h.position)
		h.moved_from = h.position


func _new_animal() -> Animal:
	return Hen.new()


func all() -> Array[Hen]:
	var list: Array[Hen] = []
	list.assign(_animals)
	return list


## Los que se ven sueltos: a los que van en brazos los dibuja quien los lleva.
func near(p: Vector3, radius: float) -> Array[Animal]:
	return super(p, radius).filter(func(h: Hen) -> bool: return h.holder == 0)


## Donde estaba hace esos ticks.
func was_at(h: Hen, ago: int) -> Vector3:
	return h.trail[posmod(_ticks - clampi(ago, 0, REWIND - 1), REWIND)]


func step(people: Array[Person]) -> void:
	_now += Protocol.DT
	_people = people
	_turn = (_turn + 1) % TURNS
	for i in range(_turn, _animals.size(), TURNS):
		var h: Hen = _animals[i]
		if h.holder == 0:
			_think(h)
			var pen := _yard.pen_at(h.position, 0.3 if h.pen != 0 else -0.3) # dos medidas: en la raya no baila
			if pen != h.pen:
				h.pen = pen
				h.until = 0
	_ticks += 1
	for h: Hen in _animals:
		h.trail[_ticks % REWIND] = h.position


## Se acabo: que se queden donde estan.
func settle() -> void:
	for h: Hen in _animals:
		h.scared = false
		h.dash_until = 0
		h.until = 0


func take(h: Hen, who: int) -> void:
	h.holder = who
	h.scared = false
	h.dash_until = 0


## La lleva alguien: va con el.
func carry_to(h: Hen, at: Vector3, yaw: float) -> void:
	h.position = at
	h.yaw = yaw


## En el suelo, corriendo hacia delante. En un corral, hacia el fondo.
func release(h: Hen, from: Vector3, yaw: float) -> void:
	h.by = h.holder
	h.by_at = _now
	h.holder = 0
	from.y = _yard.global_position.y
	from.x = clampf(from.x, _yard.global_position.x - _yard.limit.x + 0.6, _yard.global_position.x + _yard.limit.x - 0.6)
	from.z = clampf(from.z, _yard.global_position.z - _yard.limit.y + 0.6, _yard.global_position.z + _yard.limit.y - 0.6)
	h.position = from
	var ahead := Vector3(-sin(yaw), 0, -cos(yaw))
	h.position = from + ahead * 0.7 if _can_stand(h, from + ahead * 0.7) else from
	h.pen = _yard.pen_at(h.position)
	h.dash = _flat(_yard.pen_center(h.pen) - h.position).normalized() if h.pen != 0 else ahead
	h.dash_until = _now + (DASH * 0.6 if h.pen != 0 else DASH)
	h.yaw = yaw
	h.moved_at = _now
	h.moved_from = h.position
	h.trail.fill(h.position)


## Quien tiene que ver con que haya cambiado de sitio, o 0.
func blamed(h: Hen) -> int:
	return h.by if _now - h.by_at < BLAME else 0


func _think(h: Hen) -> void:
	if _flat(h.position - h.moved_from).length() > 0.5:
		h.moved_from = h.position
		h.moved_at = _now
	var away := _fear(h)
	if _now < h.dash_until:
		if not _run(h, h.dash):
			h.dash_until = 0
		return
	if away != Vector3.ZERO:
		if _now - h.moved_at > CORNERED:
			_break_out(h)
		elif not _run(h, _with_the_rest(h, away)):
			h.act = Act.ALERT
		return
	h.moved_at = maxf(h.moved_at, _now - CORNERED / 2) # tranquila puede estarse quieta lo que quiera
	h.home = _yard.pen_center(h.pen) if h.pen != 0 else h.home if h.act != Act.RUN else h.position
	h.roam = 3.0 if h.pen != 0 else 4.0
	if h.pen != 0 and h.act == Act.RUN: # acaba de entrar: que no se quede en la puerta
		h.target = h.home + _offset(2.5)
		_begin(h, Act.WALK, 8)
	_routine(h)


## Hacia donde huir: lo contrario de todos los que la asustan, y mas de los que estan mas cerca. Cero si esta tranquila.
func _fear(h: Hen) -> Vector3:
	var reach: float = FEAR[h.kind]
	var sum := Vector3.ZERO
	var closest := INF
	var scared := false
	for p: Herder in _people:
		if h.pen != 0 and p.team == h.pen:
			continue
		var way := _flat(h.position - p.position)
		var far := way.length()
		var felt := far * (2.2 if p.speed < 0.3 else 1.7 if p.speed < 3.2 else 1.0)
		if felt < reach:
			scared = true
		elif not h.scared or far > reach * CALM:
			continue
		sum += way.normalized() / maxf(far, 0.4)
		if far < closest:
			closest = far
			h.by = p.id
			h.by_at = _now
	h.scared = scared or h.scared and sum != Vector3.ZERO
	if not h.scared:
		return Vector3.ZERO
	return sum.normalized() if sum.length() > 0.01 else Vector3(-sin(h.yaw), 0, -cos(h.yaw))


func _with_the_rest(h: Hen, away: Vector3) -> Vector3:
	var middle := Vector3.ZERO
	var count := 0
	var apart := Vector3.ZERO
	for o: Hen in _animals:
		if o == h or o.holder != 0 or o.pen != h.pen:
			continue
		var way := _flat(o.position - h.position)
		var far := way.length()
		if far < TOGETHER:
			middle += way
			count += 1
		if far < APART:
			apart -= way.normalized()
	var pull := (middle / count).limit_length(1) * 0.35 if count > 0 else Vector3.ZERO
	return (away + pull + apart * 0.5).normalized()


## Corre hacia alli o, si algo lo impide, resbala siempre hacia el mismo lado.
func _run(h: Hen, dir: Vector3) -> bool:
	var s := h.species
	for turn: float in [0.0, 0.35, 0.7, 1.05, 1.4, 1.75, 2.1]:
		for side: float in [h.side, -h.side]:
			var d := dir.rotated(Vector3.UP, turn * side)
			if _can_stand(h, h.position + d * (s.body + 0.35 + s.run * 0.12)):
				if turn > 0:
					h.side = side
				_advance(h, d, s.run, Act.RUN)
				return true
	return false


## Acorralada: sale disparada por el hueco mas lejos de la gente, aunque sea entre las piernas.
func _break_out(h: Hen) -> void:
	var best := Vector3.ZERO
	var room := -INF
	for i in 12:
		var d := Vector3.FORWARD.rotated(Vector3.UP, i * TAU / 12)
		var free := 0.0
		while free < 3 and _can_stand(h, h.position + d * (free + 0.5)):
			free += 0.5
		var near_people := 0.0
		for p in _people:
			near_people += maxf(0, d.dot(_flat(p.position - h.position).normalized())) / maxf(1, p.position.distance_to(h.position))
		var score := free - 2 * near_people
		if free > 0 and score > room:
			room = score
			best = d
	h.moved_at = _now
	if best != Vector3.ZERO:
		h.dash = best
		h.dash_until = _now + DASH


## Tranquilas no salen de su corral ni entran en otro.
func _can_stand(a: Animal, p: Vector3) -> bool:
	if not super(a, p):
		return false
	var h := a as Hen
	return h.scared or _now < h.dash_until or _yard.pen_at(p, 0.1 if h.pen != 0 else 0.0) == h.pen
