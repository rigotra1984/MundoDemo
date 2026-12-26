@tool
class_name Obstacle
extends StaticBody3D
## Un obstaculo que se mueve por formula: dado un reloj, siempre esta en el mismo sitio. Por eso cliente y
## servidor coinciden, y el cliente puede repetir inputs. Nunca AnimatableBody3D: no se deja recolocar en el acto.
## Solo la viajera tiene colision. El tronco y el mazo golpean por formula, asi que no pueden aplastar a nadie.

## SLAB es un trozo de la arena: ver Slab. HAZARD, lo que hace tropezar: ver Hazard.
enum Type { TRAVELER, SPINNER, PENDULUM, SLAB, HAZARD }

const NEAR := 25.0        # mas lejos no puede tocarte: ni se recoloca
const BAR_HEIGHT := 0.3   # tronco: altura del eje sobre el suelo
const BAR_RADIUS := 0.22
const BAR_PUSH := Vector2(7.5, 4.5) # empuje: horizontal y hacia arriba
const HEAD_RADIUS := 0.7  # mazo
const HEAD_CLEARANCE := 1.0 # del suelo al centro del mazo en su punto mas bajo
const HEAD_SWING := deg_to_rad(55)
const HEAD_PUSH := Vector2(8.5, 4.0)
const WOOD := Color("6d4b2a")
const RED := Color("b5452f")

static var _all: Array[Obstacle] = []

@export var type := Type.TRAVELER
## Segundos que tarda en repetir su movimiento.
@export var period := 6.0
## Adelanto en segundos, para que dos iguales no vayan a la vez.
@export var shift := 0.0
## Viajera: hasta donde va, desde el sitio donde esta colocada.
@export var travel := Vector3(4, 0, 0)
## Viajera: tamaño de la balsa. El origen del nodo es la superficie que se pisa.
@export var size := Vector3(2.6, 0.55, 3.2)
## Viajera: si no es 0, es un columpio que cuelga del techo con cuerdas asi de largas, y no una balsa. Los extremos quedan
## a la altura del nodo y en medio baja un poco.
@export var hang := 0.0
## Tronco: largo de cada brazo. Mazo: largo del mango; oscila a lo largo de su eje X.
@export var reach := 2.7

var _home: Transform3D
var _placed := -1
var _drawn := 0.0
## El dibujo, o null en el servidor. Va aparte de la colision: se interpola entre ticks.
var _view: Node3D
var _ropes: Array[Node3D] = []


func _enter_tree() -> void:
	_all.append(self)


func _exit_tree() -> void:
	_all.erase(self)


func _ready() -> void:
	collision_layer = 1
	collision_mask = 0
	_home = global_transform
	if type == Type.TRAVELER:
		var box := BoxShape3D.new()
		box.size = size
		var body := CollisionShape3D.new()
		body.shape = box
		body.position = Vector3.DOWN * (size.y / 2)
		add_child(body)
	if Platform.draws:
		_build_view()


## Los que estan cerca de un punto, solo del mismo mundo: jugando offline hay dos mapas cargados.
static func near(world: World3D, p: Vector3) -> Array[Obstacle]:
	var list: Array[Obstacle] = []
	for o in _all:
		if o._home.origin.distance_squared_to(p) < NEAR * NEAR and o.get_world_3d() == world:
			list.append(o)
	return list


## Mueve la colision al sitio que toca en ese tick. bout y elapsed, la ronda de arena y sus ticks, solo los usa Slab.
func place(clock: int, _bout := 0, _elapsed := 0) -> void:
	if type != Type.TRAVELER or clock == _placed:
		return
	_placed = clock
	global_position = _home.origin + _offset(clock)
	force_update_transform() # sin esto, la fisica no se entera hasta el tick siguiente


## Donde esta la viajera en ese tick. La colision puede ir por el reloj de otro jugador: para calcular, usa esto.
func spot(clock: int) -> Vector3:
	return _home.origin + _offset(clock)


func home() -> Vector3:
	return _home.origin


## El extremo de su recorrido mas cercano a un punto.
func nearest_end(p: Vector3) -> Vector3:
	var end := _home.origin + travel
	return _home.origin if p.distance_squared_to(_home.origin) < p.distance_squared_to(end) else end


## Lo que la viajera arrastra en este tick a quien tenia los pies encima. Un StaticBody3D no lleva a nadie.
func carry(feet: Vector3, clock: int) -> Vector3:
	if type != Type.TRAVELER:
		return Vector3.ZERO
	var before := _offset(clock - 1)
	var p := _home.affine_inverse() * (feet - before)
	if absf(p.y) > 0.12 or absf(p.x) > size.x / 2 + PlayerMotor.BODY_RADIUS or absf(p.z) > size.z / 2 + PlayerMotor.BODY_RADIUS:
		return Vector3.ZERO
	return _offset(clock) - before


## Velocidad con la que sale despedido quien este ahi en ese tick, o cero si no le toca.
func push(feet: Vector3, clock: int) -> Vector3:
	match type:
		Type.SPINNER: return _bar_push(feet - _home.origin, clock)
		Type.PENDULUM: return _head_push(feet, clock)
	return Vector3.ZERO


func _bar_push(p: Vector3, clock: int) -> Vector3:
	if p.y > BAR_HEIGHT + BAR_RADIUS or p.y < -PlayerMotor.BODY_HEIGHT:
		return Vector3.ZERO
	p.y = 0
	var along := Basis(Vector3.UP, _bar_angle(clock)) * Vector3.RIGHT
	if p.distance_to(along * clampf(p.dot(along), -reach, reach)) > BAR_RADIUS + PlayerMotor.BODY_RADIUS:
		return Vector3.ZERO
	var across := Vector3.UP.cross(along)
	if p.dot(across) < 0: # te lanza hacia el lado en el que estas, nunca a traves del tronco
		across = -across
	return across * BAR_PUSH.x + Vector3.UP * BAR_PUSH.y


func _head_push(feet: Vector3, clock: int) -> Vector3:
	var head := _home * _head_at(clock)
	var body := feet
	body.y = clampf(head.y, feet.y + PlayerMotor.BODY_RADIUS, feet.y + PlayerMotor.BODY_HEIGHT - PlayerMotor.BODY_RADIUS)
	if body.distance_to(head) > HEAD_RADIUS + PlayerMotor.BODY_RADIUS:
		return Vector3.ZERO
	var forward := 1.0 if cos(_phase(clock) * TAU) >= 0 else -1.0
	return _home.basis.x * forward * HEAD_PUSH.x + Vector3.UP * HEAD_PUSH.y


# ---------- Formulas. Aceptan ticks a medias, para dibujar ----------

func _phase(clock: float) -> float:
	var ticks := roundf(period * Protocol.TICK_RATE)
	return fposmod(clock + roundf(shift * Protocol.TICK_RATE), ticks) / ticks


func _offset(clock: float) -> Vector3:
	var swing := cos(_phase(clock) * TAU)
	var at := travel * (0.5 - 0.5 * swing)
	if hang > 0: # un arco de circulo, como cualquier cosa que cuelga
		var half := travel.length() / 2
		at.y -= sqrt(hang * hang - half * half * swing * swing) - sqrt(hang * hang - half * half)
	return at


## De donde cuelga el columpio, en el mundo.
func _hook() -> Vector3:
	var half := travel.length() / 2
	return _home.origin + travel / 2 + Vector3.UP * sqrt(hang * hang - half * half)


func _bar_angle(clock: float) -> float:
	return _phase(clock) * TAU


func _head_angle(clock: float) -> float:
	return HEAD_SWING * sin(_phase(clock) * TAU)


func _head_at(clock: float) -> Vector3:
	var a := _head_angle(clock)
	return Vector3(sin(a) * reach, HEAD_CLEARANCE + reach * (1 - cos(a)), 0)


# ---------- Dibujo ----------

## Coloca los modelos de todos los obstaculos. El reloj puede ir entre dos ticks.
static func draw_all(clock: float, bout := 0, elapsed := 0.0) -> void:
	for o in _all:
		if o._view:
			o._draw_at(clock, bout, elapsed)


## Todas las balsas que se ven, para que el cliente les ponga barquero. Un columpio no lo lleva.
static func boats() -> Array[Obstacle]:
	return _all.filter(func(o: Obstacle) -> bool: return o._view and o.type == Type.TRAVELER and o.hang == 0)


## Monta algo encima del dibujo, y se mueve con el.
func ride(passenger: Node3D) -> void:
	_view.add_child(passenger)


## Por donde va el movimiento en lo que se esta viendo, de 0 a 1.
func drawn_phase() -> float:
	return _phase(_drawn)


func _draw_at(clock: float, _bout := 0, _elapsed := 0.0) -> void:
	_drawn = clock
	match type:
		Type.TRAVELER:
			_view.global_position = _home.origin + _offset(clock)
			var up := (_hook() - _view.global_position).normalized() if hang > 0 else Vector3.UP
			for rope in _ropes: # las cuatro, paralelas: por eso el asiento no se inclina
				rope.global_basis = Basis(Quaternion(Vector3.UP, up))
		Type.SPINNER: _view.rotation = Vector3(0, _bar_angle(clock), 0)
		Type.PENDULUM: _view.rotation = Vector3(0, 0, _head_angle(clock))


func _build_view() -> void:
	_view = Node3D.new()
	add_child(_view)
	match type:
		Type.TRAVELER:
			_view.top_level = true
			_view.global_transform = _home
			if hang > 0:
				_build_swing()
			else:
				_build_raft()
		Type.SPINNER:
			_add_cylinder(_view, BAR_RADIUS, reach * 2, WOOD, Vector3.UP * BAR_HEIGHT, true)
			for side: float in [-1, 1]:
				_add_cylinder(_view, BAR_RADIUS + 0.03, 0.35, RED, Vector3(side * (reach - 0.3), BAR_HEIGHT, 0), true)
			_add_cylinder(self, 0.32, 0.8, WOOD, Vector3.UP * 0.4)
		Type.PENDULUM:
			var top := HEAD_CLEARANCE + reach
			_view.position = Vector3.UP * top
			_add_cylinder(_view, 0.09, reach, WOOD, Vector3.DOWN * (reach / 2))
			_add_cylinder(_view, HEAD_RADIUS * 0.85, HEAD_RADIUS * 2, RED, Vector3.DOWN * reach, true)
			# El portico del que cuelga: fuera de la pasarela y donde no llega el mazo.
			for z: float in [-1.3, 1.3]:
				for x: float in [-1.4, 1.4]:
					_add_cylinder(self, 0.12, top + 7, WOOD, Vector3(x, (top - 7) / 2, z))
				_add_cylinder(self, 0.12, 3.1, WOOD, Vector3(0, top, z), true)
			_add_cylinder(self, 0.12, 2.6, WOOD, Vector3.UP * top).rotation.x = PI / 2


## Troncos a lo largo del viaje, sujetos con dos travesaños.
func _build_raft() -> void:
	const LOG := 0.2
	var count := roundi(size.z / (LOG * 2))
	for i in count:
		var z := -size.z / 2 + (i + 0.5) * size.z / count
		var length := size.x + (0.16 if i % 2 else -0.12) # desiguales: no los corto un carpintero
		_add_cylinder(_view, LOG, length, Deck.LIGHT if i % 3 else Deck.DARK, Vector3(0, -LOG, z), true)
	for x: float in [-0.85, 0.85]:
		_add_cylinder(_view, 0.06, size.z + 0.1, WOOD, Vector3(x * size.x / 2, 0, 0)).rotation.x = PI / 2


## Un asiento de tablas, cuatro cuerdas y, arriba, una viga encajada en la roca. La viga no se mueve.
func _build_swing() -> void:
	const ROPE := Color("b39a6b")
	_view.add_child(Deck.planks(size))
	var frame := Node3D.new()
	add_child(frame)
	frame.top_level = true
	frame.global_transform = Transform3D(_home.basis, _hook())
	for x: float in [-1, 1]:
		_add_cylinder(_view, 0.09, size.z + 0.3, WOOD, Vector3(x * (size.x / 2 - 0.12), -size.y - 0.05, 0)).rotation.x = PI / 2
		_add_cylinder(frame, 0.16, size.z + 1.6, WOOD, Vector3(x * (size.x / 2 - 0.12), 0, 0)).rotation.x = PI / 2
		for z: float in [-1, 1]:
			var rope := Node3D.new()
			rope.position = Vector3(x * (size.x / 2 - 0.12), 0, z * (size.z / 2 - 0.12))
			_view.add_child(rope)
			_ropes.append(rope)
			_add_cylinder(rope, 0.045, hang, ROPE, Vector3.UP * hang / 2)
			_add_cylinder(rope, 0.1, 0.22, ROPE, Vector3.UP * 0.1) # el nudo
			_add_cylinder(frame, 0.1, 0.3, ROPE, Vector3(x * (size.x / 2 - 0.12), 0, z * (size.z / 2 - 0.12)))
	for z: float in [-1, 1]: # dos estalactitas gruesas que sujetan la viga y se pierden en el techo
		var rock := _add_cylinder(frame, 0.5, 15, Color("5d5668"), Vector3(0, 7.3, z * (size.z / 2 + 0.3)))
		(rock.mesh as CylinderMesh).top_radius = 2.2
		_add_cylinder(frame, 0.14, size.x + 0.5, WOOD, Vector3(0, -0.12, z * (size.z / 2 + 0.3)), true)


## Un cilindro de pie, o tumbado a lo largo de X.
static func _add_cylinder(parent: Node3D, radius: float, length: float, color: Color, at: Vector3, lying := false) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = length
	mesh.radial_segments = 10
	mesh.rings = 1
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 1
	mesh.material = material
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.position = at
	if lying:
		node.rotation.z = PI / 2
	parent.add_child(node)
	return node
