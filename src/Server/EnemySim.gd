class_name EnemySim
## Las arañas de la cueva profunda: aparecer, elegir a quien, perseguir, avisar, atacar, quedar aturdidas y volver.
## No usan fisica ni PlayerMotor: solo las mueve el servidor, y nadie las predice. El suelo se lo dice CaveField.
## Todo ataque se anuncia al menos medio segundo. Ninguna tiene vida: se las vence tirandolas al vacio o, si son
## pequeñas, con otro golpe cuando estan patas arriba. De puntos de control y caidos se ocupa CaveMode.

const Kind := Fauna.Kind
const Act := Fauna.Act
const DT := Protocol.DT

enum Mood { SLEEP, DROP, CHASE, WARN, ATTACK, REST, FLIPPED, DAZED, FALL, GONE, STOMP }
## Lo que ha pasado en este tick y a CaveMode le importa. Ver happened.
enum Event { MARK, SHOVED, NEST_CLEAR, QUEEN_LANDS, PHASE, COLUMN, COLUMNS_BACK, QUEEN_DEAD }

# Araña pequeña
const SPIDER_SPEED := 3.8
const SPIDER_REACH := 3.4      # desde aqui salta
const SPIDER_WARN := 34
const SPIDER_LEAP := 14        # ticks de salto...
const SPIDER_DASH := 13.0      # ...a esta velocidad
const SPIDER_POWER := 0.1
const SPIDER_REST := 75
const SPIDER_BELLY := 270      # lo que tarda en darse la vuelta
# Tejedora
const WEAVER_SPEED := 4.4      # corriendo se la alcanza
const WEAVER_NEAR := 7.0       # mas cerca, huye
const WEAVER_FAR := 15.0
const WEAVER_WARN := 50
const WEAVER_REST := Vector2i(130, 210)
const WEB_RADIUS := CaveField.WEB_RADIUS
# Araña grande
const QUEEN_RADIUS := CaveField.QUEEN_RADIUS
const QUEEN_FEET := CaveField.QUEEN_FEET
# Lo que cambia con la fase: 1, 2 y 3. Nunca avisa menos de medio segundo.
const QUEEN_SPEED := [3.0, 3.5, 4.0]
const QUEEN_WARN := [60, 50, 42]
const QUEEN_CHARGE := [14.5, 16.0, 17.5]
const QUEEN_DAZED := [420, 380, 340]
const QUEEN_REST := [75, 60, 45]
const QUEEN_WAIT := [Vector2i(60, 120), Vector2i(50, 95), Vector2i(40, 80)] # entre un ataque y otro
const QUEEN_POWER := 0.75
const AGAIN_WARN := 36         # la segunda embestida seguida, en la ultima fase
const STOMP_NEAR := 7.5        # con alguien asi de cerca, puede dar un pisoton
const STOMP_WARN := 48
const STOMP_ODDS := [0.4, 0.5, 0.55]
const WAVE_POWER := 0.25
const RAIN_WARN := 60
const RAIN_EVERY := [0, 420, 330] # desde la segunda fase, telas del techo encima de cada uno
const QUEEN_GONE := 200        # de caer al pozo a volver a salir
const COLUMNS_BACK := 300
const YOUNG_EVERY := 780
const SAFE_HIT := 14           # un mismo golpe no cuenta dos veces

const SPIN := 7.0              # radianes por segundo

class Enemy extends Combat.Foe:
	var kind := 0
	var act := 0
	var yaw := 0.0
	var velocity: Vector3
	var mood := Mood.SLEEP
	var until := 0
	var room := 0              # nido, o 2 en la sala de la grande
	var home: Vector3
	var target: ServerPlayer
	var way: Vector3           # hacia donde ataca
	var aim: Vector3           # donde cae la tela
	var hit := {}              # a quien ha dado ya en este ataque
	var safe_until := 0
	var again := false         # ya va por la segunda embestida seguida
	var stomped := false       # lo ultimo que ha hecho es un pisoton
	var sim: EnemySim

	func can_be_hit() -> bool:
		if sim._tick < safe_until:
			return false
		if kind == Kind.QUEEN:
			return mood == Mood.DAZED
		return mood != Mood.FALL and mood != Mood.GONE and mood != Mood.DROP

	func struck(_by: ServerPlayer, blow: Combat.Blow, direction: Vector3, power: float) -> void:
		sim._struck(self, blow, direction, power)

	func snared() -> void:
		sim._snared(self)

var phase := 0          # de la araña grande: 1, 2 o 3; 0, aun no ha salido
var bout := CaveField.NORMAL_BOUT
var sunk_from := 0      # tick en que empezo a hundirse el suelo
var broken: Array[bool] = []
## [Event, datos...] de este tick.
var happened := []

var _field: CaveField
var _enemies: Array[Enemy] = []
var _standing := 1      # y cuantos de ellos siguen en pie
var _crowd := 1         # cuantos juegan
var _tick := 0
var _next_id := 1
var _nests_done := [false, false]
var _columns_at := 0
var _young_at := 0
var _rain_at := 0
var _first_phase := 1
var _webs := []          # telas que caen del techo: [donde, tick]
var _waves := []         # ondas de pisoton: [centro, tick en que salieron, a quien han dado]
# Para las pruebas.
var moods := {}


func _init(field: CaveField) -> void:
	_field = field
	broken.resize(field.columns.size())
	broken.fill(false)


## El tramo desde el principio. from: con que fase sale la araña grande.
func reset(stage: CaveField.Stage, crowd: int, from := 1) -> void:
	_first_phase = maxi(1, from)
	_enemies.clear()
	_webs.clear()
	_waves.clear()
	_crowd = clampi(crowd, 1, CaveField.MAX_PLAYERS)
	phase = 0
	bout = CaveField.NORMAL_BOUT
	broken.fill(false)
	_columns_at = 0
	_nests_done = [stage > CaveField.Stage.NESTS, stage > CaveField.Stage.NESTS]
	if stage <= CaveField.Stage.NESTS:
		_fill_nest(0, 2 + _crowd * 2, 0)
		_fill_nest(1, 1 + _crowd, [1, 2, 2, 3][_crowd - 1])


func all() -> Array[Enemy]:
	return _enemies


func foes() -> Array[Combat.Foe]:
	var list: Array[Combat.Foe] = []
	list.assign(_enemies)
	return list


## Los que se ven. El que espera a volver a salir del pozo, no.
func shown() -> Array[Enemy]:
	return _enemies.filter(func(e: Enemy) -> bool: return e.mood != Mood.GONE)


func left_in_nests() -> int:
	return _enemies.filter(func(e: Enemy) -> bool: return e.room < 2 and e.mood != Mood.FALL).size()


func queen() -> Enemy:
	for e in _enemies:
		if e.kind == Kind.QUEEN:
			return e
	return null


func column_stands(i: int) -> bool:
	return not broken[i] and _field.column_stands(i, bout, _tick - sunk_from)


# ---------- Aparecer ----------

func _fill_nest(room: int, spiders: int, weavers: int) -> void:
	var r := _field.rect_of("Nido%d" % (room + 1))
	for i in spiders + weavers:
		var e := _add(Kind.CAVE_SPIDER if i < spiders else Kind.WEAVER, room)
		var across := (i + 0.5) / (spiders + weavers) - 0.5
		var deep := 0.5 if i % 2 else 0.68 # hacia el fondo: que se las vea antes de llegar
		if e.kind == Kind.WEAVER:
			deep = 0.84
			across = (i - spiders + 0.5) / weavers - 0.5
		e.home = Vector3(r.get_center().x + across * r.size.x * 0.8, _field.global_position.y, r.end.y - r.size.y * deep)
		e.position = e.home
		e.yaw = PI


func _add(kind: int, room: int) -> Enemy:
	var e := Enemy.new()
	var used := _enemies.map(func(o: Enemy) -> int: return o.id)
	while used.has(_next_id) or _next_id == 0:
		_next_id = (_next_id + 1) % 256
	e.id = _next_id
	_next_id = (_next_id + 1) % 256
	e.sim = self
	e.kind = kind
	e.room = room
	e.radius = QUEEN_RADIUS if kind == Kind.QUEEN else 0.45
	_enemies.append(e)
	return e


## Alguien ha entrado en su sala.
func wake_queen() -> void:
	if queen():
		return
	var e := _add(Kind.QUEEN, 2)
	phase = _first_phase
	e.home = _field.center + Vector3(0, 0, -7)
	_drop_in(e, e.home, 100)


## Cae del techo; se ve la sombra antes.
func _drop_in(e: Enemy, at: Vector3, ticks: int) -> void:
	e.position = at + Vector3.UP * 14
	e.aim = at
	_enter(e, Mood.DROP, ticks)
	e.act = Act.JUMP
	happened.append([Event.MARK, CaveField.Mark.DROP, at, 0.0, ticks])


func _call_young() -> void:
	var here := _enemies.filter(func(e: Enemy) -> bool: return e.kind == Kind.CAVE_SPIDER).size()
	for i in mini(1 + _crowd / 2, 2 + _crowd - here):
		var angle := randf() * TAU
		var at := _field.center + Vector3(cos(angle), 0, sin(angle)) * 7.5
		_drop_in(_add(Kind.CAVE_SPIDER, 2), at, 70 + i * 12)


# ---------- Un tick ----------

## up: los que siguen en pie.
func step(tick: int, up: Array[ServerPlayer]) -> void:
	_tick = tick
	_standing = clampi(up.size(), 1, CaveField.MAX_PLAYERS)
	happened.clear()
	for e: Enemy in _enemies.duplicate():
		if e.mood == Mood.FALL:
			_fall(e)
			continue
		if e.mood == Mood.DROP:
			_drop(e)
			continue
		match e.kind:
			Kind.QUEEN: _queen(e, up)
			Kind.WEAVER: _weaver(e, up)
			_: _spider(e, up)
		if e.mood != Mood.GONE and e.mood != Mood.FALL and not _has_floor(e.position):
			_enter(e, Mood.FALL, 90)
			e.act = Act.FALL
	_keep_apart()
	_move_waves(up)
	_drop_webs(up)
	for room: int in [0, 1]:
		if not _nests_done[room] and not _enemies.any(func(e: Enemy) -> bool: return e.room == room and e.mood != Mood.FALL):
			_nests_done[room] = true
			happened.append([Event.NEST_CLEAR, room])
	if phase > 0:
		_watch_columns()


func _enter(e: Enemy, mood: Mood, ticks: int) -> void:
	e.mood = mood
	e.until = _tick + ticks
	moods["%d.%d" % [e.kind, mood]] = true


func _has_floor(p: Vector3, later := 0) -> bool:
	return _field.holds(p, bout, _tick - sunk_from + later)


func _drop(e: Enemy) -> void:
	var left := e.until - _tick
	e.position.y = e.aim.y + 14 * clampf(left / 40.0, 0, 1) # los ultimos dos tercios de segundo
	if left > 0:
		return
	e.position = e.aim
	e.home = e.aim
	_enter(e, Mood.REST, 40)
	if e.kind == Kind.QUEEN:
		_young_at = _tick + YOUNG_EVERY / 3
		_rain_at = _tick + 240
		happened.append([Event.QUEEN_LANDS, phase])


func _fall(e: Enemy) -> void:
	e.velocity.y -= PlayerMotor.GRAVITY * DT
	e.position += e.velocity * DT
	if _tick < e.until:
		return
	if e.kind != Kind.QUEEN:
		_enemies.erase(e)
		return
	if phase >= CaveField.PHASES:
		_enemies.erase(e)
		happened.append([Event.QUEEN_DEAD])
		return
	phase += 1
	_webs.clear()
	broken.fill(false)
	_columns_at = 0
	_enter(e, Mood.GONE, QUEEN_GONE)
	happened.append([Event.PHASE, phase])


## Empieza a hundirse el suelo. Lo llama CaveMode, que tambien tiene que decirselo a cada jugador.
func sink() -> void:
	bout = CaveField.SINK_BOUT
	sunk_from = _tick


# ---------- Araña pequeña ----------

func _spider(e: Enemy, up: Array[ServerPlayer]) -> void:
	match e.mood:
		Mood.SLEEP:
			e.act = Act.IDLE
			if _pick(e, up):
				_enter(e, Mood.CHASE, 0)
		Mood.CHASE:
			if not _pick(e, up):
				_go_home(e)
				return
			var far := _flat(e.target.motor.global_position - e.position).length()
			if far < SPIDER_REACH and _may_attack(e):
				_face(e, e.target.motor.global_position, true)
				_enter(e, Mood.WARN, SPIDER_WARN)
				e.act = Act.WARN
				return
			_walk(e, e.target.motor.global_position if far > 1.6 else e.position, SPIDER_SPEED)
		Mood.WARN:
			_stop(e)
			if e.until - _tick > 14: # el ultimo cuarto de segundo ya no corrige: es el hueco para apartarse
				_face(e, e.target.motor.global_position)
			if _tick >= e.until:
				e.way = Combat.facing(e.yaw)
				e.hit.clear()
				_enter(e, Mood.ATTACK, SPIDER_LEAP)
				e.act = Act.ATTACK
		Mood.ATTACK:
			var next := e.position + e.way * SPIDER_DASH * DT
			if _has_floor(next + e.way * 0.5, 30):
				e.position = next
			_bump(e, up, 0.95, SPIDER_POWER)
			if _tick >= e.until and e.mood == Mood.ATTACK:
				_enter(e, Mood.REST, SPIDER_REST + randi() % 40)
		Mood.REST:
			_stop(e)
			e.act = Act.IDLE
			if _tick >= e.until:
				_enter(e, Mood.CHASE, 0)
		Mood.FLIPPED:
			_slide(e)
			if _tick >= e.until:
				_enter(e, Mood.REST, 30)


## No todas a la vez: dos por persona como mucho.
func _may_attack(e: Enemy) -> bool:
	return _enemies.filter(func(o: Enemy) -> bool:
		return o != e and o.kind == Kind.CAVE_SPIDER and o.target == e.target and (o.mood == Mood.WARN or o.mood == Mood.ATTACK)).size() < 2


## Da a quien tenga encima. Contra un escudo de frente, quien sale mal parada es ella.
func _bump(e: Enemy, up: Array[ServerPlayer], reach: float, power: float) -> void:
	for p in up:
		if e.hit.has(p.id):
			continue
		var way := p.motor.global_position - e.position
		if absf(way.y) > 1.2 or _flat(way).length() > reach or not p.motor.can_be_shoved():
			continue
		e.hit[p.id] = true
		if p.motor.using(Abilities.Type.GUARD) and Combat.facing(p.motor.yaw).dot(_flat(way)) < 0:
			p.motor.parried()
			if e.kind == Kind.QUEEN:
				_enter(e, Mood.REST, _now(QUEEN_REST))
				e.act = Act.IDLE
			else:
				_flip(e, -e.way * 8)
			return
		var out := e.way
		if e.kind == Kind.QUEEN: # te aparta de su camino, no te lleva por delante
			var side := _flat(way) - e.way * _flat(way).dot(e.way)
			out = (e.way + (side.normalized() if side.length() > 0.1 else e.way.cross(Vector3.UP)) * 0.8).normalized()
		p.motor.shove(out, power)
		happened.append([Event.SHOVED, p, e.kind])


# ---------- Tejedora ----------

func _weaver(e: Enemy, up: Array[ServerPlayer]) -> void:
	match e.mood:
		Mood.SLEEP:
			e.act = Act.IDLE
			if _pick(e, up):
				_enter(e, Mood.REST, 60)
		Mood.CHASE, Mood.REST:
			if not _pick(e, up):
				_go_home(e)
				return
			var way := _flat(e.position - e.target.motor.global_position)
			if way.length() < WEAVER_NEAR:
				_walk(e, e.position + _escape(e, way.normalized()) * 3, WEAVER_SPEED)
			elif way.length() > WEAVER_FAR:
				_walk(e, e.target.motor.global_position, SPIDER_SPEED)
			else:
				_stop(e)
				_face(e, e.target.motor.global_position)
				e.act = Act.IDLE
			if _tick >= e.until and way.length() < WEAVER_FAR + 2:
				e.aim = e.target.motor.global_position + _flat(e.target.motor.velocity) * 0.35
				e.aim.y = _field.global_position.y
				if _has_floor(e.aim):
					_enter(e, Mood.WARN, WEAVER_WARN)
					e.act = Act.WARN
					happened.append([Event.MARK, CaveField.Mark.WEB, e.aim, 0.0, WEAVER_WARN])
				else:
					_enter(e, Mood.REST, 40)
		Mood.WARN:
			_stop(e)
			_face(e, e.aim)
			if _tick >= e.until:
				_web_lands(e.aim, up, e.kind)
				_enter(e, Mood.ATTACK, 20)
				e.act = Act.ATTACK
		Mood.ATTACK:
			if _tick >= e.until:
				_enter(e, Mood.REST, randi_range(WEAVER_REST.x, WEAVER_REST.y))
		Mood.FLIPPED:
			_slide(e)
			if _tick >= e.until:
				_enter(e, Mood.REST, 30)


## Huye hacia donde haya sitio. En una esquina se queda sin el: por eso se la puede alcanzar.
func _escape(e: Enemy, away: Vector3) -> Vector3:
	for turn: float in [0.0, 0.6, -0.6, 1.2, -1.2]:
		var d := away.rotated(Vector3.UP, turn)
		if _in_room(e, e.position + d * 1.5):
			return d
	return Vector3.ZERO


# ---------- Araña grande ----------

## El valor de esta fase.
func _now(by_phase: Array) -> Variant:
	return by_phase[clampi(phase, 1, CaveField.PHASES) - 1]


func _queen(e: Enemy, up: Array[ServerPlayer]) -> void:
	if phase >= 2 and e.mood != Mood.GONE and e.mood != Mood.DAZED and _tick >= _rain_at:
		_rain_at = _tick + _now(RAIN_EVERY)
		_call_rain(up)
	if phase >= 2 and e.mood != Mood.GONE and _tick >= _young_at:
		_young_at = _tick + YOUNG_EVERY - _crowd * 60
		_call_young()
	match e.mood:
		Mood.GONE:
			if _tick >= e.until:
				_drop_in(e, e.home if _has_floor(e.home) else _field.center + Vector3(0, 0, -7), 90)
		Mood.REST:
			_stop(e)
			e.act = Act.IDLE
			if _tick >= e.until:
				e.target = _choose(e, up)
				var wait: Vector2i = _now(QUEEN_WAIT)
				_enter(e, Mood.CHASE, randi_range(wait.x, wait.y))
		Mood.CHASE:
			if not e.target or not up.has(e.target):
				e.target = _choose(e, up)
			if not e.target:
				_stop(e)
				e.act = Act.IDLE
				return
			var at := e.target.motor.global_position
			var far := _flat(at - e.position).length()
			var turned := _face(e, _field.around(e.position, at, QUEEN_FEET + 0.4) if _blocked(e, at) else at)
			if _tick >= e.until and not e.stomped and up.any(func(p: ServerPlayer) -> bool: return _flat(p.motor.global_position - e.position).length() < STOMP_NEAR):
				e.stomped = true # y a la siguiente embiste
				if randf() < _now(STOMP_ODDS):
					_stop(e)
					_enter(e, Mood.STOMP, STOMP_WARN)
					e.act = Act.STOMP
					happened.append([Event.MARK, CaveField.Mark.STOMP, e.position, 0.0, STOMP_WARN])
					return
			if _tick >= e.until and turned and not _blocked(e, at):
				e.again = false
				e.stomped = false
				_aim_charge(e, at, _now(QUEEN_WARN))
			elif _blocked(e, at) or far > 6:
				_walk(e, at, _now(QUEEN_SPEED))
			else:
				_stop(e)
				e.act = Act.IDLE
		Mood.WARN:
			_stop(e)
			if _tick >= e.until:
				e.hit.clear()
				_enter(e, Mood.ATTACK, 180)
				e.act = Act.ATTACK
		Mood.STOMP:
			_stop(e)
			if _tick >= e.until:
				_waves.append([e.position, _tick, {}])
				_enter(e, Mood.REST, _now(QUEEN_REST))
				e.act = Act.IDLE
		Mood.ATTACK:
			_charge(e, up)
		Mood.DAZED:
			_slide(e)
			if _tick >= e.until:
				_enter(e, Mood.REST, 30)


## Se planta y enseña por donde va a pasar.
func _aim_charge(e: Enemy, at: Vector3, warn: int) -> void:
	e.way = _flat(at - e.position).normalized()
	e.yaw = atan2(-e.way.x, -e.way.z)
	_stop(e)
	_enter(e, Mood.WARN, warn)
	e.act = Act.WARN
	happened.append([Event.MARK, CaveField.Mark.CHARGE, e.position, e.yaw, warn])


## La onda de cada pisoton tira a quien pille con los pies en el suelo: se salta o se esquiva.
func _move_waves(up: Array[ServerPlayer]) -> void:
	for w: Array in _waves.duplicate():
		var reach: float = (_tick - w[1]) * DT * CaveField.WAVE_SPEED
		if reach > CaveField.WAVE_REACH:
			_waves.erase(w)
			continue
		for p in up:
			var way := _flat(p.motor.global_position - w[0])
			if w[2].has(p.id) or absf(way.length() - reach) > 0.35:
				continue
			if p.motor.global_position.y - _field.global_position.y > CaveField.WAVE_HEIGHT or not p.motor.grounded or not p.motor.can_be_shoved():
				continue
			w[2][p.id] = true
			p.motor.shove(way.normalized() if way.length() > 0.1 else Vector3.BACK, WAVE_POWER)
			happened.append([Event.SHOVED, p, Kind.QUEEN])


## Una tela encima de cada uno: nadie se queda detras de la misma columna.
func _call_rain(up: Array[ServerPlayer]) -> void:
	var room := _field.queen_room()
	for p in up:
		var at := p.motor.global_position + _flat(p.motor.velocity) * 0.3
		at.y = _field.global_position.y
		if room.has_point(Vector2(at.x, at.z)) and _has_floor(at):
			_webs.append([at, _tick + RAIN_WARN])
			happened.append([Event.MARK, CaveField.Mark.WEB, at, 0.0, RAIN_WARN])


func _drop_webs(up: Array[ServerPlayer]) -> void:
	for w: Array in _webs.duplicate():
		if _tick >= w[1]:
			_webs.erase(w)
			_web_lands(w[0], up, Kind.QUEEN)


func _web_lands(at: Vector3, up: Array[ServerPlayer], from: int) -> void:
	for p in up:
		if p.motor.can_be_trapped() and _flat(p.motor.global_position - at).length() < WEB_RADIUS:
			p.motor.trap()
			happened.append([Event.SHOVED, p, from])


## Si entre los dos esta el pozo: por ahi no embiste, da la vuelta.
func _blocked(e: Enemy, at: Vector3) -> bool:
	return _field.around(e.position, at, 0.6) != at


## En linea recta, hasta una columna o hasta donde se acaba el suelo. Ella sola no se cae.
func _charge(e: Enemy, up: Array[ServerPlayer]) -> void:
	var next: Vector3 = e.position + e.way * _now(QUEEN_CHARGE) * DT
	for i in _field.columns.size():
		var off := _flat(_field.columns[i].at - next)
		var side := (off - e.way * off.dot(e.way)).length() # con las patas la roza; para chocar tiene que darle de lleno
		if _field.column_stands(i, bout, _tick - sunk_from) and off.dot(e.way) > 0 and side < QUEEN_FEET + CaveField.COLUMN_RADIUS and off.length() < QUEEN_RADIUS + CaveField.COLUMN_RADIUS:
			if broken[i]: # solo queda la base: se para, pero no se hace daño
				_enter(e, Mood.REST, _now(QUEEN_REST))
				return
			broken[i] = true
			happened.append([Event.COLUMN, i])
			_enter(e, Mood.DAZED, _now(QUEEN_DAZED))
			e.act = Act.DAZED
			e.velocity = -e.way * 3
			return
	if not _has_floor(next + e.way * (QUEEN_FEET * 0.7), 60) or _tick >= e.until:
		if phase == CaveField.PHASES and not e.again: # en la ultima, se da la vuelta y embiste otra vez
			e.target = _choose(e, up)
			if e.target and not _blocked(e, e.target.motor.global_position):
				e.again = true
				_aim_charge(e, e.target.motor.global_position, AGAIN_WARN)
				return
		_enter(e, Mood.REST, _now(QUEEN_REST))
		return
	e.position = next
	_bump(e, up, QUEEN_RADIUS + 0.5, QUEEN_POWER)


func _watch_columns() -> void:
	var any := false
	for i in broken.size():
		any = any or column_stands(i)
	if any:
		_columns_at = 0
	elif _columns_at == 0:
		_columns_at = _tick + COLUMNS_BACK
	elif _tick >= _columns_at and queen() and queen().mood != Mood.DAZED:
		broken.fill(false)
		_columns_at = 0
		happened.append([Event.COLUMNS_BACK])


## A cualquiera de los que esten en la sala, algo mas a los que tiene cerca.
func _choose(e: Enemy, up: Array[ServerPlayer]) -> ServerPlayer:
	var room := _field.queen_room()
	var best: ServerPlayer
	var least := INF
	for p in up:
		var at := p.motor.global_position
		if not room.has_point(Vector2(at.x, at.z)):
			continue
		var score := _flat(at - e.position).length() * randf_range(0.4, 1.0)
		if score < least:
			least = score
			best = p
	return best


# ---------- Golpes que recibe ----------

func _struck(e: Enemy, blow: Combat.Blow, direction: Vector3, power: float) -> void:
	e.safe_until = _tick + SAFE_HIT
	if e.kind == Kind.QUEEN:
		# Cuantos mas seguis en pie, menos la mueve cada uno: entre todos cuesta lo mismo.
		e.velocity = direction * lerpf(4.0, 8.6, power) * [1.0, 0.85, 0.72, 0.62][_standing - 1]
		return
	if e.mood == Mood.FLIPPED or e.kind == Kind.WEAVER: # patas arriba no se agarra a nada
		_enter(e, Mood.FALL, 70)
		e.act = Act.FALL
		e.velocity = direction * 9 + Vector3.UP * 6
		return
	_flip(e, direction * (5.0 if blow == Combat.Blow.TRIP else lerpf(8, 15, power)))


func _flip(e: Enemy, push: Vector3) -> void:
	_enter(e, Mood.FLIPPED, SPIDER_BELLY)
	e.act = Act.FLIPPED
	e.velocity = push


## Un cepo del Explorador: a las pequeñas las deja patas arriba; a la grande no le llega ni a la pata.
func _snared(e: Enemy) -> void:
	if e.kind != Kind.QUEEN and e.mood != Mood.FLIPPED:
		_flip(e, Vector3.ZERO)


# ---------- Moverse ----------

static func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0, v.z)


## La persona mas cercana de su sala, o null.
func _pick(e: Enemy, up: Array[ServerPlayer]) -> bool:
	var best: ServerPlayer
	var least := INF
	for p in up:
		var at := p.motor.global_position
		if e.room == 2:
			if not _field.queen_room().has_point(Vector2(at.x, at.z)):
				continue
		elif _field.nest_at(at) != e.room:
			continue
		var far := _flat(at - e.position).length() - (1.5 if p == e.target else 0.0) # que no dude entre dos
		if far < least:
			least = far
			best = p
	e.target = best
	return best != null


func _in_room(e: Enemy, p: Vector3) -> bool:
	if not _has_floor(p, 60):
		return false
	return e.room == 2 or _field.nest_at(p) == e.room


func _go_home(e: Enemy) -> void:
	if _flat(e.home - e.position).length() < 0.4:
		_stop(e)
		_enter(e, Mood.SLEEP, 0)
		return
	_walk(e, e.home, SPIDER_SPEED * 0.6)


func _stop(e: Enemy) -> void:
	e.velocity = Vector3.ZERO


## Lo que necesita para andar.
static func _feet(e: Enemy) -> float:
	return QUEEN_FEET if e.kind == Kind.QUEEN else e.radius


## Un paso hacia alli, rodeando el pozo y las columnas y sin salirse de su sala.
func _walk(e: Enemy, to: Vector3, speed: float) -> void:
	if e.room == 2:
		to = _field.around(e.position, to, _feet(e) + 0.5)
	var way := _flat(to - e.position)
	if way.length() < 0.15:
		_stop(e)
		e.act = Act.IDLE
		return
	_face(e, to)
	way = way.normalized()
	for turn: float in [0.0, 0.5, -0.5, 1.0, -1.0, 1.6, -1.6]:
		var d := way.rotated(Vector3.UP, turn)
		var next := e.position + d * speed * DT
		if _in_room(e, next + d * (_feet(e) + 0.15)) and not _in_column(next, _feet(e)):
			e.velocity = d * speed
			e.position = next
			e.act = Act.RUN if speed > 3 else Act.WALK
			return
	# Sin sitio por ninguna parte, como en un trozo que se hunde: hacia el medio.
	var middle := _field.center + Vector3(0, 0, 7) if e.room == 2 else e.home
	e.position += _flat(middle - e.position).limit_length(1) * speed * DT


func _in_column(p: Vector3, radius: float) -> bool:
	if p.z > _field.center.z + CaveField.RIM + 2:
		return false
	for i in _field.columns.size():
		if _flat(_field.columns[i].at - p).length() < radius + CaveField.COLUMN_RADIUS and _field.column_stands(i, bout, _tick - sunk_from):
			return true
	return false


## Se gira poco a poco. Devuelve si ya esta de cara.
func _face(e: Enemy, at: Vector3, now := false) -> bool:
	var way := _flat(at - e.position)
	if way.length() < 0.1:
		return true
	var yaw := atan2(-way.x, -way.z)
	e.yaw = yaw if now else rotate_toward(e.yaw, yaw, (2.6 if e.kind == Kind.QUEEN else SPIN) * DT)
	return absf(angle_difference(e.yaw, yaw)) < 0.15


## Resbala por un golpe. Aqui si puede salirse del suelo.
func _slide(e: Enemy) -> void:
	var next := e.position + e.velocity * DT
	if _in_column(next, _feet(e) * 0.6):
		e.velocity = Vector3.ZERO
		return
	e.position = next
	e.velocity = e.velocity.move_toward(Vector3.ZERO, 15 * DT)


func _keep_apart() -> void:
	for i in _enemies.size():
		for j in range(i + 1, _enemies.size()):
			var a := _enemies[i]
			var b := _enemies[j]
			var way := _flat(b.position - a.position)
			var room := a.radius + b.radius + 0.15
			if way.length() >= room or a.mood > Mood.REST or b.mood > Mood.REST or a.mood == Mood.DROP or b.mood == Mood.DROP or absf(a.position.y - b.position.y) > 1:
				continue
			var push := (way.normalized() if way.length() > 0.01 else Vector3(sin(i), 0, cos(i))) * (room - way.length()) * 0.2
			for e: Enemy in [a, b]:
				var to := e.position + (push if e == b else -push)
				if e.kind != Kind.QUEEN and _in_room(e, to):
					e.position = to
