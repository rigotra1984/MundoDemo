class_name Cup
## La Copa del Valle: quien participa, en que ronda va, quien sigue y quien mira. Cada ronda es un Match normal, y de el
## solo usa su clasificacion: no sabe de gallinas ni de circuitos. Las rondas estan en CupPlan.
## Quien pierde se queda mirando la ronda siguiente, y se cierra cuando no queda ninguna persona, ni jugando ni mirando.

const State := CupPlan.State

const BETWEEN_SECONDS := 10 # como poco, con la clasificacion delante
const SHOWN_SECONDS := 8    # el resultado de cada ronda, antes de seguir
const PODIUM_SECONDS := 15
const CHEER_SECONDS := 4    # cada cuanto celebran los bots que estan en el podio
const RESULT_SECONDS := 60  # sin que nadie pida otra
const AGAIN_SECONDS := 15   # desde que la pide el primero

## Un sitio de la Copa. Lo ocupa una persona o un bot, y puede cambiar de uno a otro; los puestos son del sitio.
class Contestant:
	var slot := 0
	var character: CharacterData # quien lo ocupa ahora
	var owner := ""              # id del personaje de la persona a la que se le guarda, o ""
	var place := 0               # en la ultima ronda que jugo
	var out := -1                # ronda en la que cayo, o -1 si sigue

var door: Door
var level := 1
var state := State.FREE
var number := -1 # ronda, desde 0
var game: Match
var people: Array[ServerPlayer] = []
var contestants: Array[Contestant] = []

var _maker: MatchMaker
var _net: NetApi
var _tick := 0
var _until := 0
var _judged := false
var _bets := {}  # id del personaje -> sitio por el que apuesta en esta ronda
var _tips := {}  # id del personaje -> [nombre, aciertos, apuestas]
var _again := {} # id de quien quiere otra Copa


func _init(maker: MatchMaker, net: NetApi, at: Door, bot_level: int, tick: int) -> void:
	_maker = maker
	_net = net
	door = at
	level = bot_level
	_tick = tick


## Empieza una Copa con esa gente y bots en los huecos. Falso si no hay sitio para su mapa.
func start(who: Array[ServerPlayer]) -> bool:
	contestants.clear()
	_tips.clear()
	_again.clear()
	number = -1
	people = who.duplicate()
	for p in people:
		p.cup = self
	for i in CupPlan.SIZE:
		var c := Contestant.new()
		c.slot = i
		contestants.append(c)
		if i < people.size():
			c.character = people[i].character
			c.owner = c.character.id
		else:
			c.character = _new_bot()
	return _open_round()


func _new_bot() -> CharacterData:
	var taken := []
	for c in contestants:
		if c.character:
			taken.append(c.character.name)
	return _maker.bot_character(taken)


# ---------- Quien es quien ----------

func _of(p: ServerPlayer) -> Contestant:
	for c in contestants:
		if c.character == p.character:
			return c
	return null


## El sitio que se le guarda a una persona que se desconecto, si aun sigue en juego.
func _kept_for(character: CharacterData) -> Contestant:
	for c in contestants:
		if c.owner == character.id and c.out < 0 and c.character != character:
			return c
	return null


## Si alguien que acaba de volver al valle tiene aqui su sitio.
func has_seat(p: ServerPlayer) -> bool:
	return (state == State.BETWEEN or state == State.PLAY and not _judged) and _kept_for(p.character) != null


func _body_of(c: Contestant) -> ServerPlayer:
	for p in game.players:
		if p.character == c.character:
			return p
	for p in people:
		if p.character == c.character:
			return p
	return null


## Que equipo le toca en esta ronda, segun su puesto en la anterior.
func team_of(p: ServerPlayer) -> int:
	return 1 if CupPlan.ROUNDS[number].blue.has(_of(p).place) else 2


## Su puesto en la ronda anterior: decide los empates.
func seed_of(p: ServerPlayer) -> int:
	var c := _of(p)
	return c.place * CupPlan.SIZE + c.slot


# ---------- Rondas ----------

func _open_round() -> bool:
	var plan: Dictionary = CupPlan.ROUNDS[number + 1]
	var next := _maker.open(_maker.doors[plan.door], level, not plan.blue.is_empty())
	if not next:
		return false
	number += 1
	if game:
		_empty(game)
	game = next
	game.cup = self
	game.opens_at = _tick + (BETWEEN_SECONDS if number > 0 else 0) * Protocol.TICK_RATE
	_judged = false
	_bets.clear()
	state = State.BETWEEN
	for p in people: # quien volvio cuando la ronda anterior ya habia acabado
		var c := _kept_for(p.character)
		if c:
			c.character = p.character
	_tell_all()
	for p in people:
		_maker.travel(p, game, _plays(p))
	for c in contestants:
		if c.out < 0 and not _body_of(c):
			_maker.add_bot(game, c.character)
	print("[copa] ronda %d en «%s»: siguen %d, personas %d" % [number + 1, plan.door, game.players.size(), people.size()])
	return true


func _plays(p: ServerPlayer) -> bool:
	var c := _of(p)
	return c != null and c.out < 0


## De un mapa al siguiente van todos a la vez: el que dejan se queda vacio y MatchMaker lo quita.
func _empty(m: Match) -> void:
	for p: ServerPlayer in m.watchers.duplicate():
		m.unwatch(p)
	for p: ServerPlayer in m.players.duplicate():
		m.remove(p)
		if p.is_bot():
			_maker.drop_bot(p)
	m.state = Match.State.CLOSED


func step(tick: int) -> void:
	_tick = tick
	if state == State.BETWEEN and game.state != Match.State.WAITING:
		state = State.PLAY
		_tell_all()
	if state == State.PLAY:
		if game.state == Match.State.RESULT and not _judged:
			_judge()
		elif _judged and tick >= _until:
			if number + 1 < CupPlan.ROUNDS.size():
				_open_round() # si no hubiera hueco para el mapa, lo intenta otra vez en el tick siguiente
			else:
				_crown()
	elif state == State.PODIUM and tick >= _until:
		state = State.RESULT
		_until = tick + RESULT_SECONDS * Protocol.TICK_RATE
		_tell_all()
	elif state == State.PODIUM and (_until - tick) % (CHEER_SECONDS * Protocol.TICK_RATE) == 0:
		_cheer()
	elif state == State.RESULT and (tick >= _until or people.all(func(p: ServerPlayer) -> bool: return _again.has(p.id))):
		_repeat()
	for p in game.watchers:
		if not p.traveling and (not p.follows or not game.can_follow(p.follows)):
			_follow_next(p)


## Quien sigue y quien no, y quien ha acertado su apuesta.
func _judge() -> void:
	_judged = true
	_until = _tick + SHOWN_SECONDS * Protocol.TICK_RATE
	var order := game.ranking()
	var names := PackedStringArray()
	for i in order.size():
		var c := _of(order[i])
		c.place = i + 1
		if i >= CupPlan.ROUNDS[number].passes:
			c.out = number
		names.append(c.character.name)
	var best := _of(order[0])
	for id: String in _bets:
		_tips[id][2] += 1
		if _bets[id] == best.slot:
			_tips[id][1] += 1
	print("[copa] fin de la ronda %d: %s" % [number + 1, ", ".join(names)])
	if number + 1 == CupPlan.ROUNDS.size():
		print("[copa] gana %s" % best.character.name)
		if not order[0].is_bot():
			var records := order[0].character.records
			records[CupPlan.RECORD] = records.get(CupPlan.RECORD, 0) + 1
			_maker.record_broken()


func _crown() -> void:
	state = State.PODIUM
	_until = _tick + PODIUM_SECONDS * Protocol.TICK_RATE
	var podium := Podium.of_map(game.map)
	for c in _standings().slice(0, Podium.STEPS.size()):
		var p := _body_of(c)
		if not p or p.game != game or not podium:
			continue
		p.place(podium.spot(c.place - 1), MotorState.FOREVER)
		if not p.is_bot():
			_net.send_turned(p.id, p.motor.yaw)
	_cheer()
	_tell_all()
	for p in people: # tambien quien cayo antes, si se ha quedado hasta el final
		_maker.awards.report(p.account, {copa = 1, copa_ganada = int(_body_of(_standings()[0]) == p)})
		_maker.awards.tell_news(p)


func _cheer() -> void:
	for c in _standings().slice(0, Podium.STEPS.size()):
		var p := _body_of(c)
		if p and p.is_bot() and p.game == game:
			p.brain.celebrate()


func want_again(p: ServerPlayer) -> void:
	if state != State.RESULT or _again.has(p.id):
		return
	if _again.is_empty():
		_until = mini(_until, _tick + AGAIN_SECONDS * Protocol.TICK_RATE)
		_tell_all()
	_again[p.id] = true


## La revancha es de la Copa entera, con quien la haya pedido.
func _repeat() -> void:
	var who: Array[ServerPlayer] = people.filter(func(p: ServerPlayer) -> bool: return _again.has(p.id))
	for p: ServerPlayer in people.duplicate():
		if not who.has(p):
			_maker.expel(p)
	if who.is_empty() or start(who):
		return
	for p in who:
		_maker.expel(p, "Ahora mismo no se puede abrir otra Copa.")


# ---------- Entrar y salir ----------

## Se va o se le corta (keep: se le guarda el sitio). Un bot sigue por el, y los demas ni lo notan.
## Llamar antes de moverlo a otra parte.
func leave(p: ServerPlayer, keep: bool) -> void:
	people.erase(p)
	p.cup = null
	p.traveling = false
	_bets.erase(p.character.id)
	var c := _of(p)
	var last := _judged and number + 1 == CupPlan.ROUNDS.size()
	if c and c.out < 0 and not last: # si ya no juega mas, su nombre se queda en la tabla
		c.owner = p.character.id if keep else ""
		c.character = _new_bot()
	elif not c and not keep and _kept_for(p.character):
		_kept_for(p.character).owner = ""
	if p.watched:
		game.unwatch(p)
	elif p.game and (people.is_empty() or game.state == Match.State.RESULT):
		game.remove(p)
	elif p.game:
		game.swap(p, _maker.new_bot(game, c.character))
	_net.send_cup(p.id, State.FREE, 0, [], 0, -1, [], 0)
	if people.is_empty():
		state = State.FREE
		game.state = Match.State.CLOSED
		print("[copa] se cierra: no queda nadie")
	else:
		_tell_all()


## Vuelve quien se desconecto. Carga el mapa como si fuera a mirar y, al llegar, ocupa el sitio de su bot.
func rejoin(p: ServerPlayer) -> void:
	p.cup = self
	people.append(p)
	_tell(p)
	_maker.travel(p, game, false)


## Ha cargado el mapa de esta ronda.
func loaded(p: ServerPlayer) -> void:
	if not p.traveling:
		return
	p.traveling = false
	if p.game:
		p.place(game.arrival(p), MotorState.FOREVER)
		_net.send_turned(p.id, p.motor.yaw)
		game.ready(p)
		return
	var c := _kept_for(p.character)
	if c and not _judged:
		var bot := _body_of(c)
		c.character = p.character
		game.unwatch(p)
		game.swap(bot, p)
		_maker.drop_bot(bot)
		game.ready(p)
		print("[copa] %s recupera su sitio" % p.character.name)
		_tell_all()
		return
	p.place(game.stand(), MotorState.FOREVER)
	game.show_to(p)
	_tell(p)


# ---------- Mirar y apostar ----------

func _follow_next(p: ServerPlayer) -> void:
	var options := game.players.filter(game.can_follow)
	if options.is_empty():
		if p.follows and game.players.has(p.follows):
			return
		options = game.players
	if options.is_empty():
		return
	p.follows = options[(options.find(p.follows) + 1) % options.size()]
	_net.send_watch(p.id, p.follows.id, p.follows.character.name)
	game.followed(p)


## Pasar a otro. Solo quien mira: a quien juega no se le hace caso.
func follow(p: ServerPlayer) -> void:
	if p.watched and not p.traveling and state == State.PLAY:
		_follow_next(p)


## Apostar por el siguiente de la lista. Solo entre rondas, y solo quien ya no juega.
func bet(p: ServerPlayer) -> void:
	if state != State.BETWEEN or not p.watched or _kept_for(p.character):
		return
	var alive := _standings().filter(func(c: Contestant) -> bool: return c.out < 0).map(func(c: Contestant) -> int: return c.slot)
	var id := p.character.id
	_bets[id] = alive[(alive.find(_bets.get(id, -1)) + 1) % alive.size()]
	if not _tips.has(id):
		_tips[id] = [p.character.name, 0, 0]
	_tell(p)


# ---------- Avisos ----------

## Primero los que siguen; despues, quien cayo mas tarde. Dentro de cada grupo, por su ultimo puesto.
func _standings() -> Array[Contestant]:
	var order := contestants.duplicate()
	order.sort_custom(func(a: Contestant, b: Contestant) -> bool:
		if a.out != b.out:
			return a.out < 0 or b.out >= 0 and a.out > b.out
		return a.place < b.place if a.place != b.place else a.slot < b.slot)
	return order


func _tell_all() -> void:
	for p in people:
		_tell(p)


func _tell(p: ServerPlayer) -> void:
	if state == State.PLAY and p.traveling:
		return # aun esta cargando: se lo dira loaded
	var rows := []
	for c in _standings():
		var body := _body_of(c)
		rows.append([c.slot, body.id if body else 0, c.character.name, c.out, c.place])
	var tips := []
	if state == State.RESULT:
		tips = _tips.values().filter(func(t: Array) -> bool: return t[2] > 0)
		tips.sort_custom(func(a: Array, b: Array) -> bool: return a[1] > b[1])
	var left := (game.opens_at if state == State.BETWEEN else _until) - _tick
	_net.send_cup(p.id, state, number, rows, maxi(0, left), _bets.get(p.character.id, -1), tips, p.character.records.get(CupPlan.RECORD, 0))
