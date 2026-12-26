class_name HenBrain
extends FightBrain
## Juega al Gran Gallinero: arrea las gallinas sueltas, roba las del otro corral o defiende el suyo. Para pelear usa
## lo mismo que en la arena. Como los demas, solo decide teclas y solo sabe lo que se ve en pantalla.

enum Role { HERD, STEAL, GUARD }

## Lo que se ve de una gallina.
class Hen:
	var id := 0
	var kind := 0
	var at: Vector3
	var pen := 0
	var holder := 0

const LOOK_EVERY := 45      # ticks entre pensar en una gallina y volver a pensarlo
const DRIVE_RANGE := 12.0   # tan cerca de su entrada merece la pena arrearla en vez de llevarla
const DRIVE_PATIENCE := 240 # arreando sin conseguirlo: la coge
const TAP_RANGE := 1.25
const GUARD_RANGE := 9.0    # un defensor sale a por quien se acerque tanto a su entrada
const CHASE_RANGE := 14.0   # ...o a por quien se lleve una, algo mas lejos
const DUEL := 200
const TRUCE := 220
const STUCK := 16

var role := Role.HERD
var team := 1
var mates: Array[Rival] = []
var hens: Array[Hen] = []
var taken := {}             # las que persiguen sus compañeros, para no ir todos a la misma
var wanted := -1            # la que persigue

var _yard: HenYard
var _look := 0
var _driving := 0
var _still := 0
var _duel := 0
var _truce := 0
var _here: Vector3
var _post: Vector3
var _drop_at: Vector3       # en que punto de su corral la suelta


func enlist(yard: HenYard, level: int, id: int, own_team: int) -> void:
	start(null, level, id, Arena.TEAM_NAMES[own_team])
	_yard = yard
	team = own_team
	wanted = -1
	_look = 0
	_driving = 0
	_duel = 0
	_truce = 0
	_post = Vector3(HenYard.outward(team) * randf_range(1, 3), 0, randf_range(-3, 3))
	_choose_drop()


func _choose_drop() -> void:
	_drop_at = _yard.pen_center(team) + Vector3(randf_range(-1.5, 2.5) * HenYard.outward(team), 0, randf_range(-2.5, 2.5))


## Aqui no se cae nadie: cualquier direccion es buena para empujar.
func _center(_near: Vector3) -> Vector3:
	return _here


func _safe(_m: PlayerMotor, _p: Vector3) -> bool:
	return true


func think(m: PlayerMotor) -> PlayerInput:
	_ticks += 1
	_here = m.global_position
	var input := PlayerInput.new()
	if m.held() or _party > 0:
		_yaw = m.yaw
	input.yaw = _yaw
	if _party > 0:
		_party -= 1
		if _party == 0:
			input.emote = 1 + Emotes.index_of(PlayerMotor.Anim.CHEER)
		return input
	if m.held() or not _yard:
		return input
	_rest = maxi(0, _rest - 1)
	_truce = maxi(0, _truce - 1)
	if m.grounded and _reacts(input, m):
		return input
	if m.full_hands:
		_bring(input, m)
		return input
	var foe := _enemy()
	if foe and m.grounded:
		_duel += 1
		if _duel > DUEL:
			_duel = 0
			_truce = TRUCE
		if not _attacks(input, m, foe):
			if _here.distance_to(foe.position) > THREAT_RANGE: # puede haber una valla en medio
				_travel(input, m, foe.position)
			else:
				_hunt(input, m, foe)
				_unstick(input, m)
		return input
	_duel = maxi(0, _duel - 2)
	var hen := _choose()
	if hen:
		_chase(input, m, hen)
	else:
		_travel(input, m, _yard.mouth(team) + _post)
	return input


func _carries(id: int) -> bool:
	return hens.any(func(h: Hen) -> bool: return h.holder == id)


## Con quien merece la pena pelearse ahora, o null.
func _enemy() -> Rival:
	var door := _yard.mouth(team)
	var best: Rival
	var nearest := INF
	for r in rivals:
		if r.id == me or r.side == side or absf(r.position.y - _here.y) > 1.3:
			continue
		var far := _here.distance_to(r.position)
		var reach := 0.0
		if _carries(r.id):
			reach = CHASE_RANGE if role == Role.GUARD else 5.0
			far *= 0.5
		elif _truce > 0:
			continue
		elif role == Role.GUARD and (door.distance_to(r.position) < GUARD_RANGE or _yard.pen_at(r.position) == team):
			reach = GUARD_RANGE
		if far < reach and far < nearest:
			nearest = far
			best = r
	return best


## La gallina a por la que va. No cambia de idea a cada tick.
func _choose() -> Hen:
	_look -= 1
	var best: Hen
	var score := INF
	var home := _yard.mouth(team)
	for h in hens:
		if h.holder != 0 or h.pen == team:
			continue
		if h.id == wanted and _look > 0:
			return h
		var s := _here.distance_to(h.at) + 0.4 * home.distance_to(h.at)
		if h.kind == Fauna.Kind.ROOSTER:
			s -= 7 # vale por tres
		if taken.has(h.id):
			s += 30
		if h.pen != 0 and role == Role.STEAL:
			s -= 40
		elif h.pen != 0:
			s += 25
		if role == Role.GUARD: # solo las que pasen por delante
			if h.pen != 0 or home.distance_to(h.at) > GUARD_RANGE:
				continue
		if s < score:
			score = s
			best = h
	if best and best.id != wanted:
		_driving = 0
	wanted = best.id if best else -1
	_look = LOOK_EVERY + randi() % 30
	return best


func _chase(input: PlayerInput, m: PlayerMotor, hen: Hen) -> void:
	var home := _yard.mouth(team)
	var way := _flat(hen.at - _here)
	if hen.pen == 0 and hen.kind != Fauna.Kind.ROOSTER and home.distance_to(hen.at) < DRIVE_RANGE and _driving < DRIVE_PATIENCE and (hen.at - home).x * HenYard.outward(team) > 0:
		_driving += 1
		# Por detras, hacia la entrada. Ella hace el resto.
		var push := _flat(home - hen.at).normalized()
		if way.normalized().dot(push) > 0.6:
			_travel(input, m, hen.at - push * 0.9)
			if way.length() < 2:
				input.buttons |= PlayerInput.WALK
		else:
			var aside := push.cross(Vector3.UP) * (1.0 if push.cross(Vector3.UP).dot(way) < 0 else -1.0)
			_travel(input, m, hen.at - push * 3 + aside * 1.5)
		return
	if way.length() < TAP_RANGE and absf(hen.at.y - _here.y) < 1.2:
		_yaw = rotate_toward(_yaw, atan2(-way.x, -way.z), 9 * Protocol.DT)
		input.yaw = _yaw
		input.move_z = 1 if way.length() > 0.7 else 0
		if m.push_wait == 0 and _rest == 0 and m.charge == 0 and _facing(_yaw).dot(way.normalized()) > 0.85:
			input.buttons |= PlayerInput.PUSH # un toque: al tick siguiente ya no esta pulsado
			_rest = randi_range(_skill.rest.x, _skill.rest.y)
		return
	_travel(input, m, hen.at)


## A su corral, y dentro la suelta.
func _bring(input: PlayerInput, m: PlayerMotor) -> void:
	wanted = -1
	_travel(input, m, _drop_at)
	if _yard.pen_at(_here, -1.5) == team and _flat(_drop_at - _here).length() < 2.5 and m.grounded:
		input.buttons |= PlayerInput.DOWN
		_choose_drop()


func _travel(input: PlayerInput, m: PlayerMotor, goal: Vector3) -> void:
	if _flat(goal - _here).length() < 0.5:
		return
	var way := _flat(_yard.steer(_here, _yard.way(_here, goal)) - _here)
	_yaw = rotate_toward(_yaw, atan2(-way.x, -way.z), 9 * Protocol.DT)
	input.yaw = _yaw
	input.move_z = 1 if absf(angle_difference(_yaw, atan2(-way.x, -way.z))) < 1.0 else 0
	if input.move_z != 0 and _trap_ahead(_here, _facing(_yaw)):
		input.move_x = 1 if (_ticks / 40) % 2 else -1
	if input.move_z != 0 and _hazard_ahead(m, _facing(_yaw)):
		input.move_z = 0
	_unstick(input, m)


## Contra una valla o una caja: la salta y, si no basta, se aparta.
func _unstick(input: PlayerInput, m: PlayerMotor) -> void:
	_still = _still + 1 if input.move_z != 0 and Vector2(m.velocity.x, m.velocity.z).length() < 1 and m.stun == 0 and m.lift == 0 else maxi(0, _still - 1)
	if _still > STUCK:
		if _still % 30 < 4:
			input.buttons |= PlayerInput.JUMP
		if _still > 60:
			input.move_x = 1 if (_still / 80) % 2 else -1
