class_name DominionBrain
extends FightBrain
## Juega a Dominio: va a la zona que le toca, se planta dentro y echa a quien entre. Para pelear usa lo mismo que en
## la arena, sin salirse de la zona. A cual va se lo dice DominionMode, que reparte a todo el equipo a la vez. Como los
## demas, solo decide teclas y solo sabe lo que se ve en pantalla.

const DUEL := 240      # lo que aguanta una pelea por el camino...
const TRUCE := 200     # ...y lo que tarda en buscar otra
const ON_THE_WAY := 3.2 # a cuanto se para con alguien si aun no ha llegado
const LEASH := 1.5     # lo que sale de la zona persiguiendo a alguien
const LOOK_EVERY := 12
const STUCK := 25
const MIND := 4 * Protocol.TICK_RATE # yendo por su cuenta, cada cuanto cambia de idea

var team := 1
var zone := -1:        # a la que va
	set(value):
		if value != zone:
			_post = Vector2.from_angle(randf() * TAU) * randf_range(0.5, 3.0)
			_look = 0
		zone = value
var mates: Array[Rival] = []
var status: Array[ControlZone.Status] = [] # como esta cada zona

var _field: DominionField
var _post: Vector2     # donde se planta, desde el centro de su zona
var _step_to: Vector3
var _look := 0
var _still := 0
var _duel := 0
var _truce := 0
var _mind := 0


func enlist(field: DominionField, level: int, id: int, own_team: int) -> void:
	start(null, level, id, Arena.TEAM_NAMES[own_team])
	_field = field
	team = own_team
	_look = 0
	_duel = 0
	_truce = 0
	_still = 0


func _center(near: Vector3) -> Vector3:
	return _field.inland(near)


func _safe(_m: PlayerMotor, p: Vector3) -> bool:
	return _field.is_firm(p, 0.6)


func think(m: PlayerMotor) -> PlayerInput:
	_ticks += 1
	var input := PlayerInput.new()
	if m.held() or _party > 0:
		_yaw = m.yaw
	input.yaw = _yaw
	if _party > 0:
		_party -= 1
		if _party == 0:
			input.emote = 1 + Emotes.index_of(PlayerMotor.Anim.CHEER)
		return input
	if m.held() or not _field or zone < 0 or m.swimming:
		return input
	var here := m.global_position
	if not m.grounded: # empujado: a tierra firme
		if not _field.is_firm(here, 0.6):
			_head(input, here, _center(here))
			if _can_use(m, Abilities.Type.BLINK):
				input.buttons |= PlayerInput.ABILITY
		else:
			input.move_z = 1
		return input
	_rest = maxi(0, _rest - 1)
	_truce = maxi(0, _truce - 1)
	if not _field.is_firm(here, 0.5):
		_head(input, here, _center(here))
		if m.charge > 0:
			input.buttons |= PlayerInput.PUSH
		return input
	if _reacts(input, m):
		return input
	var inside := _field.zones[zone].contains(here)
	var foe := _enemy(here, inside)
	if not foe:
		_duel = maxi(0, _duel - 2)
		_travel(input, m)
		return input
	_duel += 1
	if _duel > DUEL and not inside:
		_duel = 0
		_truce = TRUCE
	if _attacks(input, m, foe):
		return input
	_hunt(input, m, foe)
	_keep_in(input, here, inside)
	return input


## Con quien merece la pena pelearse ahora, o null: dentro, con quien estorbe; de camino, solo si le cierra el paso.
func _enemy(here: Vector3, inside: bool) -> Rival:
	var home := _field.zones[zone]
	var best: Rival
	var nearest := INF
	for r in rivals:
		if r.id == me or r.side == side or absf(r.position.y - here.y) > 1.6 or not _field.is_firm(r.position):
			continue
		var far := _flat(r.position - here).length()
		if inside:
			if _flat(r.position - home.global_position).length() > home.radius + LEASH:
				continue
		elif far > ON_THE_WAY or _truce > 0:
			continue
		if far < nearest:
			nearest = far
			best = r
	return best


## Peleando no se sale de la zona, ni pisa donde no hay suelo.
func _keep_in(input: PlayerInput, here: Vector3, inside: bool) -> void:
	if input.move_z == 0 and input.move_x == 0:
		return
	var step := Basis(Vector3.UP, input.yaw) * Vector3(input.move_x, 0, -input.move_z).normalized() * 0.8
	var home := _field.zones[zone]
	var out := _flat(here + step - home.global_position).length()
	if not _field.is_firm(here + step, 0.4) or inside and out > home.radius - 0.3 and out > _flat(here - home.global_position).length():
		input.move_z = 0
		input.move_x = 0
	elif _trap_ahead(here, step):
		input.move_x = 1 if (_ticks / 40) % 2 else -1
		input.move_z = 0


func _travel(input: PlayerInput, m: PlayerMotor) -> void:
	var here := m.global_position
	var goal := _field.zones[zone].global_position + Vector3(_post.x, 0, _post.y)
	_look -= 1
	if _look <= 0:
		_look = LOOK_EVERY + randi() % 6
		_step_to = _field.route(here, goal)[0]
	var way := _flat(_step_to - here)
	if _flat(goal - here).length() < 0.6:
		_still = 0
		return # en su puesto
	_yaw = rotate_toward(_yaw, atan2(-way.x, -way.z), 9 * Protocol.DT)
	input.yaw = _yaw
	input.move_z = 1 if absf(angle_difference(_yaw, atan2(-way.x, -way.z))) < 1.0 else 0
	var step := _facing(_yaw)
	if input.move_z != 0 and not _field.is_firm(here + step * 0.8):
		input.move_z = 0 # aun esta girando, y ahi no hay suelo
	elif input.move_z != 0 and _trap_ahead(here, step):
		input.move_x = 1 if (_ticks / 40) % 2 else -1
	if input.move_z != 0 and _hazard_ahead(m, step):
		input.move_z = 0
	# Atascado contra una columna: salta y se aparta.
	_still = _still + 1 if input.move_z != 0 and _flat(m.velocity).length() < 1.2 and m.stun == 0 else maxi(0, _still - 1)
	if _still > STUCK:
		if _still % 40 < 4:
			input.buttons |= PlayerInput.JUMP
		if _still > 50:
			var aside := 1 if (_still / 70) % 2 else -1
			if _field.is_firm(here + Basis(Vector3.UP, _yaw) * Vector3(aside, 0, 0), 0.4):
				input.move_x = aside


## Sin nadie que reparta (el cliente de las pruebas): a la mas cercana que no sea suya.
func choose_alone(here: Vector3) -> void:
	_mind -= 1
	if _mind > 0 and zone >= 0 and status[zone].owner != team:
		return
	_mind = MIND
	var nearest := INF
	var best := 1
	for i in status.size():
		var far: float = _field.route(here, _field.zones[i].global_position)[1]
		if status[i].owner != team and far < nearest:
			nearest = far
			best = i
	zone = best
