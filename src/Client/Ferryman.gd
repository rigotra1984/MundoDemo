class_name Ferryman
extends Node3D
## El barquero de la balsa. Es decorado: va montado en el dibujo del obstaculo viajero, rema hacia donde va
## y se da la vuelta en cada orilla. No choca ni pasa por el servidor; todos lo ven igual porque usa el mismo reloj.

const STROKE := 1.5       # segundos de cada palada; los clips de remar duran lo mismo
const OAR_ABOVE := 0.3    # lo que asoma el remo por encima de la mano de arriba
const OAR_LENGTH := 2.5
const WOOD := Color("8a6238")
const HEARING := 28.0

var _boat: Obstacle
var _visual := CharacterVisual.new()
var _oar := Node3D.new()
var _hands: Array[int] = []
var _skeleton: Skeleton3D
var _side := ""
var _next_splash := 0.0


func _init(boat: Obstacle) -> void:
	_boat = boat
	position = Vector3(0, 0, boat.size.z / 2 - 0.35) # al borde, para dejar sitio a los pasajeros
	var look := CharacterData.new()
	look.name = "Barquero"
	look.kind = 4
	look.skin = 3
	look.hair = 4
	look.cloth = 1
	look.cape = false
	add_child(_visual)
	_visual.audible = false
	_visual.apply(look, true)
	_skeleton = _visual.find_children("*", "Skeleton3D", true, false)[0]
	_hands = [_skeleton.find_bone("handslot.l"), _skeleton.find_bone("handslot.r")]
	_build_oar()


func _build_oar() -> void:
	add_child(_oar)
	var material := StandardMaterial3D.new()
	material.albedo_color = WOOD
	material.roughness = 1
	var pole := CylinderMesh.new()
	pole.top_radius = 0.035
	pole.bottom_radius = 0.035
	pole.height = OAR_LENGTH
	pole.radial_segments = 6
	pole.rings = 1
	var blade := BoxMesh.new()
	blade.size = Vector3(0.24, 0.5, 0.04)
	for part: Array in [[pole, 0.0], [blade, -OAR_LENGTH / 2]]:
		part[0].material = material
		var node := MeshInstance3D.new()
		node.mesh = part[0]
		node.position.y = OAR_ABOVE - OAR_LENGTH / 2 + part[1]
		_oar.add_child(node)


func _process(delta: float) -> void:
	var trip := _boat.drawn_phase() # 0 y 1 en el muelle, 0.5 en la otra orilla
	# Media vuelta alrededor de cada orilla, siempre por el lado del agua para que el remo no barra la balsa.
	var turned := smoothstep(0.42, 0.58, trip) - smoothstep(0.92, 1.08, trip) + 1 - smoothstep(-0.08, 0.08, trip)
	_visual.rotation.y = -PI / 2 - PI * turned
	var side := "izq" if turned > 0.5 else "der"
	if side != _side:
		_side = side
		_visual.play_clip("gestos/remar_" + side)
	_place_oar(side == "izq")
	_next_splash -= delta
	if _next_splash <= 0:
		_next_splash = STROKE
		Sfx.play("brazada", _oar.global_transform * Vector3(0, OAR_ABOVE - OAR_LENGTH, 0), -16, 0.8, HEARING)


## El remo pasa por las dos manos, asi que sigue a la animacion sin tener la suya.
func _place_oar(left: bool) -> void:
	var to_me := global_transform.affine_inverse() * _skeleton.global_transform
	var low := to_me * _skeleton.get_bone_global_pose(_hands[0 if left else 1]).origin
	var high := to_me * _skeleton.get_bone_global_pose(_hands[1 if left else 0]).origin
	var up := high - low
	if up.length() < 0.05:
		return
	up = up.normalized()
	var x := up.cross(Vector3.RIGHT).normalized() # la pala, de cara al avance
	_oar.transform = Transform3D(Basis(x, up, x.cross(up)), high)
