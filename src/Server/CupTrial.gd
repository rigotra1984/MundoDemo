class_name CupTrial
extends Node
## Comprueba la Copa sin jugarla: caer en cada ronda, desconectarse en el peor momento, mirar, apostar, los portales
## cerrados y que al acabar no quede ningun mapa. Las rondas las acaba la prueba, con el orden que quiere: una Copa
## jugada de verdad es cosa de RunnerBot (--race=copa).
## Lo ejecuta scripts/probar.sh:  godot --headless --path . -- --pruebas-copa
## Escribe una linea por prueba,
## "[prueba] bien ..." o "[prueba] MAL ...", y al final "[prueba] fin".

var _server: GameServer
var _maker: MatchMaker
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
	_maker = _server._matches
	await get_tree().physics_frame
	for one: Callable in [_locked, _old_saves, _falls_in_each_round, _teams, _late, _leaves_between, _comes_back, _back_between,
			_watching, _bets, _everyone_leaves, _again, _two_people]:
		one.call()
		await _clean(one.get_method())
	print("[prueba] fin")
	get_tree().quit()


# ---------- Piezas ----------

func _person(finished: Array[String] = ["circuito", "gallinero", "arena"]) -> ServerPlayer:
	var p := ServerPlayer.new()
	p.id = _next_id
	_next_id += 1
	p.character = CharacterData.random("Prueba%d" % p.id)
	p.character.id = str(p.id)
	p.character.finished = finished
	p.account = p.character.id
	_enter(p)
	return p


## Entra al mundo, como si acabara de conectarse.
func _enter(p: ServerPlayer) -> void:
	var s := GameServer.Session.new()
	s.peer = p.id
	s.player = p
	_server._sessions[p.id] = s
	_server._add_motor(p, Transform3D(Basis.IDENTITY, Vector3(-39, 2.5, -11)))
	p.door = "copa"


func _disconnect(p: ServerPlayer) -> void:
	_server._on_disconnected(p.id)


## Vuelve con el mismo personaje y otra conexion.
func _reconnect(old: ServerPlayer) -> ServerPlayer:
	var p := ServerPlayer.new()
	p.id = _next_id
	_next_id += 1
	p.character = old.character
	_enter(p)
	return p


func _start(who: Array[ServerPlayer], load_now := true) -> Cup:
	_maker._start(_maker.doors["copa"], who, 0, 1, false)
	if load_now:
		for p in who:
			_maker._on_loaded(p.id)
	return who[0].cup


func _tick(times: int) -> void:
	for i in times:
		_server._tick += 1
		for p in _server.people():
			p.last_processed += 1
			p.motor.simulate(PlayerInput.new())
			_maker.moved(p)
		for b: ServerPlayer in _server._bots.duplicate():
			b.motor.simulate(b.brain.think(b.motor))
			_maker.moved(b)
		_maker.step(_server._tick)


func _load_all(cup: Cup) -> void:
	for p: ServerPlayer in cup.people.duplicate():
		_maker._on_loaded(p.id)


## Hasta que se este jugando la ronda actual.
func _to_play(cup: Cup) -> void:
	_load_all(cup)
	var ticks := 0
	while cup.game.state != Match.State.PLAYING and ticks < 1200:
		_tick(1)
		ticks += 1


## Acaba la ronda con ese orden; los demas, detras.
func _finish(cup: Cup, first: Array) -> void:
	var m := cup.game
	var order := first.duplicate()
	for p in m.players:
		if not order.has(p):
			order.append(p)
	for i in order.size():
		var id: int = order[i].id
		if m is RaceMode:
			m._runs[id].ticks = 1000 + i
		elif m is ArenaMode:
			m._fighters[id].wins = 10 - i
		else:
			m._seats[id].brought = 100 - i * 10
	m.finish()
	_tick(1)


func _to_next(cup: Cup) -> void:
	var from := cup.number
	var ticks := 0
	while cup.number == from and cup.state == Cup.State.PLAY and ticks < 1200:
		_tick(1)
		ticks += 1


func _bots_of(cup: Cup) -> Array:
	return cup.game.players.filter(func(p: ServerPlayer) -> bool: return p.is_bot())


func _maps() -> int:
	return _server._world.get_children().filter(func(n: Node) -> bool: return n.name.begins_with("Partida") and not n.is_queued_for_deletion()).size()


## Todo el mundo fuera: no debe quedar nada.
func _clean(what: String) -> void:
	for p in _server.people():
		_disconnect(p)
	_tick(2)
	await get_tree().physics_frame
	var left := _maker._matches.size() + _maker._cups.size() + _maps() + _server._bots.size() - 1 # el de practica
	if left != 0:
		_check(false, "%s deja algo cargado: partidas %d, copas %d, mapas %d, bots %d" % [what, _maker._matches.size(), _maker._cups.size(), _maps(), _server._bots.size() - 1])


# ---------- Casos ----------

func _locked() -> void:
	var p := _person([])
	_maker._on_join(p.id, "copa", NetApi.Join.BOTS, 0, 1, false)
	_check(not p.cup, "sin terminar nada, la Copa no se abre aunque el cliente lo pida")
	_maker.completed(p, "circuito")
	_maker.completed(p, "arena")
	_maker._on_join(p.id, "copa", NetApi.Join.BOTS, 0, 1, false)
	_check(not p.cup and _maker._missing(p, _maker.doors["copa"]) == ["Gran Gallinero"], "con dos de tres, tampoco, y dice cuál falta")
	_maker.completed(p, "gallinero")
	_maker._on_join(p.id, "copa", NetApi.Join.SOLO, 0, 1, false)
	_check(p.cup != null and p.cup.contestants.size() == 8 and p.cup.game.players.size() == 8, "con las tres, entra con siete bots")
	var open := _person()
	var shut := _person(["circuito"])
	for one: ServerPlayer in [open, shut]:
		_maker._on_join(one.id, "copa", NetApi.Join.SEEK, 0, 1, false)
	_check(_maker._groups.size() == 1 and _maker._groups[0].people == [open], "en grupo, solo entra quien la tenga abierta")


func _old_saves() -> void:
	var c := CharacterData.from_save({"Id": "x", "Name": "Vieja", "Cape": true, "HeadGear": true, "BestTimes": {"grande": 6000.0}, "Records": {"arena": 3.0}})
	_check(c.finished.has("circuito") and c.finished.has("arena") and not c.finished.has("gallinero"), "un personaje antiguo conserva lo que ya había terminado")
	var again := CharacterData.from_save(JSON.parse_string(JSON.stringify(c.to_save())))
	_check(again.finished == c.finished and again.best_times == c.best_times, "y se guarda y se lee igual")


func _falls_in_each_round() -> void:
	for falls: int in [0, 1, 2]:
		var p := _person()
		var cup := _start([p])
		for n in 3:
			_to_play(cup)
			var others := cup.game.players.filter(func(o: ServerPlayer) -> bool: return o != p)
			var plays := p.game == cup.game
			if n < falls:
				_finish(cup, [p] + others)
			elif plays:
				_finish(cup, others + [p])
			else:
				_finish(cup, others)
			_to_next(cup)
		var body := cup._of(p)
		_check(cup.state == Cup.State.PODIUM and body.out == falls, "caer en la ronda %d: sigue hasta el podio, y mira si ya no juega" % (falls + 1))
		_check(cup._standings()[0].out < 0 and cup.contestants.filter(func(c: Cup.Contestant) -> bool: return c.out < 0).size() == 1, "y hay un solo campeón")
		_tick(Cup.PODIUM_SECONDS * 60 + 2)
		_check(cup.state == Cup.State.RESULT, "del podio a la tabla final")
		_tick(Cup.RESULT_SECONDS * 60 + 2)
		_check(p.cup == null and not p.away and p.leaps_at > 0 and p.motor.held(), "y al acabar, espera dentro del portal violeta")
		_maker._on_loaded(p.id)
		_tick(120)
		_check(p.leaps_at == 0 and p.motor.grounded and p.motor.global_position.distance_to(_maker.doors["copa"].portal.front().origin) < 6, "y sale de un salto en cuanto ve el valle")


func _teams() -> void:
	var p := _person()
	var cup := _start([p])
	_to_play(cup)
	_finish(cup, cup.game.players.duplicate())
	var place := {}
	for c in cup.contestants:
		place[c.character] = c.place
	_check(cup.contestants.filter(func(c: Cup.Contestant) -> bool: return c.out < 0).size() == 6, "de la carrera pasan 6")
	_to_next(cup)
	_to_play(cup)
	var hens := cup.game as HenMode
	var blue := hens.players.filter(func(o: ServerPlayer) -> bool: return hens._seats[o.id].team == 1).map(func(o: ServerPlayer) -> int: return place[o.character])
	blue.sort()
	_check(blue == [1, 4, 6], "el equipo azul son los puestos 1, 4 y 6")
	var red := hens.players.filter(func(o: ServerPlayer) -> bool: return hens._seats[o.id].team == 2)
	var best := hens.players.filter(func(o: ServerPlayer) -> bool: return hens._seats[o.id].team == 1)[1] as ServerPlayer
	for h in hens.flock.all(): # todas, al corral rojo
		h.pen = 2
	hens._seats[best.id].brought = 9
	hens.finish()
	_tick(1)
	var pass_on := cup.contestants.filter(func(c: Cup.Contestant) -> bool: return c.out < 0).map(func(c: Cup.Contestant) -> CharacterData: return c.character)
	_check(pass_on.size() == 4 and pass_on.has(best.character) and red.all(func(o: ServerPlayer) -> bool: return pass_on.has(o.character)), "pasan los tres que ganan y el mejor del otro equipo")


func _late() -> void:
	var a := _person()
	var b := _person()
	var cup := _start([a, b], false)
	_maker._on_loaded(a.id)
	_tick(Match.LOAD_SECONDS * 60 + 2)
	_check(b.cup == null and not b.away and cup.game.state == Match.State.COUNTDOWN and cup.game.players.size() == 8 and _bots_of(cup).size() == 7, "quien no carga a tiempo vuelve al valle y un bot corre por él")


func _leaves_between() -> void:
	var a := _person()
	var b := _person()
	var cup := _start([a, b])
	_to_play(cup)
	_finish(cup, [a, b])
	_to_next(cup)
	_maker._on_loaded(b.id)
	_disconnect(a)
	_tick(60)
	_check(cup.game.players.size() == 6 and _bots_of(cup).size() == 5 and cup.game.state == Match.State.WAITING, "se corta entre dos mapas: un bot ocupa su sitio")
	_tick(Cup.BETWEEN_SECONDS * 60)
	_check(cup.state == Cup.State.PLAY and _maps() == 1, "la ronda empieza, y solo queda un mapa")


func _comes_back() -> void:
	var a := _person()
	var b := _person()
	var cup := _start([a, b])
	for n in 3:
		_to_play(cup)
		_tick(30)
		var before := cup.game.players.size()
		var slot := cup._of(a).slot
		var race := cup.game as RaceMode
		if race:
			race._runs[a.id].next = 2
		_disconnect(a)
		_tick(30)
		_check(cup.game.players.size() == before and cup.contestants[slot].character != a.character, "ronda %d: se corta y un bot sigue por él" % (n + 1))
		a = _reconnect(a)
		_check(_maker._cup_of(a) == cup, "al volver, la Copa le espera")
		_maker._on_accept(a.id)
		_check(a.watched == cup.game and a.game == null, "mientras carga, solo mira")
		_maker._on_loaded(a.id)
		_check(a.game == cup.game and a.watched == null and cup._of(a).slot == slot and cup.game.players.size() == before and _bots_of(cup).size() == before - 2, "y recupera su sitio")
		if race:
			_check(race._runs[a.id].next >= 2, "con los puntos que llevaba")
		elif cup.game is ArenaMode:
			_check(a.motor.bout > 0 and a.motor.bout_ticks() == cup.game._tick - cup.game._started, "y con el suelo de la ronda en su momento")
		_tick(90)
		_finish(cup, [a, b])
		_to_next(cup)
	_check(cup._standings()[0].character == a.character and a.character.records.get("copa", 0) == 1, "gana la Copa, y se le apunta")
	var gone := _person()
	gone.character = a.character
	_disconnect(a)
	_check(_maker._cup_of(gone) == null and cup._standings()[0].character == a.character, "si el campeón se va del podio, sigue siendo el campeón")


func _back_between() -> void:
	var a := _person()
	var b := _person()
	var cup := _start([a, b])
	_to_play(cup)
	_disconnect(a)
	_finish(cup, cup.game.players.filter(func(p: ServerPlayer) -> bool: return p.is_bot()))
	var alive := cup._kept_for(a.character) != null
	_to_next(cup)
	a = _reconnect(a)
	_maker._on_accept(a.id)
	_maker._on_loaded(a.id)
	_check(alive and a.game == cup.game and cup.game.state == Match.State.WAITING and _bots_of(cup).size() == 5, "vuelve entre dos rondas y juega la siguiente")
	_maker._on_quit(a.id)
	a.door = "copa"
	_check(a.cup == null and _maker._cup_of(a) == null and _maker._pending_door(a) == "", "quien abandona no conserva el sitio")


func _watching() -> void:
	var a := _person()
	var b := _person()
	var cup := _start([a, b])
	_to_play(cup)
	_finish(cup, [b])
	cup._of(a).out = 0 # ha caido, este donde este
	for c in cup.contestants:
		if c.character != a.character and c.out >= 0 and cup.contestants.filter(func(x: Cup.Contestant) -> bool: return x.out < 0).size() < 6:
			c.out = -1
	_to_next(cup)
	_check(a.watched == cup.game and not cup.game.players.has(a), "quien ha caído mira")
	_maker._on_loaded(b.id)
	_tick(Cup.BETWEEN_SECONDS * 60 + 10)
	_check(cup.state == Cup.State.PLAY and a.traveling, "y no hace esperar a nadie, aunque no haya cargado")
	_maker._on_loaded(a.id)
	_tick(200)
	_check(a.follows != null and GameServer._eyes(a) == a.follows, "recibe lo que rodea al que sigue")
	var first := a.follows
	_maker._net.follow_received.emit(a.id)
	_check(a.follows != first and cup.game.players.has(a.follows), "y puede pasar a otro")
	var from := a.motor.global_position
	var input := PlayerInput.new()
	input.move_z = 1
	input.buttons = PlayerInput.PUSH | PlayerInput.JUMP
	for i in 60:
		a.motor.simulate(input)
	_maker._net.rematch_received.emit(a.id)
	_maker._net.race_return_received.emit(a.id)
	_maker._net.call_received.emit(a.id, 0)
	_maker._net.join_received.emit(a.id, "copa", 1, 0, 1, false)
	_check(a.motor.global_position.distance_to(from) < 0.1 and a.motor.charge == 0 and a.game == null and a.watched == cup.game, "pida lo que pida, no hace nada en la partida")
	_disconnect(b)
	_tick(10)
	_check(cup.game.state == Match.State.PLAYING and cup.game.players.size() == 6, "si solo quedan espectadores, los bots siguen")
	_maker._on_quit(a.id)
	_tick(2)
	_check(not a.away and _maps() == 0, "se va cuando quiere, y sin nadie se cierra")


func _bets() -> void:
	var a := _person()
	var b := _person()
	var cup := _start([a, b])
	_to_play(cup)
	cup.bet(a)
	_check(cup._bets.is_empty(), "quien juega no apuesta")
	_finish(cup, cup.game.players.filter(func(p: ServerPlayer) -> bool: return p != a))
	_to_next(cup)
	cup.bet(b)
	_check(cup._bets.is_empty(), "ni quien sigue, entre rondas")
	cup.bet(a)
	var one: int = cup._bets[a.character.id]
	cup.bet(a)
	var two: int = cup._bets[a.character.id]
	_check(one != two and cup.contestants[two].out < 0, "quien ha caído apuesta, y puede cambiar")
	_to_play(cup)
	cup.bet(a)
	_check(cup._bets[a.character.id] == two, "pero no con la ronda empezada")
	_finish(cup, [cup._body_of(cup.contestants[two])])
	_check(cup._tips[a.character.id] == [a.character.name, 1, 1], "y se cuenta el acierto")


func _everyone_leaves() -> void:
	for n in 3:
		var a := _person()
		var b := _person()
		var cup := _start([a, b])
		_to_play(cup)
		for i in n:
			_finish(cup, [a, b])
			_to_next(cup)
			_to_play(cup)
		_maker._on_quit(a.id)
		_disconnect(b)
		_tick(2)
		_check(_maker._cups.is_empty() and _maker._matches.is_empty() and _maps() == 0 and not a.away, "se van todos en la ronda %d: la Copa se cierra" % (n + 1))


func _again() -> void:
	var a := _person()
	var b := _person()
	var cup := _start([a, b])
	for n in 3:
		_to_play(cup)
		_finish(cup, [a, b])
		_maker._on_rematch(a.id)
		_to_next(cup)
	_check(cup._again.is_empty(), "entre rondas no hay revancha")
	var prizes: Array = _maker._store.awards(a.account)
	_check(prizes.has("aspirante") and _maker._store.counts(a.account).copa == [1, 1], "terminar la Copa se apunta, una sola vez")
	_check(prizes.has("capa_copa") == (a.character.records.get(CupPlan.RECORD, 0) > 0), "y ganarla, solo a quien la gana")
	_tick(Cup.PODIUM_SECONDS * 60 + 2)
	_maker._on_rematch(a.id)
	_tick(Cup.AGAIN_SECONDS * 60 + 2)
	_check(a.cup == cup and cup.number == 0 and cup.state == Cup.State.BETWEEN and cup.game.players.size() == 8 and b.cup == null and not b.away, "la revancha es de la Copa entera, con quien la pide")


func _two_people() -> void:
	var a := _person()
	var b := _person()
	var one := _start([a])
	var two := _start([b])
	_to_play(one)
	_to_play(two)
	_check(one != two and one.game.place != two.game.place and _maps() == 2, "dos Copas a la vez, cada una en su mapa")
