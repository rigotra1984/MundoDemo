class_name AbilityFx
## Los destellos de las habilidades y el cepo. Solo decorado: nadie decide nada mirando esto.

const GLOW := Color("8fd0ff")
const DUST := Color("ffe2a8")
const MAGIC := Color("c79bff")
const STEEL := Color("8d9096")
const FRIEND := Color("6fe08a")
const FOE := Color("ff6a52")


static func _shine(color: Color, alpha: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.albedo_color = Color(color, alpha)
	return m


static func _piece(mesh: Mesh, material: Material) -> MeshInstance3D:
	var n := MeshInstance3D.new()
	n.mesh = mesh
	n.material_override = material
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return n


## El arco de luz del escudo, para colgarlo de un personaje. Solo cubre el frente (-Z), que es lo que protege.
static func shield() -> Node3D:
	const PARTS := 10
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in PARTS:
		var a := lerpf(-1.25, 1.25, i / float(PARTS))
		var b := lerpf(-1.25, 1.25, (i + 1) / float(PARTS))
		var low_a := Vector3(sin(a), 0.15, -cos(a)) * Vector3(0.95, 1, 0.95)
		var low_b := Vector3(sin(b), 0.15, -cos(b)) * Vector3(0.95, 1, 0.95)
		var up := Vector3.UP * 1.6
		for p: Vector3 in [low_a, low_a + up, low_b, low_b, low_a + up, low_b + up]:
			tool.add_vertex(p)
	return _piece(tool.commit(), _shine(GLOW, 0.32))


## Un aro que crece desde un punto hasta el alcance del torbellino.
static func ring(root: Node, at: Vector3, radius: float) -> void:
	if not Platform.draws:
		return
	var mesh := TorusMesh.new()
	mesh.inner_radius = 0.86
	mesh.outer_radius = 1.0
	mesh.rings = 40
	mesh.ring_segments = 4
	_burst(root, _piece(mesh, _shine(DUST, 0.8)), at + Vector3.UP * 0.5, Vector3(0.3, 1, 0.3), Vector3(radius, 1, radius), 0.28)


## Donde desaparece y donde aparece quien parpadea.
static func flash(root: Node, at: Vector3) -> void:
	if not Platform.draws:
		return
	var mesh := SphereMesh.new()
	mesh.radius = 0.7
	mesh.height = 1.9
	mesh.radial_segments = 16
	mesh.rings = 8
	_burst(root, _piece(mesh, _shine(MAGIC, 0.75)), at + Vector3.UP * 0.9, Vector3.ONE, Vector3(0.1, 1.5, 0.1), 0.3)


static func _burst(root: Node, piece: MeshInstance3D, at: Vector3, from: Vector3, to: Vector3, seconds: float) -> void:
	root.add_child(piece)
	piece.global_position = at
	piece.scale = from
	var t := piece.create_tween().set_parallel()
	t.tween_property(piece, "scale", to, seconds).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	t.tween_property(piece.material_override, "albedo_color:a", 0.0, seconds)
	t.chain().tween_callback(piece.queue_free)


## Estrellitas alrededor de la cabeza de quien esta aturdido.
static func stars(radius: float) -> Node3D:
	var root := Node3D.new()
	for i in 5:
		var mesh := PrismMesh.new()
		mesh.size = Vector3(0.4, 0.4, 0.1)
		var star := _piece(mesh, _shine(DUST, 0.95))
		star.position = Vector3(cos(i * TAU / 5), 0.15 * (i % 2), sin(i * TAU / 5)) * Vector3(radius, 1, radius)
		root.add_child(star)
	return root


## Un cepo en el suelo. Los tuyos, con la marca redonda y verde; los de otros, en rombo y roja.
static func snare(own: bool) -> Node3D:
	var root := Node3D.new()
	var steel := StandardMaterial3D.new()
	steel.albedo_color = STEEL
	steel.metallic = 0.5
	steel.roughness = 0.5
	var jaw := TorusMesh.new()
	jaw.inner_radius = 0.34
	jaw.outer_radius = 0.42
	jaw.rings = 20
	jaw.ring_segments = 5
	var base := _piece(jaw, steel)
	base.position.y = 0.05
	root.add_child(base)
	var tooth := CylinderMesh.new()
	tooth.top_radius = 0.0
	tooth.bottom_radius = 0.05
	tooth.height = 0.2
	tooth.radial_segments = 5
	for i in 10:
		var t := _piece(tooth, steel)
		t.position = Vector3(sin(i * TAU / 10) * 0.38, 0.14, cos(i * TAU / 10) * 0.38)
		root.add_child(t)
	var mark := TorusMesh.new()
	mark.inner_radius = 0.52
	mark.outer_radius = 0.58
	mark.rings = 32 if own else 4
	mark.ring_segments = 4
	var halo := _piece(mark, _shine(FRIEND if own else FOE, 0.8))
	halo.position.y = 0.05
	root.add_child(halo)
	return root
