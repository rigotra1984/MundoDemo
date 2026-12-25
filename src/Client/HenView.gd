class_name HenView
extends Node3D
## El Gran Gallinero visto por el cliente: el marcador, quien lleva cada gallina y el recuento final. No decide nada:
## enseña lo que dice HenMode. Las sueltas las dibuja AnimalVisual, y las que van en brazos, CharacterVisual.

const State := HenYard.State
const LAST := 60          # segundos con latido
const HURRY := 15         # ...y con el latido mas rapido
const COUNT_MSEC := 260   # lo que tarda en contarse cada gallina, al final

var state := State.FREE
## [gallinas del corral azul, del rojo, en cual esta el gallo o 0]
var score := [0, 0, 0]
## Listas [id, nombre, equipo, metidas, robadas], de mejor a peor.
var rows: Array = []
## Animal -> [especie, quien la lleva].
var held := {}
## Las sueltas, tal como llegaron en la ultima foto. Solo lo usa el bot de las pruebas.
var seen: Array[Fauna.State] = []
var yard: HenYard

var _ends := 0         # msec
var _last_number := 0
var _beat := 0         # msec del proximo latido
var _count_from := 0   # msec en que empezo el recuento
var _counted := 0


func add_map(map: Node3D) -> void:
	yard = HenYard.of_map(map)


func remove_map() -> void:
	yard = null
	reset()


func reset() -> void:
	state = State.FREE
	score = [0, 0, 0]
	rows = []
	held = {}
	seen = []


func change(now: int, points: Array, carried: Array, table: Array, ticks_left: int) -> void:
	if now == State.FREE:
		reset()
		return
	if now == State.COUNTDOWN and state != now:
		_last_number = 0
	elif now == State.PLAY and state == State.COUNTDOWN:
		Sfx.play_ui("carrera_ya", -8)
		Sfx.play_ui("gallo", -8)
	elif now == State.RESULT and state != now:
		_count_from = Time.get_ticks_msec()
		_counted = 0
	state = now as State
	score = points
	rows = table
	held = {}
	for h: Array in carried:
		held[h[0]] = [h[1], h[2]]
	_ends = Time.get_ticks_msec() + ticks_left * 1000 / Protocol.TICK_RATE


func on() -> bool:
	return state != State.FREE


func playing() -> bool:
	return state == State.PLAY or state == State.EXTRA


func seconds_left() -> int:
	return maxi(0, ceili((_ends - Time.get_ticks_msec()) / 1000.0))


func row_of(id: int) -> Array:
	for r: Array in rows:
		if r[0] == id:
			return r
	return []


func team_of(id: int) -> int:
	var r := row_of(id)
	return r[2] if not r.is_empty() else 0


## La especie de la que lleva esa persona, o -1.
func carried_by(id: int) -> int:
	for h: Array in held.values():
		if h[1] == id:
			return h[0]
	return -1


func winner() -> int:
	return HenYard.winner_of(score)


## Donde esta el gallo, en una linea.
func rooster(me: int) -> String:
	for h: Array in held.values():
		if h[0] == Fauna.Kind.ROOSTER:
			return "lo llevas tú" if h[1] == me else "lo lleva %s" % row_of(h[1])[1] if not row_of(h[1]).is_empty() else "en brazos"
	return "suelto" if score[2] == 0 else "en el corral %s" % Arena.TEAM_NAMES[score[2]]


## Lo que ya se ha contado de cada corral, primero el azul y despues el rojo. El gallo, al final de cada uno.
func counted() -> Array:
	var left := _counted
	var list := [0, 0, 0]
	for team: int in [1, 2]:
		list[team - 1] = mini(left, score[team - 1])
		left -= list[team - 1]
		if score[2] == team and left > 0:
			list[2] = team
			left -= 1
	return list


func count_done() -> bool:
	return _counted >= _to_count()


func _to_count() -> int:
	return score[0] + score[1] + (1 if score[2] != 0 else 0)


## Llamar una vez por fotograma.
func update(motor: PlayerMotor) -> void:
	if not on():
		return
	var now := Time.get_ticks_msec()
	if state == State.COUNTDOWN and motor and motor.held() and motor.hold != MotorState.FOREVER:
		var number := clampi(ceili((motor.hold - motor.clock) / float(Protocol.TICK_RATE)), 1, 3)
		if number != _last_number:
			_last_number = number
			Sfx.play_ui("carrera_cuenta", -8)
	elif playing() and seconds_left() <= LAST and now >= _beat:
		var hurry := seconds_left() <= HURRY
		_beat = now + (500 if hurry else 1000)
		Sfx.play_ui("gallinero_latido", -8 if hurry else -12, 1.15 if hurry else 1.0)
	elif state == State.RESULT and not count_done() and now - _count_from > (_counted + 2) * COUNT_MSEC:
		_counted += 1
		var rooster_now: bool = counted()[2] != 0 and _was_rooster(_counted)
		Sfx.play_ui("gallo" if rooster_now else "gallinero_cuenta", -8, 1.0 if rooster_now else 0.9 + 0.04 * _counted)


## Si lo que se acaba de contar era el gallo.
func _was_rooster(number: int) -> bool:
	return number == (score[0] + 1 if score[2] == 1 else score[0] + score[1] + 1)
