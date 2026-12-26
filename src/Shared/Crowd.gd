class_name Crowd
## Donde estaban los demas, foto a foto, para poder chocar con ellos sin romper la prediccion. El cliente guarda las que
## recibe y el servidor, las que ha mandado a cada uno: son las mismas. Cada input dice en que tick se les estaba viendo
## (PlayerInput.sight), asi que los dos lados chocan contra las mismas posiciones, aunque haya latencia.

const KEEP := 30      # fotos: segundo y medio
const NEAR := 8.0     # mas lejos no se puede chocar en este tick
const JUMP := 3.0     # en 50 ms nadie recorre esto por su pie: ha cambiado de sitio

## Alguien con quien se choca.
class Body:
	var id := 0
	var position: Vector3

	static func at(who: int, where: Vector3) -> Body:
		var b := Body.new()
		b.id = who
		b.position = where
		return b

var _ticks: Array[int] = []
var _shots := [] # de cada tick, un diccionario: id -> posicion


func record(tick: int, others: Array[Snapshot.Remote]) -> void:
	if not _ticks.is_empty() and tick <= _ticks[-1]:
		return
	var shot := {}
	for o in others:
		if o.soft:
			continue
		shot[o.id] = o.position
	_ticks.append(tick)
	_shots.append(shot)
	if _ticks.size() > KEEP:
		_ticks.pop_front()
		_shots.pop_front()


## El tick mas parecido al que se queria del que hay datos seguros: entre dos fotos seguidas o, si falta alguna, el de
## una que si llego. 0 si aun no hay ninguna.
func pick(wanted: int) -> int:
	var base := wanted - wanted % Protocol.TICKS_PER_SNAPSHOT
	if _ticks.has(base) and (wanted == base or _ticks.has(base + Protocol.TICKS_PER_SNAPSHOT)):
		return wanted
	var best := 0
	for t in _ticks:
		if t <= wanted or best == 0:
			best = t
	return best


## Los que habia cerca de un punto en ese tick. Lo que no cuadre (un cliente puede mentir) se lleva a lo que hay guardado.
func around(tick: int, here: Vector3) -> Array[Body]:
	var list: Array[Body] = []
	if _ticks.is_empty():
		return list
	tick = clampi(tick, _ticks[0], _ticks[-1])
	var i := _ticks.size() - 1
	while _ticks[i] > tick:
		i -= 1
	var now: Dictionary = _shots[i]
	var next: Dictionary = _shots[i + 1] if i + 1 < _ticks.size() else now
	var f := (tick - _ticks[i]) / float(_ticks[i + 1] - _ticks[i]) if i + 1 < _ticks.size() else 0.0
	for id: int in now:
		var p: Vector3 = now[id]
		if p.distance_squared_to(here) > NEAR * NEAR:
			continue
		if next.has(id) and p.distance_to(next[id]) < JUMP:
			p = p.lerp(next[id], f)
		list.append(Body.at(id, p))
	return list


## De una lista ya hecha, los cercanos a alguien, sin el mismo.
static func close_to(bodies: Array[Body], id: int, here: Vector3) -> Array[Body]:
	return bodies.filter(func(b: Body) -> bool: return b.id != id and b.position.distance_squared_to(here) < NEAR * NEAR)
