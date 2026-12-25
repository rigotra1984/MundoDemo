class_name RemotePlayer
extends Node3D
## Otro jugador. No se predice: se dibuja 100 ms en el pasado, interpolando entre dos fotos del
## servidor. Asi se ve fluido aunque los datos lleguen solo 20 veces por segundo.

const JUMP := 6.0  # en 50 ms nadie recorre esto por su pie
const GONE := 0.25 # si las fotos nuevas ya no lo traen, no esta

var _visual := CharacterVisual.new()
var _times := PackedFloat64Array()
var _states: Array[Snapshot.Remote] = []
var _vertical_speed := 0.0


func setup(c: CharacterData) -> void:
	add_child(_visual)
	_visual.apply(c, true)
	visible = false # hasta recibir la primera posicion


## Su equipo en la arena, o 0.
func mark(team: int) -> void:
	_visual.mark(team)


## La bandera que lleva, o 0.
func carry(team: int) -> void:
	_visual.carry(team)


## El animal que lleva en brazos (Fauna.Kind), o -1.
func hold(kind: int) -> void:
	_visual.hold(kind)


## Con sus armas en la mano, o sin ellas.
func arm(armed: bool) -> void:
	_visual.arm(armed)


## Como se le esta viendo ahora mismo, para los bots de las pruebas.
func shown() -> Snapshot.Remote:
	return _states[0] if visible and not _states.is_empty() else null


func push(time: float, s: Snapshot.Remote) -> void:
	# Si estuvo fuera de alcance, ha parpadeado o ha cambiado de sitio de golpe, no lo arrastres desde donde estaba.
	var blinked := s.anim == PlayerMotor.Anim.BLINK and not _states.is_empty() and _states[-1].anim != s.anim
	if not _times.is_empty() and (blinked or time - _times[-1] > 1 or _states[-1].position.distance_to(s.position) > JUMP):
		_times.clear()
		_states.clear()
	_times.append(time)
	_states.append(s)
	if _times.size() > 40:
		_drop_oldest()


func _drop_oldest() -> void:
	_times.remove_at(0)
	_states.remove_at(0)


## newest: la hora de la ultima foto recibida.
func render(time: float, newest: float, delta: float) -> void:
	while _times.size() > 2 and _times[1] <= time:
		_drop_oldest()
	visible = not _times.is_empty() and newest - _times[-1] < GONE and time - _times[-1] < 1.5
	if not visible:
		return

	var next := mini(1, _times.size() - 1)
	var a := _states[0]
	var b := _states[next]
	var span := _times[next] - _times[0]
	var f := clampf((time - _times[0]) / span, 0, 1) if span > 0 else 1.0
	var pos := a.position.lerp(b.position, f)
	if delta > 0:
		_vertical_speed = lerpf(_vertical_speed, clampf((pos.y - global_position.y) / delta, -6, 6), 0.2)
	global_position = pos
	_visual.rotation = Vector3(0, lerp_angle(a.yaw, b.yaw, f), 0)
	_visual.play(a.anim if f < 0.5 else b.anim)
	_visual.animate(delta)
	_visual.update_tilt(_vertical_speed, delta)
