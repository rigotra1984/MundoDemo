class_name Combat
## Que alcanza cada empujon y cada habilidad. Vale para cualquier sitio en el que se pelee; no sabe de rondas ni
## de equipos: quien lo usa le dice de que lado esta cada uno.
## Quien ataca ve a los demas un poco en el pasado, asi que se mira donde estaban cuando los vio, con un limite.
## En cambio, si el otro ya ha esquivado o ha alzado el escudo, vale: la duda es para quien recibe.

const REACH := 2.0
const CONE := 0.7071  # coseno de medio cono: 90 grados en total
const TOUCHING := 0.6 # una esquiva puede acabar dentro de otro: encima de alguien no hay angulo que valga
const HEIGHT := 1.3   # diferencia de altura
const REWIND := 18    # ticks, 300 ms: 100 de interpolacion y hasta 150 de red

enum Blow { PUSH, BOUNCE, SPIN, TRIP, TRAP }

## Un golpe que ha llegado a su sitio.
class Hit:
	var by: ServerPlayer
	var to: ServerPlayer
	var blow := Blow.PUSH
	var power := 0.0

class Trap:
	var id := 0
	var owner := 0 # id
	var side := ""
	var position: Vector3
	var ready_at := 0
	var until := 0

## Algo que no es un jugador y a lo que tambien se le puede pegar. Que le pasa lo dice quien la extiende: ver EnemySim.
class Foe:
	var id := 0
	var position: Vector3
	var radius := 0.4

	func can_be_hit() -> bool: return true
	func struck(_by: ServerPlayer, _blow: Blow, _way: Vector3, _power: float) -> void: pass
	func snared() -> void: pass

class Trail:
	var spots := PackedVector3Array()
	var last := -1 # tick apuntado por ultima vez

var traps: Array[Trap] = []
## [quien, fuerza] de los golpes que han dado en algo que no es un jugador, en el ultimo step.
var foe_hits := []

var _trails: Dictionary[int, Trail] = {}
var _foe_trails: Dictionary[int, Trail] = {}
var _acts := [] # [quien, Blow, fuerza] desde el ultimo step
var _next_trap := 1


## Ronda nueva: nada de lo anterior cuenta.
func forget() -> void:
	_trails.clear()
	_foe_trails.clear()
	_acts.clear()
	traps.clear()


## Alguien se va, o ya no pelea.
func leave(p: ServerPlayer) -> void:
	_trails.erase(p.id)
	_acts = _acts.filter(func(a: Array) -> bool: return a[0] != p)
	traps = traps.filter(func(t: Trap) -> bool: return t.owner != p.id)


## Tras cada input simulado: apunta lo que ese jugador acaba de hacer.
func add(p: ServerPlayer) -> void:
	if p.motor.struck >= 0:
		_acts.append([p, Blow.PUSH, p.motor.struck])
	match p.motor.cast:
		Abilities.Type.SPIN: _acts.append([p, Blow.SPIN, Abilities.SPIN_POWER])
		Abilities.Type.TRIP: _acts.append([p, Blow.TRIP, 0.5])
		Abilities.Type.TRAP: _acts.append([p, Blow.TRAP, 0.0])


## Una vez por tick, con los que siguen en pie. side(jugador) dice su lado: los del mismo no se hacen nada.
## Primero se mira a quien alcanza cada uno y despues se aplica: si dos se empujan a la vez, salen los dos.
func step(tick: int, up: Array[ServerPlayer], side: Callable, foes: Array[Foe] = []) -> Array[Hit]:
	_record(tick, up)
	for foe in foes:
		_note(_foe_trails.get_or_add(foe.id, Trail.new()), tick, foe.position)
	foe_hits.clear()
	var landed: Array[Hit] = []
	var struck := [] # [Foe, quien, Blow, fuerza]
	for act: Array in _acts:
		var by: ServerPlayer = act[0]
		if not up.has(by):
			continue
		if act[1] == Blow.TRAP:
			_set_trap(tick, by, side.call(by))
			continue
		for to in up:
			if side.call(to) != side.call(by) and _reaches(tick, by, to, act[1]):
				landed.append(_hit(by, to, act[1], act[2]))
		for foe in foes:
			if foe.can_be_hit() and _reaches_foe(tick, by, foe, act[1]):
				struck.append([foe, by, act[1], act[2]])
	_acts.clear()

	var done: Array[Hit] = []
	for h in landed:
		var hit := _apply(h)
		if hit:
			done.append(hit)
	for s: Array in struck:
		var by: ServerPlayer = s[1]
		var way: Vector3 = s[0].position - by.motor.global_position
		way.y = 0
		var out := way.normalized() if way.length() > 0.05 else facing(by.motor.yaw)
		s[0].struck(by, s[2], facing(by.motor.yaw) if s[2] == Blow.PUSH else out, s[3])
		foe_hits.append([by, s[3]])
	done.append_array(_spring(tick, up, side))
	_snare(tick, foes)
	return done


static func _hit(by: ServerPlayer, to: ServerPlayer, blow: Blow, power: float) -> Hit:
	var h := Hit.new()
	h.by = by
	h.to = to
	h.blow = blow
	h.power = power
	return h


func _record(tick: int, players: Array[ServerPlayer]) -> void:
	for p in players:
		_note(_trails.get_or_add(p.id, Trail.new()), tick, p.motor.global_position)


static func _note(trail: Trail, tick: int, here: Vector3) -> void:
	if trail.last != tick - 1: # nuevo, o ha estado fuera: lo apuntado ya no dice nada
		trail.spots.resize(REWIND + 1)
		trail.spots.fill(here)
	trail.last = tick
	trail.spots[tick % (REWIND + 1)] = here


## Lo mismo que _reaches, contando lo gordo que es: se mide hasta su costado, no hasta su centro.
func _reaches_foe(tick: int, by: ServerPlayer, foe: Foe, blow: Blow) -> bool:
	var seen := tick if by.is_bot() else clampi(by.seen, tick - REWIND, tick)
	var from := by.motor.global_position
	var at := _foe_trails[foe.id].spots[seen % (REWIND + 1)]
	var way := at - from
	if absf(way.y) > HEIGHT:
		return false
	way.y = 0
	var far := maxf(0, way.length() - foe.radius)
	match blow:
		Blow.PUSH:
			if far > REACH or far > TOUCHING and facing(by.motor.yaw).dot(way.normalized()) < CONE:
				return false
		Blow.SPIN:
			if far > Abilities.SPIN_REACH:
				return false
		Blow.TRIP:
			if far > Abilities.TRIP_REACH:
				return false
	return not _wall_between(by.motor, at)


func _reaches(tick: int, by: ServerPlayer, to: ServerPlayer, blow: Blow) -> bool:
	if not (to.motor.can_be_tripped() if blow == Blow.TRIP else to.motor.can_be_shoved()):
		return false
	var seen := tick if by.is_bot() else clampi(by.seen, tick - REWIND, tick)
	var from := by.motor.global_position
	var at := _trails[to.id].spots[seen % (REWIND + 1)]
	var way := at - from
	var far := Vector2(way.x, way.z).length()
	match blow:
		Blow.PUSH:
			if not _in_cone(from, by.motor.yaw, at):
				return false
		Blow.SPIN:
			if far > Abilities.SPIN_REACH or absf(way.y) > HEIGHT:
				return false
		Blow.TRIP: # saltarla cuenta segun donde esta ahora, no donde se le veia
			if far > Abilities.TRIP_REACH or absf(to.motor.global_position.y - from.y) > Abilities.TRIP_HEIGHT:
				return false
	return not _wall_between(by.motor, at)


static func _in_cone(from: Vector3, yaw: float, to: Vector3) -> bool:
	var way := to - from
	if absf(way.y) > HEIGHT:
		return false
	way.y = 0
	var far := way.length()
	return far < TOUCHING or far <= REACH and facing(yaw).dot(way / far) >= CONE


## Lo que pasa de verdad, o null si otro se ha adelantado. Contra un escudo de frente, sale rebotado quien pega.
static func _apply(h: Hit) -> Hit:
	var way := h.to.motor.global_position - h.by.motor.global_position
	way.y = 0
	var out := way.normalized() if way.length() > 0.05 else facing(h.by.motor.yaw)
	if h.to.motor.using(Abilities.Type.GUARD) and facing(h.to.motor.yaw).dot(out) < 0:
		h.to.motor.parried()
		if not h.by.motor.can_be_shoved():
			return null
		h.by.motor.shove(-out, Abilities.BOUNCE_POWER)
		return _hit(h.to, h.by, Blow.BOUNCE, Abilities.BOUNCE_POWER)
	if h.blow == Blow.TRIP:
		if not h.to.motor.can_be_tripped():
			return null
		h.to.motor.trip()
		return h
	if not h.to.motor.can_be_shoved():
		return null
	h.to.motor.shove(facing(h.by.motor.yaw) if h.blow == Blow.PUSH else out, h.power)
	return h


static func facing(yaw: float) -> Vector3:
	return Basis(Vector3.UP, yaw) * Vector3.FORWARD


static func _wall_between(motor: PlayerMotor, to: Vector3) -> bool:
	var chest := Vector3.UP * 1.1
	var ray := PhysicsRayQueryParameters3D.create(motor.global_position + chest, to + chest, 1)
	return not motor.get_world_3d().direct_space_state.intersect_ray(ray).is_empty()


# ---------- Trampas ----------

## Una por jugador: la nueva sustituye a la anterior.
func _set_trap(tick: int, by: ServerPlayer, side: String) -> void:
	traps = traps.filter(func(t: Trap) -> bool: return t.owner != by.id)
	var t := Trap.new()
	t.id = _next_trap
	_next_trap = _next_trap % 0xFFFF + 1
	t.owner = by.id
	t.side = side
	t.position = by.motor.global_position
	t.ready_at = tick + Abilities.TRAP_ARMS
	t.until = tick + Abilities.TRAP_LIVES
	traps.append(t)


func _spring(tick: int, up: Array[ServerPlayer], side: Callable) -> Array[Hit]:
	var hits: Array[Hit] = []
	for t: Trap in traps.duplicate():
		if tick >= t.until:
			traps.erase(t)
			continue
		if tick < t.ready_at:
			continue
		for p in up:
			if side.call(p) == t.side or not p.motor.can_be_trapped() or p.motor.global_position.distance_to(t.position) > Abilities.TRAP_REACH:
				continue
			traps.erase(t)
			p.motor.trap()
			for owner in up: # si ya no esta en pie, no hay a quien apuntarselo
				if owner.id == t.owner:
					hits.append(_hit(owner, p, Blow.TRAP, 0.2))
			break
	return hits


func _snare(tick: int, foes: Array[Foe]) -> void:
	for t: Trap in traps.duplicate():
		if tick < t.ready_at:
			continue
		for foe in foes:
			if foe.can_be_hit() and foe.position.distance_to(t.position) < Abilities.TRAP_REACH + foe.radius:
				traps.erase(t)
				foe.snared()
				break


## Las que esa persona puede ver: las de su lado y las que tiene cerca.
func traps_for(p: ServerPlayer, side: String) -> Array[Snapshot.Trap]:
	var list: Array[Snapshot.Trap] = []
	for t in traps:
		if t.side != side and p.motor.global_position.distance_to(t.position) > Abilities.TRAP_SEEN:
			continue
		var seen := Snapshot.Trap.new()
		seen.id = t.id
		seen.position = t.position
		seen.own = t.side == side
		list.append(seen)
	return list
