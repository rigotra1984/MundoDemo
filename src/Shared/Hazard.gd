@tool
class_name Hazard
extends Obstacle
## Lo que hace tropezar: una llamarada, un chorro de agua, un rayo que sube y baja, una bala de cañon o un pez que
## salta. Como el resto de obstaculos, todo sale de una formula con el reloj de cada jugador: se predice y no viaja nada.
## El camino va a lo largo de su eje X; la trampa lo cruza a lo largo de Z. El origen esta en el suelo, en mitad del paso.
## Se evitan esperando, saltando (la bala y el rayo bajo) o esquivando, que las atraviesa todas.

enum Kind { FIRE, JET, LASER, CANNON, FISH }

const FLAME_HEIGHT := 2.6
const WARNING := 0.7          # segundos de aviso, antes de la llamarada, el chorro, el cañonazo y el salto
const BEAM := Vector2(0.3, 2.3) # lo mas bajo y lo mas alto del rayo
const BALL_RADIUS := 0.42
const BALL_HEIGHT := 0.55
const BALL_SPEED := 13.0
const FISH_RADIUS := 0.5
const FISH_TOP := 1.7         # lo que sube por encima del suelo
const FISH_SECONDS := 1.25
const KNOCK := Vector2(2.6, 3.4) # horizontal y hacia arriba
const METAL := Color("4a4d55")
const FLAME := Color("ff7a1f")
const FLAME_HEART := Color("ffd95a")
const WATER := Color("bfe9f2")
const RAY := Color("ff2f4a")

@export var kind := Kind.FIRE
## Lo que ocupa: X, lo que hay que recorrer para cruzarla; Z, lo ancha que es. En el rayo, la bala y el pez solo cuenta
## Z: de donde a donde van.
@export var area := Vector2(1.0, 3.0)
## Fuego y chorro: que parte del tiempo estan encendidos.
@export_range(0.1, 0.9) var burns := 0.4
## Metros desde el suelo hasta el agua, o hasta donde lleguen las patas del cañon.
@export var above_water := 1.0

var _parts: Array[Node3D] = []
var _light: OmniLight3D
var _warn: Node3D
var _body: Node3D
var _on := false
## Se ha encendido, disparado o saltado en lo que se esta viendo. GameClient le pone el sonido.
signal fired


func _init() -> void:
	type = Type.HAZARD


# ---------- Formulas ----------

## Si a quien tenga los pies ahi le da en ese tick.
func touches(feet: Vector3, clock: int) -> bool:
	const R := PlayerMotor.BODY_RADIUS
	var p := _home.affine_inverse() * feet
	if p.y > 4 or p.y < -4:
		return false
	match kind:
		Kind.FIRE, Kind.JET:
			return _burning(clock) and p.y > -0.6 and p.y < FLAME_HEIGHT and absf(p.x) < area.x / 2 + R * 0.6 and absf(p.z) < area.y / 2 + R * 0.6
		Kind.LASER:
			var y := beam_height(clock)
			return absf(p.x) < R * 0.8 and absf(p.z) < area.y / 2 and y > p.y and y < p.y + PlayerMotor.BODY_HEIGHT
	var at := flying(clock)
	if at == Vector3.INF:
		return false
	var chest := Vector3(p.x, clampf(at.y, p.y + R, p.y + PlayerMotor.BODY_HEIGHT - R), p.z)
	return chest.distance_to(at) < R + (BALL_RADIUS if kind == Kind.CANNON else FISH_RADIUS)


## No se mueve de su sitio: se mueve lo que lanza.
func spot(_clock: int) -> Vector3:
	return _home.origin


## Para quien ensaya un paso (RaceBrain): distinto de cero si le daria.
func push(feet: Vector3, clock: int) -> Vector3:
	return Vector3.UP if touches(feet, clock) else Vector3.ZERO


## La velocidad con la que sale quien tropieza. El fuego, el rayo y el chorro lo echan hacia atras; la bala y el pez, a su
## lado.
func knock(velocity: Vector3) -> Vector3:
	var flat := Vector3(velocity.x, 0, velocity.z)
	var back := -flat.normalized() * KNOCK.x if flat.length() > 0.5 else Vector3.ZERO
	match kind:
		Kind.CANNON, Kind.FISH: return -_home.basis.z * KNOCK.x + back * 0.3 + Vector3.UP * KNOCK.y
		Kind.JET: return back + Vector3.UP * KNOCK.y * 2
	return back + Vector3.UP * KNOCK.y


func _seconds(clock: float) -> float:
	return _phase(clock) * period


func _burning(clock: float) -> bool:
	return _phase(clock) < burns


func beam_height(clock: float) -> float:
	return lerpf(BEAM.x, BEAM.y, 0.5 + 0.5 * cos(_phase(clock) * TAU))


## Por donde va la bala o el pez, respecto al nodo. INF si no hay ninguno en el aire.
func flying(clock: float) -> Vector3:
	var t := _seconds(clock)
	if kind == Kind.CANNON:
		var far := BALL_SPEED * t
		if far > area.y + 4: # cae al agua, mas alla del paso
			return Vector3.INF
		var past := maxf(0, far - area.y)
		return Vector3(0, BALL_HEIGHT - past * past * 0.25, area.y / 2 - far)
	if t > FISH_SECONDS:
		return Vector3.INF
	var s := t / FISH_SECONDS
	return Vector3(0, -above_water + (above_water + FISH_TOP) * 4 * s * (1 - s), area.y * (0.5 - s))


# ---------- Dibujo ----------

func _draw_at(clock: float, _bout := 0, _elapsed := 0.0) -> void:
	_drawn = clock
	var t := _seconds(clock)
	var left := period - t # hasta la proxima vez
	var on := false
	match kind:
		Kind.FIRE, Kind.JET:
			on = _burning(clock)
			var full := smoothstep(0, 0.15, t) * smoothstep(0, 0.2, burns * period - t)
			for i in _parts.size():
				var flicker := 1 + 0.16 * sin(clock * 0.7 + i * 2.1) + 0.08 * sin(clock * 1.7 + i)
				_parts[i].visible = full > 0.01
				_parts[i].scale = Vector3(1, maxf(0.02, full * flicker), 1)
			_light.light_energy = 2.6 * full
			_warn.visible = left < WARNING
			_warn.scale = Vector3.ONE * (0.8 + 0.25 * sin(clock * 0.9))
		Kind.LASER:
			on = _phase(clock) < 0.5 # suena cada vez que empieza a bajar
			_view.position.y = beam_height(clock)
		Kind.CANNON, Kind.FISH:
			var at := flying(clock)
			on = at != Vector3.INF
			_view.visible = on
			if on:
				_view.position = at
				if kind == Kind.FISH: # de morro al subir y al bajar
					var s := t / FISH_SECONDS
					_view.rotation = Vector3(atan2((above_water + FISH_TOP) * 4 * (1 - 2 * s), area.y), 0, 0.25 * sin(clock * 0.6))
			if kind == Kind.CANNON: # se encoge antes de disparar y recula al hacerlo
				var tense := 1 - smoothstep(0, WARNING, left)
				_body.position.z = area.y / 2 + 0.9 + 0.35 * (1 - smoothstep(0, 0.5, t))
				_body.scale = Vector3.ONE * (1 + 0.12 * tense + 0.03 * tense * sin(clock * 1.5))
			else:
				_warn.visible = left < WARNING
				_warn.scale = Vector3.ONE * (0.5 + 0.8 * (1 - left / WARNING))
	if on and not _on:
		fired.emit()
	_on = on


func _build_view() -> void:
	_view = Node3D.new()
	add_child(_view)
	match kind:
		Kind.FIRE, Kind.JET: _build_burner()
		Kind.LASER: _build_laser()
		Kind.CANNON: _build_cannon()
		Kind.FISH: _build_fish()


static func _glow(color: Color, alpha: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(color, alpha)
	if alpha < 1:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return m


static func _shape(parent: Node3D, mesh: PrimitiveMesh, material: Material, at: Vector3) -> MeshInstance3D:
	mesh.material = material
	var n := MeshInstance3D.new()
	n.mesh = mesh
	n.position = at
	parent.add_child(n)
	return n


static func _box(size_: Vector3) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = size_
	return b


static func _tube(bottom: float, top: float, height: float) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.bottom_radius = bottom
	c.top_radius = top
	c.height = height
	c.radial_segments = 8
	c.rings = 1
	return c


## Una rejilla en el suelo, y encima las llamas o los chorros.
func _build_burner() -> void:
	var fire := kind == Kind.FIRE
	_shape(self, _box(Vector3(area.x, 0.05, area.y)), Deck._material(METAL.darkened(0.45)), Vector3.UP * 0.015)
	var bars := int(area.y / 0.3)
	for i in bars + 1:
		_shape(self, _box(Vector3(area.x + 0.1, 0.05, 0.07)), Deck._material(METAL), Vector3(0, 0.05, -area.y / 2 + i * area.y / bars))
	var count := maxi(1, roundi(area.y / 0.75))
	for i in count:
		var pillar := Node3D.new()
		pillar.position = Vector3(0.12 * (1 if i % 2 else -1), 0, (i + 0.5) * area.y / count - area.y / 2)
		_view.add_child(pillar)
		_parts.append(pillar)
		var tall := FLAME_HEIGHT * (0.9 + 0.14 * sin(i * 2.3))
		if fire:
			_shape(pillar, _tube(0.42, 0.04, tall), _glow(FLAME, 0.55), Vector3.UP * tall / 2)
			_shape(pillar, _tube(0.24, 0.02, tall * 0.65), _glow(FLAME_HEART, 0.85), Vector3.UP * tall * 0.325)
		else:
			_shape(pillar, _tube(0.2, 0.34, tall), _glow(WATER, 0.5), Vector3.UP * tall / 2)
			_shape(pillar, _tube(0.1, 0.16, tall), _glow(Color.WHITE, 0.7), Vector3.UP * tall / 2)
			for k in 3: # la espuma de arriba
				var foam := SphereMesh.new()
				foam.radius = 0.3 - 0.05 * k
				foam.height = foam.radius * 1.6
				foam.radial_segments = 8
				foam.rings = 4
				_shape(pillar, foam, _glow(Color.WHITE, 0.6), Vector3(sin(k * 2.1) * 0.28, tall - 0.1 * k, cos(k * 2.1) * 0.28))
	_warn = _shape(self, _box(Vector3(area.x * 0.8, 0.03, area.y * 0.9)), _glow(FLAME if fire else WATER, 0.75), Vector3.UP * 0.07)
	_light = OmniLight3D.new()
	_light.light_color = FLAME if fire else WATER
	_light.omni_range = 6
	_light.position = Vector3.UP * 1.3
	add_child(_light)


## Dos postes con su guia y el rayo entre ellos, que sube y baja.
func _build_laser() -> void:
	for side: float in [-1, 1]:
		var z := side * (area.y / 2 + 0.12)
		_shape(self, _box(Vector3(0.34, BEAM.y + 1.1, 0.24)), Deck._material(METAL), Vector3(0, (BEAM.y - 0.1) / 2, z))
		_shape(self, _box(Vector3(0.46, 0.18, 0.36)), Deck._material(METAL.darkened(0.3)), Vector3(0, BEAM.y + 0.55, z))
		_shape(_view, _box(Vector3(0.44, 0.26, 0.34)), _glow(RAY, 1), Vector3(0, 0, z))
	for ray: Array in [[0.035, 1.0, RAY.lightened(0.6)], [0.1, 0.4, RAY]]:
		_shape(_view, _tube(ray[0], ray[0], area.y), _glow(ray[2], ray[1]), Vector3.ZERO).rotation.x = PI / 2
	_light = OmniLight3D.new()
	_light.light_color = RAY
	_light.light_energy = 1.4
	_light.omni_range = 5
	_view.add_child(_light)


## El cañon, a un lado del paso y sobre su propio pilote; la bala es la vista que se mueve.
func _build_cannon() -> void:
	var ball := SphereMesh.new()
	ball.radius = BALL_RADIUS
	ball.height = BALL_RADIUS * 2
	ball.radial_segments = 14
	ball.rings = 7
	_shape(_view, ball, Deck._material(Color("26282e")), Vector3.ZERO)
	_shape(_view, _box(Vector3(0.1, 0.1, 0.1)), _glow(FLAME_HEART, 1), Vector3(0, BALL_RADIUS, 0.1)) # la mecha
	var z := area.y / 2 + 1.0
	_shape(self, _box(Vector3(1.9, 0.3, 2.3)), Deck._material(Deck.DARK), Vector3(0, -0.25, z))
	if above_water > 0:
		_shape(self, _tube(0.4, 0.4, above_water + 6), Deck._material(Deck.DARK), Vector3(0, -0.4 - (above_water + 6) / 2, z))
	_body = Node3D.new()
	_body.position = Vector3(0, BALL_HEIGHT, z)
	add_child(_body)
	_shape(_body, _tube(0.5, 0.62, 1.7), Deck._material(METAL), Vector3.ZERO).rotation.x = -PI / 2
	_shape(_body, _tube(0.72, 0.72, 0.25), Deck._material(METAL.darkened(0.3)), Vector3(0, 0, -0.75)).rotation.x = PI / 2
	_shape(_body, _tube(0.5, 0.5, 0.04), _glow(Color.BLACK, 1), Vector3(0, 0, -0.88)).rotation.x = PI / 2
	for side: float in [-1, 1]:
		_shape(self, _tube(0.42, 0.42, 0.2), Deck._material(Deck.LIGHT), Vector3(side * 0.7, 0.3, z + 0.2)).rotation.z = PI / 2


func _build_fish() -> void:
	var fish: Node3D = load("res://assets/animales/PezTrucha.glb").instantiate()
	fish.rotation.y = PI # los modelos miran a +Z
	fish.scale = Vector3.ONE * 0.4
	_view.add_child(fish)
	var player: AnimationPlayer = fish.find_children("*", "AnimationPlayer", true, false)[0]
	var clip := player.get_animation_list()[0]
	player.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
	player.play(clip)
	player.speed_scale = 2.5
	# Burbujas en el sitio del que va a salir.
	_warn = Node3D.new()
	_warn.position = Vector3(0, -above_water + 0.06, area.y / 2)
	add_child(_warn)
	for i in 6:
		var bubble := SphereMesh.new()
		bubble.radius = 0.14 + 0.05 * (i % 3)
		bubble.height = bubble.radius * 1.4
		bubble.radial_segments = 8
		bubble.rings = 4
		_shape(_warn, bubble, _glow(Color.WHITE, 0.8), Vector3(cos(i * 1.1), 0, sin(i * 1.1)) * (0.25 + 0.09 * i))
