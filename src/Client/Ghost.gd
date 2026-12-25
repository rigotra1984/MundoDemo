class_name Ghost
extends Node3D
## Tu mejor vuelta, grabada, corriendo contigo en la contrarreloj. Vive solo en este equipo: un archivo por
## circuito. El servidor no sabe nada, asi que no vale como prueba de ningun record.

const EVERY := 6         # ticks entre muestras: 10 por segundo
const MAX_SAMPLES := 6000 # diez minutos; una vuelta mas larga no se graba
const MAGIC := 0x534E5446 # "FTNS"
const VERSION := 1
const HEADER := 18
const SAMPLE := 15
const TINT := Color(0.55, 0.8, 1, 0.33)

## Una vuelta: posiciones respecto al circuito, porque su mapa no siempre se pone en el mismo sitio.
class Lap:
	var ticks := 0
	var positions := PackedVector3Array()
	var yaws := PackedFloat32Array()
	var anims := PackedByteArray()

	func add(at: Vector3, yaw: float, anim: int) -> void:
		positions.append(at)
		yaws.append(yaw)
		anims.append(anim)

var _folder: String
var _track: RaceTrack
var _best: Lap
var _now: Lap
var _visual: CharacterVisual
var _look: CharacterData


func _init(folder: String) -> void:
	_folder = folder.path_join("fantasmas")
	visible = false


## Empieza una contrarreloj: carga la mejor vuelta, si la hay, y se prepara para grabar.
func start(track: RaceTrack, look: CharacterData) -> void:
	_track = track
	_now = Lap.new()
	_best = read(_file(track), track.fingerprint())
	visible = false
	if _best and Platform.draws and look != _look:
		_look = look
		if not _visual:
			_visual = CharacterVisual.new()
			_visual.audible = false
			add_child(_visual)
		_visual.apply(look)
		var veil := StandardMaterial3D.new()
		veil.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		veil.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		veil.albedo_color = TINT
		for mesh: MeshInstance3D in _visual.find_children("*", "MeshInstance3D", true, false):
			mesh.material_override = veil
			mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func stop() -> void:
	_now = null
	_best = null
	visible = false


## Llamar una vez por tick mientras se corre. elapsed: ticks desde la salida.
func record(motor: PlayerMotor, elapsed: int) -> void:
	if _now and elapsed >= 0 and elapsed % EVERY == 0 and _now.positions.size() <= MAX_SAMPLES:
		_now.add(motor.global_position - _track.global_position, motor.yaw, motor.anim)


## Has llegado. Si es la mejor vuelta de este equipo, se guarda.
func finish(ticks: int) -> void:
	if _now and _now.positions.size() in range(2, MAX_SAMPLES + 1) and (not _best or ticks < _best.ticks):
		_now.ticks = ticks
		write(_file(_track), _track.fingerprint(), _now)
	stop()


## Llamar una vez por fotograma, con los ticks transcurridos (pueden ir a medias).
func draw(elapsed: float, delta: float) -> void:
	visible = _best != null and _visual != null and elapsed >= 0 and elapsed <= _best.ticks
	if not visible:
		return
	var f := elapsed / EVERY
	var i := mini(int(f), _best.positions.size() - 1)
	var j := mini(i + 1, _best.positions.size() - 1)
	var a := _best.positions[i]
	var b := _best.positions[j]
	f = clampf(f - i, 0, 1)
	if a.distance_to(b) > 4:
		f = 0 # volvio a un punto de control: salta, no patina
	global_position = _track.global_position + a.lerp(b, f)
	_visual.rotation.y = lerp_angle(_best.yaws[i], _best.yaws[j], f)
	_visual.play(_best.anims[i])
	_visual.animate(delta)
	_visual.update_tilt((b.y - a.y) * Protocol.TICK_RATE / EVERY, delta)


func _file(track: RaceTrack) -> String:
	return _folder.path_join(track.id.validate_filename() + ".bin")


static func write(path: String, fingerprint: int, lap: Lap) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var file := FileAccess.open(path, FileAccess.WRITE)
	if not file:
		return # sin permiso de escritura se juega sin fantasma
	file.store_32(MAGIC)
	file.store_16(VERSION)
	file.store_32(fingerprint)
	file.store_32(lap.ticks)
	file.store_32(lap.positions.size())
	for i in lap.positions.size():
		file.store_float(lap.positions[i].x)
		file.store_float(lap.positions[i].y)
		file.store_float(lap.positions[i].z)
		file.store_half(lap.yaws[i])
		file.store_8(lap.anims[i])


## La vuelta guardada, o null si no hay, esta dañada o es de otra version del circuito.
static func read(path: String, fingerprint: int) -> Lap:
	var file := FileAccess.open(path, FileAccess.READ) if FileAccess.file_exists(path) else null
	if not file or file.get_length() < HEADER:
		return null
	if file.get_32() != MAGIC or file.get_16() != VERSION or file.get_32() != fingerprint:
		return null
	var lap := Lap.new()
	lap.ticks = file.get_32()
	var count := file.get_32()
	if count < 2 or count > MAX_SAMPLES or file.get_length() != HEADER + count * SAMPLE:
		return null
	for i in count:
		var at := Vector3(file.get_float(), file.get_float(), file.get_float())
		var yaw := file.get_half()
		var anim := file.get_8()
		if not at.is_finite() or not is_finite(yaw) or anim >= PlayerMotor.Anim.size():
			return null
		lap.add(at, yaw, anim)
	return lap
