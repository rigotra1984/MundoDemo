class_name CupView
extends Node3D
## La Copa del Valle vista por el cliente: en que ronda va, quien sigue, a quien miras si ya has caido y la fiesta del
## podio. No decide nada: enseña lo que dice Cup desde el servidor.

const State := CupPlan.State
const CONFETTI := [Color("ff6b5e"), Color("ffd35a"), Color("6fe08a"), Color("6fb7ff"), Color("c58bff")]

var state := State.FREE
var number := 0
## Listas [sitio, id, nombre, ronda en la que cayo o -1, puesto], de mejor a peor.
var rows: Array = []
var bet := -1
## Al final, [nombre, aciertos, apuestas], de mejor a peor.
var tips: Array = []
var won := 0 # las Copas que tienes
## A quien miras, o 0 si juegas.
var watched := 0
var watched_name := ""
var podium: Podium

var _ends := 0 # msec
var _party: Node3D


func add_map(map: Node3D) -> void:
	podium = Podium.of_map(map)


func remove_map() -> void:
	podium = null
	_end_party()


func reset() -> void:
	state = State.FREE
	number = 0
	rows = []
	bet = -1
	tips = []
	_stop_watching()
	_end_party()


func change(now: int, round_number: int, table: Array, ticks_left: int, my_bet: int, best_tips: Array, cups: int) -> void:
	if now == State.FREE:
		reset()
		return
	var before := state
	state = now as State
	number = round_number
	rows = table
	bet = my_bet
	tips = best_tips
	won = cups
	_ends = Time.get_ticks_msec() + ticks_left * 1000 / Protocol.TICK_RATE
	if state == State.BETWEEN and before != state:
		_stop_watching()
		_end_party()
	elif state == State.PODIUM and before != state:
		Sfx.play_ui("copa_victoria", -4)
		_start_party()


func watch(id: int, who: String) -> void:
	watched = id
	watched_name = who


func _stop_watching() -> void:
	watched = 0
	watched_name = ""


func on() -> bool:
	return state != State.FREE


func watching() -> bool:
	return watched != 0


func row_of(id: int) -> Array:
	for r: Array in rows:
		if r[1] == id:
			return r
	return []


## Si ya has caido. Mientras se vuelve a cargar un mapa, tu sitio puede ser aun de un bot: entonces no.
func is_out(me: int) -> bool:
	var r := row_of(me)
	return not r.is_empty() and r[3] >= 0


func can_bet(me: int) -> bool:
	return state == State.BETWEEN and is_out(me)


## El nombre de por quien apuestas, o "".
func bet_name() -> String:
	for r: Array in rows:
		if r[0] == bet:
			return r[2]
	return ""


func champion() -> Array:
	return rows[0] if not rows.is_empty() else []


func msec_left() -> int:
	return maxi(0, _ends - Time.get_ticks_msec())


func _start_party() -> void:
	_end_party()
	if not podium or not Platform.draws:
		return
	_party = Node3D.new()
	add_child(_party)
	_party.global_position = podium.global_position
	var paper := QuadMesh.new()
	paper.size = Vector2(0.09, 0.14)
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.vertex_color_use_as_albedo = true
	paper.material = material
	var colors := Gradient.new()
	colors.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CONSTANT
	colors.offsets = PackedFloat32Array([0, 0.2, 0.4, 0.6, 0.8])
	colors.colors = PackedColorArray(CONFETTI)
	for side: float in [-1, 1]:
		var rain := CPUParticles3D.new()
		rain.mesh = paper
		rain.amount = 70
		rain.lifetime = 4.0
		rain.position = Vector3(side * 3, 0.5, 1)
		rain.direction = Vector3(-side * 0.35, 1, 0)
		rain.spread = 24
		rain.initial_velocity_min = 6
		rain.initial_velocity_max = 10
		rain.gravity = Vector3.DOWN * 5
		rain.damping_min = 1
		rain.damping_max = 2
		rain.angle_max = 360
		rain.angular_velocity_min = -360
		rain.angular_velocity_max = 360
		rain.particle_flag_rotate_y = true
		rain.color_initial_ramp = colors
		_party.add_child(rain)


func _end_party() -> void:
	if _party:
		_party.queue_free()
		_party = null
