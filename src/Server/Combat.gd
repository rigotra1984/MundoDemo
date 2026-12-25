class_name Combat
## A quien alcanza un empujon. Vale para cualquier modo en el que se pelee; no sabe de rondas ni de equipos.
## Quien empuja ve a los demas un poco en el pasado, asi que se mira donde estaban cuando los vio, con un limite.
## En cambio, si el otro ya ha esquivado, ha esquivado: la duda es para quien recibe.

const REACH := 2.0
const CONE := 0.7071  # coseno de medio cono: 90 grados en total
const TOUCHING := 0.6 # los personajes se atraviesan: encima de alguien no hay angulo que valga
const HEIGHT := 1.3   # diferencia de altura
const REWIND := 18    # ticks, 300 ms: 100 de interpolacion y hasta 150 de red

var _trails := {} # id -> donde ha estado en los ultimos ticks


func forget() -> void:
	_trails.clear()


## Una vez por tick, antes de resolver nada.
func record(tick: int, players: Array[ServerPlayer]) -> void:
	for p in players:
		var here := p.motor.global_position
		if not _trails.has(p.id):
			var trail := PackedVector3Array()
			trail.resize(REWIND + 1)
			trail.fill(here)
			_trails[p.id] = trail
		_trails[p.id][tick % (REWIND + 1)] = here


## De esos candidatos, los que alcanza.
func reached(tick: int, attacker: ServerPlayer, targets: Array[ServerPlayer]) -> Array[ServerPlayer]:
	var list: Array[ServerPlayer] = []
	var seen := tick if attacker.is_bot() else clampi(attacker.seen, tick - REWIND, tick)
	var from := attacker.motor.global_position
	for t in targets:
		if t == attacker or not t.motor.can_be_shoved() or not _trails.has(t.id):
			continue
		var at: Vector3 = _trails[t.id][seen % (REWIND + 1)]
		if _in_cone(from, attacker.motor.yaw, at) and not _wall_between(attacker.motor, at):
			list.append(t)
	return list


static func _in_cone(from: Vector3, yaw: float, to: Vector3) -> bool:
	var way := to - from
	if absf(way.y) > HEIGHT:
		return false
	way.y = 0
	var far := way.length()
	return far < TOUCHING or far <= REACH and facing(yaw).dot(way / far) >= CONE


static func facing(yaw: float) -> Vector3:
	return Basis(Vector3.UP, yaw) * Vector3.FORWARD


static func _wall_between(motor: PlayerMotor, to: Vector3) -> bool:
	var chest := Vector3.UP * 1.1
	var ray := PhysicsRayQueryParameters3D.create(motor.global_position + chest, to + chest, 1)
	return not motor.get_world_3d().direct_space_state.intersect_ray(ray).is_empty()
