class_name DominionView
extends Node3D
## Dominio visto por el cliente: el marcador, de quien es cada zona y como se ven. No decide nada: enseña lo que dice
## DominionMode. Entre dos avisos avanza el progreso y los puntos con la misma cuenta que el servidor
## (ControlZone.Status), pero nunca cambia una zona de dueño por su cuenta: eso espera al aviso.

const State := DominionField.State
const MODELS := ["", "res://escenas/props/BanderaAzul.tscn", "res://escenas/props/BanderaRoja.tscn"]
const NEUTRAL := Color("e8e4d8")
const LOW := -4.0 # lo que baja la bandera, por debajo del suelo

var state := State.FREE
var zones: Array[ControlZone.Status] = [ControlZone.Status.new(), ControlZone.Status.new(), ControlZone.Status.new()]
## Listas [id, nombre, equipo, capturas, segundos en zona, derribos], de mejor a peor.
var rows: Array = []
var field: DominionField

var _earned := [0, 0] # ticks de zona, como en el servidor
var _told := 0        # msec del ultimo aviso
var _advanced := 0    # ticks que ya se han sumado desde entonces
var _ends := 0        # msec
var _last_number := 0
var _rings: Array[MeshInstance3D] = []
var _discs: Array[MeshInstance3D] = []
var _flags: Array[Array] = [] # por zona: [nada, la azul, la roja]


func add_map(map: Node3D) -> void:
	field = DominionField.of_map(map)
	if not field or not Platform.draws:
		return
	for z in field.zones:
		var ring := TorusMesh.new()
		ring.inner_radius = z.radius - 0.16
		ring.outer_radius = z.radius
		ring.rings = 48
		ring.ring_segments = 4
		_rings.append(_glow(ring, z.global_position + Vector3.UP * 0.06, 0.95))
		var disc := CylinderMesh.new()
		disc.height = 0.02
		disc.top_radius = z.radius - 0.2
		disc.bottom_radius = z.radius - 0.2
		disc.radial_segments = 40
		_discs.append(_glow(disc, z.global_position + Vector3.UP * 0.09, 0.3))
		var pair := [null]
		for team: int in [1, 2]:
			var flag: Node3D = load(MODELS[team]).instantiate()
			flag.scale = Vector3(0.75, 1.5, 0.75)
			add_child(flag)
			pair.append(flag)
		_flags.append(pair)


func remove_map() -> void:
	field = null
	reset()
	for n in get_children():
		n.queue_free()
	_rings.clear()
	_discs.clear()
	_flags.clear()


func _glow(mesh: PrimitiveMesh, at: Vector3, alpha: float) -> MeshInstance3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(NEUTRAL, alpha)
	mesh.material = m
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	node.global_position = at
	return node


func reset() -> void:
	state = State.FREE
	rows = []
	_earned = [0, 0]
	for i in zones.size():
		zones[i] = ControlZone.Status.new()


func change(now: int, score: Array, list: Array, table: Array, ticks_left: int) -> void:
	if now == State.FREE:
		reset()
		return
	if now == State.COUNTDOWN and state != now:
		_last_number = 0
	elif now == State.PLAY and state == State.COUNTDOWN:
		Sfx.play_ui("carrera_ya", -8)
	state = now as State
	_earned = score.duplicate()
	rows = table
	_told = Time.get_ticks_msec()
	_advanced = 0
	_ends = _told + ticks_left * 1000 / Protocol.TICK_RATE
	for i in mini(zones.size(), list.size()):
		zones[i].owner = list[i][0]
		zones[i].tilt = list[i][1]
		zones[i].inside = list[i][2]


func on() -> bool:
	return state != State.FREE


func playing() -> bool:
	return state == State.PLAY or state == State.SUDDEN


func seconds_left() -> int:
	return maxi(0, ceili((_ends - Time.get_ticks_msec()) / 1000.0))


func points(team: int) -> int:
	# En la muerte subita, la ultima captura suma uno por encima del tope.
	var most := DominionField.TO_WIN if state == State.PLAY else DominionField.TO_WIN + 1
	return mini(_earned[team - 1] / Protocol.TICK_RATE, most)


func winner() -> int:
	return 0 if points(1) == points(2) else 1 if points(1) > points(2) else 2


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


## Llamar una vez por fotograma.
func update(motor: PlayerMotor) -> void:
	if not on():
		return
	if state == State.COUNTDOWN and motor and motor.held() and motor.hold != MotorState.FOREVER:
		var number := clampi(ceili((motor.hold - motor.clock) / float(Protocol.TICK_RATE)), 1, 3)
		if number != _last_number:
			_last_number = number
			Sfx.play_ui("carrera_cuenta", -8)
	if playing():
		_advance()
	for i in _rings.size():
		_draw_zone(i)


func _advance() -> void:
	var ticks := (Time.get_ticks_msec() - _told) * Protocol.TICK_RATE / 1000
	while _advanced < ticks:
		_advanced += 1
		for z in zones:
			var owner_now := z.owner
			var tilt := z.tilt
			if z.step(): # se queda en el borde hasta que lo diga el servidor
				z.owner = owner_now
				z.tilt = tilt
			if z.owner != 0 and state == State.PLAY:
				_earned[z.owner - 1] += 1


func _draw_zone(i: int) -> void:
	var z := zones[i]
	var zone := field.zones[i]
	var side := 1 if z.tilt > 0 else 2 if z.tilt < 0 else 0
	var full := absf(z.tilt) / ControlZone.HOLD
	var disputed := z.inside == ControlZone.BOTH
	var beat := 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.012)
	var color: Color = Arena.TEAM_COLORS[z.owner] if z.owner != 0 else NEUTRAL
	(_rings[i].mesh as TorusMesh).material.albedo_color = Color(color.lerp(Color.WHITE, 0.7 * beat) if disputed else color, 0.95)
	_discs[i].visible = side != 0
	if side != 0: # el disco crece desde el centro segun lo que lleva
		_discs[i].scale = Vector3(maxf(0.02, full), 1, maxf(0.02, full))
		(_discs[i].mesh as CylinderMesh).material.albedo_color = Color(Arena.TEAM_COLORS[side], 0.34)
	for team: int in [1, 2]:
		var flag: Node3D = _flags[i][team]
		flag.visible = team == side
		flag.global_position = zone.global_position + Vector3.UP * lerpf(LOW, 0, full)
