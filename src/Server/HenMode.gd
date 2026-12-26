class_name HenMode
extends TeamMatch
## El Gran Gallinero: quien coge cada gallina, cuantas hay en cada corral y quien gana al acabar el tiempo. Como se
## mueven lo dice HenFlock, y a quien alcanza cada golpe, Combat. Una gallina esta siempre en un solo sitio: suelta,
## en unos brazos o en un corral. Solo cuentan las que estan sueltas dentro de un corral cuando se acaba.

const TAP := 0.2           # fuerza de empujon hasta la que cuenta como un toque: con mas, no se coge
const ROOSTER_TICKS := 6 * Protocol.TICK_RATE # lo que aguanta el gallo en brazos
const SEEN_LATE := 6       # los animales se ven estos ticks por detras de la gente (GameClient.FAUNA_DELAY)
const HEIGHT := 1.3
const EXTRA_SECONDS := 60
const LAST_SECONDS := 60

const N := HenYard.News

## Lo de cada jugador, ademas de lo de TeamMatch.
class Seat extends TeamMatch.TeamSeat:
	var brought := 0
	var stolen := 0
	var roosters := 0
	var hen: HenFlock.Hen     # la que lleva
	var slips_at := 0         # cuando se le escapa el gallo

var yard: HenYard
var flock: HenFlock

var _pens := {}     # id de la gallina -> corral en el que se contaba, para saber si ha cambiado
var _reaching: Array[ServerPlayer] = [] # los que han dado un toque desde el ultimo step
var _warned := false
# Para las pruebas.
var _grabs := 0
var _slips := 0


func _on_setup() -> void:
	super()
	yard = HenYard.of_map(map)
	flock = HenFlock.new(yard)


func make_brain() -> BotBrain:
	return HenBrain.new()


func fauna() -> FaunaSim:
	return flock


func _new_seat() -> TeamSeat: return Seat.new()
func _usual_minutes() -> int: return HenYard.MINUTES
func _extra_seconds() -> int: return EXTRA_SECONDS
func _spot(team: int, slot: int) -> Transform3D: return yard.spot(team, slot)


# ---------- Partida ----------

func step(tick: int) -> void:
	super(tick)
	if state != State.PLAYING and state != State.CLOSED:
		flock.step([]) # mientras se espera, pasean


func _reset() -> void:
	_warned = false
	_reaching.clear()
	flock = HenFlock.new(yard)
	_pens.clear()
	_grabs = 0
	_slips = 0


func _enlist(p: ServerPlayer) -> void:
	(p.brain as HenBrain).enlist(yard, level, p.id, _seats[p.id].team)


func _on_removed(p: ServerPlayer) -> void:
	_reaching.erase(p)
	super(p)


func _on_swapped(old: ServerPlayer, new: ServerPlayer) -> void:
	_reaching.erase(old)
	super(old, new)


func moved(p: ServerPlayer) -> void:
	if state != State.PLAYING or not _playing(p):
		return
	_combat.add(p)
	if p.motor.let_go:
		_drop_from(p)
	elif p.motor.struck >= 0 and p.motor.struck < TAP and not p.motor.carrying and not _reaching.has(p):
		_reaching.append(p)


func _on_step() -> void:
	var up: Array[ServerPlayer] = players.filter(_playing)
	var busy := {} # quien ha empujado a alguien, o lo han empujado: ya no coge nada
	for h in _fight():
		busy[h.by.id] = true
		busy[h.to.id] = true
		if h.blow != Combat.Blow.TRAP:
			_drop_from(h.to)
	_grab_all(busy)
	var herders: Array[FaunaSim.Person] = []
	for p in up:
		_look_after(p, _seats[p.id])
		var who := HenFlock.Herder.new()
		who.id = p.id
		who.team = _seats[p.id].team
		who.position = p.motor.global_position
		who.speed = p.motor.velocity.length()
		herders.append(who)
	flock.step(herders)
	_watch_pens()
	if _tick % THINK_TICKS == 0:
		_assign()
	_show_all()
	_watch_clock()


func _watch_clock() -> void:
	if not _warned and not extra and _ends_at - _tick <= LAST_SECONDS * Protocol.TICK_RATE and _minutes > 1:
		_warned = true
		_announce(N.LAST, 0, null, false)
	super()


func _on_extra() -> void:
	_announce(N.EXTRA, 0, null, false)


## La gallina que lleva va con el, y el gallo se cansa. Quien deja de responder la pierde: no se le puede empujar.
func _look_after(p: ServerPlayer, s: Seat) -> void:
	if _is_silent(p):
		_drop_from(p)
	if not s.hen:
		return
	flock.carry_to(s.hen, p.motor.global_position + Combat.facing(p.motor.yaw) * 0.4 + Vector3.UP, p.motor.yaw)
	if s.hen.kind == Fauna.Kind.ROOSTER and _tick >= s.slips_at:
		_slips += 1
		_drop_from(p)
		_announce(N.SLIPPED, 0, p, true)


## A quien lleva una se le ve siempre.
func always_seen(p: ServerPlayer) -> bool:
	return p.motor.carrying


func rescue(p: ServerPlayer) -> void:
	if p.motor.global_position.y < yard.global_position.y - 20 and _playing(p):
		_drop_from(p)
		_enter(p, p.motor.clock + Protocol.TICK_RATE)


# ---------- Gallinas ----------

## Todos los toques de este tick a la vez: si dos van a por la misma, es del que esta mas cerca.
func _grab_all(busy: Dictionary) -> void:
	var tries := [] # [distancia, quien, gallina]
	for p in _reaching:
		if busy.has(p.id) or p.motor.stun > 0 or p.motor.carrying:
			continue
		for h in flock.all():
			var far := _reach(p, h)
			if far < INF:
				tries.append([far, p, h])
	_reaching.clear()
	tries.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for t: Array in tries:
		if t[2].holder == 0 and not t[1].motor.carrying:
			_take(t[1], t[2])


## A que distancia la tiene, o INF si no puede cogerla. Las de su propio corral se dejan estar.
func _reach(p: ServerPlayer, h: HenFlock.Hen) -> float:
	if h.holder != 0 or h.pen == _seats[p.id].team:
		return INF
	# Las ve un poco en el pasado: vale donde estaba cuando la vio, con un limite.
	var at := h.position if p.is_bot() else flock.was_at(h, _tick - p.seen + SEEN_LATE)
	var from := p.motor.global_position
	var way := Vector2(at.x - from.x, at.z - from.z)
	var far := way.length()
	if far > HenYard.GRAB or absf(at.y - from.y) > HEIGHT:
		return INF
	var ahead := Combat.facing(p.motor.yaw)
	if far > Combat.TOUCHING and Vector2(ahead.x, ahead.z).dot(way / far) < Combat.CONE:
		return INF
	return INF if flock.fenced(Vector2(from.x, from.z), Vector2(at.x, at.z)) else far


func _take(p: ServerPlayer, h: HenFlock.Hen) -> void:
	var s: Seat = _seats[p.id]
	flock.take(h, p.id)
	s.hen = h
	s.slips_at = _tick + ROOSTER_TICKS
	p.motor.load_up(true, true)
	_grabs += 1
	_tell()


## Si lleva alguna, se le va de los brazos: porque quiere, por un golpe, porque se va...
func _drop_from(p: ServerPlayer) -> void:
	var s: Seat = _seats[p.id]
	if not s.hen:
		return
	if p.motor.carrying: # si la ha soltado el mismo, ya no
		p.motor.load_up(false)
	flock.release(s.hen, p.motor.global_position, p.motor.yaw)
	s.hen = null
	_tell()


## Cual ha entrado o salido de un corral. Una en brazos sigue siendo del corral hasta que sale por la puerta.
func _watch_pens() -> void:
	var changed := false
	for h in flock.all():
		var before: int = _pens.get(h.id, 0)
		var now := h.pen
		if h.holder != 0:
			now = before if before != 0 and yard.pen_at(h.position, 0.3) == before else 0
		if now == before:
			continue
		_pens[h.id] = now
		changed = true
		var who := _player(h.holder if h.holder != 0 else flock.blamed(h))
		var rooster := h.kind == Fauna.Kind.ROOSTER
		if before != 0:
			var thief := who if who and _seats[who.id].team != before else null
			if thief:
				_seats[thief.id].stolen += 1
			_announce(N.OUT, before, thief, rooster)
		if now != 0:
			var helper := who if who and _seats[who.id].team == now else null
			if helper:
				_seats[helper.id].brought += 1
				_seats[helper.id].roosters += int(rooster)
			_announce(N.IN, now, helper, rooster)
	if changed:
		_tell()


## [gallinas del azul, del rojo, donde esta el gallo]. En brazos no cuentan.
func count() -> Array:
	var list := [0, 0, 0]
	for h in flock.all():
		if h.holder != 0 or h.pen == 0:
			continue
		if h.kind == Fauna.Kind.ROOSTER:
			list[2] = h.pen
		else:
			list[h.pen - 1] += 1
	return list


## Con empate a puntos, quien tenga el gallo. 0 si no lo tiene nadie.
func winner() -> int:
	return HenYard.winner_of(count())


func _deeds(p: ServerPlayer) -> Dictionary:
	return {gallo = _seats[p.id].roosters, robadas = _seats[p.id].stolen}


func _on_result() -> void:
	for p in players: # las que van en brazos no cuentan
		_let_go_quietly(p)
	var c := count()
	print("[gallinero] fin: %s. Azul %d, rojo %d, gallo %s. Cogidas %d, gallos escapados %d, animales %d" % ["empate" if winner() == 0 else "gana el equipo " + Arena.TEAM_NAMES[winner()],
		c[0], c[1], "suelto" if c[2] == 0 else Arena.TEAM_NAMES[c[2]], _grabs, _slips, flock.all().size()])
	_reaching.clear()
	flock.settle()
	_send_all_home()
	_tell()


## Al acabar: la suelta fuera de los corrales, aunque estuviera dentro.
func _let_go_quietly(p: ServerPlayer) -> void:
	var s: Seat = _seats[p.id]
	if not s.hen:
		return
	p.motor.load_up(false)
	flock.release(s.hen, yard.mouth(s.team) + Vector3(HenYard.outward(s.team) * 3, 0, 0), p.motor.yaw)
	s.hen = null


# ---------- Bots ----------

## Quien arrea, quien roba y quien defiende. Con ventaja y poco tiempo, defienden mas.
func _assign() -> void:
	var c := count()
	var loose := flock.all().filter(func(h: HenFlock.Hen) -> bool: return h.pen == 0).size()
	for team: int in [1, 2]:
		var other := FlagField.rival_of(team)
		var bots: Array[ServerPlayer] = []
		for p in players:
			if p.is_bot() and _seats[p.id].team == team:
				bots.append(p)
		var size := _count(team)
		var ahead: bool = HenYard.worth(c, team) > HenYard.worth(c, other)
		var ending := _ends_at - _tick < LAST_SECONDS * Protocol.TICK_RATE
		var guards := 0
		if c[team - 1] > 1 or c[2] == team:
			guards = 1
		if ending:
			guards = ceili(size / 2.0) if ahead else 0
		var thieves := 0
		if c[other - 1] > 2 or c[2] == other:
			thieves = 1
		if loose < 4 or ending and not ahead:
			thieves = size
		# Defienden los que estan mas cerca de casa, y roban los que estan mas lejos.
		bots.sort_custom(func(a: ServerPlayer, b: ServerPlayer) -> bool:
			return a.motor.global_position.distance_squared_to(yard.mouth(team)) < b.motor.global_position.distance_squared_to(yard.mouth(team)))
		for i in bots.size():
			(bots[i].brain as HenBrain).role = HenBrain.Role.GUARD if i < guards else HenBrain.Role.STEAL if i >= bots.size() - thieves else HenBrain.Role.HERD


func _show_all() -> void:
	var seen := _in_sight()
	var wanted := {} # gallina -> quien va a por ella
	for p in players:
		if p.is_bot() and (p.brain as HenBrain).wanted >= 0:
			wanted.get_or_add(_seats[p.id].team * 100 + (p.brain as HenBrain).wanted, []).append(p.id)
	var known: Array[HenBrain.Hen] = []
	for h in flock.all():
		var k := HenBrain.Hen.new()
		k.id = h.id
		k.kind = h.kind
		k.at = h.position
		k.pen = h.pen
		k.holder = h.holder
		known.append(k)
	for p in players:
		if not p.is_bot():
			continue
		var brain := p.brain as HenBrain
		var team := _seats[p.id].team
		brain.mates = seen[team]
		brain.rivals = seen[FlagField.rival_of(team)]
		brain.hens = known
		brain.traps = _combat.traps_for(p, _side(p))
		brain.taken.clear()
		for h in known:
			var who: Array = wanted.get(team * 100 + h.id, [])
			if who.size() > (1 if who.has(p.id) else 0):
				brain.taken[h.id] = true


# ---------- Avisos ----------

func _announce(what: HenYard.News, team: int, who: ServerPlayer, rooster: bool) -> void:
	for p in _audience():
		_net.send_hen_news(p.id, what, team, who.character.name if who else "", rooster)


func _tell_one(p: ServerPlayer, what: int) -> void:
	var rows := []
	for o in _order():
		var s: Seat = _seats[o.id]
		rows.append([o.id, o.character.name, s.team, s.brought, s.stolen])
	var held := []
	for h in flock.all():
		if h.holder != 0:
			held.append([h.id, h.kind, h.holder])
	_net.send_hens(p.id, what, count(), held, rows, _ticks_left())


func _send_free(peer: int) -> void:
	_net.send_hens(peer, HenYard.State.FREE, [], [], [], 0)


func _worth(s: TeamSeat) -> int:
	return s.brought + s.stolen * 2
