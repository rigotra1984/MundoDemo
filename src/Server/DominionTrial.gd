class_name DominionTrial
extends Node
## Comprueba Dominio sin jugarlo: lo que se tarda en llegar a cada zona, los casos que en una partida casi nunca salen
## y partidas enteras de bots, para ver si algun lado del mapa tiene ventaja. Lo ejecuta scripts/probar.sh, y
## scripts/dominio.sh para medir el equilibrio:  godot --headless --path . -- --pruebas-dominio
## Con --parte=casos, rutas o partidas hace solo eso; --partidas=4 dice cuantas. Escribe una linea por prueba,
## "[prueba] bien ..." o "[prueba] MAL ...", y al final "[prueba] fin".

const BLUE := 1
const RED := 2
const OWN := 0
const CENTER := 1
const THEIRS := 2

var _server: GameServer
var _mode: DominionMode
var _next_id := 500


func _ready() -> void:
	_run.call_deferred()


func _check(good: bool, what: String) -> void:
	print("[prueba] %s %s" % ["bien" if good else "MAL ", what])


func _run() -> void:
	var net := NetApi.new()
	add_child(net)
	_server = GameServer.start_offline(self, net, Platform.arg("data", "user://pruebas"))
	_server.set_physics_process(false) # los ticks los da esta prueba
	await get_tree().physics_frame
	match Platform.arg("parte"): # cada una por su lado, para que quien las lance las ponga a la vez
		"casos": _cases()
		"rutas": _routes()
		"partidas": await _whole_matches()
		_:
			_cases()
			_routes()
			await _whole_matches()
	print("[prueba] fin")
	get_tree().quit()


func _cases() -> void:
	_captures()
	_undone()
	_contested()
	_many_are_not_faster()
	_scores()
	_owner_disconnects()
	_silent()
	_knocked_out()
	_jumped()
	_both_reach()
	_time_up()
	_calls()
	_even_teams()


# ---------- Piezas ----------

## Una partida de 3 contra 3 ya empezada, con dos personas que solo se mueven si la prueba las mueve.
func _new_game(people := 2, bots := 5) -> void:
	if _mode:
		for p in _mode.players: # en las partidas enteras, la persona tambien juega con cerebro de bot
			if p.id > 0:
				p.brain = null
		for p in _mode.people():
			_mode._maker.left(p)
			p.motor.queue_free()
		_tick(1)
	var who: Array[ServerPlayer] = []
	for i in people:
		var p := ServerPlayer.new()
		p.id = _next_id
		_next_id += 1
		p.character = CharacterData.random("Prueba" + char(65 + i))
		p.character.id = str(p.id)
		_server._add_motor(p, Transform3D(Basis.IDENTITY, Vector3(0, 3, 50)))
		who.append(p)
	var maker := _server._matches
	maker._start(maker.doors["dominio"], who, bots, 1, true)
	_mode = maker._matches[-1]
	for p in who:
		maker._on_loaded_by(p)
	_tick(1)
	_tick(Match.COUNTDOWN_SECONDS * Protocol.TICK_RATE + 1)


func _tick(times: int, bots := false) -> void:
	for i in times:
		_server._tick += 1
		for p: ServerPlayer in _mode.players.duplicate():
			_move(p, p.brain.think(p.motor) if p.is_bot() and bots else PlayerInput.new())
		_server._matches.step(_server._tick)


func _move(p: ServerPlayer, input: PlayerInput) -> void:
	if not p.is_bot():
		p.last_processed += 1
		p.seen = _server._tick
	p.motor.simulate(input)
	_server._matches.moved(p)


## En una zona, a esos metros de su centro.
func _put(p: ServerPlayer, zone: int, off := Vector3.ZERO, yaw := 0.0) -> void:
	p.place(Transform3D(Basis(Vector3.UP, yaw), _mode.field.zones[zone].global_position + off), 0, 1)


func _of(team: int) -> ServerPlayer:
	for p in _mode.people():
		if _mode._seats[p.id].team == team:
			return p
	return null


func _home(p: ServerPlayer) -> void:
	p.place(_mode.field.spot(_mode._seats[p.id].team, 0), 0, 1)


# ---------- Casos ----------

func _captures() -> void:
	_new_game()
	var a := _of(BLUE)
	var b := _of(RED)
	var z := _mode.status[CENTER]
	_put(a, CENTER)
	_tick(ControlZone.HOLD - 1)
	var before := z.owner
	_tick(1)
	_check(before == 0 and z.owner == BLUE and _mode._seats[a.id].captures == 1, "una zona neutral es tuya a los 5 s")
	_home(a)
	_put(b, CENTER)
	_tick(ControlZone.HOLD - 1)
	before = z.owner
	_tick(1)
	_check(before == BLUE and z.owner == 0, "la del rival, a los 5 s queda neutral")
	_tick(ControlZone.HOLD)
	_check(z.owner == RED and _mode._seats[b.id].captures == 1, "y a los 10 es tuya")


func _undone() -> void:
	_new_game()
	var a := _of(BLUE)
	var z := _mode.status[CENTER]
	_put(a, CENTER)
	_tick(200)
	_home(a)
	_tick(200)
	_check(z.owner == 0 and z.tilt == 0, "si te vas a medias, se deshace")
	_put(a, CENTER)
	_tick(ControlZone.HOLD)
	_home(a)
	_tick(300)
	_check(z.owner == BLUE and z.tilt == ControlZone.HOLD, "una zona tuya lo sigue siendo sin nadie dentro")


func _contested() -> void:
	_new_game()
	var a := _of(BLUE)
	var b := _of(RED)
	var z := _mode.status[CENTER]
	_put(a, CENTER, Vector3(-4, 0, 0))
	_tick(100)
	_put(b, CENTER, Vector3(4, 0, 0))
	_tick(1)
	var half := z.tilt
	_tick(200)
	_check(half > 90 and z.tilt == half and z.inside == ControlZone.BOTH, "con los dos equipos dentro, se para donde estaba")
	_home(b)
	_tick(ControlZone.HOLD - half)
	_check(z.owner == BLUE, "y al quedarse solo, sigue desde ahí")


func _many_are_not_faster() -> void:
	_new_game()
	var i := 0
	for p in _mode.players:
		if _mode._seats[p.id].team == BLUE:
			_put(p, CENTER, Vector3(i * 2 - 2, 0, 0))
			i += 1
	_tick(ControlZone.HOLD - 1)
	var before := _mode.status[CENTER].owner
	_tick(1)
	_check(i == 3 and before == 0 and _mode.status[CENTER].owner == BLUE, "tres no capturan más deprisa que uno")


func _scores() -> void:
	_new_game()
	_mode.status[OWN].owner = BLUE
	_mode.status[OWN].tilt = ControlZone.HOLD
	_mode.status[CENTER].owner = BLUE
	_mode.status[CENTER].tilt = ControlZone.HOLD
	_mode.status[THEIRS].owner = RED
	_mode.status[THEIRS].tilt = -ControlZone.HOLD
	_tick(10 * Protocol.TICK_RATE)
	_check(_mode.points(BLUE) == 20 and _mode.points(RED) == 10, "cada zona da un punto por segundo")
	_mode.earned[BLUE] = DominionField.TO_WIN * Protocol.TICK_RATE - 3
	_tick(1)
	_check(_mode.state == Match.State.PLAYING, "con 199, se sigue")
	_tick(1)
	_check(_mode.state == Match.State.RESULT and _mode.winner() == BLUE and _mode.points(BLUE) == DominionField.TO_WIN, "con 200 se gana")


func _owner_disconnects() -> void:
	_new_game()
	var a := _of(BLUE)
	_put(a, CENTER)
	_tick(ControlZone.HOLD + 10)
	_mode._maker.left(a)
	_tick(60)
	_check(_mode.status[CENTER].owner == BLUE and _mode.status[CENTER].inside == ControlZone.NOBODY, "se le corta al que está dentro: la zona sigue siendo suya, y él ya no cuenta")
	_check(_mode._count(BLUE) == 3 and _mode.players.size() == 6, "un bot ocupa su sitio")
	_mode._maker._bring(a, _mode)
	_mode._maker._on_loaded_by(a)
	_tick(70)
	_check(_mode._count(BLUE) == 3 and _mode.players.size() == 6 and _mode._seats[a.id].team == BLUE and _mode._seats[a.id].captures == 1 and not a.motor.held(), "vuelve y recupera su sitio, con lo que llevaba")


func _silent() -> void:
	_new_game()
	var a := _of(BLUE)
	_put(a, CENTER)
	_tick(30)
	for i in TeamMatch.SILENT_TICKS + 2:
		_server._tick += 1
		_server._matches.step(_server._tick)
	_check(_mode.status[CENTER].inside == ControlZone.NOBODY, "quien deja de responder no retiene la zona")


func _knocked_out() -> void:
	_new_game()
	var a := _of(BLUE)
	var b := _of(RED)
	_put(a, OWN, Vector3(7.8, 0, -3))
	_put(b, OWN, Vector3(6.6, 0, -3), -PI / 2)
	_tick(3)
	var input := PlayerInput.new()
	input.yaw = -PI / 2
	for i in 60: # un empujon cargado hacia fuera
		_server._tick += 1
		input.buttons = PlayerInput.PUSH if i < 57 else 0
		_move(b, input)
		_move(a, PlayerInput.new())
		_mode.step(_server._tick)
	var ticks := 0
	while not _mode._seats[a.id].down and ticks < 200:
		_tick(1)
		ticks += 1
	_check(_mode._seats[a.id].down and _mode._seats[b.id].knocks == 1, "tirarlo al vacío es un derribo")
	ticks = 0
	while _mode._seats[a.id].down and ticks < 600:
		_tick(1)
		ticks += 1
	_check(absi(ticks - 300) <= 3 and a.motor.global_position.distance_to(_mode.field.spot(BLUE, 0).origin) < 8 and a.motor.shield > 60, "vuelve a su base a los %.1f s, y protegido" % (ticks * Protocol.DT))


func _jumped() -> void:
	_new_game()
	var a := _of(BLUE)
	_put(a, OWN, Vector3(11, 1, -4))
	_tick(90)
	_check(_mode._seats[a.id].down and _mode.players.all(func(p: ServerPlayer) -> bool: return _mode._seats[p.id].knocks == 0), "si te caes tú, vuelves igual, pero no es derribo de nadie")


func _both_reach() -> void:
	_new_game()
	for team: int in [1, 2]:
		_mode.earned[team] = DominionField.TO_WIN * Protocol.TICK_RATE - 1
	_mode.status[OWN].owner = BLUE
	_mode.status[OWN].tilt = ControlZone.HOLD
	_mode.status[THEIRS].owner = RED
	_mode.status[THEIRS].tilt = -ControlZone.HOLD
	_tick(1)
	_check(_mode.state == Match.State.PLAYING and _mode.extra and _mode.winner() == 0, "si los dos llegan a 200 a la vez, sigue: gana la próxima captura")
	_tick(120)
	_check(_mode.winner() == 0 and _mode.points(BLUE) == DominionField.TO_WIN, "y ya no se suman puntos")
	_put(_of(RED), CENTER)
	_tick(ControlZone.HOLD)
	_check(_mode.state == Match.State.RESULT and _mode.winner() == RED, "que decide la partida")


func _time_up() -> void:
	_new_game()
	_mode.earned[RED] = 600
	_mode._ends_at = _server._tick + 1
	_tick(1)
	_check(_mode.state == Match.State.RESULT and _mode.winner() == RED, "al acabar el tiempo gana quien lleve más")
	_new_game()
	_mode._ends_at = _server._tick + 1
	_tick(1)
	_check(_mode.extra and _mode.state == Match.State.PLAYING, "con empate, muerte súbita")
	_tick(DominionMode.SUDDEN_SECONDS * Protocol.TICK_RATE)
	_check(_mode.state == Match.State.RESULT and _mode.winner() == 0, "y si nadie captura, empate")


func _calls() -> void:
	var good := true
	for team: int in [BLUE, RED]:
		_new_game()
		var p := _of(team)
		_mode.call_out(p, 1)
		good = good and _mode._meant_for(p, _mode._seats[p.id]) == CENTER
		_tick(DominionMode.CALL_TICKS)
		_mode.call_out(p, 0)
		good = good and _mode._meant_for(p, _mode._seats[p.id]) == (OWN if team == BLUE else THEIRS)
		for i in 9: # con el centro libre y una persona de camino, no hacen falta todos alli
			_tick(1)
		_mode.call_out(p, 77)
		good = good and _mode._seats[p.id].call == 0
	_check(good, "los bots entienden a qué zona dices que vas")
	_new_game()
	var a := _of(BLUE)
	_put(a, CENTER)
	for i in 8:
		_mode._assign()
		_tick(30, true)
		_put(a, CENTER)
	var there := _mode.players.filter(func(p: ServerPlayer) -> bool: return p.is_bot() and _mode._seats[p.id].team == BLUE and _mode._seats[p.id].zone == CENTER).size()
	_check(there < 2, "si vas al centro, no te siguen todos")


func _even_teams() -> void:
	for n: int in [1, 2, 3, 5]:
		_new_game(n)
		_check(absi(_mode._people_in(1) - _mode._people_in(2)) <= 1 and _mode._count(1) == _mode._count(2), "%d personas, repartidas en equipos iguales" % n)


# ---------- Distancias ----------

func _routes() -> void:
	_new_game()
	const WANTED := [Vector2(5, 7.5), Vector2(8, 11.5), Vector2(14, 18)] # segundos hasta pisar cada zona
	for team: int in [BLUE, RED]:
		for i in 3:
			var zone := DominionField.seen_by(team, i)
			var m := PlayerMotor.new()
			_mode.field.add_child(m)
			m.global_position = _mode.field.spot(team, 2).origin
			var brain := DominionBrain.new()
			brain.enlist(_mode.field, 2, 1, team)
			brain.status = _mode.status
			brain.zone = zone
			var ticks := 0
			while ticks < 3600 and not _mode.field.zones[zone].contains(m.global_position):
				ticks += 1
				m.simulate(brain.think(m))
			var time := ticks * Protocol.DT
			_check(time >= WANTED[i].x and time <= WANTED[i].y, "el equipo %s llega a %s en %.1f s" % [Arena.TEAM_NAMES[team], ["su zona", "el centro", "la del rival"][i], time])
			m.queue_free()
	for i in 3:
		var doors := 0
		for f in _mode.field._floors.size():
			if _mode.field._floors[f].has_point(Vector2(_mode.field.zones[i].global_position.x, _mode.field.zones[i].global_position.z)):
				doors = _mode.field._on[f].size()
		_check(doors >= 2, "%s tiene %d entradas" % [DominionField.ZONES[i], doors])


# ---------- Partidas ----------

## Partidas de bots iguales y con el reloj de verdad. La persona que hace falta para que haya partida piensa como un
## bot mas, y el equipo la cuenta como tal. La ultima linea la suma scripts/dominio.sh.
func _whole_matches() -> void:
	var games := Platform.arg("partidas", "3").to_int()
	var bots := Platform.arg("bots", "5").to_int()
	var wins := [0, 0, 0]
	var changes := 0
	var fewest := 999
	var turned := 0
	var seconds := 0
	var falls := 0
	var knocks := 0
	var ended := true
	for i in games:
		_new_game(1, bots)
		await get_tree().physics_frame # suelta el mapa de la anterior: si no, cada una va mas lenta. De fisica: move_and_slide usa su delta
		var me := _mode.people()[0]
		me.brain = DominionBrain.new()
		me.character.kind = randi() % CharacterOptions.CLASSES.size()
		_mode._enlist(me)
		_mode._assign()
		var half := 0
		var start := _server._tick
		while _mode.state == Match.State.PLAYING and _server._tick - start < 9 * 60 * Protocol.TICK_RATE:
			_tick(1, true)
			if half == 0 and maxi(_mode.points(1), _mode.points(2)) >= DominionField.TO_WIN / 2:
				half = _mode.winner() if _mode.winner() != 0 else -1
		ended = ended and _mode.state == Match.State.RESULT
		var won := _mode.winner()
		wins[won] += 1
		changes += _mode._changes
		fewest = mini(fewest, _mode._changes)
		falls += _mode._falls
		for s: TeamMatch.TeamSeat in _mode._seats.values():
			knocks += s.knocks
		seconds += (_server._tick - start) / Protocol.TICK_RATE
		if half > 0 and won > 0 and half != won:
			turned += 1
	_check(ended, "%d partidas de bots, y todas terminan" % games)
	_check(changes / float(games) >= 6, "cambian de dueño %.1f veces por partida (la que menos, %d)" % [changes / float(games), fewest])
	print("[equilibrio] %d %d %d %d %d %d %d %d %d" % [games, wins[1], wins[2], wins[0], changes, turned, seconds, falls, knocks])
