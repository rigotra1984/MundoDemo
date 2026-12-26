@tool
class_name Portal
extends StaticBody3D
## La entrada a un modo con mapa propio: un arco de piedra con una membrana. Se arrastra a Mundo.tscn y se rellena
## en el inspector; no hace falta tocar codigo. El frente es -Z: por ahi se vuelve. El arco choca; la membrana no.
## Quien ha cruzado lo decide el servidor. La luz, las motas, el nombre y el sonido los pone PortalView.

const INNER := Vector2(2.6, 3.4) # hueco: ancho y alto
const PILLAR := 0.7
const DEPTH := 0.8
const SUNK := 1.5         # lo que baja la piedra, para que no flote en una cuesta
const FOUND := 9.0        # a esta distancia queda descubierto
const STONE := Color("8b8779")
const STONE_DARK := Color("6f6c63")
const CLOSED := Color("3a3742")

## Con el que se guarda como descubierto y se nombra en la red. No lo cambies.
@export var id := ""
## Clave en MatchMaker.MODES.
@export var mode := "carrera"
@export var title := ""
@export var color := Color("ffd35a"):
	set(value):
		color = value
		if _membrane:
			_membrane.set_shader_parameter("color", color)
## El segundo color de la membrana, si lleva dos: transparente, no lleva.
@export var second_color := Color.TRANSPARENT
@export_file("*.tscn") var map := ""
## Cerrado hasta terminar una partida en estas puertas (sus id). Vacio, siempre abierto.
@export var needs: PackedStringArray = []

@export_group("Pantalla de carga")
@export_file("*.webp", "*.png", "*.jpg") var image := ""
@export_multiline var goal := ""
@export var tips: PackedStringArray = []

var _membrane: ShaderMaterial


func _ready() -> void:
	collision_layer = 1
	collision_mask = 0
	var side := (INNER.x + PILLAR) / 2
	_block(Vector3(PILLAR, INNER.y + SUNK, DEPTH), Vector3(-side, (INNER.y - SUNK) / 2, 0))
	_block(Vector3(PILLAR, INNER.y + SUNK, DEPTH), Vector3(side, (INNER.y - SUNK) / 2, 0))
	_block(Vector3(INNER.x + PILLAR * 2 + 0.3, PILLAR, DEPTH + 0.15), Vector3(0, INNER.y + PILLAR / 2, 0))
	if Platform.draws:
		_draw_stones(side)
		_draw_membrane()


static func all_in(world: Node) -> Array[Portal]:
	var list: Array[Portal] = []
	for p in world.find_children("*", "StaticBody3D", true, false):
		if p is Portal:
			list.append(p)
	return list


func crossed(feet: Vector3) -> bool:
	var p := to_local(feet)
	return absf(p.x) < INNER.x / 2 and absf(p.z) < 0.45 and p.y > -0.6 and p.y < INNER.y


## Delante del portal y mirando hacia fuera: donde se vuelve de una partida.
func front() -> Transform3D:
	return global_transform.orthonormalized() * Transform3D(Basis.IDENTITY, Vector3(0, 0.1, -2.2))


## Cuanto se agita la membrana: 0 en calma, 1 con alguien delante.
func stir(amount: float) -> void:
	if _membrane:
		_membrane.set_shader_parameter("stir", amount)


## Apagado, se ve gris y sin brillo.
func light_up(open: bool) -> void:
	if _membrane:
		_membrane.set_shader_parameter("color", color if open else CLOSED)
		_membrane.set_shader_parameter("second", (second_color if second_color.a > 0 else color) if open else CLOSED)


func _block(size: Vector3, at: Vector3) -> void:
	var shape := BoxShape3D.new()
	shape.size = size
	var body := CollisionShape3D.new()
	body.shape = shape
	body.position = at
	add_child(body)


## Sillares desiguales, siempre los mismos: el azar sale de su posicion.
func _draw_stones(side: float) -> void:
	const COURSES := 9
	var height := (INNER.y + SUNK) / COURSES
	for s: float in [-1, 1]:
		for i in COURSES:
			var odd := Terrain.hash2(i, int(s) + 5)
			_stone(Vector3(PILLAR + 0.06 * odd, height - 0.03, DEPTH + 0.08 * Terrain.hash2(i, int(s) + 9)),
				Vector3(s * side, -SUNK + (i + 0.5) * height, 0), 0.03 * odd)
		_stone(Vector3(PILLAR + 0.35, 0.3, DEPTH + 0.35), Vector3(s * side, 0.1, 0), 0) # basa
	for i in 5: # dintel, con la clave mas alta
		var middle := i == 2
		_stone(Vector3(0.82, PILLAR + (0.28 if middle else 0.0), DEPTH + (0.25 if middle else 0.1)),
			Vector3((i - 2) * 0.86, INNER.y + PILLAR / 2 + (0.1 if middle else 0.0), 0), 0.02 * Terrain.hash2(i, 3))


func _stone(size: Vector3, at: Vector3, turn: float) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	var material := StandardMaterial3D.new()
	material.albedo_color = STONE_DARK.lerp(STONE, 0.5 + 0.5 * Terrain.hash2(int(at.x * 10), int(at.y * 10)))
	material.roughness = 1
	mesh.material = material
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.position = at
	node.rotation.y = turn
	add_child(node)


func _draw_membrane() -> void:
	_membrane = ShaderMaterial.new()
	_membrane.shader = load("res://shaders/portal.gdshader")
	_membrane.set_shader_parameter("color", color)
	_membrane.set_shader_parameter("second", second_color if second_color.a > 0 else color)
	_membrane.set_shader_parameter("size", INNER)
	var quad := QuadMesh.new()
	quad.size = INNER
	quad.material = _membrane
	var node := MeshInstance3D.new()
	node.mesh = quad
	node.position = Vector3(0, INNER.y / 2, 0)
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
