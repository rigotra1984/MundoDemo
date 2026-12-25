class_name RaceView
extends Node3D
## La carrera vista por el cliente: el haz de luz del siguiente punto, el circulo de salida, el cartel de
## records y el cronometro. No decide nada: enseña lo que dice RaceMode desde el servidor. Solo la cuenta atras
## sale de tu propio reloj, que es el que de verdad te suelta.

const State := RaceTrack.State
const BEAM_HEIGHT := 45.0
const GOLD := Color("ffd35a")
const BLUE := Color("6fc3ff")

var state := State.FREE
var track: RaceTrack
var next := 0

var racers := 0
## Tu puesto ahora mismo, o 0 si corres solo.
var place := 0

var _tracks: Array[RaceTrack] = []
var _visiting: Array[RaceTrack] = [] # los del mapa aparte, si hay uno
var _boards := {} # id del circuito -> Label3D
var _rings := {}  # id del circuito -> circulo de la salida
var _extras: Array[Node3D] = [] # lo que se quita con el mapa
var _beam: MeshInstance3D
var _ring: MeshInstance3D
var _since := 0        # msec en que empezo la carrera
var _hold := 0         # valor del reloj del jugador en el que arranca, o 0 si aun no se sabe
var _left := 0         # ticks que faltan para salir
var _last_number := 0


func _init(world: Node) -> void:
	_tracks = RaceTrack.all_in(world)
	_beam = _cylinder(0.45, BEAM_HEIGHT, 0.32)
	_ring = _circle(1, GOLD)
	add_child(_beam)
	add_child(_ring)


func _ready() -> void:
	for t in _tracks:
		_rings[t.id] = _circle(t.start.radius, BLUE)
		add_child(_rings[t.id])
		_rings[t.id].global_position = t.start.global_position + Vector3.UP * 0.06
		_build_sign(t)
	reset()


## Los circuitos de un mapa aparte. Su salida no lleva circulo: alli no hay que apuntarse.
func add_map(map: Node3D) -> void:
	for t in RaceTrack.all_in(map):
		_visiting.append(t)
		var sign := _build_sign(t)
		if sign:
			_extras.append(sign)


func remove_map() -> void:
	if _visiting.has(track):
		reset()
	for t in _visiting:
		_boards.erase(t.id)
	for n in _extras:
		n.queue_free()
	_extras.clear()
	_visiting.clear()


func reset() -> void:
	state = State.FREE
	track = null
	next = 0
	place = 0
	racers = 0
	_show_next()


func change(id: String, now: int, how_many: int) -> void:
	if now == State.FREE:
		reset()
		return
	for t in _tracks + _visiting:
		if t.id == id:
			track = t
	if not track:
		return
	racers = how_many
	if now == State.RUNNING and state == State.RUNNING:
		return # ya habia salido segun tu reloj
	if now == State.COUNTDOWN:
		next = 0
		place = 0
		_hold = 0
		_last_number = 0
	state = now as State
	if state == State.RUNNING:
		_go()
	_show_next()


func _go() -> void:
	state = State.RUNNING
	_since = Time.get_ticks_msec()
	Sfx.play_ui("carrera_ya", -8)
	_show_next()


## Has pasado por un punto. El servidor manda su tiempo y el cronometro se ajusta a el.
func reach(point: int, ticks: int) -> void:
	if not track or state != State.RUNNING or point >= track.points.size():
		return
	next = point
	_since = Time.get_ticks_msec() - ticks * 1000 / Protocol.TICK_RATE
	Sfx.play_ui("carrera_punto", -8)
	_show_next()


func set_board(id: String, mine: int, top: Array) -> void:
	if not _boards.has(id):
		return
	var lines := PackedStringArray(["Tu récord: %s" % (RaceTrack.format(mine) if mine > 0 else "sin tiempo"), ""])
	for i in top.size():
		lines.append("%d. %s   %s" % [i + 1, top[i][0], RaceTrack.format(top[i][1])])
	if top.is_empty():
		lines.append("Nadie la ha terminado todavía")
	_boards[id].text = "\n".join(lines)


func elapsed_ticks() -> int:
	return (Time.get_ticks_msec() - _since) * Protocol.TICK_RATE / 1000


## Ticks desde que arrancaste, segun tu reloj. Negativo si aun no.
func run_clock(clock: float) -> float:
	return clock - _hold if state == State.RUNNING and _hold > 0 else -1.0


## El numero de la cuenta atras, de 3 a 1.
func countdown() -> int:
	return clampi(ceili(_left / float(Protocol.TICK_RATE)), 1, 3)


## Llamar una vez por fotograma. motor: el tuyo, o null fuera del mundo.
func update(motor: PlayerMotor) -> void:
	if state == State.COUNTDOWN and motor:
		if motor.held() and motor.hold != MotorState.FOREVER:
			_hold = motor.hold
			_left = motor.hold - motor.clock
			if countdown() != _last_number:
				_last_number = countdown()
				Sfx.play_ui("carrera_cuenta", -8)
		elif _hold > 0 and motor.clock >= _hold:
			_go()
	if _ring.visible:
		_ring.scale = Vector3.ONE * track.points[next].radius * (1 + 0.06 * sin(Time.get_ticks_msec() * 0.006))


func _show_next() -> void:
	var on := state == State.RUNNING
	_beam.visible = on
	_ring.visible = on
	for id: String in _rings:
		_rings[id].visible = state == State.FREE
	if on:
		var at := track.points[next].global_position
		_beam.global_position = at + Vector3.UP * (BEAM_HEIGHT / 2)
		_ring.global_position = at + Vector3.UP * 0.1


func _build_sign(t: RaceTrack) -> Node3D:
	var spot: Node3D = t.get_node_or_null("Cartel")
	if not spot:
		return null
	var board := Node3D.new()
	add_child(board)
	board.global_transform = spot.global_transform
	for part: Array in [[Vector3(0.16, 2.9, 0.16), Vector3(-1.35, 1.45, 0)], [Vector3(0.16, 2.9, 0.16), Vector3(1.35, 1.45, 0)],
			[Vector3(2.9, 1.9, 0.1), Vector3(0, 1.85, 0)]]:
		var box := BoxMesh.new()
		box.size = part[0]
		var wood := StandardMaterial3D.new()
		wood.albedo_color = Deck.DARK
		wood.roughness = 1
		box.material = wood
		var mesh := MeshInstance3D.new()
		mesh.mesh = box
		mesh.position = part[1]
		board.add_child(mesh)
	var title := _text(board, 44, GOLD, Vector3(0, 2.55, 0.07))
	title.font = Ui.title_font()
	title.text = t.title
	var list := _text(board, 30, Color("ece4d2"), Vector3(0, 2.3, 0.07))
	list.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_boards[t.id] = list
	return board


static func _text(parent: Node3D, size: int, color: Color, at: Vector3) -> Label3D:
	var l := Label3D.new()
	l.font_size = size
	l.pixel_size = 0.005
	l.modulate = color
	l.outline_size = 8
	l.position = at
	parent.add_child(l)
	return l


static func _cylinder(radius: float, height: float, alpha: float) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = 16
	mesh.rings = 1
	mesh.cap_top = false
	mesh.cap_bottom = false
	mesh.material = _glow(Color(GOLD, alpha))
	return _node(mesh)


static func _circle(radius: float, color: Color) -> MeshInstance3D:
	var mesh := TorusMesh.new()
	mesh.inner_radius = radius - 0.12
	mesh.outer_radius = radius
	mesh.rings = 40
	mesh.ring_segments = 6
	mesh.material = _glow(Color(color, 0.85))
	return _node(mesh)


static func _glow(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.disable_fog = true # se tiene que ver de lejos
	m.albedo_color = color
	return m


static func _node(mesh: Mesh) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node
