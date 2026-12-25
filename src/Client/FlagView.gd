class_name FlagView
extends Node3D
## La Guerra de Banderas vista por el cliente: el marcador, donde esta cada bandera y como se ven. No decide nada:
## enseña lo que dice FlagMode. A quien lleva una se le sigue por su personaje, que el servidor manda siempre.

const State := FlagField.State
const FlagState := FlagField.FlagState
const MODELS := ["", "res://escenas/props/BanderaAzul.tscn", "res://escenas/props/BanderaRoja.tscn"]
const BEAM_HEIGHT := 30.0

class Flag:
	var state := FlagState.HOME
	var at: Vector3
	var carrier := 0
	var until := 0 # msec en que vuelve sola

var state := State.FREE
var score := [0, 0]
## Listas [id, nombre, equipo, capturas, devoluciones, derribos], de mejor a peor.
var rows: Array = []
## La [1] es la azul y la [2], la roja.
var flags: Array[Flag] = [Flag.new(), Flag.new(), Flag.new()]
var field: FlagField

var _ends := 0        # msec
var _last_number := 0
var _models: Array[Node3D] = [null, null, null]
var _beams: Array[MeshInstance3D] = [null, null, null]


func add_map(map: Node3D) -> void:
	field = FlagField.of_map(map)
	if not field or not Platform.draws:
		return
	for team: int in [1, 2]:
		_models[team] = load(MODELS[team]).instantiate()
		add_child(_models[team])
		_beams[team] = _beam(Arena.TEAM_COLORS[team])
		add_child(_beams[team])


func remove_map() -> void:
	field = null
	reset()
	for team: int in [1, 2]:
		if _models[team]:
			_models[team].queue_free()
			_beams[team].queue_free()
			_models[team] = null
			_beams[team] = null


static func _beam(color: Color) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.3
	mesh.bottom_radius = 0.3
	mesh.height = BEAM_HEIGHT
	mesh.radial_segments = 10
	mesh.cap_top = false
	mesh.cap_bottom = false
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(color, 0.3)
	mesh.material = m
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node


func reset() -> void:
	state = State.FREE
	score = [0, 0]
	rows = []
	for team: int in [1, 2]:
		flags[team] = Flag.new()


func change(now: int, points: Array, list: Array, table: Array, ticks_left: int) -> void:
	if now == State.FREE:
		reset()
		return
	if now == State.COUNTDOWN and state != now:
		_last_number = 0
	elif now == State.PLAY and state == State.COUNTDOWN:
		Sfx.play_ui("carrera_ya", -8)
	state = now as State
	score = points
	rows = table
	_ends = Time.get_ticks_msec() + ticks_left * 1000 / Protocol.TICK_RATE
	for i in mini(2, list.size()):
		var f := flags[i + 1]
		f.state = list[i][0]
		f.at = list[i][1]
		f.carrier = list[i][2]
		f.until = Time.get_ticks_msec() + int(list[i][3]) * 1000 / Protocol.TICK_RATE


func on() -> bool:
	return state != State.FREE


func playing() -> bool:
	return state == State.PLAY or state == State.SUDDEN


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


func name_of(id: int) -> String:
	var r := row_of(id)
	return r[1] if not r.is_empty() else ""


func winner() -> int:
	return 0 if score[0] == score[1] else 1 if score[0] > score[1] else 2


## Que se lee de una bandera, en una linea.
func status(team: int, me: int) -> String:
	var f := flags[team]
	match f.state:
		FlagState.CARRIED: return "la llevas tú" if f.carrier == me else "la lleva %s" % name_of(f.carrier)
		FlagState.DOWN: return "suelta, vuelve en %d s" % maxi(0, ceili((f.until - Time.get_ticks_msec()) / 1000.0))
	return "en su base"


## Llamar una vez por fotograma. where(id) da el nodo de ese jugador, o null si no se le ve.
func update(motor: PlayerMotor, where: Callable) -> void:
	if not on():
		return
	if state == State.COUNTDOWN and motor and motor.held() and motor.hold != MotorState.FOREVER:
		var number := clampi(ceili((motor.hold - motor.clock) / float(Protocol.TICK_RATE)), 1, 3)
		if number != _last_number:
			_last_number = number
			Sfx.play_ui("carrera_cuenta", -8)
	for team: int in [1, 2]:
		var f := flags[team]
		if f.state == FlagState.CARRIED:
			var who: Node3D = where.call(f.carrier)
			if who:
				f.at = who.global_position
		if not _models[team]:
			continue
		_models[team].visible = f.state != FlagState.CARRIED # si alguien la lleva, la pinta CharacterVisual
		_beams[team].visible = f.state != FlagState.HOME
		_models[team].global_position = f.at
		if f.state == FlagState.DOWN:
			_models[team].global_position.y += 0.12 * sin(Time.get_ticks_msec() * 0.004)
		_models[team].rotation = Vector3(0, 0, 0.35 if f.state == FlagState.DOWN else 0.0)
		_beams[team].global_position = f.at + Vector3.UP * (BEAM_HEIGHT / 2 + 3)
