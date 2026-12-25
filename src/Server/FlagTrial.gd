class_name FlagTrial
extends Node
## Comprueba la Guerra de Banderas sin jugarla: cuanto se tarda en cruzar por cada ruta y los casos que en una
## partida casi nunca salen. Lo ejecuta scripts/probar.sh:  godot --headless --path . -- --pruebas-banderas
## Escribe una linea por prueba, "[prueba] bien ..." o "[prueba] MAL ...", y al final "[prueba] fin".

const F := FlagField.FlagState
const BLUE := 1
const RED := 2

var _server: GameServer
var _mode: FlagMode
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
	await _routes()
	_both_at_once()
	_dropped_in_water()
	_out_of_reach()
	_let_go()
	_knocked_out()
	_carrier_disconnects()
	_last_tick()
	_sudden_death()
	_even_teams()
	print("[prueba] fin")
	get_tree().quit()


# ---------- Piezas ----------

## Una partida de 3 contra 3 ya empezada, con dos personas que solo se mueven si la prueba las mueve.
func _new_game(people := 2) -> Array[ServerPlayer]:
	if _mode:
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
	maker._start(maker.doors["banderas"], who, 5, 1, true)
	_mode = maker._matches[-1]
	for p in who:
		maker._on_loaded_by(p)
	_tick(1)
	_tick(Match.COUNTDOWN_SECONDS * Protocol.TICK_RATE + 1, false)
	return who


func _tick(times: int, bots := false) -> void:
	for i in times:
		_server._tick += 1
		for p in _mode.players:
			if not p.is_bot():
				p.last_processed += 1
			p.motor.simulate(p.brain.think(p.motor) if p.is_bot() and bots else PlayerInput.new())
			_server._matches.moved(p)
		_server._matches.step(_server._tick)


func _put(p: ServerPlayer, at: Vector3) -> void:
	p.place(Transform3D(Basis.IDENTITY, at), 0, 1)


func _of(team: int) -> ServerPlayer:
	for p in _mode.people():
		if _mode._seats[p.id].team == team:
			return p
	return null


func _steal(p: ServerPlayer) -> void:
	_put(p, _mode.field.stand(FlagField.rival_of(_mode._seats[p.id].team)))
	_tick(2)


## Cada bandera en un solo sitio, y lo que dice cada jugador coincide.
func _sane() -> bool:
	var carrying := _mode.players.filter(func(p: ServerPlayer) -> bool: return p.motor.carrying).map(func(p: ServerPlayer) -> int: return p.id)
	var carried := []
	for team: int in [1, 2]:
		if _mode._flags[team].state == F.CARRIED:
			carried.append(_mode._flags[team].carrier)
	carrying.sort()
	carried.sort()
	return carrying == carried


# ---------- Casos ----------

func _routes() -> void:
	_new_game()
	var field := _mode.field
	var times := {}
	for name: String in FlagField.ROUTES:
		var m := PlayerMotor.new()
		field.add_child(m)
		m.global_position = field.stand(BLUE)
		var brain := FlagBrain.new()
		brain.enlist(field, 2, 1, BLUE)
		brain._prefer = FlagField.ROUTES[name]
		brain._truce = 1 << 30
		brain.flags[BLUE].at = field.stand(BLUE)
		brain.flags[RED].at = field.stand(RED)
		var ticks := 0
		var crossed := -1
		var trail := []
		while ticks < 3600 and m.global_position.distance_to(field.stand(RED)) > FlagMode.TOUCH:
			ticks += 1
			m.simulate(brain.think(m))
			if absf(m.global_position.x - field.global_position.x) < 1:
				crossed = field.zone_at(m.global_position)
			if ticks % 120 == 0:
				trail.append("%.0v" % (m.global_position - field.global_position))
			if ticks % 600 == 0:
				await get_tree().physics_frame
		times[name] = ticks * Protocol.DT
		_check(ticks < 3600 and crossed == FlagField.ROUTES[name], "por %s se llega en %.1f s" % [name, times[name]])
		if ticks >= 3600:
			print("[prueba] camino: ", ", ".join(PackedStringArray(trail)))
		m.queue_free()
	_check(times["Puente"] >= 15 and times["Puente"] <= 20, "el puente cuesta entre 15 y 20 s")
	for name: String in ["Cueva", "Agua"]:
		var more: float = 100 * (times[name] / times["Puente"] - 1)
		_check(more >= 20 and more <= 40, "por %s se tarda un %.0f %% más" % [name, more])


func _both_at_once() -> void:
	_new_game()
	var a := _of(BLUE)
	var b := _of(RED)
	_put(a, _mode.field.stand(RED))
	_put(b, _mode.field.stand(BLUE))
	_tick(2)
	_check(a.motor.carrying and b.motor.carrying and _sane(), "las dos banderas cogidas a la vez")
	_put(a, _mode.field.stand(BLUE))
	a.motor.load_up(true)
	_tick(5)
	_check(_mode.score == [0, 0, 0], "sin la tuya en casa no se puntúa")
	b.motor.global_position = _mode.field.stand(BLUE) + Vector3(8, 0, 0)
	_mode._drop_from(b)
	a.motor.global_position = b.motor.global_position
	_tick(1)
	_check(_mode._flags[BLUE].state == F.HOME and _mode._seats[a.id].returns == 1, "tocar la propia la devuelve")
	a.motor.global_position = _mode.field.stand(BLUE)
	_tick(1)
	_check(_mode.score[BLUE] == 1 and _sane(), "y entonces sí se captura")


func _dropped_in_water() -> void:
	_new_game()
	var a := _of(BLUE)
	_steal(a)
	a.motor.global_position = _mode.field.global_position + Vector3(0, -5, -10)
	_mode._drop_from(a)
	var flag := _mode._flags[RED]
	_check(flag.state == F.DOWN and absf(WaterVolume.depth_at(flag.at) - 0.9) < 0.05, "soltada en el agua, flota")
	_put(a, flag.at + Vector3(0, -0.3, 0))
	_tick(FlagMode.LET_GO_TICKS + 5)
	_check(a.motor.swimming and a.motor.carrying and _sane(), "y se coge nadando")
	_mode._drop_from(a)
	a.motor.global_position = _mode.field.stand(BLUE)
	_tick(FlagMode.LOOSE_TICKS + 1)
	_check(flag.state == F.HOME, "sola, vuelve a los 10 s")


func _out_of_reach() -> void:
	_new_game()
	var a := _of(BLUE)
	_steal(a)
	a.motor.global_position = _mode.field.global_position + Vector3(95, 3, 0)
	_mode._drop_from(a)
	_check(_mode._flags[RED].state == F.HOME and not a.motor.carrying, "si cae donde no se llega, vuelve a casa")


func _let_go() -> void:
	_new_game()
	var a := _of(BLUE)
	_steal(a)
	_put(a, _mode.field.global_position + Vector3(40, 2, 5))
	a.motor.load_up(true)
	_tick(10)
	var input := PlayerInput.new()
	input.buttons = PlayerInput.DOWN
	a.motor.simulate(input)
	_mode.moved(a)
	_check(_mode._flags[RED].state == F.DOWN and not a.motor.carrying and _sane(), "se suelta queriendo")
	_tick(10)
	_check(_mode._flags[RED].state == F.DOWN, "y no se vuelve a coger en el acto")


func _knocked_out() -> void:
	_new_game()
	var a := _of(BLUE)
	var b := _of(RED)
	_steal(a)
	_put(a, _mode.field.global_position + Vector3(0, 3.2, 1.8))
	a.motor.load_up(true)
	_put(b, _mode.field.global_position + Vector3(0, 3.2, 0.6))
	_tick(5)
	var input := PlayerInput.new()
	input.yaw = PI
	for i in 60: # un empujon cargado hacia el rio
		_server._tick += 1
		b.seen = _server._tick
		b.last_processed += 1
		a.last_processed += 1
		input.buttons = PlayerInput.PUSH if i < 55 else 0
		b.motor.simulate(input)
		_mode.moved(b)
		a.motor.simulate(PlayerInput.new())
		_mode.moved(a)
		_mode.step(_server._tick)
	_check(not a.motor.carrying and _mode._loose == 1 and _sane(), "un empujón cargado hace soltarla")
	var ticks := 0
	while not _mode._seats[a.id].down and ticks < 200:
		_tick(1)
		ticks += 1
	_check(_mode._seats[a.id].down and _mode._seats[b.id].knocks == 1, "tirarlo al río es un derribo")
	ticks = 0
	while _mode._seats[a.id].down and ticks < 600:
		_tick(1)
		ticks += 1
	_check(absi(ticks - 300) <= 3 and a.motor.global_position.distance_to(_mode.field.stand(BLUE)) < 20 and a.motor.shield > 60, "vuelve a su base a los %.1f s, y protegido" % (ticks * Protocol.DT))


func _carrier_disconnects() -> void:
	_new_game()
	var a := _of(BLUE)
	_steal(a)
	_put(a, _mode.field.global_position + Vector3(40, 2, 5))
	a.motor.load_up(true)
	_tick(1)
	_mode._maker.left(a)
	_check(_mode._flags[RED].state == F.DOWN and _sane(), "se le corta al que la lleva: queda en el suelo")
	_check(_mode._count(BLUE) == 3 and _mode.players.size() == 6, "un bot ocupa su sitio")
	_tick(30, true)
	_mode._maker._bring(a, _mode)
	_check(_mode._count(BLUE) == 3 and _mode.players.size() == 6 and _mode._seats[a.id].team == BLUE, "vuelve y recupera su sitio")
	_mode._maker._on_loaded_by(a)
	_tick(70)
	_check(_mode._playing(a) and a.motor.can_fight() and not a.motor.held(), "y juega")


func _last_tick() -> void:
	_new_game()
	var a := _of(BLUE)
	_steal(a)
	_put(a, _mode.field.global_position + Vector3(-40, 2, 5))
	a.motor.load_up(true)
	_mode._ends_at = _server._tick + 5
	_tick(4)
	a.motor.global_position = _mode.field.stand(BLUE)
	_tick(1)
	_check(_mode.score[BLUE] == 1 and _mode.state == Match.State.RESULT and _mode.winner() == BLUE, "captura en el último tick: vale")


func _sudden_death() -> void:
	_new_game()
	_mode._ends_at = _server._tick + 1
	_tick(1)
	_check(_mode.sudden and _mode.state == Match.State.PLAYING, "con empate, muerte súbita")
	var b := _of(RED)
	_steal(b)
	b.motor.global_position = _mode.field.stand(RED)
	_tick(1)
	_check(_mode.state == Match.State.RESULT and _mode.winner() == RED, "que acaba con una captura")
	_new_game()
	_mode._ends_at = _server._tick + 1
	_tick(1 + FlagMode.SUDDEN_SECONDS * Protocol.TICK_RATE)
	_check(_mode.state == Match.State.RESULT and _mode.winner() == 0, "o en empate a los 2 minutos")


func _even_teams() -> void:
	for n: int in [1, 2, 3, 5]:
		_new_game(n)
		_check(absi(_mode._people_in(1) - _mode._people_in(2)) <= 1 and _mode._count(1) == _mode._count(2), "%d personas, repartidas en equipos iguales" % n)
