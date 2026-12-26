class_name AnimalVisual
extends Node3D
## Un animal en pantalla: modelo, animacion y voz. Donde esta y que hace lo decide el servidor (FaunaSim).

const Kind := Fauna.Kind
const Act := Fauna.Act
const NONE := -1

# walk y run: metros por segundo a los que la animacion pisa sin patinar.
const DEFAULTS := {walk = 1.0, run = 4.0, voice = "", fright = "", alert = "", pitch = 1.0, loudness = -8.0, tint = Color.WHITE, glow = 0.0}
const LOOKS := {
	Kind.HEN: {model = "Gallina", scale = 0.62, walk = 0.8, run = 1.5, voice = "cacareo", fright = "cacareo_susto", loudness = -10.0},
	Kind.CHICK: {model = "Pollito", scale = 0.3, walk = 0.5, run = 1.0, voice = "cacareo", fright = "cacareo", pitch = 2.1, loudness = -20.0},
	Kind.HUSKY: {model = "Husky", scale = 0.25, walk = 1.1, run = 5.0, alert = "ladrido", pitch = 0.85},
	Kind.SHIBA: {model = "Shiba", scale = 0.21, run = 4.6, alert = "ladrido", pitch = 1.15},
	Kind.CAT: {model = "Gato", scale = 0.36, walk = 0.8, run = 3.0, voice = "maullido", fright = "maullido", loudness = -12.0},
	Kind.STAG: {model = "Ciervo", scale = 0.42, walk = 1.3, run = 7.0},
	Kind.DOE: {model = "Cierva", scale = 0.37, walk = 1.2, run = 6.5},
	Kind.FOX: {model = "Zorro", scale = 0.23, walk = 1.1, run = 5.5},
	Kind.ROOSTER: {model = "Gallina", scale = 0.85, walk = 1.0, run = 2.0, voice = "gallo", fright = "cacareo_susto", pitch = 0.9, tint = Color(1.0, 0.42, 0.2)},
	Kind.FROG: {model = "Rana", scale = 0.17, run = 1.0, fright = "croar", alert = "croar", loudness = -6.0},
	Kind.TROUT: {model = "PezTrucha", scale = 0.13, walk = 0.8, run = 2.5},
	Kind.BLUE_FISH: {model = "PezAzul", scale = 0.09, walk = 0.8, run = 2.5},
	Kind.ORANGE_FISH: {model = "PezNaranja", scale = 0.09, walk = 0.8, run = 2.5},
	Kind.BIG_SPIDER: {model = "Arana", scale = 0.32, walk = 1.5, run = 3.0, alert = "arana", pitch = 0.7, loudness = -4.0},
	Kind.SMALL_SPIDER: {model = "Arana", scale = 0.09, walk = 0.5, run = 1.1},
	Kind.CAVE_SPIDER: {model = "Arana", scale = 0.2, walk = 1.2, run = 2.6, pitch = 1.35, loudness = -6.0, tint = Color(0.62, 0.36, 0.34)},
	Kind.WEAVER: {model = "Arana", scale = 0.23, walk = 1.2, run = 2.6, pitch = 1.1, loudness = -6.0, tint = Color(0.86, 0.84, 0.95)},
	Kind.QUEEN: {model = "Arana", scale = 1.15, walk = 2.6, run = 7.0, pitch = 0.55, loudness = 0.0, tint = Color(0.72, 0.26, 0.5), glow = 0.45},
	Kind.BAT: {model = "Murcielago", scale = 0.16, walk = 2.0, run = 5.0, voice = "murcielago", fright = "murcielago", pitch = 1.1, loudness = -14.0},
	Kind.RAT: {model = "Rata", scale = 0.11, walk = 0.7, run = 3.0, fright = "murcielago", pitch = 1.8, loudness = -24.0},
}

# Para cada accion, nombres de clip por orden de preferencia (cada modelo trae los suyos).
const CLIPS := {
	Act.IDLE: ["Idle", "Frog_Idle", "Spider_Idle", "Rat_Idle", "Swim", "Swim_001", "Bat_Flying"],
	Act.LOOK: ["Idle_2", "Idle", "Spider_Idle", "Rat_Idle"],
	Act.EAT: ["Eating", "Idle_Eating", "Idle_Peck", "Rat_Idle", "Spider_Idle"],
	Act.WALK: ["Walk", "Spider_Walk", "Rat_Walk", "Swim", "Swim_001", "Bat_Flying", "Run", "Frog_Idle"],
	Act.RUN: ["Gallop", "Run", "Spider_Walk", "Rat_Run", "Swim", "Swim_001", "Bat_Flying"],
	Act.JUMP: ["Frog_Jump", "Swim", "Swim_001"],
	Act.WARN: ["Spider_Idle"],
	Act.ATTACK: ["Spider_Jump"],
	Act.FLIPPED: ["Spider_Walk"],
	Act.DAZED: ["Spider_Idle"],
	Act.FALL: ["Spider_Walk"],
	Act.STOMP: ["Spider_Idle"],
	Act.ALERT: ["Spider_Attack", "Frog_Idle", "Idle_2"],
}

static var _last_fright := 0

var _times := PackedFloat64Array()
var _states: Array[Fauna.State] = []
var _clips := {}
var _look: Dictionary
var _kind := 0
var _player: AnimationPlayer
var _model: Node3D
var _pose := Vector3.ZERO # como se inclina el modelo segun lo que hace una araña de la cueva
var _stars: Node3D
var _act := NONE
var _speed := 0.0
var _pitch := 0.0
var _voice_in := 0.0
var _bark_in := 0.0
var _was_under := true


func last_seen() -> float:
	return 0.0 if _times.is_empty() else _times[-1]


func setup(s: Fauna.State) -> void:
	_kind = s.kind
	_look = LOOKS[s.kind].merged(DEFAULTS)
	var model := make_model(s.kind)
	model.scale *= 1 + 0.1 * sin(s.id * 2.4) # ninguno mide exactamente igual
	add_child(model)
	_model = model
	_player = model.find_children("*", "AnimationPlayer", true, false)[0]
	for act: int in CLIPS:
		_clips[act] = _find_clip(CLIPS[act])
	_voice_in = randf_range(2, 30)
	visible = false


## Ese numero lo lleva ahora otro animal.
func is_other(kind: int) -> bool:
	return kind != _kind


## Solo el modelo, con su tamaño y su color. Tambien para el que va en brazos.
static func make_model(kind: int) -> Node3D:
	var look: Dictionary = LOOKS[kind].merged(DEFAULTS)
	var model: Node3D = load("res://assets/animales/%s.glb" % look.model).instantiate()
	model.rotation = Vector3(0, PI, 0) # los modelos miran a +Z
	model.scale = Vector3.ONE * look.scale
	for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		for i in mesh.mesh.get_surface_count():
			var m := mesh.mesh.surface_get_material(i) as StandardMaterial3D
			if not m:
				continue
			m.roughness = 0.9 # mate, como KayKit
			m.metallic = 0
			m.metallic_specular = 0.2
			if look.tint != Color.WHITE: # el material es de todos los que usan ese modelo: este necesita el suyo
				var own: StandardMaterial3D = m.duplicate()
				own.albedo_color = look.tint
				if look.glow > 0: # a oscuras hay que verla venir
					own.emission_enabled = true
					own.emission = look.tint * look.glow
				mesh.set_surface_override_material(i, own)
	if kind == Kind.QUEEN:
		_add_eyes(model)
	return model


## Van colgados del hueso de la cabeza, para que la sigan al andar y al encabritarse. En el hueso, +Y es hacia delante, -Z
## hacia arriba, y todo mide cien veces menos.
static func _add_eyes(model: Node3D) -> void:
	var head := BoneAttachment3D.new()
	head.bone_name = "Head"
	model.find_children("*", "Skeleton3D", true, false)[0].add_child(head)
	var shine := StandardMaterial3D.new()
	shine.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	shine.albedo_color = Color("ff4a36")
	for eye: Array in [[0.0019, 0.0128, -0.0038, 0.001], [0.0045, 0.0108, -0.0036, 0.0007], [0.0014, 0.0106, -0.0048, 0.0006]]:
		for side: float in [-1, 1]:
			var ball := SphereMesh.new()
			ball.radius = eye[3]
			ball.height = eye[3] * 2
			ball.radial_segments = 10
			ball.rings = 5
			ball.material = shine
			var n := MeshInstance3D.new()
			n.mesh = ball
			n.position = Vector3(side * eye[0], eye[1], eye[2])
			head.add_child(n)


## Ya no esta suelto: lo lleva alguien. Cuando vuelva a verse, sera en otro sitio.
func forget() -> void:
	_times.clear()
	_states.clear()
	visible = false


func _find_clip(options: Array) -> String:
	var names := _player.get_animation_list()
	for option: String in options:
		for n in names:
			if n == option or n.ends_with("|" + option):
				return n
	return names[0]


func push(time: float, s: Fauna.State) -> void:
	if time - last_seen() > 1:
		_times.clear()
		_states.clear()
	_times.append(time)
	_states.append(s)
	if _times.size() > 20:
		_drop_oldest()


func _drop_oldest() -> void:
	_times.remove_at(0)
	_states.remove_at(0)


func render(time: float, delta: float) -> void:
	while _times.size() > 2 and _times[1] <= time:
		_drop_oldest()
	var was := visible
	visible = not _times.is_empty() and time - _times[-1] < 1
	if not visible or delta <= 0:
		return

	var next := mini(1, _times.size() - 1)
	var a := _states[0]
	var b := _states[next]
	var span := _times[next] - _times[0]
	var f := clampf((time - _times[0]) / span, 0, 1) if span > 0 else 1.0
	var velocity := (b.position - a.position) / span if span > 0 else Vector3.ZERO
	global_position = a.position.lerp(b.position, f)

	# La inclinacion sale del movimiento: cuestas, saltos y peces que suben o bajan.
	var flat := Vector2(velocity.x, velocity.z).length()
	_speed = lerpf(_speed, velocity.length(), 1 - exp(-8 * delta)) if was else velocity.length()
	var limit := 0.4 if _kind == Kind.BAT else 0.9
	_pitch = lerpf(_pitch, clampf(atan2(velocity.y, flat), -limit, limit) if flat > 0.3 else 0.0, 1 - exp(-6 * delta))
	rotation = Vector3(_pitch, lerp_angle(a.yaw, b.yaw, f), 0)

	_set_act(a.act if f < 0.5 else b.act)
	if _act == Act.WALK or _act == Act.RUN:
		_player.speed_scale = clampf(_speed / (_look.run if _act == Act.RUN else _look.walk), 0.4, 2.6)
	if _kind >= Kind.CAVE_SPIDER:
		_menace(delta)
	_voice(delta)
	if _kind >= Kind.FROG and _kind <= Kind.ORANGE_FISH:
		_water()


func _set_act(act: int) -> void:
	if act == _act:
		return
	var before := _act
	_act = act
	var clip: String = _clips[act]
	var leap := act == Act.JUMP and _kind == Kind.FROG
	_player.get_animation(clip).loop_mode = Animation.LOOP_NONE if leap else Animation.LOOP_LINEAR
	_player.speed_scale = 1.5 if leap else 1.0
	if act >= Act.WARN:
		_player.speed_scale = {Act.WARN: 3.0, Act.ATTACK: 1.4, Act.FLIPPED: 2.6, Act.DAZED: 0.4, Act.FALL: 3.5, Act.STOMP: 2.0}[act]
		_menace_sound(act)
	if _player.current_animation != clip:
		_player.play(clip, 0.12 if act == Act.RUN or act == Act.JUMP else 0.3)
	if before == NONE: # que no vayan todos a la vez
		_player.seek(randf() * _player.current_animation_length)
		return

	var now := Time.get_ticks_msec()
	if act == Act.RUN and _look.fright != "" and now - _last_fright > 1600: # si huye todo el gallinero, chilla solo una
		_last_fright = now
		_say(_look.fright, -3)
	if act == Act.ALERT:
		_say(_look.alert, 2)
		_bark_in = 0.45
	if leap and randf() < 0.3:
		_say(_look.fright, 0)


## Posturas que no trae el modelo: se encoge y tiembla al avisar, patas arriba, ladeada si esta aturdida...
func _menace(delta: float) -> void:
	var t := Time.get_ticks_msec() * 0.001
	var to := Vector3.ZERO
	var lift := 0.0
	match _act:
		Act.WARN: to = Vector3(0.45, 0.06 * sin(t * 55), 0) # levanta las patas de delante
		Act.STOMP: # se encabrita, y al caer golpea
			to = Vector3(0.75, 0, 0.04 * sin(t * 40))
			lift = 0.7
		Act.ATTACK: to = Vector3(-0.2, 0, 0)
		Act.FLIPPED:
			to = Vector3(0, 0, PI)
			lift = 0.35
		Act.DAZED: to = Vector3(-0.12, 0, 0.22 + 0.1 * sin(t * 3))
		Act.FALL: to = Vector3(t * 7, 0, t * 5)
	_pose = to if _act == Act.FALL else _pose.lerp(to, 1 - exp(-14 * delta))
	_model.basis = Basis.from_euler(_pose) * Basis(Vector3.UP, PI) * Basis.from_scale(_model.scale)
	_model.position.y = lerpf(_model.position.y, lift, 1 - exp(-14 * delta))
	if _act == Act.DAZED and not _stars:
		_stars = AbilityFx.stars(1.3)
		add_child(_stars)
		_stars.position.y = 4.4
	if _stars:
		_stars.visible = _act == Act.DAZED
		_stars.rotation.y = t * 4


func _menace_sound(act: int) -> void:
	match act:
		Act.WARN:
			if _kind == Kind.CAVE_SPIDER: # el de las otras lo pone su marca en el suelo
				Sfx.play("arana_aviso", global_position, -5, randf_range(0.95, 1.1), 40)
		Act.ATTACK:
			if _kind == Kind.CAVE_SPIDER:
				Sfx.play("impulso", global_position, -9, 1.4, 30)
		Act.FLIPPED: Sfx.play("golpe", global_position, -4, 1.3, 40)
		Act.DAZED: Sfx.play("arana_grande", global_position, 0, 1.35, 80)
		Act.FALL: Sfx.play("arana_grande" if _kind == Kind.QUEEN else "arana", global_position, 0, 1.0 if _kind == Kind.QUEEN else 1.5, 80)


func _say(sound: String, extra: float) -> void:
	if sound != "":
		Sfx.play(sound, global_position, _look.loudness + extra, _look.pitch, 32)


func _voice(delta: float) -> void:
	if _act == Act.ALERT and (_kind == Kind.HUSKY or _kind == Kind.SHIBA):
		_bark_in -= delta
		if _bark_in <= 0:
			_bark_in = randf_range(0.35, 0.8)
			_say(_look.alert, 2)
	_voice_in -= delta
	if _voice_in <= 0:
		_voice_in = randf_range(14, 45)
		_say(_look.voice, 0)


## Salpica cuando una rana o un pez cruza la superficie.
func _water() -> void:
	var under := WaterVolume.depth_at(global_position) > 0.12
	if under != _was_under:
		Sfx.play("gota_grande", global_position, -5.0 if under else -12.0, 1, 26)
		Sfx.splash(Vector3(global_position.x, 0, global_position.z), 0.15)
	_was_under = under
