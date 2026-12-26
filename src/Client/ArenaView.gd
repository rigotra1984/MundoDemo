class_name ArenaView
extends Node3D
## La arena vista por el cliente: en que esta la ronda, quien sigue en pie, a quien mira quien ha caido y el
## temblor de los trozos. No decide nada: enseña lo que dice ArenaMode. Como en las carreras, la cuenta atras y
## el suelo que se hunde salen de tu propio reloj, que es con el que pisas.

const State := Arena.State

var state := State.FREE
var bout := 0
var winner := ""
## Listas [id, nombre, equipo, rondas, tirados, ha caido], de mejor a peor.
var rows: Array = []
var best := -1 # record de oleadas, o -1 si no es supervivencia
var arena: Arena

var _start := 0       # valor de tu reloj en el que arranca la ronda, o 0 si aun no se sabe
var _left := 0
var _elapsed := 0     # ticks que llevaba la ronda en el ultimo aviso
var _last_number := 0
var _watching := 0
var _creaked := {}    # trozos que ya han crujido


func add_map(map: Node3D) -> void:
	arena = Arena.of_map(map)


func remove_map() -> void:
	arena = null
	reset()


func reset() -> void:
	state = State.FREE
	bout = 0
	rows = []
	best = -1
	_start = 0
	_watching = 0


## ticks_left: peleando, los que lleva la ronda.
func change(now: int, round_number: int, who_won: String, table: Array, ticks_left: int, record: int) -> void:
	if now == State.FREE:
		reset()
		return
	if now == State.COUNTDOWN:
		_start = 0
		_last_number = 0
		_watching = 0
		_creaked.clear()
	var begins := now == State.FIGHT and state == State.COUNTDOWN
	bout = round_number
	winner = who_won
	rows = table
	best = record
	if now == State.FIGHT and state != State.FIGHT and state != State.COUNTDOWN:
		_start = 0
	if now == State.FIGHT:
		_elapsed = ticks_left
	if now == State.FIGHT and state == State.FIGHT:
		return # solo ha cambiado quien queda
	state = now as State
	if begins:
		Sfx.play_ui("carrera_ya", -8)


func is_survival() -> bool:
	return best >= 0


func fighting() -> bool:
	return state == State.FIGHT or state == State.OVER


func row_of(id: int) -> Array:
	for r: Array in rows:
		if r[0] == id:
			return r
	return []


func is_out(id: int) -> bool:
	var r := row_of(id)
	return not r.is_empty() and r[5]


func standing() -> int:
	return rows.filter(func(r: Array) -> bool: return not r[5]).size()


## La ronda y sus ticks en un momento de tu reloj, para dibujar el suelo. Entero salvo mientras se pelea.
func drawn_bout() -> int:
	return bout if _start > 0 and fighting() else 0


func elapsed(clock: float) -> float:
	return clock - _start


func countdown() -> int:
	return clampi(ceili(_left / float(Protocol.TICK_RATE)), 1, 3)


## A quien mira la camara si has caido: el elegido o, si ya no esta, el primero que quede. 0 si nadie.
func watched(me: int, next := false) -> int:
	if not fighting() or not is_out(me):
		return 0
	var up := rows.filter(func(r: Array) -> bool: return not r[5]).map(func(r: Array) -> int: return r[0])
	if up.is_empty():
		return 0
	up.sort() # la tabla cambia de orden; esto no
	var at := up.find(_watching)
	if at < 0 or next:
		_watching = up[(at + 1) % up.size()]
	return _watching


func name_of(id: int) -> String:
	var r := row_of(id)
	return r[1] if not r.is_empty() else ""


## Si quien gana eres tu, o tu equipo.
func won(me: int) -> bool:
	var r := row_of(me)
	return not r.is_empty() and winner == ("el equipo " + Arena.TEAM_NAMES[r[2]] if r[2] > 0 else r[1])


## Llamar una vez por fotograma. motor: el tuyo, o null fuera del mundo.
func update(motor: PlayerMotor) -> void:
	if not motor:
		return
	if state == State.COUNTDOWN and motor.held() and motor.hold != MotorState.FOREVER:
		_start = motor.hold
		_left = motor.hold - motor.clock
		if countdown() != _last_number:
			_last_number = countdown()
			Sfx.play_ui("carrera_cuenta", -8)
	elif state == State.FIGHT and _start == 0: # mira sin jugar, o ha llegado a mitad
		_start = motor.hold if motor.bout > 0 and not motor.held() else motor.clock - _elapsed
	if not arena or not Platform.draws:
		return
	for s in arena.slabs:
		if s.is_shaking() and not _creaked.has(s):
			_creaked[s] = true
			Sfx.play("crujido", s.middle(), -4, 1, 50)
