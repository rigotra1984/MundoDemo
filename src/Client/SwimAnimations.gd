class_name SwimAnimations
## El paquete gratuito no trae animacion de nado, asi que se construye aqui moviendo los huesos:
## "nadar" (crol) y "flotar". El dia que tengas una animada a mano, basta con cambiar el nombre
## del clip en CharacterVisual.

const LIBRARY := "nado"
const KEYS := 16
const SIDES := [["l", 1.0, 0.0], ["r", -1.0, PI]]

static var _cache := {}


## Todas las copias de una clase comparten los clips.
static func add_to(player: AnimationPlayer, sk: Skeleton3D, model: String) -> void:
	if not _cache.has(model):
		var path := str(player.get_node(player.root_node).get_path_to(sk))
		var lib := AnimationLibrary.new()
		lib.add_animation("nadar", _build(sk, path, 1.15, _crawl))
		lib.add_animation("flotar", _build(sk, path, 1.8, _tread))
		_cache[model] = lib
	player.add_animation_library(LIBRARY, _cache[model])


# Espacio del modelo: +Y cabeza, +Z frente (hacia el fondo cuando va tumbado), +X su izquierda.
# dir dice hacia donde apunta un hueso; turn, cuanto gira sobre su postura.
static func _crawl(t: float, dir: Dictionary, turn: Dictionary) -> void:
	for s: Array in SIDES:
		var side: String = s[0]
		var x: float = s[1]
		var a: float = t + s[2] # el brazo da la vuelta completa: delante, abajo, atras y por fuera del agua
		var recover := maxf(0, -sin(a))
		var arm := Vector3(x * (0.25 + 0.55 * recover), cos(a), sin(a) * 0.9)
		dir["upperarm." + side] = arm
		dir["lowerarm." + side] = arm + Vector3(-x * 0.25, 0.5 * recover, 0.2)
		var kick := sin(t * 3 + s[2])
		dir["upperleg." + side] = Vector3(x * 0.12, -1, 0.35 * kick)
		dir["lowerleg." + side] = Vector3(x * 0.08, -1, 0.35 * kick - 0.3)
		dir["foot." + side] = Vector3(0, -1, 0.35)
	turn["chest"] = Quaternion(Vector3.UP, 0.28 * cos(t))
	turn["head"] = Quaternion(Vector3.RIGHT, -1.1)


static func _tread(t: float, dir: Dictionary, turn: Dictionary) -> void:
	for s: Array in SIDES:
		var side: String = s[0]
		var x: float = s[1]
		var sweep := sin(t)
		dir["upperarm." + side] = Vector3(x, -0.35 + 0.12 * cos(t), 0.45 + 0.35 * sweep)
		dir["lowerarm." + side] = Vector3(x * (0.8 - 0.5 * sweep), -0.1, 0.9)
		var pedal: float = t + s[2]
		dir["upperleg." + side] = Vector3(x * 0.2, -1, 0.35 + 0.4 * sin(pedal))
		dir["lowerleg." + side] = Vector3(x * 0.1, -1, -0.35 + 0.35 * cos(pedal))
	turn["head"] = Quaternion(Vector3.RIGHT, -0.15)


static func _build(sk: Skeleton3D, path: String, length: float, pose: Callable) -> Animation:
	var anim := Animation.new()
	anim.length = length
	anim.loop_mode = Animation.LOOP_LINEAR
	var bones := sk.get_bone_count()
	var tracks := PackedInt32Array()
	var rests: Array[Quaternion] = []
	for b in bones:
		var full := NodePath("%s:%s" % [path, sk.get_bone_name(b)])
		var r := anim.add_track(Animation.TYPE_ROTATION_3D)
		anim.track_set_path(r, full)
		tracks.append(r)
		var p := anim.add_track(Animation.TYPE_POSITION_3D)
		anim.track_set_path(p, full)
		anim.position_track_insert_key(p, 0, sk.get_bone_rest(b).origin)
		rests.append(sk.get_bone_global_rest(b).basis.get_rotation_quaternion())

	for k in KEYS + 1:
		var dir := {}
		var turn := {}
		pose.call(k * TAU / KEYS, dir, turn)
		var now: Array[Quaternion] = []
		for b in bones: # en Skeleton3D los padres van antes que los hijos
			var name := sk.get_bone_name(b)
			var parent := sk.get_bone_parent(b)
			var parent_now := Quaternion.IDENTITY if parent < 0 else now[parent]
			var parent_rest := Quaternion.IDENTITY if parent < 0 else rests[parent]
			var moved := parent_now * parent_rest.inverse() # lo que ya se movio el padre
			if dir.has(name):
				now.append(Quaternion((rests[b] * Vector3.UP).normalized(), dir[name].normalized()) * rests[b]) # el hueso apunta a lo largo de su Y
			elif turn.has(name):
				now.append(moved * turn[name] * rests[b])
			else:
				now.append(moved * rests[b])
			anim.rotation_track_insert_key(tracks[b], k * length / KEYS, (parent_now.inverse() * now[b]).normalized())
	return anim
