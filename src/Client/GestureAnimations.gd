class_name GestureAnimations
## Gestos que el paquete gratuito no trae (bailar, rascarse, saludar...), hechos moviendo los huesos.
## Cada gesto se construye ENCIMA de la animacion "Idle": empieza y termina exactamente en esa postura,
## asi que el personaje sigue respirando y no hay saltos al enlazar uno con otro.
## Se construye la primera vez que hace falta: hacerlos todos de golpe se notaria como un tiron.

const LIBRARY := "gestos"
const KEYS_PER_SECOND := 20
const SIDES := [["l", 1.0], ["r", -1.0]]
const DANCE_BEAT := 1.0666667

class Frame:
	var point := {}      # hacia donde apunta un hueso
	var turn := {}       # giro añadido a la postura
	var foot := {}       # cuanto se despega un pie de su sitio
	var hips: Vector3    # desplazamiento de la cadera; las piernas se adaptan

static var _cache := {} # modelo -> AnimationLibrary; todas las copias de una clase comparten los clips


static func add_to(player: AnimationPlayer, model: String) -> void:
	player.add_animation_library(LIBRARY, _cache.get_or_add(model, AnimationLibrary.new()))


## Construye un gesto ("gestos/bailar") si aun no existe. Los clips de otro tipo se ignoran.
static func prepare(player: AnimationPlayer, sk: Skeleton3D, clip: String) -> void:
	if not clip.begins_with(LIBRARY + "/") or player.has_animation(clip):
		return
	var idle := player.get_animation("Idle")
	var path := str(player.get_node(player.root_node).get_path_to(sk))
	var name := clip.get_slice("/", 1)
	var a: Animation
	match name:
		"saludar": a = _build(sk, path, idle, 2.6, _wave)
		"rascarse": a = _build(sk, path, idle, 2.8, _scratch)
		"barriga": a = _build(sk, path, idle, 2.6, _belly)
		"estirarse": a = _build(sk, path, idle, 3.4, _stretch)
		"mirar": a = _build(sk, path, idle, 4.2, _look_around)
		"impaciente": a = _build(sk, path, idle, 3.6, _tap_foot)
		"reverencia": a = _build(sk, path, idle, 2.4, _bow)
		"aplaudir": a = _build(sk, path, idle, 2.4, _clap)
		"musculo": a = _build(sk, path, idle, 2.8, _flex)
		"gallina": a = _build(sk, path, idle, 3.2, _chicken)
		"bailar": a = _build(sk, path, idle, 4 * DANCE_BEAT, _dance, true)
		"pasito": a = _build(sk, path, idle, 4 * DANCE_BEAT, _dance)
		"remar_der": a = _build(sk, path, idle, Ferryman.STROKE, _row.bind(-1.0), true)
		"remar_izq": a = _build(sk, path, idle, Ferryman.STROKE, _row.bind(1.0), true)
	player.get_animation_library(LIBRARY).add_animation(name, a)


# ---------- Los gestos. +Y arriba, +Z al frente, +X la izquierda del personaje ----------

# + agacha la cabeza o el tronco
static func _nod(a: float) -> Quaternion:
	return Quaternion(Vector3.RIGHT, a)


# + mira a su izquierda
static func _spin(a: float) -> Quaternion:
	return Quaternion(Vector3.UP, a)


# + se inclina a su derecha
static func _lean(a: float) -> Quaternion:
	return Quaternion(Vector3.BACK, a)


static func _wave(t: float, f: Frame) -> void:
	f.point["upperarm.r"] = Vector3(-1, 0.55, 0.15)
	f.point["lowerarm.r"] = Vector3(-0.35 + 0.5 * sin(t * 11), 1, 0.15)
	f.turn["head"] = _lean(-0.14) * _nod(-0.06)
	f.turn["chest"] = _lean(-0.07)


static func _scratch(t: float, f: Frame) -> void:
	var s := sin(t * 17)
	f.point["upperarm.r"] = Vector3(-1, 0.75 + 0.05 * s, 0.25)
	f.point["lowerarm.r"] = Vector3(0.12 + 0.1 * s, 1, 0.05)
	f.turn["head"] = _lean(0.24) * _nod(0.14)
	f.turn["chest"] = _lean(0.05)


static func _belly(t: float, f: Frame) -> void:
	var a := t * 6
	f.point["upperarm.l"] = Vector3(0.75, -0.8, 0.35)
	f.point["lowerarm.l"] = Vector3(-0.55 + 0.15 * sin(a), -0.15 + 0.2 * cos(a), 0.75)
	f.turn["head"] = _nod(0.2) * _lean(0.05 * sin(a))
	f.turn["chest"] = _nod(-0.08)


static func _stretch(t: float, f: Frame) -> void:
	var side := sin(t * 1.85)
	for s: Array in SIDES:
		f.point["upperarm." + s[0]] = Vector3(s[1] * 0.85 + 0.25 * side, 1, -0.12)
		f.point["lowerarm." + s[0]] = Vector3(s[1] * 0.25 + 0.3 * side, 1, -0.1)
	f.turn["chest"] = _nod(-0.14) * _lean(-0.2 * side)
	f.turn["head"] = _nod(-0.22)
	f.hips = Vector3(0, 0.015, 0)


static func _look_around(t: float, f: Frame) -> void:
	var look := clampf(1.6 * sin(t * TAU / 4.2), -1, 1)
	f.turn["head"] = _spin(0.75 * look)
	f.turn["chest"] = _spin(0.22 * look)
	f.turn["hips"] = _spin(0.06 * look)
	f.hips = Vector3(0.03 * look, 0, 0)


static func _tap_foot(t: float, f: Frame) -> void:
	for s: Array in SIDES: # brazos en jarras
		f.point["upperarm." + s[0]] = Vector3(s[1], -0.6, -0.1)
		f.point["lowerarm." + s[0]] = Vector3(-s[1] * 0.3, -0.7, 0.6)
	f.turn["foot.r"] = _nod(-0.45 * maxf(0, sin(t * 10)))
	f.hips = Vector3(0.035, 0, 0)
	f.turn["head"] = _lean(0.1) * _spin(0.25 * sin(t * 1.4))


static func _bow(_t: float, f: Frame) -> void:
	f.turn["spine"] = _nod(0.3)
	f.turn["chest"] = _nod(0.35)
	f.turn["head"] = _nod(0.45)
	f.point["upperarm.r"] = Vector3(-0.6, -0.75, 0.45)
	f.point["lowerarm.r"] = Vector3(0.75, -0.2, 0.65)
	f.point["upperarm.l"] = Vector3(1, -0.1, -0.55)
	f.point["lowerarm.l"] = Vector3(0.8, 0.25, -0.55)
	f.hips = Vector3(0, -0.02, -0.06)


static func _clap(t: float, f: Frame) -> void:
	var open := 0.5 + 0.5 * sin(t * 19)
	for s: Array in SIDES:
		f.point["upperarm." + s[0]] = Vector3(s[1] * (0.55 + 0.3 * open), -0.4, 0.8)
		f.point["lowerarm." + s[0]] = Vector3(-s[1] * (0.5 - 0.6 * open), 0.45, 0.8)
	f.turn["head"] = _nod(-0.08 + 0.05 * open)
	f.hips = Vector3(0, -0.015 * open, 0)


# Los dos brazos doblados hacia arriba, y los aprieta tres veces.
static func _flex(t: float, f: Frame) -> void:
	var squeeze := 0.5 + 0.5 * sin(t * 7 - 1.2)
	for s: Array in SIDES:
		f.point["upperarm." + s[0]] = Vector3(s[1], -0.05 + 0.2 * squeeze, 0.1)
		f.point["lowerarm." + s[0]] = Vector3(s[1] * (0.55 - 0.45 * squeeze), 1, 0.1)
	f.turn["chest"] = _nod(-0.1 - 0.08 * squeeze)
	f.turn["head"] = _nod(-0.05) * _spin(0.4 * sin(t * 2.2))
	f.hips = Vector3(0, -0.03 * squeeze, 0)


# Aletea con los dos brazos y picotea el suelo a mitad.
static func _chicken(t: float, f: Frame) -> void:
	var flap := sin(t * 15)
	var peck := smoothstep(1.2, 1.5, t) * (1 - smoothstep(2.2, 2.5, t)) * (0.7 + 0.3 * sin(t * 14))
	for s: Array in SIDES:
		f.point["upperarm." + s[0]] = Vector3(s[1], 0.6 * flap, -0.2)
		f.point["lowerarm." + s[0]] = Vector3(s[1] * 0.7, -0.5 + 0.6 * flap, -0.1)
		f.foot[s[0]] = Vector3(0, 0.09 * maxf(0, sin(t * 7.5) * s[1]) * (1 - peck), 0)
	f.turn["spine"] = _nod(0.12 + 0.3 * peck)
	f.turn["chest"] = _nod(0.3 * peck)
	f.turn["head"] = _nod(0.16 * sin(t * 15 + 1) + 0.25 * peck)
	f.hips = Vector3(0, -0.05 - 0.05 * peck, -0.05 * peck)


# De pie, con el remo por un costado: side es 1 a la izquierda y -1 a la derecha. La mano de fuera va abajo.
static func _row(t: float, f: Frame, side: float) -> void:
	var a := t / Ferryman.STROKE * TAU
	var reach := cos(a)              # 1 delante, -1 atras
	var lift := maxf(0, -sin(a)) * 0.35 # al volver, el remo sale un poco del agua
	var outer := "l" if side > 0 else "r"
	var inner := "r" if side > 0 else "l"
	f.point["upperarm." + outer] = Vector3(side * 0.8, -0.55 + lift, 0.25 + 0.5 * reach)
	f.point["lowerarm." + outer] = Vector3(side * 0.55, -0.5 + lift, 0.45 + 0.55 * reach)
	f.point["upperarm." + inner] = Vector3(side * 0.35, 0.15, 0.9)
	f.point["lowerarm." + inner] = Vector3(side * 0.75, 0.45, 0.55 - 0.25 * reach)
	f.turn["chest"] = _nod(0.1 + 0.12 * reach) * _spin(side * 0.25)
	f.turn["head"] = _nod(-0.08 * reach) * _spin(-side * 0.2)
	f.hips = Vector3(0, -0.02, 0.05 * reach)


# Ocho tiempos: cuatro meneando los brazos arriba y cuatro moviendo los codos con pasitos.
static func _dance(t: float, f: Frame) -> void:
	var beat := t / DANCE_BEAT * TAU           # un ciclo cada dos tiempos
	var sway := sin(beat)
	var bounce := absf(cos(beat))
	var second := _terrace(t / DANCE_BEAT)     # 0 en la primera mitad, 1 en la segunda
	f.hips = Vector3(0.1 * sway, -0.06 * bounce, 0)
	f.turn["hips"] = _lean(0.1 * sway) * _spin(0.3 * sway * second)
	f.turn["chest"] = _lean(-0.24 * sway) * _spin(-0.45 * sway * second)
	f.turn["head"] = _lean(0.16 * sway) * _nod(0.12 * bounce)
	for s: Array in SIDES:
		var x: float = s[1]
		var mine := sway * x
		var upper := Vector3(x * 0.9, 0.75 + 0.35 * mine, 0.2)
		var lower := Vector3(x * 0.5 + 0.5 * sway, 1, 0.15)
		f.point["upperarm." + s[0]] = upper.lerp(Vector3(x * 0.75, -0.55, 0.15 + 0.5 * mine), second)
		f.point["lowerarm." + s[0]] = lower.lerp(Vector3(-x * 0.3, 0.35 + 0.35 * mine, 0.85), second)
		var lift := maxf(0, -mine)             # levanta el pie que no lleva el peso
		f.foot[s[0]] = Vector3(x * 0.03 * lift, 0.1 * lift * lift, 0.05 * lift * second)


# De 0 a 1 a mitad del baile y vuelta a 0 justo al final, para que el bucle no se note.
static func _terrace(x: float) -> float:
	return smoothstep(1.75, 2.25, x) - smoothstep(3.5, 4.0, x)


# ---------- Construccion ----------

static func _build(sk: Skeleton3D, path: String, idle: Animation, length: float, pose: Callable, loop := false) -> Animation:
	var bones := sk.get_bone_count()
	var keys := ceili(length * KEYS_PER_SECOND)
	var anim := Animation.new()
	anim.length = length
	anim.loop_mode = Animation.LOOP_LINEAR if loop else Animation.LOOP_NONE
	var tracks := PackedInt32Array()
	var idle_tracks := PackedInt32Array()
	var origin := PackedVector3Array()
	var parents := PackedInt32Array()
	var names := PackedStringArray()
	var rests: Array[Quaternion] = []
	for b in bones:
		names.append(sk.get_bone_name(b))
		parents.append(sk.get_bone_parent(b))
		origin.append(sk.get_bone_rest(b).origin)
		rests.append(sk.get_bone_rest(b).basis.get_rotation_quaternion())
		var full := NodePath("%s:%s" % [path, names[b]])
		tracks.append(anim.add_track(Animation.TYPE_ROTATION_3D))
		anim.track_set_path(tracks[b], full)
		idle_tracks.append(idle.find_track(full, Animation.TYPE_ROTATION_3D))
	var hips := sk.find_bone("hips")
	var hips_rest := origin[hips]
	var hips_path := NodePath("%s:hips" % path)
	var idle_hips := idle.find_track(hips_path, Animation.TYPE_POSITION_3D)
	var hips_track := anim.add_track(Animation.TYPE_POSITION_3D)
	anim.track_set_path(hips_track, hips_path)

	var base_local: Array[Quaternion] = []
	var base_turn: Array[Quaternion] = []
	var turn: Array[Quaternion] = []
	for list: Array in [base_local, base_turn, turn]:
		list.resize(bones)
	var base_pos := PackedVector3Array()
	var pos := PackedVector3Array()
	var aim := PackedVector3Array()
	base_pos.resize(bones)
	pos.resize(bones)
	aim.resize(bones)
	for k in keys + 1:
		var t := k * length / keys
		var idle_time := fmod(t, idle.length)
		var fade := minf(0.45, length * 0.25)
		var w := 1.0 if loop else smoothstep(0, fade, t) * (1 - smoothstep(length - fade, length, t))
		var f := Frame.new()
		pose.call(t, f)

		# Primero la postura de reposo, para saber donde estan plantados los pies.
		origin[hips] = idle.position_track_interpolate(idle_hips, idle_time) if idle_hips >= 0 else hips_rest
		for b in bones:
			var p := parents[b]
			base_local[b] = idle.rotation_track_interpolate(idle_tracks[b], idle_time).normalized() if idle_tracks[b] >= 0 else rests[b]
			base_turn[b] = (base_local[b] if p < 0 else base_turn[p] * base_local[b]).normalized()
			base_pos[b] = origin[b] if p < 0 else base_pos[p] + base_turn[p] * origin[b]
		origin[hips] += f.hips * w
		anim.position_track_insert_key(hips_track, t, origin[hips])

		for b in bones:
			var p := parents[b]
			var above := Quaternion.IDENTITY if p < 0 else turn[p]
			pos[b] = origin[b] if p < 0 else pos[p] + above * origin[b]
			var now := (above * base_local[b]).normalized()
			var name := names[b]
			if name.begins_with("upperleg."):
				# Las piernas buscan solas el pie: la cadera se mueve y los pies no patinan.
				var knee := b + 1
				var foot := b + 2
				var target: Vector3 = base_pos[foot] + f.foot.get(name.substr(9), Vector3.ZERO) * w
				var upper := origin[knee].length()
				var lower := origin[foot].length()
				var to := target - pos[b]
				var d := clampf(to.length(), 0.05, (upper + lower) * 0.999)
				to = to.normalized()
				var forward := (Vector3.BACK - to * to.dot(Vector3.BACK)).normalized()
				var along := (upper * upper - lower * lower + d * d) / (2 * d)
				var bend := to * along + forward * sqrt(maxf(0, upper * upper - along * along))
				aim[b] = bend
				aim[knee] = to * d - bend
			if name.begins_with("upperleg.") or name.begins_with("lowerleg."):
				now = _align(now, origin[b + 1], aim[b])
			elif name.begins_with("foot."):
				now = base_turn[b] # la planta sigue apoyada
			elif f.point.has(name):
				now = now.slerp(_align(now, Vector3.UP, f.point[name]).normalized(), w)
			if f.turn.has(name):
				now = Quaternion.IDENTITY.slerp(f.turn[name].normalized(), w) * now
			turn[b] = now.normalized()
			anim.rotation_track_insert_key(tracks[b], t, (above.inverse() * turn[b]).normalized())
	return anim


## Gira lo minimo para que el eje "axis" del hueso apunte hacia "dir".
static func _align(now: Quaternion, axis: Vector3, dir: Vector3) -> Quaternion:
	return Quaternion((now * axis.normalized()).normalized(), dir.normalized()).normalized() * now
