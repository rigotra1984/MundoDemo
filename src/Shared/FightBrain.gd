class_name FightBrain
extends BotBrain
## Pelea en una Arena: se aparta de lo que se hunde, busca rivales cerca del borde, los empuja hacia fuera y
## esquiva a veces. Cada clase usa ademas su habilidad. Decide teclas, como una persona, y solo sabe de los demas lo que se ve: por eso sirve igual
## para los bots del servidor y para el cliente automatico de las pruebas.

## Lo que se ve de otro luchador.
class Rival:
	var id := 0
	var side := ""
	var position: Vector3
	var yaw := 0.0
	var anim := 0

	static func of(who: int, on_side: String, m: PlayerMotor) -> Rival:
		var r := Rival.new()
		r.id = who
		r.side = on_side
		r.position = m.global_position
		r.yaw = m.yaw
		r.anim = m.anim
		return r

## react: ticks que tarda en ver venir un golpe; dodge: probabilidad de esquivarlo; charge: de cargar el suyo;
## aim: cuanto tiene que apuntar hacia fuera para soltarlo (coseno); rest: ticks de pausa entre ataques;
## ahead: ticks de antelacion con los que se fia del suelo.
const LEVELS := [
	{react = Vector2i(24, 45), dodge = 0.15, charge = 0.15, aim = -0.5, rest = Vector2i(50, 130), ahead = 45},
	{react = Vector2i(14, 30), dodge = 0.4, charge = 0.35, aim = 0.0, rest = Vector2i(20, 70), ahead = 60},
	{react = Vector2i(8, 18), dodge = 0.7, charge = 0.5, aim = 0.35, rest = Vector2i(5, 30), ahead = 80},
]
const STRIKE_RANGE := 1.7
const THREAT_RANGE := 3.4
const EDGE := 1.1      # margen que deja hasta donde ya no hay suelo
const PATIENCE := 150  # ticks rondando sin poder empujar hacia fuera: empuja como sea

var me := 0
var side := ""
var rivals: Array[Rival] = []
var traps: Array[Snapshot.Trap] = [] # las que ve

var _arena: Arena
var _skill: Dictionary = LEVELS[1]
var _prey := 0
var _look_again := 0
var _rest := 0
var _hunting := 0
var _full := false   # este golpe lo carga
var _threat := 0     # quien le amenaza
var _alarm := 0      # ticks hasta reaccionar
var _party := 0
var _patient := 0    # hasta este tick no vuelve a pensar en la habilidad
var _limping := 0    # a quien ha visto pisar un cepo, y hasta cuando cojea
var _limps_until := 0
var _noticed := {}   # trampa -> si se ha dado cuenta de que esta ahi


func start(arena: Arena, level: int, id: int, own_side: String) -> void:
	_arena = arena
	_skill = LEVELS[clampi(level, 0, LEVELS.size() - 1)]
	me = id
	side = own_side
	_prey = 0
	_look_again = 0
	_threat = 0
	_hunting = 0
	_party = 0
	_noticed.clear()
	_limping = 0
	_patient = _ticks + randi_range(_skill.rest.x, _skill.rest.y)
	_rest = randi_range(_skill.rest.x, _skill.rest.y)


func celebrate() -> void:
	_party = randi_range(20, 70)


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
	if m.held() or not _arena or m.swimming:
		return input
	var here := m.global_position
	var center := _arena.global_position
	if not m.grounded: # empujado o cayendo: hacia el centro
		_head(input, here, center)
		if _can_use(m, Abilities.Type.BLINK) and not _safe(m, here):
			input.buttons |= PlayerInput.ABILITY
		return input
	_rest = maxi(0, _rest - 1)

	# Primero, no caerse.
	if not _safe(m, here):
		_head(input, here, center)
		if m.charge > 0:
			input.buttons |= PlayerInput.PUSH # que no se le escape: ya lo soltara
		return input
	if _reacts(input, m):
		return input

	var foe := _pick(here, center)
	if not foe:
		if _flat(center - here).length() > 1.5:
			_head(input, here, center)
		return input
	if _attacks(input, m, foe):
		return input
	_hunt(input, m, foe)
	# Y no andar hacia un hueco.
	if input.move_z != 0:
		var step := Basis(Vector3.UP, input.yaw) * Vector3(0, 0, -input.move_z)
		if not _safe(m, here + step * 0.6):
			input.move_z = 0
		elif _trap_ahead(here, step):
			input.move_x = 1 if (_ticks / 40) % 2 else -1
			input.move_z = 0
	return input


## El sitio seguro mas cercano: lejos de donde se cae uno. Hacia fuera es donde conviene empujar.
func _center(_near: Vector3) -> Vector3:
	return _arena.global_position


## Que haya suelo aqui y alrededor, ahora y dentro de un rato.
func _safe(m: PlayerMotor, p: Vector3) -> bool:
	var later: int = m.bout_ticks() + _skill.ahead
	var out := _flat(p - _arena.global_position)
	return _arena.holds(p, m.bout, later) and (out.length() < 1 or _arena.holds(p + out.normalized() * EDGE, m.bout, later) \
			or m.bout_ticks() > 55 * Protocol.TICK_RATE) # al final ya no queda margen que guardar


func _head(input: PlayerInput, here: Vector3, to: Vector3) -> void:
	var way := _flat(to - here)
	if way.length() < 0.3:
		return
	_yaw = atan2(-way.x, -way.z)
	input.yaw = _yaw
	input.move_z = 1


## Ve venir un golpe y, si llega a tiempo, hace algo. Devuelve si este tick ya esta decidido.
func _reacts(input: PlayerInput, m: PlayerMotor) -> bool:
	var here := m.global_position
	if _threat == 0:
		for r in rivals:
			if r.side != side and _threatens(r, here):
				_threat = r.id
				_alarm = randi_range(_skill.react.x, _skill.react.y)
				if randf() > _skill.dodge:
					_alarm = -90 # no lo ve venir: ni lo intenta en un rato
				break
		return false
	if _alarm < 0:
		_alarm += 1
		if _alarm == 0:
			_threat = 0
		return false
	_alarm -= 1
	if _alarm > 0:
		return false
	var from := _threat
	_threat = 0
	for r in rivals:
		if r.id == from:
			return m.grounded and _counter(input, m, r)
	return false


static func _threatens(r: Rival, here: Vector3) -> bool:
	var way := _flat(here - r.position)
	match r.anim:
		PlayerMotor.Anim.SPIN_UP:
			return way.length() < Abilities.SPIN_REACH + 0.5
		PlayerMotor.Anim.CHARGE, PlayerMotor.Anim.TRIP:
			return way.length() < THREAT_RANGE and _facing(r.yaw).dot(way.normalized()) > 0.6
	return false


func _counter(input: PlayerInput, m: PlayerMotor, r: Rival) -> bool:
	var here := m.global_position
	if r.anim == PlayerMotor.Anim.TRIP:
		input.buttons |= PlayerInput.JUMP
		return true
	if _can_use(m, Abilities.Type.GUARD):
		_head(input, here, r.position)
		input.move_z = 0
		input.buttons |= PlayerInput.ABILITY
		return true
	if _can_use(m, Abilities.Type.BLINK):
		var past := _flat(r.position - here).normalized() * Abilities.BLINK_FAR
		_head(input, here, here + past if _safe(m, here + past) else _center(here))
		input.buttons |= PlayerInput.ABILITY
		return true
	if m.dodge_wait > 0 or m.slow > 0:
		return false
	# De lado, por donde haya suelo.
	var across := Vector3.UP.cross(_flat(here - r.position).normalized())
	if across.dot(_center(here) - here) < 0:
		across = -across
	if not _safe(m, here + across * 4):
		return false
	_head(input, here, here + across * 4)
	input.buttons |= PlayerInput.DODGE
	return true


func _can_use(m: PlayerMotor, type: Abilities.Type) -> bool:
	return Abilities.of(m.kind).type == type and m.ability_wait == 0 and m.ability == 0 and m.stun == 0 and m.slow == 0


## La habilidad como ataque. El escudo no lo es: solo sale en _counter.
func _attacks(input: PlayerInput, m: PlayerMotor, foe: Rival) -> bool:
	if m.ability_wait > 0 or m.ability > 0 or m.slow > 0 or _ticks < _patient:
		return false
	var here := m.global_position
	var center := _center(here)
	var way := _flat(foe.position - here)
	var far := way.length()
	var clear := foe.anim != PlayerMotor.Anim.DODGE and not _blocks(foe, here)
	var go := false
	match Abilities.of(m.kind).type:
		Abilities.Type.SPIN: # a varios a la vez, o a uno que tenga el borde detras
			var near := rivals.filter(func(r: Rival) -> bool: return r.side != side and _flat(r.position - here).length() < 2.4).size()
			go = near > 1 or near == 1 and far < 2.4 and clear and _flat(foe.position - center).length() > _flat(here - center).length()
		Abilities.Type.TRIP:
			go = far > 1.0 and far < 3.4 and clear and foe.anim != PlayerMotor.Anim.AIR and foe.anim != PlayerMotor.Anim.DOWN \
					and _safe(m, here + way.normalized() * 4)
		Abilities.Type.BLINK: # pasar por encima de quien tiene el centro
			go = far < 4.5 and _flat(here - center).length() > _flat(foe.position - center).length() + 0.8 and _safe(m, here + way.normalized() * Abilities.BLINK_FAR)
		Abilities.Type.TRAP: # y a esperar detras
			go = far > 2.0 and far < 5.5
			if go:
				_rest = maxi(_rest, 25)
	if not go:
		return false
	_patient = _ticks + randi_range(_skill.rest.x, _skill.rest.y) # si no sale, no insistir en cada tick
	_head(input, here, foe.position)
	input.buttons |= PlayerInput.ABILITY
	return true


## Tiene el escudo alzado hacia aqui.
static func _blocks(r: Rival, here: Vector3) -> bool:
	return (r.anim == PlayerMotor.Anim.GUARD or r.anim == PlayerMotor.Anim.PARRY) and _facing(r.yaw).dot(_flat(here - r.position)) > 0


## Una trampa en el camino que si ha visto.
func _trap_ahead(here: Vector3, step: Vector3) -> bool:
	for t in traps:
		if t.own:
			continue
		if not _noticed.has(t.id):
			_noticed[t.id] = randf() < _skill.dodge * 0.6 # pasa mas desapercibida que un golpe
		var way := _flat(t.position - here)
		if _noticed[t.id] and way.length() < Abilities.TRAP_REACH + 0.7 and step.dot(way) > 0:
			return true
	return false


## Cerca y, a ser posible, con el borde detras. No cambia de idea a cada tick.
func _pick(here: Vector3, center: Vector3) -> Rival:
	_look_again -= 1
	var best: Rival
	var score := INF
	for r in rivals:
		if r.side == side or r.id == me:
			continue
		if r.id == _prey and _look_again > 0:
			return r
		var s := _flat(r.position - here).length() - 0.8 * _flat(r.position - center).length()
		if s < score:
			score = s
			best = r
	if best:
		if best.id != _prey:
			_hunting = 0
		_prey = best.id
		_look_again = randi_range(50, 110)
	return best


func _hunt(input: PlayerInput, m: PlayerMotor, foe: Rival) -> void:
	var here := m.global_position
	var out := _flat(foe.position - _center(foe.position))
	var way := _flat(foe.position - here)
	var far := way.length()
	_hunting += 1
	if foe.anim == PlayerMotor.Anim.TRAPPED:
		_limping = foe.id
		_limps_until = _ticks + Abilities.SLOW_TICKS - Abilities.SNAP_TICKS
	var helpless := foe.anim == PlayerMotor.Anim.DOWN or foe.id == _limping and _ticks < _limps_until
	if helpless:
		_rest = 0
	var blocked := _blocks(foe, here)
	var ready := m.push_wait == 0 and _rest == 0 and not blocked
	# Se coloca del lado del centro, para empujar hacia fuera. Si descansa, guarda distancia.
	var behind := foe.position - (out.normalized() if out.length() > 0.5 else way.normalized()) * (1.2 if ready else 3.2)
	if far > THREAT_RANGE or _flat(behind - here).length() > 1.4 and far > 1.0 and _hunting < PATIENCE:
		_head(input, here, behind)
	else: # ya esta: de cara a el
		_yaw = rotate_toward(_yaw, atan2(-way.x, -way.z), 9 * Protocol.DT)
		input.yaw = _yaw
		input.move_z = 1 if far > 1.2 and ready else 0
	if not ready:
		return
	if m.charge == 0:
		if far > THREAT_RANGE:
			return
		_full = helpless or randf() < _skill.charge
	input.buttons |= PlayerInput.PUSH
	var aimed := far < 0.6 or _facing(_yaw).dot(way.normalized()) > 0.85
	var outward: bool = out.length() < 1.5 or _facing(_yaw).dot(out.normalized()) > _skill.aim
	var loaded: bool = m.charge >= PlayerMotor.CHARGE_TICKS - 5 if _full else m.charge >= 6
	if m.charge > 0 and far < STRIKE_RANGE and aimed and loaded and (outward or _hunting > PATIENCE):
		input.buttons &= ~PlayerInput.PUSH
		_rest = randi_range(_skill.rest.x, _skill.rest.y)
		_hunting = 0


static func _facing(yaw: float) -> Vector3:
	return Basis(Vector3.UP, yaw) * Vector3.FORWARD


static func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0, v.z)
