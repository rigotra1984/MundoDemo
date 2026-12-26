class_name CharacterVisual
extends Node3D
## El aspecto de un personaje: modelo, colores, animaciones y nombre flotante. No sabe nada de red.

const Anim := PlayerMotor.Anim

const MODEL_SCALE := 0.8
const SWIM_PIVOT := 0.85 # altura de la cadera: el cuerpo se tumba girando sobre ella
const NONE := -1
const BLEND := 0.18
const SOFT_BLEND := 0.35

# Clip y velocidad de cada animacion.
const CLIPS := {
	Anim.IDLE: ["Idle", 1.0], Anim.WALK: ["Walking_A", 1.35], Anim.RUN: ["Running_A", 1.25],
	Anim.BACK: ["Walking_Backwards", 1.7], Anim.STRAFE_LEFT: ["Running_Strafe_Left", 1.2],
	Anim.STRAFE_RIGHT: ["Running_Strafe_Right", 1.2], Anim.AIR: ["Jump_Idle", 1.0],
	Anim.SWIM_IDLE: ["nado/flotar", 1.0], Anim.SWIM: ["nado/nadar", 1.0],
	Anim.WAVE: ["gestos/saludar", 1.0], Anim.DANCE: ["gestos/bailar", 1.0], Anim.SCRATCH: ["gestos/rascarse", 1.0],
	Anim.CHEER: ["Cheer", 1.0], Anim.SIT: ["Sit_Floor_Idle", 1.0], Anim.STRETCH: ["gestos/estirarse", 1.0],
	Anim.BOW: ["gestos/reverencia", 1.0], Anim.CLAP: ["gestos/aplaudir", 1.0], Anim.GUARD: ["Blocking", 1.0],
	Anim.FLEX: ["gestos/musculo", 1.0], Anim.CHICKEN: ["gestos/gallina", 1.0],
}

# Pelea: clip, segundo en el que empieza, segundo en el que acaba y en cuanto tiempo se hace. Al llegar al final
# se queda en esa postura hasta la animacion siguiente.
const MOVES := {
	Anim.CHARGE: ["Unarmed_Melee_Attack_Punch_A", 0.0, 0.42, 0.22],
	Anim.PUSH: ["Unarmed_Melee_Attack_Punch_A", 0.45, 0.95, 0.3],
	Anim.HIT: ["Hit_B", 0.0, 0.8, 0.6],
	Anim.DODGE: ["Dodge_Forward", 0.0, 0.4, 0.28], Anim.DODGE_BACK: ["Dodge_Backward", 0.0, 0.4, 0.28],
	Anim.DODGE_LEFT: ["Dodge_Left", 0.0, 0.4, 0.28], Anim.DODGE_RIGHT: ["Dodge_Right", 0.0, 0.4, 0.28],
	Anim.PARRY: ["Block_Hit", 0.0, 0.5, 0.23],
	Anim.SPIN_UP: ["2H_Melee_Attack_Spin", 0.0, 0.6, 0.45], Anim.SPIN: ["2H_Melee_Attack_Spin", 0.6, 1.35, 0.32],
	Anim.BLINK: ["Spellcast_Shoot", 0.15, 0.6, 0.22], Anim.TRIP: ["Dodge_Forward", 0.0, 0.4, 0.32],
	Anim.SET_TRAP: ["PickUp", 0.15, 1.0, 0.32], Anim.TRAPPED: ["Hit_A", 0.0, 0.6, 0.4],
	Anim.DOWN: ["Lie_StandUp", 0.0, 2.1, 0.88],
	Anim.PICK_UP: ["PickUp", 0.15, 1.0, 0.3],
}

# Lo que hace el personaje por su cuenta cuando esta parado, y con que frecuencia relativa.
const FIDGETS := {
	"gestos/mirar": 4.0, "gestos/rascarse": 2.5, "gestos/estirarse": 2.0, "gestos/impaciente": 2.0,
	"gestos/barriga": 1.5, "gestos/pasito": 1.2, "gestos/saludar": 1.0,
}

## Los personajes del menu no hacen ruido.
var audible := true

var _tilt := Node3D.new()
var _model: Node3D
var _player: AnimationPlayer
var _label: Label3D
var _title: Label3D # el titulo que ha ganado, debajo del nombre
var _capes: Array[MeshInstance3D] = []
var _cape_style := 0
var _cloth: Material # el de todo el cuerpo
var _name := ""
var _team := 0
var _ring: MeshInstance3D # el aro del equipo
var _flag: Node3D         # la bandera que lleva a la espalda
var _flag_team := 0
var _pet: Node3D          # la gallina que lleva en brazos
var _pet_kind := NONE
var _arms: ArmsAround
var _armed := false
var _weapons: Array = [] # nombres de malla
var _shield: Node3D      # el arco de luz del escudo
var _was_at: Vector3     # donde se dibujo en el fotograma anterior
var _stop_at := INF # segundo del clip en el que se queda parado
var _skeleton: Skeleton3D
var _current := NONE
var _tilt_angle := 0.0
var _busy := 0.0        # segundos que le quedan a un gesto suelto (rascarse, aterrizar...)
var _next_fidget := 0.0 # cuando toca el siguiente
var _last_fidget := ""

# Sonido de los pasos
var _feet: Array[int] = [0, 0]
var _lifted: Array[bool] = [false, false]
var _swim_phase := 0.0


func _init() -> void:
	_tilt.position = Vector3.UP * SWIM_PIVOT
	add_child(_tilt)


func apply(c: CharacterData, show_name := false) -> void:
	var info: Dictionary = CharacterOptions.CLASSES[c.kind]
	if not _model or _model.scene_file_path != info.scene:
		_set_model(info.scene)
	scale = Vector3.ONE * c.height
	_weapons = info.weapons

	var material := _make_material(c, info)
	_cloth = material
	_cape_style = c.cape_style
	_capes.clear()
	for mesh: MeshInstance3D in _model.find_children("*", "MeshInstance3D", true, false):
		var hand := mesh.get_parent() as BoneAttachment3D
		if hand and hand.bone_name.begins_with("handslot"):
			mesh.visible = _armed and info.weapons.has(str(mesh.name))
		elif mesh.name.ends_with("_Cape"):
			mesh.visible = c.cape
			_capes.append(mesh)
		elif mesh.name.ends_with("_Hat") or mesh.name.ends_with("_Helmet"):
			mesh.visible = c.head_gear
		mesh.material_override = material
	_dye_cape()

	if _label:
		_label.free()
		_label = null
	if _title:
		_title.free()
		_title = null
	if not show_name:
		return
	_name = c.name
	var title := Awards.title_of(c.title)
	_label = _write(_name, 2.45 if title == "" else 2.68, 56)
	if title != "":
		_title = _write(title, 2.42, 38)
		_title.modulate = Color("d8d2c2") # no cambia con el equipo: para eso esta el nombre
	mark(_team)


func _write(text: String, height: float, size: int) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.position = Vector3.UP * height
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.pixel_size = 0.0045
	l.font_size = size
	l.outline_size = 16
	l.modulate = Color("ffe9a8")
	l.outline_modulate = Color(0, 0, 0, 0.85)
	add_child(l)
	return l


## La capa de siempre va del color de la ropa y las ganadas llevan la suya. Por equipos, todas son del color del equipo:
## nadie tiene que fijarse en si una capa azul es un premio.
func _dye_cape() -> void:
	var material := _cloth
	if _team > 0 or _cape_style > 0:
		var look: Dictionary = {base = Arena.TEAM_COLORS[_team], trim = Color.WHITE, pattern = 0} if _team > 0 else CharacterOptions.CAPES[_cape_style]
		var dye := ShaderMaterial.new()
		dye.shader = load("res://shaders/capa.gdshader")
		for field: String in look:
			dye.set_shader_parameter(field, look[field])
		material = dye
	for cape in _capes:
		cape.material_override = material


## Saca o guarda las armas: solo se llevan donde se puede pelear.
func arm(armed: bool) -> void:
	armed = armed and _pet_kind == NONE # con las manos ocupadas, no
	if armed == _armed or not _model:
		return
	_armed = armed
	for hand: BoneAttachment3D in _model.find_children("*", "BoneAttachment3D", true, false):
		if hand.bone_name.begins_with("handslot"):
			for mesh in hand.get_children():
				if mesh is MeshInstance3D:
					mesh.visible = armed and _weapons.has(str(mesh.name))


## Señala su equipo con el color, una letra en el nombre y un aro de forma distinta. 0 lo quita.
func mark(team: int) -> void:
	if team != _team:
		_team = team
		_dye_cape()
	if _label:
		_label.text = Arena.TEAM_MARKS[team] + _name
		_label.modulate = Arena.TEAM_COLORS[team]
	if _ring:
		_ring.queue_free()
		_ring = null
	if team == 0 or not Platform.draws:
		return
	var mesh := TorusMesh.new()
	mesh.inner_radius = 0.52
	mesh.outer_radius = 0.64
	mesh.rings = 32 if team == 1 else 4 # redondo o en rombo
	mesh.ring_segments = 4
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.albedo_color = Arena.TEAM_COLORS[team]
	mesh.material = glow
	_ring = MeshInstance3D.new()
	_ring.mesh = mesh
	_ring.position.y = 0.05
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_ring)


## La bandera de ese equipo, a la espalda; 0 se la quita. Va con el cuerpo: al nadar se tumba con el.
func carry(team: int) -> void:
	if team == _flag_team:
		return
	_flag_team = team
	if _flag:
		_flag.queue_free()
		_flag = null
	if team == 0 or not Platform.draws:
		return
	_flag = load(FlagView.MODELS[team]).instantiate()
	_flag.collision_layer = 0
	# A la espalda y a un lado, con la tela hacia atras: asi no tapa a quien la lleva.
	_flag.transform = Transform3D(Basis(Vector3.RIGHT, 0.25) * Basis(Vector3.UP, 2.2) * Basis.from_scale(Vector3(0.36, 0.6, 0.5)), Vector3(0.2, 0.1, 0.32))
	_tilt.add_child(_flag)


## Un animal en brazos (Fauna.Kind), o -1.
func hold(kind: int) -> void:
	if kind == _pet_kind:
		return
	_pet_kind = kind
	if _pet:
		_pet.queue_free()
		_pet = null
	if _arms:
		_arms.queue_free()
		_arms = null
	if kind == NONE:
		if audible:
			Sfx.play("cacareo_susto", global_position, -6)
		return
	if audible:
		Sfx.play("cacareo_susto", global_position, -4, 0.75 if kind == Fauna.Kind.ROOSTER else 1.0)
	if not Platform.draws:
		return
	_pet = AnimalVisual.make_model(kind)
	_pet.position = Vector3(0.26, 0.3 - SWIM_PIVOT, -0.44)
	_pet.rotation.y += deg_to_rad(-75) # de lado: asoma la cabeza, y se ve tambien desde la espalda
	_tilt.add_child(_pet)
	var player: AnimationPlayer = _pet.find_children("*", "AnimationPlayer", true, false)[0]
	for clip in player.get_animation_list():
		if clip.ends_with("|Idle"):
			player.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
			player.play(clip, 0, 2.5) # inquieta
	_arms = ArmsAround.new()
	_skeleton.add_child(_arms)


func _set_model(scene: String) -> void:
	if _model:
		_model.free()
	_model = load(scene).instantiate()
	_model.rotation = Vector3(0, PI, 0) # KayKit mira a +Z; Godot usa -Z como "adelante"
	_model.scale = Vector3.ONE * MODEL_SCALE
	_model.position = Vector3.DOWN * SWIM_PIVOT
	_tilt.add_child(_model)
	_player = _model.get_node("AnimationPlayer")
	_capes.clear()
	_skeleton = _model.find_children("*", "Skeleton3D", true, false)[0]
	_feet[0] = _skeleton.find_bone("foot.l")
	_feet[1] = _skeleton.find_bone("foot.r")
	SwimAnimations.add_to(_player, _skeleton, scene)
	GestureAnimations.add_to(_player, scene)
	_current = NONE
	play(Anim.IDLE)


func _make_material(c: CharacterData, info: Dictionary) -> ShaderMaterial:
	var atlas: Texture2D
	for mesh: MeshInstance3D in _model.find_children("*", "MeshInstance3D", true, false):
		var original := mesh.mesh.surface_get_material(0) as BaseMaterial3D
		if original and original.albedo_texture:
			atlas = original.albedo_texture
			break
	var cells := PackedInt32Array()
	cells.resize(32)
	for i: int in info.skin:
		cells[i] = 1
	for i: int in info.hair:
		cells[i] = 2
	for i: int in info.cloth:
		cells[i] = 3
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/personaje.gdshader")
	m.set_shader_parameter("atlas", atlas)
	m.set_shader_parameter("cells", cells)
	m.set_shader_parameter("skin", CharacterOptions.SKINS[c.skin])
	m.set_shader_parameter("hair", CharacterOptions.HAIRS[c.hair])
	m.set_shader_parameter("cloth", CharacterOptions.CLOTHS[c.cloth])
	return m


static func _is_step(a: int) -> bool:
	return a >= Anim.WALK and a <= Anim.STRAFE_RIGHT


static func _is_swim(a: int) -> bool:
	return a == Anim.SWIM_IDLE or a == Anim.SWIM


func play(anim: int) -> void:
	if anim == _current or not _player or not CLIPS.has(anim) and not MOVES.has(anim):
		return
	var before := _current
	_current = anim
	_busy = 0
	_next_fidget = randf_range(2.5, 7)
	_stop_at = INF
	_sound_of_change(before, anim)
	_show_shield(anim == Anim.GUARD or anim == Anim.PARRY)

	if MOVES.has(anim):
		var move: Array = MOVES[anim]
		_player.get_animation(move[0]).loop_mode = Animation.LOOP_NONE
		_player.play(move[0], 0.06, (move[2] - move[1]) / move[3])
		_player.seek(move[1])
		_stop_at = move[2]
		return

	if anim == Anim.IDLE and before == Anim.AIR: # dobla las rodillas al caer
		_play_once("Jump_Land", 0.08)
		return
	if anim == Anim.SIT: # y al terminar se queda sentado
		_play_once("Sit_Floor_Down", SOFT_BLEND)
		return
	# Andar y correr comparten el compas: al cambiar de uno a otro el pie sigue donde iba.
	var phase := _phase() if _is_step(before) and _is_step(anim) else -1.0
	_play_loop(BLEND if _is_step(anim) or anim == Anim.AIR or _is_swim(anim) else SOFT_BLEND)
	if phase >= 0:
		_player.seek(phase * _player.current_animation_length)


## Un clip suelto en bucle, para personajes que no son jugadores. Hasta el siguiente play() no hay gestos espontaneos.
func play_clip(clip: String) -> void:
	GestureAnimations.prepare(_player, _skeleton, clip)
	_player.play(clip, SOFT_BLEND)
	_current = NONE


## Por donde va la animacion actual, de 0 a 1.
func _phase() -> float:
	return _player.current_animation_position / _player.current_animation_length if _player.is_playing() else 0.0


func _play_loop(blend: float) -> void:
	var clip: String = CLIPS[_current][0]
	GestureAnimations.prepare(_player, _skeleton, clip)
	# Los gestos con final (saludar, aplaudir) duran lo mismo que su clip; el resto se repite.
	if not clip.begins_with(GestureAnimations.LIBRARY) and _current != Anim.CHEER:
		_player.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
	_player.play(clip, blend, CLIPS[_current][1])


func _play_once(clip: String, blend: float) -> void:
	GestureAnimations.prepare(_player, _skeleton, clip)
	_player.play(clip, blend)
	_busy = _player.get_animation(clip).length


## Gestos espontaneos y sonido de los pasos. Llamar una vez por fotograma.
func animate(delta: float) -> void:
	if not _player:
		return
	if _stop_at < INF and _player.is_playing() and _player.current_animation_position >= _stop_at:
		_player.pause()
	if _busy > 0:
		# Se funde con la animacion base un poco antes de acabar, para que no haya corte.
		_busy -= delta
		if _busy <= SOFT_BLEND * 0.6:
			_busy = 0
			_play_loop(SOFT_BLEND)
	elif _current == Anim.IDLE:
		_next_fidget -= delta
		if _next_fidget <= 0:
			_next_fidget = randf_range(3, 9)
			_last_fidget = _pick_fidget()
			_play_once(_last_fidget, SOFT_BLEND)
	if audible:
		_footsteps()
	_was_at = global_position


func _pick_fidget() -> String:
	var options := FIDGETS.keys().filter(func(clip: String) -> bool: return clip != _last_fidget)
	var weights := options.map(func(clip: String) -> float: return FIDGETS[clip])
	return options[RandomNumberGenerator.new().rand_weighted(weights)]


func _show_shield(up: bool) -> void:
	if up and not _shield and Platform.draws:
		_shield = AbilityFx.shield()
		add_child(_shield)
	elif not up and _shield:
		_shield.queue_free()
		_shield = null


# ---------- Sonido ----------

func _sound_of_change(before: int, now: int) -> void:
	if not audible or before == NONE:
		return
	if now == Anim.PUSH:
		Sfx.play("empujon", global_position, -5)
		return
	if now == Anim.HIT:
		Sfx.play("golpe", global_position, 0, 1, 45)
		Sfx.dust(global_position + Vector3.UP * 0.9, 1)
		return
	if now >= Anim.DODGE and now <= Anim.DODGE_RIGHT:
		Sfx.play("esquiva", global_position, -7)
		Sfx.dust(global_position + Vector3.UP * 0.1, 0.4)
		return
	if now >= Anim.GUARD and now <= Anim.TRAPPED:
		_ability_effect(before, now)
		return
	if now == Anim.CHARGE:
		return
	if now == Anim.CHICKEN:
		Sfx.play("cacareo", global_position, -6, 0.8)
		return
	if _is_swim(now) and not _is_swim(before):
		var dive := before == Anim.AIR
		Sfx.play("chapuzon", global_position, 0.0 if dive else -10.0, 1.0 if dive else 1.2, 45)
		Sfx.splash(global_position + Vector3.UP * WaterVolume.depth_at(global_position), 1.0 if dive else 0.4)
	elif now == Anim.AIR:
		if _is_swim(before):
			Sfx.play("brazada", global_position, -2)
			Sfx.splash(global_position + Vector3.UP, 0.5)
		else:
			Sfx.play("salto", global_position, -15)
	elif before == Anim.AIR:
		Sfx.play(_ground_sound(), global_position, -1, 0.8) # caer suena mas grave que pisar


func _ability_effect(before: int, now: int) -> void:
	var here := global_position
	match now:
		Anim.GUARD:
			if before != Anim.PARRY:
				Sfx.play("escudo", here, -6)
		Anim.PARRY:
			Sfx.play("rebote", here, 0, 1, 45)
		Anim.SPIN_UP:
			Sfx.play("impulso", here, -6)
		Anim.SPIN:
			Sfx.play("torbellino", here, -2, 1, 45)
			Sfx.dust(here + Vector3.UP * 0.1, 1)
			AbilityFx.ring(get_parent().get_parent(), here, Abilities.SPIN_REACH)
		Anim.BLINK:
			Sfx.play("parpadeo", here, -3)
			AbilityFx.flash(get_parent().get_parent(), _was_at)
			AbilityFx.flash(get_parent().get_parent(), here)
		Anim.TRIP:
			Sfx.play("esquiva", here, -4, 0.8)
			Sfx.dust(here + Vector3.UP * 0.1, 0.7)
		Anim.DOWN:
			Sfx.play("golpe", here, 0, 0.8, 45)
			Sfx.dust(here + Vector3.UP * 0.2, 1)
		Anim.SET_TRAP:
			Sfx.play("trampa", here, -10)
		Anim.TRAPPED:
			Sfx.play("trampa_salta", here, 0, 1, 45)


## Suena un paso justo cuando un pie de la animacion baja al suelo.
func _footsteps() -> void:
	if _is_step(_current):
		for i in 2:
			var y := _skeleton.get_bone_global_pose(_feet[i]).origin.y
			if y > 0.24:
				_lifted[i] = true
			elif _lifted[i] and y < 0.19:
				_lifted[i] = false
				Sfx.play(_ground_sound(), global_position, -15.0 if _current == Anim.WALK else -9.0, 1, 22)
		return
	if _current != Anim.SWIM:
		return
	var phase := fmod(_phase() * 2, 1) # dos brazadas por ciclo
	if phase < _swim_phase:
		if WaterVolume.depth_at(global_position) < PlayerMotor.FLOAT_DEPTH + 0.5:
			Sfx.play("brazada", global_position, -9)
		else:
			Sfx.play("gota_grande", global_position, -14, 0.6) # buceando
	_swim_phase = phase


func _ground_sound() -> String:
	var p := global_position
	if WaterVolume.depth_at(p) > 0.08:
		return "paso_agua"
	if Cave.depth_at(p) > 0:
		return "paso_piedra"
	var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(p + Vector3.UP * 0.5, p + Vector3.DOWN * 0.6, 1))
	if not hit.is_empty() and hit.collider is Block:
		return "paso_piedra" if hit.collider.kind == Block.Kind.STONE else "paso_hierba"
	if not Terrain.contains(p):
		return "paso_piedra" if not hit.is_empty() and hit.collider.name.begins_with("Roca") else "paso_madera"
	if hit.is_empty() or hit.collider is Terrain:
		return "paso_piedra" if Terrain.ground_at(p.x, p.z) == Terrain.Ground.STONE else "paso_hierba"
	return "paso_piedra" if hit.collider.name.begins_with("Roca") else "paso_madera"


## Tumba el cuerpo al nadar. Llamar una vez por fotograma.
func update_tilt(vertical_speed: float, delta: float) -> void:
	var target := 0.0
	if _current == Anim.SWIM:
		target = -deg_to_rad(78) + clampf(vertical_speed * 0.08, -0.9, 0.9)
	elif _current == Anim.SWIM_IDLE:
		target = -deg_to_rad(12)
	_tilt_angle = lerp_angle(_tilt_angle, target, 1 - exp(-9 * delta))
	_tilt.rotation = Vector3(_tilt_angle, 0, 0)
	_tilt.position = Vector3.UP * (SWIM_PIVOT - 0.22 * _tilt_angle) # tumbado flota un poco mas arriba, con la espalda fuera
