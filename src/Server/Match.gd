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

var _maker: MatchMaker
var _net: NetApi
var _tick := 0
var _until := 0 # tick en que acaba el estado actual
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
	players.erase(p)
	_ready_ids.erase(p.id)
	p.game = null
	if people().is_empty():
		state = State.CLOSED
	_on_removed(p)
	if state == State.WAITING:
		_tell_missing()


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
			if waiting.is_empty() or late:
				for p: ServerPlayer in waiting:
					_maker.expel(p, "El mapa tardó demasiado en cargar.")
					if state != State.CLOSED:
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
			if waiting.is_empty() or late:
				for p: ServerPlayer in waiting:
					_maker.expel(p)
				_begin()


func _begin() -> void:
	if state == State.CLOSED:
		return
	state = State.COUNTDOWN
	_until = _tick + COUNTDOWN_SECONDS * Protocol.TICK_RATE
	_ready_ids.clear()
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
	_on_result()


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

## Un aviso rapido a su equipo.
func call_out(_p: ServerPlayer, _what: int) -> void: pass

## Volver a un sitio seguro del mapa, porque lo pide o porque se ha caido fuera.
func rescue(_p: ServerPlayer) -> void: pass

## Las trampas que esa persona ve, si el modo las tiene.
func traps_for(_p: ServerPlayer) -> Array[Snapshot.Trap]: return []

## Lo que piensa un bot de este modo.
func make_brain() -> BotBrain: return null
