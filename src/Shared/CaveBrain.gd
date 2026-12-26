class_name CaveBrain
extends FightBrain
## Un compañero en el Asalto a la Cueva. Cruza las trampas como en una carrera, pelea en los nidos, recupera a quien ha
## caido y, con la araña grande, se pone detras de una columna para que choque y la empuja al pozo. No va por delante de
## las personas: si hay alguna, la sigue. Solo sabe lo que se ve; por eso sirve tambien para el cliente de las pruebas.

const PERSON := "persona"
const BOT := "bot"
const FOE := "araña"
const NEAR := 4.5       # lo que se separa de la persona a la que sigue
const AHEAD := 1.0      # lo que puede adelantarla
const LANE := CaveField.QUEEN_RADIUS + 1.2       # lo que ocupa la embestida, a cada lado

var stage := 0
var in_nests := 0
## Los demas que siguen en pie.
var mates: Array[Rival] = []
## [de quien es, donde]
var crystals := []
var broken: Array[bool] = []

var _field: CaveField
var _runner := RaceBrain.new()
var _leads := false     # no espera a nadie: es el cliente de las pruebas
var _queen: Object      # la araña grande, tal como se ve
var _lane_side := 0.0
var _wave_from := 0     # tick en que salio la onda del ultimo pisoton, o 0
var _wave_at: Vector3
var _stomping := false
var _jumps_well := 1.0
var _will_jump := false
var _place_runner := false # ha hecho otra cosa: que busque por donde seguir


## leads: va delante, como una persona.
func begin(field: CaveField, level: int, id: int, leads: bool) -> void:
	_field = field
	_skill = LEVELS[clampi(level, 0, LEVELS.size() - 1)]
	me = id
	side = BOT
	_leads = leads
	_party = 0
	_wave_from = 0
	_jumps_well = [0.7, 0.85, 0.95][clampi(level, 0, 2)]
	_prey = 0
	_threat = 0
	_noticed.clear()
	_patient = _ticks + randi_range(_skill.rest.x, _skill.rest.y)
	_rest = randi_range(_skill.rest.x, _skill.rest.y)
	_runner.start(field.track, mini(level + 1, RaceBrain.Level.HARD) as RaceBrain.Level) # aqui caerse le cuesta a otro
	_runner.on_its_own = true
	_place_runner = true


## Lo que se ve ahora. foes: cualquier cosa con los campos de Fauna.State.
func see(now: int, left: int, foes: Array, others: Array[Rival], fallen: Array, columns: Array[bool]) -> void:
	stage = now
	in_nests = left
	crystals = fallen
	broken = columns
	mates.clear()
	for o in others:
		if o.id != me:
			mates.append(o)
	rivals.clear()
	_queen = null
	for f: Object in foes:
		if f.kind == Fauna.Kind.QUEEN:
			_queen = f
			continue
		if f.act == Fauna.Act.FALL or f.position.y > _field.global_position.y + 1.5:
			continue
		var r := Rival.new()
		r.id = f.id
		r.side = FOE
		r.position = f.position
		r.yaw = f.yaw
		r.anim = PlayerMotor.Anim.CHARGE if f.act == Fauna.Act.WARN and f.kind == Fauna.Kind.CAVE_SPIDER else PlayerMotor.Anim.DOWN if f.act == Fauna.Act.FLIPPED else PlayerMotor.Anim.IDLE
		rivals.append(r)


func think(m: PlayerMotor) -> PlayerInput:
	_ticks += 1
	var input := PlayerInput.new()
	if m.held() or _party > 0 or not _field:
		_yaw = m.yaw
	input.yaw = _yaw
	if _party > 0:
		_party -= 1
		if _party == 0:
			input.emote = 1 + Emotes.index_of(PlayerMotor.Anim.CHEER)
		return input
	if m.held() or not _field:
		return input
	_rest = maxi(0, _rest - 1)
	var here := m.global_position
	if _field.stage_at(here) == CaveField.Stage.TRAPS and here.y > _field.global_position.y - 0.6:
		return _cross_traps(m, input)
	if not m.grounded: # empujado: hacia donde haya suelo
		_head(input, here, _center(here))
		if _can_use(m, Abilities.Type.BLINK) and not _safe(m, here):
			input.buttons |= PlayerInput.ABILITY
		return input
	if not _safe(m, here):
		_head(input, here, _field.around(here, _center(here), 0.7))
		if m.charge > 0:
			input.buttons |= PlayerInput.PUSH
		return input
	_jump_wave(input, m)
	if _queen and _dodges_queen(input, m) or _reacts(input, m):
		return input

	var foe := _pick(here, _center(here))
	if foe and _flat(foe.position - here).length() > (6.0 if _queen else 30.0) or foe and _field.nest_at(foe.position) != _field.nest_at(here):
		foe = null
	var dazed: bool = _queen != null and _queen.act == Fauna.Act.DAZED
	var saves := _crystal(here)
	if saves != Vector3.INF and not dazed and (not foe or _flat(foe.position - here).length() > 5):
		_travel(input, m, saves, 0.6)
	elif dazed:
		_shove_queen(input, m)
	elif foe:
		if not _attacks(input, m, foe):
			_hunt(input, m, foe)
	elif _queen:
		_hide(input, m)
	else:
		_advance(input, m)
	_watch_step(input, m)
	return input


## No andar hacia un hueco ni contra una columna.
func _watch_step(input: PlayerInput, m: PlayerMotor) -> void:
	if input.move_z == 0:
		return
	var here := m.global_position
	var step := Basis(Vector3.UP, input.yaw) * Vector3(0, 0, -input.move_z)
	if not _safe(m, here + step * 0.6) or _hazard_ahead(m, step):
		input.move_z = 0


func _center(near: Vector3) -> Vector3:
	var nest := _field.nest_at(near)
	if nest >= 0:
		var r := _field.rect_of("Nido%d" % (nest + 1))
		return Vector3(r.get_center().x, near.y, r.get_center().y)
	if _field.queen_room().has_point(Vector2(near.x, near.z)):
		# El medio es el pozo: lo seguro es el anillo que lo rodea.
		var out := _flat(near - _field.center)
		var ring := 7.0 / maxf(absf(out.x), absf(out.z)) if out.length() > 0.5 else 0.0
		return _field.center + (out * ring if ring > 0 else Vector3(0, 0, 7))
	return Vector3(_field.center.x, near.y, near.z)


func _safe(m: PlayerMotor, p: Vector3) -> bool:
	var later: int = m.bout_ticks() + _skill.ahead
	for d: Vector3 in [Vector3.ZERO, Vector3(0.45, 0, 0), Vector3(-0.45, 0, 0), Vector3(0, 0, 0.45), Vector3(0, 0, -0.45)]:
		if not _field.holds(p + d, m.bout, later):
			return false
	return true


# ---------- Ir de un sitio a otro ----------

## Como en una carrera, sin dejar atras a las personas.
func _cross_traps(m: PlayerMotor, input: PlayerInput) -> PlayerInput:
	var here := m.global_position
	if _place_runner and m.grounded:
		_place_runner = false
		_runner.pick_up(here)
	if m.grounded and _field.is_firm(here):
		var saves := _crystal(here)
		if saves != Vector3.INF and _field._floor_at(saves) == _field._floor_at(here):
			_place_runner = true
			_head(input, here, saves)
			if _flat(saves - here).length() < 0.8:
				input.move_z = 0
			return input
		if not _leads and _field.progress(here) > _farthest() + AHEAD:
			_place_runner = true
			return input
	_runner.crowd = crowd
	return _runner.think(m)


## Hasta donde ha llegado la persona que va delante, o INF si no hay ninguna.
func _farthest() -> float:
	var most := -INF
	for o in mates:
		if o.side == PERSON:
			most = maxf(most, _field.progress(o.position))
	return most if most > -INF else INF


func _travel(input: PlayerInput, m: PlayerMotor, to: Vector3, stop: float) -> void:
	var here := m.global_position
	if _flat(to - here).length() < stop:
		return
	_head(input, here, _past_columns(here, _field.way(here, to, 1.0)))


## Rodea la columna que haya en medio.
func _past_columns(here: Vector3, to: Vector3) -> Vector3:
	const ROOM := CaveField.COLUMN_RADIUS + 0.65
	var way := _flat(to - here)
	if way.length() < 0.1:
		return to
	var ahead := way.normalized()
	for c in _field.columns:
		var off := _flat(c.at - here)
		var along := off.dot(ahead)
		if along < 0 or along > way.length() or off.length() > 5:
			continue
		var across := off - ahead * along
		if across.length() < ROOM:
			var push := -across.normalized() if across.length() > 0.05 else ahead.cross(Vector3.UP)
			return c.at + push * (ROOM + 0.15)
	return to


## El cristal que le toca: el mas cercano, si no hay otro bot mas cerca. INF si ninguno.
func _crystal(here: Vector3) -> Vector3:
	var best := Vector3.INF
	var least := INF
	for c: Array in crystals:
		var far := _flat(c[1] - here).length()
		if far >= least or absf(c[1].z - here.z) > 45:
			continue
		var closer := func(o: Rival) -> bool: return o.side == BOT and _flat(o.position - c[1]).length() < far - 0.3
		if mates.any(closer):
			continue
		least = far
		best = c[1]
	return best


## Con las personas o, si va delante, hacia lo que toca.
func _advance(input: PlayerInput, m: PlayerMotor) -> void:
	var here := m.global_position
	var friend: Rival
	if not _leads:
		for o in mates:
			if o.side == PERSON and (not friend or o.position.distance_to(here) < friend.position.distance_to(here)):
				friend = o
	if friend:
		var spot := friend.position + Vector3((me % 3 - 1) * 1.5, 0, 1.5) # un poco por detras, cada uno a su lado
		if _flat(friend.position - here).length() > NEAR:
			_travel(input, m, spot if _safe(m, spot) else friend.position, 1.0)
		return
	var goal := _field.center + Vector3(0, 0, 7)
	if stage < CaveField.Stage.QUEEN and in_nests > 0:
		var r := _field.rect_of("Nido1" if rivals.any(func(f: Rival) -> bool: return _field.nest_at(f.position) == 0) else "Nido2")
		goal = Vector3(r.get_center().x, here.y, r.get_center().y)
	elif stage == CaveField.Stage.NESTS:
		goal = _field.spot(CaveField.Stage.QUEEN, 1).origin
	elif stage == CaveField.Stage.QUEEN and mates.size() < crystals.size():
		return # con tan pocos no se empieza: primero, a recuperar
	_travel(input, m, goal, 1.0)


# ---------- La araña grande ----------

## Salta la onda del pisoton cuando le va a llegar a los pies.
func _jump_wave(input: PlayerInput, m: PlayerMotor) -> void:
	var now: bool = _queen != null and _queen.act == Fauna.Act.STOMP
	if _stomping and not now and _queen:
		_wave_from = _ticks
		_wave_at = _queen.position
		_will_jump = randf() < _jumps_well
	_stomping = now
	if _wave_from == 0 or not _will_jump or not m.grounded:
		return
	var reach := (_ticks - _wave_from) * Protocol.DT * CaveField.WAVE_SPEED
	var far := _flat(m.global_position - _wave_at).length()
	if reach > far + 0.5:
		_wave_from = 0
	elif far - reach < CaveField.WAVE_SPEED * 0.2 and far < CaveField.WAVE_REACH:
		input.buttons |= PlayerInput.JUMP


## Fuera de su camino.
func _dodges_queen(input: PlayerInput, m: PlayerMotor) -> bool:
	if _queen.act != Fauna.Act.WARN and _queen.act != Fauna.Act.ATTACK:
		_lane_side = 0
		return false
	var here := m.global_position
	var way := _facing(_queen.yaw)
	var off := _flat(here - _queen.position)
	var along := off.dot(way)
	var across := off - way * along
	if along < -1 or across.length() > LANE:
		return false
	for i in _field.columns.size(): # con una columna sana delante ya esta a cubierto
		var c := _flat(_field.columns[i].at - _queen.position)
		if not broken[i] and c.dot(way) > 0 and c.dot(way) < along and (c - way * c.dot(way)).length() < 1.5:
			return false
	if _lane_side == 0:
		var right := way.cross(Vector3.UP)
		_lane_side = signf(across.dot(right)) if across.length() > 0.3 else 1.0
		if not _safe(m, here + right * _lane_side * (LANE + 0.5 - across.length())):
			_lane_side = -_lane_side
	var out := here + way.cross(Vector3.UP) * _lane_side * 3
	_head(input, here, out)
	if _queen.act == Fauna.Act.ATTACK and along < 9 and m.dodge_wait == 0 and m.slow == 0 and _safe(m, here + _flat(out - here).normalized() * 4):
		input.buttons |= PlayerInput.DODGE
	elif not _safe(m, here + _flat(out - here).normalized() * 0.6):
		_head(input, here, here + way * 3)
		if not _safe(m, here + way * 0.6):
			input.move_z = 0
	return true


## Detras de una columna sana, para que al embestir choque.
func _hide(input: PlayerInput, m: PlayerMotor) -> void:
	var here := m.global_position
	var best := Vector3.INF
	var least := INF
	var elapsed: int = m.bout_ticks() + 240
	for i in _field.columns.size():
		if broken[i] or not _field.column_stands(i, m.bout, elapsed):
			continue
		var c := _field.columns[i].at
		var spot := c + _flat(c - _queen.position).normalized() * 1.5
		var crowd := mates.filter(func(o: Rival) -> bool: return _flat(o.position - spot).length() < 1.6).size()
		var far := _flat(spot - here).length() + crowd * 4
		if _safe(m, spot) and far < least:
			least = far
			best = spot
	if best == Vector3.INF: # no queda ninguna: lejos, y a esperar a que vuelvan
		var away := _flat(here - _queen.position)
		if away.length() < 9:
			_travel(input, m, _center(here + away.normalized() * 4), 0.5)
		return
	_travel(input, m, best, 0.35)


## Aturdida: desde el lado contrario al pozo, y a empujar.
func _shove_queen(input: PlayerInput, m: PlayerMotor) -> void:
	var here := m.global_position
	var at: Vector3 = _queen.position
	var local := _flat(at - _field.center)
	var edge := Vector3(clampf(local.x, -2.5, 2.5), 0, clampf(local.z, -2.5, 2.5))
	var out := (local - edge).normalized()
	var place := at + out * (CaveField.QUEEN_RADIUS + 0.7) + out.cross(Vector3.UP) * (me % 3 - 1) * 0.8
	if not _safe(m, place):
		place = at + out * (CaveField.QUEEN_RADIUS + 0.4)
	var way := _flat(at - here)
	if way.normalized().dot(-out) < 0.55: # aun no esta detras: la rodea
		var turn := out.cross(Vector3.UP) * signf(out.cross(Vector3.UP).dot(here - at) + 0.01)
		var by := at + (turn + out * 0.4).normalized() * (CaveField.QUEEN_RADIUS + 1.2)
		_travel(input, m, by if way.normalized().dot(-out) < -0.3 and _safe(m, by) else place, 0.3)
		return
	if way.length() > CaveField.QUEEN_RADIUS + 1.6:
		_travel(input, m, place, 0.3)
	else:
		_yaw = rotate_toward(_yaw, atan2(out.x, out.z), 9 * Protocol.DT)
		input.yaw = _yaw
		input.move_z = 1 if way.length() > CaveField.QUEEN_RADIUS + 0.9 else 0
	if _can_use(m, Abilities.Type.SPIN) and way.length() < 3.5:
		input.buttons |= PlayerInput.ABILITY
		return
	if m.push_wait > 0:
		return
	input.buttons |= PlayerInput.PUSH
	if m.charge >= PlayerMotor.CHARGE_TICKS - 5 and way.length() < CaveField.QUEEN_RADIUS + 1.7 and _facing(_yaw).dot(-out) > 0.8:
		input.buttons &= ~PlayerInput.PUSH
