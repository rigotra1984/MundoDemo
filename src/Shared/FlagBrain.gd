class_name FlagBrain
extends FightBrain
## Juega a la Guerra de Banderas: cruza por una de las tres rutas, roba, defiende y escolta. Para pelear usa lo
## mismo que en la arena. Como los demas, solo decide teclas y solo sabe lo que se ve en pantalla.

enum Role { ATTACK, DEFEND, ESCORT }

## Lo que se sabe de una bandera. La posicion [1] es la azul y la [2], la roja.
class Flag:
	var state := FlagField.FlagState.HOME
	var at: Vector3
	var carrier := 0

const LOOK_EVERY := 14      # ticks entre un repaso al camino y el siguiente
const DUEL := 240           # lo que aguanta una pelea que no va a ningun sitio...
const TRUCE := 200          # ...y lo que tarda en buscar otra
const GUARD_RANGE := 16.0   # un defensor sale a por quien se acerque tanto a su bandera
const STUCK := 25

var role := Role.ATTACK
var leader := 0             # a quien escolta
var team := 1
var mates: Array[Rival] = []
var flags: Array[Flag] = [Flag.new(), Flag.new(), Flag.new()]

var _field: FlagField
var _prefer := -1
var _step_to: Vector3
var _look := 0
var _still := 0
var _duel := 0
var _truce := 0
var _was_carrying := false
var _post: Vector3          # desde donde vigila


func enlist(field: FlagField, level: int, id: int, own_team: int) -> void:
	start(null, level, id, Arena.TEAM_NAMES[own_team])
	_field = field
	team = own_team
	_prefer = -1
	again()


## Acaba de aparecer en su base: otra vez a empezar, y quiza por otro camino.
func again() -> void:
	_choose_route()
	_look = 0
	_duel = 0
	_truce = 0
	_post = Vector3(randf_range(5, 11), 0, randf_range(-6, 6))


func _choose_route() -> void:
	var before := _prefer
	_prefer = [FlagField.Zone.BRIDGE, FlagField.Zone.BRIDGE, FlagField.Zone.CAVE, FlagField.Zone.WATER].pick_random()
	if _prefer == before and randf() < 0.5:
		_choose_route()


func _center(near: Vector3) -> Vector3:
	return _field.inland(near)


func _safe(_m: PlayerMotor, p: Vector3) -> bool:
	return _field.is_dry(p)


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
	if m.held() or not _field:
		_look = 0
		return input
	if m.carrying and not _was_carrying: # la vuelta, por donde le parezca
		_choose_route()
	_was_carrying = m.carrying
	_rest = maxi(0, _rest - 1)
	_truce = maxi(0, _truce - 1)

	var here := m.global_position
	var dry := m.grounded and not m.swimming and _field.is_dry(here)
	if dry and _reacts(input, m):
		return input
	var goal := _goal(m)
	var foe := _enemy(m, goal) if dry else null
	if foe:
		_duel += 1
		if _duel > DUEL:
			_duel = 0
			_truce = TRUCE
		if not m.carrying and _attacks(input, m, foe):
			return input
		_hunt(input, m, foe)
		if foe.id == _carrier_of(team) and m.charge > 0 and m.charge < PlayerMotor.CHARGE_TICKS * 0.65:
			input.buttons |= PlayerInput.PUSH # de un toque no la suelta
		if input.move_z != 0 and not _field.is_dry(here + Basis(Vector3.UP, input.yaw) * Vector3(0, 0, -0.8)):
			input.move_z = 0
		return input
	_duel = maxi(0, _duel - 2)
	_travel(input, m, goal)
	return input


func _carrier_of(flag_team: int) -> int:
	return flags[flag_team].carrier if flags[flag_team].state == FlagField.FlagState.CARRIED else 0


## A donde quiere ir.
func _goal(m: PlayerMotor) -> Vector3:
	const F := FlagField.FlagState
	var here := m.global_position
	var own := flags[team]
	var prize := flags[FlagField.rival_of(team)]
	var home := _field.stand(team)
	var inward := signf(_field.global_position.x - home.x) # hacia el rio
	if m.carrying:
		# Sin la propia en casa no se puntua: a esperar al fondo de la base.
		return home if own.state != F.CARRIED else home + Vector3(-inward * 14, 0, _post.z)
	# La propia, si esta tirada cerca o le toca a el.
	if own.state == F.DOWN and (role == Role.DEFEND or here.distance_to(own.at) < 25):
		return own.at
	if prize.state == F.DOWN and here.distance_to(prize.at) < (12.0 if role == Role.DEFEND else 60.0):
		return prize.at
	if own.state == F.CARRIED and (role != Role.ESCORT or here.distance_to(own.at) < 15):
		if role == Role.DEFEND or prize.state == F.CARRIED or here.distance_to(own.at) < 20:
			return own.at
	match role:
		Role.DEFEND:
			return home + Vector3(inward * _post.x, 0, _post.z)
		Role.ESCORT:
			for mate in mates:
				if mate.id == leader:
					var after := _flat(here - mate.position)
					return mate.position + (after.normalized() * 2.2 if after.length() > 0.5 else Vector3.ZERO)
	if prize.state == F.CARRIED: # ya la lleva otro: a por quien estorbe, delante de su base
		return _field.stand(FlagField.rival_of(team)) + Vector3(inward * -14, 0, _post.z)
	return prize.at


## Con quien merece la pena pelearse ahora, o null.
func _enemy(m: PlayerMotor, goal: Vector3) -> Rival:
	var here := m.global_position
	var thief := _carrier_of(team)
	var best: Rival
	var nearest := INF
	for r in rivals:
		var far := here.distance_to(r.position)
		if r.id == me or r.side == side or absf(r.position.y - here.y) > 1.6 or not _field.is_dry(r.position):
			continue
		var reach := 3.2
		if r.id == thief:
			reach = 5.0
			far *= 0.4
		elif _truce > 0:
			continue
		elif m.carrying:
			reach = 1.8 # solo si le cierra el paso
			if _flat(goal - here).dot(_flat(r.position - here)) < 0:
				continue
		elif role == Role.DEFEND:
			reach = GUARD_RANGE if _field.stand(team).distance_to(r.position) < GUARD_RANGE else 4.0
		elif role == Role.ESCORT:
			reach = 6.0
		if far < reach and far < nearest:
			nearest = far
			best = r
	return best


func _travel(input: PlayerInput, m: PlayerMotor, goal: Vector3) -> void:
	var here := m.global_position
	_look -= 1
	if _look <= 0:
		_look = LOOK_EVERY + randi() % 6
		_step_to = _field.way(here, goal, _prefer)
	var way := _step_to - here
	var flat := _flat(way)
	if flat.length() < 0.5 and (not m.swimming or absf(way.y) < 0.8) and _flat(goal - here).length() < 0.8:
		return # en su puesto
	_yaw = rotate_toward(_yaw, atan2(-flat.x, -flat.z), 9 * Protocol.DT)
	input.yaw = _yaw
	input.move_z = 1 if absf(angle_difference(_yaw, atan2(-flat.x, -flat.z))) < 1.2 or m.swimming else 0
	if m.swimming:
		if way.y < -1:
			input.buttons |= PlayerInput.DOWN
		elif way.y > 1 or flat.length() < 6 and way.y > 0.3:
			input.buttons |= PlayerInput.JUMP
	elif input.move_z != 0:
		var step := Basis(Vector3.UP, _yaw) * Vector3.FORWARD
		if _trap_ahead(here, step):
			input.move_x = 1 if (_ticks / 40) % 2 else -1
		if _hazard_ahead(m, step):
			input.move_z = 0
	# Atascado contra algo: salta y se aparta.
	_still = _still + 1 if input.move_z != 0 and m.velocity.length() < 1.2 and m.stun == 0 else 0
	if _still > STUCK:
		if _still % 40 < 4:
			input.buttons |= PlayerInput.JUMP
		if _still > 70:
			input.move_x = 1 if (_still / 90) % 2 else -1
