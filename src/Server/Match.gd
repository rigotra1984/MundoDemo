class_name Match
## Una partida de lo que sea: quien juega, en que momento esta y cuanto queda. No sabe nada de carreras:
## cada modo la extiende y rellena las funciones _on_... Se cierra sola cuando no queda ninguna persona.

enum State { WAITING, COUNTDOWN, PLAYING, RESULT, CLOSED }

const LOAD_SECONDS := 40      # lo que se espera a quien aun carga el mapa
const COUNTDOWN_SECONDS := 3
const LIMIT_SECONDS := 15 * 60 # para que una partida olvidada no ocupe sitio para siempre
const RESULT_SECONDS := 60    # sin que nadie pida revancha
const REMATCH_SECONDS := 15   # desde que la pide el primero

var players: Array[ServerPlayer] = []
var state := State.WAITING
var door: Door
## El mapa propio de la partida, o null si se juega en el valle.
var map: Node3D
var place := 0 # el hueco de ese mapa: ver Protocol.origin_of
var level := 1 # de los bots
var alone := false # una sola persona y ningun bot: contrarreloj, supervivencia...
var teams := false # por equipos, si el modo los tiene
## La Copa de la que es una ronda, o null. Entonces no hay revancha: lo que sigue lo decide ella.
var cup: Cup
var opens_at := 0 # no empieza antes de este tick, aunque esten todos
## Quien mira sin jugar. No cuentan para nada.
var watchers: Array[ServerPlayer] = []

var _maker: MatchMaker
var _net: NetApi
var _tick := 0
var _until := 0 # tick en que acaba el estado actual
var _reported := {} # de quien ya se ha contado lo que hizo
var _ready_ids := {} # quien ha cargado el mapa o, en el resultado, quien quiere revancha


func setup(maker: MatchMaker, net: NetApi, at: Door, own_map: Node3D, tick: int) -> void:
	_maker = maker
	_net = net
	door = at
	map = own_map
	_tick = tick
	_until = tick + LOAD_SECONDS * Protocol.TICK_RATE
	_on_setup()


func people() -> Array[ServerPlayer]:
	return players.filter(func(p: ServerPlayer) -> bool: return not p.is_bot())


func add(p: ServerPlayer) -> void:
	players.append(p)
	p.game = self
	_on_added(p)


## Sale por lo que sea: abandona, se desconecta o no cargo a tiempo. Los demas siguen.
func remove(p: ServerPlayer) -> void:
	if not players.has(p):
		return
	_on_leaving(p)
	players.erase(p)
	_ready_ids.erase(p.id)
	p.game = null
	_unfollow(p)
	if people().is_empty() and watchers.is_empty():
		state = State.CLOSED
	_on_removed(p)
	if state == State.WAITING:
		_tell_missing()


## Otro ocupa su sitio, con todo lo que llevaba hecho. Los dos tienen ya su cuerpo.
func swap(old: ServerPlayer, new: ServerPlayer) -> void:
	players[players.find(old)] = new
	_ready_ids.erase(old.id)
	old.game = null
	new.game = self
	_unfollow(old)
	_on_swapped(old, new)
	if not old.is_bot():
		_send_free(old.id)
	if state == State.WAITING:
		_tell_missing()


func watch(p: ServerPlayer) -> void:
	watchers.append(p)
	p.watched = self
	p.follows = null


func unwatch(p: ServerPlayer) -> void:
	watchers.erase(p)
	p.watched = null
	p.follows = null
	_send_free(p.id)


func _unfollow(p: ServerPlayer) -> void:
	for w in watchers:
		if w.follows == p:
			w.follows = null


## A quien hay que contarle como va: las personas que juegan y quien mira, si ya ha cargado.
func audience() -> Array[ServerPlayer]:
	return people() + watchers.filter(func(p: ServerPlayer) -> bool: return not p.traveling)


## A quien le interesa lo que le pasa a alguien: a el, si es una persona, y a quien lo sigue.
func viewers(p: ServerPlayer) -> Array[ServerPlayer]:
	var list: Array[ServerPlayer] = watchers.filter(func(w: ServerPlayer) -> bool: return w.follows == p)
	if not p.is_bot():
		list.append(p)
	return list


## Ya puede empezar: cargo el mapa. En el resultado, pide revancha.
func ready(p: ServerPlayer) -> void:
	if _ready_ids.has(p.id) or state != State.WAITING and state != State.RESULT:
		return
	if state == State.RESULT and _ready_ids.is_empty():
		_until = mini(_until, _tick + REMATCH_SECONDS * Protocol.TICK_RATE)
	_ready_ids[p.id] = true
	_tell_missing()


func is_ready(p: ServerPlayer) -> bool:
	return _ready_ids.has(p.id)


func step(tick: int) -> void:
	_tick = tick
	var waiting := people().filter(func(p: ServerPlayer) -> bool: return not _ready_ids.has(p.id))
	var late := tick >= _until
	match state:
		State.WAITING:
			if waiting.is_empty() and tick >= opens_at or late:
				for p: ServerPlayer in waiting:
					_maker.expel(p, "El mapa tardó demasiado en cargar.")
					if state != State.CLOSED and not cup: # la Copa ya ha puesto el suyo
						_maker.add_bot(self)
				_begin()
		State.COUNTDOWN:
			if late:
				state = State.PLAYING
				_until = tick + LIMIT_SECONDS * Protocol.TICK_RATE
				_on_play()
		State.PLAYING:
			if late:
				finish()
			else:
				_on_step()
		State.RESULT:
			if not cup and (waiting.is_empty() or late):
				for p: ServerPlayer in waiting:
					_maker.expel(p)
				_begin()


func _begin() -> void:
	if state == State.CLOSED:
		return
	state = State.COUNTDOWN
	_until = _tick + COUNTDOWN_SECONDS * Protocol.TICK_RATE
	_ready_ids.clear()
	_reported.clear()
	_on_countdown()


## Cuantos ticks le quedan al estado actual.
func left() -> int:
	return maxi(0, _until - _tick)


## Acorta lo que queda, por ejemplo cuando llega el primero.
func hurry(seconds: int) -> void:
	_until = mini(_until, _tick + seconds * Protocol.TICK_RATE)


func finish() -> void:
	state = State.RESULT
	_until = _tick + RESULT_SECONDS * Protocol.TICK_RATE
	_ready_ids.clear()
	for p in people():
		if _completed(p):
			_maker.completed(p, door.id)
	_on_result()
	for p in people():
		report(p)
		if not cup: # en la Copa, los premios se cuentan al final
			_maker.awards.tell_news(p)


## Apunta lo que ha hecho en esta partida, una sola vez.
func report(p: ServerPlayer) -> void:
	if p.is_bot() or _reported.has(p.id):
		return
	_reported[p.id] = true
	_maker.awards.report(p.account, _deeds(p))


## A quien se espera, para que los demas lo lean.
func _tell_missing() -> void:
	var missing := []
	for p in people():
		if not _ready_ids.has(p.id):
			missing.append(p.character.name)
	for p in people():
		if _ready_ids.has(p.id):
			_net.send_match_waiting(p.id, missing)


# ---------- Lo que rellena cada modo ----------

func _on_setup() -> void: pass
func _on_added(_p: ServerPlayer) -> void: pass
func _on_removed(_p: ServerPlayer) -> void: pass
func _on_countdown() -> void: pass
func _on_play() -> void: pass
func _on_step() -> void: pass
func _on_result() -> void: pass

## Uno sale y otro ocupa su sitio, en cualquier momento antes del resultado. new es persona o bot, igual que old.
func _on_swapped(_old: ServerPlayer, _new: ServerPlayer) -> void: pass

## Ya no juega ni mira: que su pantalla lo olvide.
func _send_free(_peer: int) -> void: pass

## Los jugadores, de mejor a peor.
func ranking() -> Array[ServerPlayer]: return players.duplicate()

## Lo que ha hecho esa persona y puede valer un premio: hecho de Awards.FACTS -> cuanto. No decide si lo da.
func _deeds(_p: ServerPlayer) -> Dictionary: return {}

## Esa persona se va, y aun esta en players.
func _on_leaving(_p: ServerPlayer) -> void: pass

## Si cuenta como partida terminada para esa persona. Hace falta para abrir los portales cerrados.
func _completed(_p: ServerPlayer) -> bool: return true

## Donde espera el cuerpo de quien mira. Nadie lo ve.
func stand() -> Transform3D: return Transform3D.IDENTITY

## Todo el estado, a quien llega a mirar.
func show_to(_p: ServerPlayer) -> void: pass

## A quien se puede mirar.
func can_follow(_p: ServerPlayer) -> bool: return true

## Esa persona ha empezado a mirar a otro: lo que tenga que saber de el.
func followed(_p: ServerPlayer) -> void: pass

## Donde aparece quien acaba de llegar al mapa.
func arrival(_p: ServerPlayer) -> Transform3D: return Transform3D.IDENTITY

## Tras cada input simulado, no una vez por tick: quien se pone al dia de golpe no debe saltarse nada.
func moved(_p: ServerPlayer) -> void: pass

## Si el mapa que acaba de cargar esa persona es para entrar en esta partida.
func awaits(_p: ServerPlayer) -> bool: return state == State.WAITING

## Se le ha cortado la conexion. Si el modo le guarda el sitio, has_seat dira que puede volver.
func keep_seat(_p: ServerPlayer) -> void: pass
func has_seat(_p: ServerPlayer) -> bool: return false

## A quien hay que ver aunque este lejos.
func always_seen(_p: ServerPlayer) -> bool: return false

## Los animales de su mapa, o null si no hay.
func fauna() -> FaunaSim: return null

## Lo que ataca en su mapa, si lo hay. Viaja como los animales, pero con cada foto: hay que verlo venir.
func has_enemies() -> bool: return false
func enemies_shown() -> Array: return []

## Un aviso rapido a su equipo.
func call_out(_p: ServerPlayer, _what: int) -> void: pass

## Volver a un sitio seguro del mapa, porque lo pide o porque se ha caido fuera.
func rescue(_p: ServerPlayer) -> void: pass

## Las trampas que esa persona ve, si el modo las tiene.
func traps_for(_p: ServerPlayer) -> Array[Snapshot.Trap]: return []

## Lo que piensa un bot de este modo.
func make_brain() -> BotBrain: return null
