class_name CaveView
extends Node3D
## El Asalto a la Cueva visto por el cliente: en que tramo se esta, los cristales de quien ha caido, las marcas de los
## ataques en el suelo y las columnas rotas. No decide nada: enseña lo que dice CaveMode. A las arañas las dibuja
## AnimalVisual.

const State := CaveField.State
const Stage := CaveField.Stage
const DANGER := Color("ff5a4a")
const WEB := Color("f1eefc")
const WAVE := Color("ffb14a")
const CRYSTAL := Color("c79bff")

var state := State.FREE
var stage := Stage.TRAPS
var phase := 0
var nest_left := 0
var recoveries := -1      # las que te quedan si vas solo, o -1
var won := false
var best := 0
var had_bots := false
var crowd := 1
var ticks := 0            # los que se han jugado; al final, el tiempo de la partida
## [id, nombre, ha caido, donde esta su cristal, % recuperado, a cuantos ha recuperado, caidas]
var rows: Array = []
var broken: Array[bool] = []
var field: CaveField
## Lo ultimo que se ha visto de las arañas. Solo lo usa el bot de las pruebas.
var seen: Array[Fauna.State] = []

var _told := 0            # msec del ultimo aviso
var _last_number := 0
var _sinking := -1        # ticks que lleva hundiendose el suelo, en el ultimo aviso
var _sink_from := 0       # tu reloj cuando empezo
var _clock := 0
var _watching := 0
var _crystals := {}       # id -> Node3D
var _marks := []          # [nodo, msec en que empieza, msec en que da, CaveField.Mark]
var _creaked := {}
var _chest: Node3D
var _spot := Node3D.new() # donde cayo uno, para mirarlo si no queda nadie en pie


func _init() -> void:
	add_child(_spot)


func add_map(map: Node3D) -> void:
	field = CaveField.of_map(map)
	if field:
		broken.resize(field.columns.size())
		broken.fill(false)


func remove_map() -> void:
	reset()
	field = null


func reset() -> void:
	state = State.FREE
	rows = []
	seen = []
	phase = 0
	_sinking = -1
	_watching = 0
	for id: int in _crystals:
		_crystals[id].queue_free()
	_crystals.clear()
	_clear_marks()
	if _chest:
		_chest.queue_free()
		_chest = null


func on() -> bool:
	return state != State.FREE


func playing() -> bool:
	return state == State.PLAY


func change(now: int, at_stage: int, info: Array, table: Array, elapsed: int) -> void:
	if now == State.FREE:
		reset()
		return
	if now == State.COUNTDOWN and state != now:
		_last_number = 0
		_creaked.clear()
		if _chest:
			_chest.queue_free()
			_chest = null
	elif now == State.PLAY and state == State.COUNTDOWN:
		Sfx.play_ui("carrera_ya", -8)
	state = now as State
	stage = at_stage as Stage
	rows = table
	ticks = elapsed
	_told = Time.get_ticks_msec()
	phase = info[0]
	nest_left = info[1]
	recoveries = info[3]
	won = info[5]
	best = info[6]
	had_bots = info[7]
	crowd = info[8]
	if _sinking < 0 or info[4] < 0:
		_sink_from = _clock - info[4]
	if info[4] < 0:
		_creaked.clear()
	_sinking = info[4]
	_show_columns(info[2])
	_show_crystals()
	if state == State.RESULT:
		_clear_marks()
		if won and not _chest and field and Platform.draws:
			_chest = load("res://escenas/props/Cofre.tscn").instantiate()
			add_child(_chest)
			_chest.global_position = field.chest()
			_chest.scale = Vector3.ONE * 1.5


func elapsed_ticks() -> int:
	return ticks + (Time.get_ticks_msec() - _told) * Protocol.TICK_RATE / 1000 if playing() else ticks


func row_of(id: int) -> Array:
	for r: Array in rows:
		if r[0] == id:
			return r
	return []


func is_down(id: int) -> bool:
	var r := row_of(id)
	return not r.is_empty() and r[2]


func standing() -> int:
	return rows.filter(func(r: Array) -> bool: return not r[2]).size()


## La araña grande esta aturdida, segun la ultima foto.
func queen_dazed() -> bool:
	return seen.any(func(s: Fauna.State) -> bool: return s.kind == Fauna.Kind.QUEEN and s.act == Fauna.Act.DAZED)


## Se ha encabritado: va a dar un pisoton.
func queen_stomps() -> bool:
	return seen.any(func(s: Fauna.State) -> bool: return s.kind == Fauna.Kind.QUEEN and s.act == Fauna.Act.STOMP)


## A quien mira la camara si has caido. 0 si nadie.
func watched(me: int, next := false) -> int:
	if not playing() or not is_down(me):
		_watching = 0
		return 0
	var up := rows.filter(func(r: Array) -> bool: return not r[2]).map(func(r: Array) -> int: return r[0])
	if up.is_empty():
		return 0
	up.sort()
	var at := up.find(_watching)
	if at < 0 or next:
		_watching = up[(at + 1) % up.size()]
	return _watching


func name_of(id: int) -> String:
	var r := row_of(id)
	return r[1] if not r.is_empty() else ""


## Donde cayo esa persona, para mirar algo si no queda nadie en pie.
func where_fell(id: int) -> Node3D:
	_spot.global_position = row_of(id)[3]
	return _spot


## El compañero al que estas recuperando, o una lista vacia.
func rescuing(me: int, at: Vector3) -> Array:
	for r: Array in rows:
		if r[0] != me and r[2] and at.distance_to(r[3]) < CaveField.RESCUE_REACH:
			return r
	return []


func drawn_bout() -> int:
	return CaveField.SINK_BOUT if _sinking >= 0 else CaveField.NORMAL_BOUT


func elapsed(clock: float) -> float:
	return clock - _sink_from


# ---------- Lo que se ve ----------

func _show_columns(bits: int) -> void:
	if not field:
		return
	for i in broken.size():
		var now := bits & (1 << i) != 0
		if now == broken[i]:
			continue
		broken[i] = now
		if not Platform.draws:
			continue
		var c := field.columns[i]
		if now:
			Sfx.play("columna", c.at + Vector3.UP * 2, 2, 1, 70)
			AbilityFx.ring(self, c.at, 4.5)
			_crumble(c.at)
			c.top.visible = false
		else: # vuelve a subir del suelo
			c.top.visible = true
			c.top.position.y = -CaveField.COLUMN_HEIGHT
			c.top.create_tween().tween_property(c.top, "position:y", 0.0, 1.2).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
			Sfx.play("crujido", c.at, -4, 0.7, 50)


## Los pedazos de la columna, que caen y desaparecen.
func _crumble(at: Vector3) -> void:
	for i in 9:
		var box := BoxMesh.new()
		box.size = Vector3.ONE * randf_range(0.35, 0.8)
		var material := StandardMaterial3D.new()
		material.albedo_color = Color("8d869a")
		material.roughness = 1
		box.material = material
		var piece := MeshInstance3D.new()
		piece.mesh = box
		add_child(piece)
		piece.global_position = at + Vector3(randf_range(-0.6, 0.6), randf_range(2, 6), randf_range(-0.6, 0.6))
		var to := at + Vector3(randf_range(-2.6, 2.6), 0.15, randf_range(-2.6, 2.6))
		var t := piece.create_tween()
		t.set_parallel()
		t.tween_property(piece, "global_position", to, randf_range(0.4, 0.7)).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
		t.tween_property(piece, "rotation", Vector3(randf_range(-4, 4), randf_range(-4, 4), 0), 0.6)
		t.chain().tween_interval(1.2)
		t.chain().tween_property(piece, "scale", Vector3.ONE * 0.01, 0.4)
		t.chain().tween_callback(piece.queue_free)


func _show_crystals() -> void:
	if not Platform.draws:
		return
	var down := {}
	if playing():
		for r: Array in rows:
			if r[2]:
				down[r[0]] = r
	for id: int in _crystals.keys():
		if not down.has(id):
			_crystals[id].queue_free()
			_crystals.erase(id)
	for id: int in down:
		if not _crystals.has(id):
			_crystals[id] = _make_crystal(down[id][1])
			Sfx.play("cristal", down[id][3], -2, 1, 60)
		_crystals[id].global_position = down[id][3]
		var ring: MeshInstance3D = _crystals[id].get_node("Aro") # crece con lo que lleva recuperado
		var full: float = maxf(0.08, down[id][4] / 100.0)
		ring.scale = Vector3(full, 1, full)


static func _make_crystal_mesh(height: float, radius: float) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = 6
	mesh.rings = 1
	var m := StandardMaterial3D.new()
	m.albedo_color = CRYSTAL
	m.emission_enabled = true
	m.emission = CRYSTAL
	m.emission_energy_multiplier = 1.6
	mesh.material = m
	var n := MeshInstance3D.new()
	n.mesh = mesh
	return n


func _make_crystal(who: String) -> Node3D:
	var root := Node3D.new()
	add_child(root)
	var gem := Node3D.new()
	gem.name = "Gema"
	root.add_child(gem)
	var up := _make_crystal_mesh(0.8, 0.32)
	up.position.y = 1.3
	gem.add_child(up)
	var low := _make_crystal_mesh(0.5, 0.32)
	low.position.y = 0.65
	low.rotation.x = PI
	gem.add_child(low)
	var light := OmniLight3D.new()
	light.light_color = CRYSTAL
	light.light_energy = 2
	light.omni_range = 7
	light.position.y = 1.4
	root.add_child(light)
	var beam := CylinderMesh.new() # se ve de lejos, por encima de todo
	beam.top_radius = 0.1
	beam.bottom_radius = 0.1
	beam.height = 9
	beam.radial_segments = 8
	var ray := AbilityFx._piece(beam, AbilityFx._shine(CRYSTAL, 0.3))
	ray.position.y = 6
	root.add_child(ray)
	var edge := AbilityFx._piece(_torus(CaveField.RESCUE_REACH), AbilityFx._shine(CRYSTAL, 0.9))
	edge.position.y = 0.05
	root.add_child(edge)
	var disc := CylinderMesh.new()
	disc.top_radius = CaveField.RESCUE_REACH
	disc.bottom_radius = CaveField.RESCUE_REACH
	disc.height = 0.02
	var ring := AbilityFx._piece(disc, AbilityFx._shine(CRYSTAL, 0.4))
	ring.name = "Aro"
	ring.position.y = 0.04
	root.add_child(ring)
	var label := Label3D.new()
	label.text = who
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.font_size = 44
	label.pixel_size = 0.006
	label.outline_size = 12
	label.position.y = 2.2
	root.add_child(label)
	return root


static func _torus(radius: float) -> TorusMesh:
	var mesh := TorusMesh.new()
	mesh.inner_radius = radius - 0.09
	mesh.outer_radius = radius
	mesh.rings = 40
	mesh.ring_segments = 4
	return mesh


# ---------- Marcas de los ataques ----------

## Se rellena hasta el momento del golpe: la forma y el movimiento lo dicen sin depender del color.
func mark(kind: int, at: Vector3, yaw: float, wait: int) -> void:
	if not Platform.draws:
		return
	var root := Node3D.new()
	add_child(root)
	root.global_position = at + Vector3.UP * 0.05
	root.rotation.y = yaw
	var color := WEB if kind == CaveField.Mark.WEB else WAVE if kind == CaveField.Mark.STOMP else DANGER
	var fill: MeshInstance3D
	if kind == CaveField.Mark.CHARGE:
		const LONG := 30.0
		var half := CaveField.QUEEN_RADIUS + 0.4
		var plane := PlaneMesh.new()
		plane.size = Vector2(half * 2, LONG)
		plane.center_offset = Vector3(0, 0, -LONG / 2)
		fill = AbilityFx._piece(plane, AbilityFx._shine(color, 0.4))
		for side: float in [-1, 1]:
			var line := BoxMesh.new()
			line.size = Vector3(0.14, 0.04, LONG)
			var border := AbilityFx._piece(line, AbilityFx._shine(color, 0.9))
			border.position = Vector3(side * half, 0, -LONG / 2)
			root.add_child(border)
		for i in 6: # flechas: hacia donde corre
			var tip := PrismMesh.new()
			tip.size = Vector3(1.8, 1.2, 0.04)
			var arrow := AbilityFx._piece(tip, AbilityFx._shine(Color.WHITE, 0.75))
			arrow.rotation.x = -PI / 2
			arrow.position = Vector3(0, 0.03, -3.5 - i * 4)
			root.add_child(arrow)
	else:
		var radius := CaveField.WEB_RADIUS if kind == CaveField.Mark.WEB else CaveField.QUEEN_RADIUS + 0.9 if kind == CaveField.Mark.STOMP else 1.6
		var disc := CylinderMesh.new()
		disc.top_radius = radius
		disc.bottom_radius = radius
		disc.height = 0.02
		fill = AbilityFx._piece(disc, AbilityFx._shine(color, 0.4))
		root.add_child(AbilityFx._piece(_torus(radius), AbilityFx._shine(color, 0.95)))
		if kind == CaveField.Mark.WEB:
			for i in 4:
				var thread := BoxMesh.new()
				thread.size = Vector3(radius * 2, 0.02, 0.05)
				var line := AbilityFx._piece(thread, AbilityFx._shine(color, 0.8))
				line.rotation.y = i * PI / 4
				root.add_child(line)
	fill.name = "Relleno"
	root.add_child(fill)
	var now := Time.get_ticks_msec()
	_marks.append([root, now, now + wait * 1000 / Protocol.TICK_RATE, kind])
	match kind:
		CaveField.Mark.WEB: Sfx.play("arana_aviso", at, -4, 1.3, 45)
		CaveField.Mark.CHARGE: Sfx.play("arana_grande", at, 2, 1, 80)
		CaveField.Mark.STOMP: Sfx.play("arana_grande", at, 1, 0.75, 80)


func _clear_marks() -> void:
	for m: Array in _marks:
		m[0].queue_free()
	_marks.clear()


func _update_marks() -> void:
	var now := Time.get_ticks_msec()
	for m: Array in _marks.duplicate():
		var root: Node3D = m[0]
		var full := clampf((now - m[1]) / float(m[2] - m[1]), 0, 1)
		var fill: MeshInstance3D = root.get_node("Relleno")
		if m[3] == CaveField.Mark.CHARGE:
			fill.scale = Vector3(1, 1, maxf(0.02, full))
		else:
			fill.scale = Vector3(maxf(0.02, full), 1, maxf(0.02, full))
		if now < m[2]:
			continue
		if m[3] == CaveField.Mark.WEB:
			Sfx.play("tela", root.global_position, -1, 1, 45)
		elif m[3] == CaveField.Mark.CHARGE:
			Sfx.play("embestida", root.global_position, 2, 1, 80)
		elif m[3] == CaveField.Mark.STOMP:
			_send_wave(root.global_position)
		_marks.erase(m)
		var t := root.create_tween()
		t.tween_property(root, "scale", Vector3(1, 1, 1) if m[3] == CaveField.Mark.CHARGE else Vector3(1.15, 1, 1.15), 0.35)
		t.tween_callback(root.queue_free)


## La onda que sale del pisoton, a la misma velocidad que la del servidor: hay que saltarla cuando llega.
func _send_wave(at: Vector3) -> void:
	Sfx.play("pisoton", at, 3, 1, 80)
	Gamepad.rumble(0.3, 0.7, 0.25)
	const SECONDS := CaveField.WAVE_REACH / CaveField.WAVE_SPEED
	var root := Node3D.new()
	add_child(root)
	root.global_position = at
	for part: Array in [[0.5, 0.95, 0.0], [0.25, 0.5, 0.35]]: # un muro bajo de luz y otro, mas tenue, detras
		var wall := CylinderMesh.new()
		wall.top_radius = 1
		wall.bottom_radius = 1
		wall.height = part[0]
		wall.radial_segments = 48
		wall.cap_top = false
		wall.cap_bottom = false
		var ring := AbilityFx._piece(wall, AbilityFx._shine(WAVE, part[1]))
		ring.position.y = part[0] / 2
		root.add_child(ring)
		var t := ring.create_tween()
		t.set_parallel()
		t.tween_method(func(r: float) -> void: ring.scale = Vector3(maxf(0.05, r - part[2]), 1, maxf(0.05, r - part[2])), 0.0, CaveField.WAVE_REACH, SECONDS)
		t.tween_property(ring, "transparency", 1.0, 0.3).set_delay(SECONDS - 0.3)
	root.create_tween().tween_callback(root.queue_free).set_delay(SECONDS + 0.05)


## Llamar una vez por fotograma. motor: el tuyo, o null fuera del mundo.
func update(motor: PlayerMotor) -> void:
	if motor:
		_clock = motor.clock
	if not on() or not motor:
		return
	if state == State.COUNTDOWN and motor.held() and motor.hold != MotorState.FOREVER:
		var number := clampi(ceili((motor.hold - motor.clock) / float(Protocol.TICK_RATE)), 1, 3)
		if number != _last_number:
			_last_number = number
			Sfx.play_ui("carrera_cuenta", -8)
	if motor.bout == CaveField.SINK_BOUT:
		_sink_from = motor.hold # el suelo que pisas va con esto
	if not Platform.draws:
		return
	_update_marks()
	var t := Time.get_ticks_msec() * 0.001
	for id: int in _crystals:
		var gem: Node3D = _crystals[id].get_node("Gema")
		gem.rotation.y = t * 1.5
		gem.position.y = 0.12 * sin(t * 2.5)
	if field and _sinking >= 0:
		for s in field.slabs:
			if s.is_shaking() and not _creaked.has(s):
				_creaked[s] = true
				Sfx.play("crujido", s.middle(), -4, 1, 50)
