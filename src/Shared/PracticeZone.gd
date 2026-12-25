@tool
class_name PracticeZone
extends Node3D
## Un circulo del valle donde se puede empujar, esquivar y usar la habilidad fuera de una partida. Es parte del
## mapa: PlayerMotor la consulta, asi que vale lo mismo en cliente y servidor. Su hijo Muneco dice donde va el bot quieto.

const HEIGHT := 4.0
const STONES := 28

static var _all: Array[PracticeZone] = []

@export var radius := 5.0


func _enter_tree() -> void:
	_all.append(self)


func _exit_tree() -> void:
	_all.erase(self)


func _ready() -> void:
	if Platform.draws:
		_build_view()


static func contains(p: Vector3) -> bool:
	for z in _all:
		var d := p - z.global_position
		if absf(d.y) < HEIGHT and d.x * d.x + d.z * d.z < z.radius * z.radius:
			return true
	return false


static func of_map(map: Node) -> PracticeZone:
	for n in map.get_children():
		if n is PracticeZone:
			return n
	return null


## Una hilera de piedras claras en el borde, siguiendo el suelo. Sin colision.
func _build_view() -> void:
	var paint := StandardMaterial3D.new()
	paint.albedo_color = Color("e4dcc4")
	paint.roughness = 1
	var stone := BoxMesh.new()
	stone.size = Vector3(0.5, 0.14, 0.2)
	stone.material = paint
	for i in STONES:
		var angle := i * TAU / STONES
		var spot := global_position + Vector3(sin(angle), 0, cos(angle)) * radius
		var view := MeshInstance3D.new()
		view.mesh = stone
		add_child(view)
		view.global_position = Vector3(spot.x, Terrain.surface_at(spot.x, spot.z) + 0.03, spot.z)
		view.global_rotation = Vector3(0, angle, 0)
