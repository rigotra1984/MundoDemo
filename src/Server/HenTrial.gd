class_name HenTrial
extends Node
## Comprueba el Gran Gallinero sin jugarlo: que se pueda arrear, que ninguna gallina se atasque ni desaparezca, y los
## casos que en una partida casi nunca salen. Lo ejecuta scripts/probar.sh:  godot --headless --path . -- --pruebas-gallinero
## Con --parte=casos, arrear o partidas hace solo eso. Escribe una linea por prueba, "[prueba] bien ..." o "[prueba] MAL ...", y al final "[prueba] fin".

const BLUE := 1
const RED := 2

var _server: GameServer
var _mode: HenMode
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
		"arrear": _herding()
		"partidas": await _whole_matches()
		_:
			_cases()
			_herding()
			await _whole_matches()
	print("[prueba] fin")
	get_tree().quit()


func _herding() -> void:
	_alone()
	_never_stuck()


func _cases() -> void:
	_far_away()
	_flees()
	_same_hen()
	_grab_or_push()
	_let_go()
	_pushed()
	_rooster_slips()
	_steal()
	_carrier_disconnects()
	_time_up()
	_draws()
	_even_teams()


# ---------- Piezas ----------

## Una partida de 2 contra 2 ya empezada, con dos personas que solo se mueven si la prueba las mueve.
func _new_game(people := 2) -> void:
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
		p.character.kind = 0
		p.character.id = str(p.id)
		_server._add_motor(p, Transform3D(Basis.IDENTITY, Vector3(0, 3, 50)))
		who.append(p)
	var maker := _server._matches
	maker._start(maker.doors["gallinero"], who, 3, 1, true)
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


## Aparta a todos y deja las gallinas donde diga la prueba.
func _clear() -> void:
	var i := 0
	for p in _mode.players:
		_put(p, Vector3(-26 + i * 2, 0, 15))
		i += 1
	for h in _mode.flock.all():
		_lay(h, Vector3(26 - h.id * 1.5, 0, -15.5))


func _put(p: ServerPlayer, at: Vector3, yaw := 0.0) -> void:
	p.place(Transform3D(Basis(Vector3.UP, yaw), _mode.yard.global_position + at), 0, 1)


func _lay(h: HenFlock.Hen, at: Vector3) -> void:
	h.position = _mode.yard.global_position + at
	h.moved_from = h.position
	h.pen = _mode.yard.pen_at(h.position)
	h.scared = false
	h.dash_until = 0
	h.act = Fauna.Act.EAT
	h.until = _mode.flock._now + 100
	h.trail.fill(h.position)


func _of(team: int) -> ServerPlayer:
	for p in _mode.people():
		if _mode._seats[p.id].team == team:
			return p
	return null


## Un toque de cada uno, a la vez.
func _tap(who: Array) -> void:
	for buttons: int in [PlayerInput.PUSH, 0]:
		_server._tick += 1
		for p in _mode.players:
			var input := PlayerInput.new()
			input.yaw = p.motor.yaw
			input.buttons = buttons if who.has(p) else 0
			_move(p, input)
		_server._matches.step(_server._tick)


func _give(p: ServerPlayer, h: HenFlock.Hen) -> void:
	_mode._take(p, h)


## Cada gallina en un solo sitio, y lo que dice cada jugador coincide.
func _sane() -> bool:
	var held := _mode.flock.all().filter(func(h: HenFlock.Hen) -> bool: return h.holder != 0)
	for h: HenFlock.Hen in held:
		var p := _mode._player(h.holder)
		if not p or _mode._seats[p.id].hen != h or not p.motor.carrying or not p.motor.full_hands:
			return false
	return _mode.flock.all().size() == HenYard.HENS + 1 and held.size() == _mode.players.filter(func(p: ServerPlayer) -> bool: return p.motor.carrying).size()


# ---------- Casos ----------

func _far_away() -> void:
	_new_game()
	var bytes := Fauna.pack(5, 16, _mode.flock.all())
	var farthest := 0.0
	var last := Fauna.State.new()
	last.position = Protocol.origin_of(16) + Vector3(30, 1, -20)
	var back := Fauna.unpack(Fauna.pack(5, 16, [last]))[0]
	farthest = back.position.distance_to(last.position)
	_check(farthest < 0.02 and Fauna.place_of(bytes) == 16, "los animales viajan bien en el mapa más lejano")
	_check(_server._fauna.near(_mode.yard.global_position, 300).is_empty() and _mode.place > 0 and _mode.fauna().near(_mode.yard.global_position, 80).size() == 13, "cada sitio tiene los suyos")


func _flees() -> void:
	_new_game()
	_clear()
	var h := _mode.flock.all()[0]
	var a := _of(BLUE)
	_lay(h, Vector3(0, 0, 6))
	_put(a, Vector3(-2, 0, 6))
	a.motor.velocity = Vector3(7, 0, 0)
	_mode.flock.step([_herder(a, 7)])
	_mode.flock.step([_herder(a, 7)])
	_mode.flock.step([_herder(a, 7)])
	_check(h.scared, "corriendo, a 2 m se asusta")
	_lay(h, Vector3(0, 0, 6))
	for i in 3:
		_mode.flock.step([_herder(a, 2.5)])
	_check(not h.scared, "despacio, no")
	_lay(h, Vector3(-24, 0, 0))
	_put(a, Vector3(-23, 0, 0))
	for i in 3:
		_mode.flock.step([_herder(a, 7)])
	_check(not h.scared, "la de tu corral no se asusta de ti")
	var b := _of(RED)
	_put(b, Vector3(-23, 0, 0))
	for i in 3:
		_mode.flock.step([_herder(b, 7)])
	_check(h.scared, "pero sí del rival")


func _herder(p: ServerPlayer, speed: float) -> HenFlock.Herder:
	var who := HenFlock.Herder.new()
	who.id = p.id
	who.team = _mode._seats[p.id].team
	who.position = p.motor.global_position
	who.speed = speed
	return who


## Uno solo, con las teclas de un bot, frente a todas las gallinas.
func _alone() -> void:
	var worst := 0
	for i in 5:
		_new_game()
		var a := _of(BLUE)
		for p in _mode.players:
			if p != a:
				_put(p, Vector3(26, 0, 16))
		var brain := HenBrain.new()
		brain.enlist(_mode.yard, 1, a.id, BLUE)
		var ticks := 0
		while _mode.count()[0] < 3 and ticks < 3600:
			ticks += 1
			_server._tick += 1
			_show(brain)
			_move(a, brain.think(a.motor))
			for p in _mode.players:
				if p != a:
					_move(p, PlayerInput.new())
			_server._matches.step(_server._tick)
		worst = maxi(worst, ticks)
	_check(worst < 40 * Protocol.TICK_RATE, "una persona sola mete tres en menos de 40 s (la peor de 5: %.0f s)" % (worst * Protocol.DT))


func _show(brain: HenBrain) -> void:
	brain.hens.clear()
	for h in _mode.flock.all():
		var k := HenBrain.Hen.new()
		k.id = h.id
		k.kind = h.kind
		k.at = h.position
		k.pen = h.pen
		k.holder = h.holder
		brain.hens.append(k)


## Dos personas corren tras ellas sin descanso, siempre a por la mas cercana, y sin cogerlas.
func _never_stuck() -> void:
	_new_game()
	var a := _of(BLUE)
	var b := _of(RED)
	var from := {}
	var since := {}
	var longest := 0
	for t in 120 * Protocol.TICK_RATE:
		_server._tick += 1
		for p in _mode.players:
			var input := PlayerInput.new()
			if p == a or p == b:
				var best: HenFlock.Hen
				for h in _mode.flock.all():
					if (h.id + t / 600) % 3 == 0 and (not best or h.position.distance_to(p.motor.global_position) < best.position.distance_to(p.motor.global_position)):
						best = h
				var way := _mode.yard.way(p.motor.global_position, best.position) - p.motor.global_position
				input.yaw = atan2(-way.x, -way.z)
				input.move_z = 1
			_move(p, input)
		_mode._ends_at = _server._tick + 9999
		_server._matches.step(_server._tick)
		for h in _mode.flock.all():
			if not from.has(h.id) or h.position.distance_to(from[h.id]) > 0.3 or not h.scared:
				from[h.id] = h.position
				since[h.id] = t
			longest = maxi(longest, t - since[h.id])
	_check(longest < 5 * Protocol.TICK_RATE, "ninguna se queda atascada huyendo (la que más, %.1f s)" % (longest * Protocol.DT))
	var out := _mode.flock.all().filter(func(h: HenFlock.Hen) -> bool: return not _mode.yard._inside(h.position))
	_check(out.is_empty() and _sane(), "y siguen todas dentro de la granja")


func _same_hen() -> void:
	_new_game()
	_clear()
	var a := _of(BLUE)
	var b := _of(RED)
	var h := _mode.flock.all()[0] # lejos de los aspersores
	_lay(h, Vector3(0, 0, 2))
	_put(a, Vector3(-1.3, 0, 2), -PI / 2)
	_put(b, Vector3(0.9, 0, 2), PI / 2)
	# Entre ellos hay mas de lo que llega un empujon.
	_tap([a, b])
	_check(h.holder == b.id and not a.motor.carrying and _sane(), "si dos cogen la misma, es del más cercano")
	_check(_mode.fauna().near(h.position, 5).all(func(x: FaunaSim.Animal) -> bool: return x.id != h.id), "y ya no viaja con las sueltas")


func _grab_or_push() -> void:
	_new_game()
	_clear()
	var a := _of(BLUE)
	var b := _of(RED)
	var h := _mode.flock.all()[0]
	_lay(h, Vector3(1, 0, 2.4))
	_put(a, Vector3(0, 0, 2), -PI / 2)
	_put(b, Vector3(1.5, 0, 2), PI / 2)
	_tap([a])
	_check(b.motor.stun > 0 and h.holder == 0, "con un rival a tiro, el mismo botón empuja")
	_put(b, Vector3(-20, 0, 15))
	_lay(h, Vector3(1, 0, 2.4))
	_put(a, Vector3(0, 0, 2), PI / 2)
	_tap([a])
	_check(h.holder == 0, "de espaldas no se coge")
	_lay(h, Vector3(-20, 0, 6.2))
	_put(a, Vector3(-20, 0, 5), PI)
	_mode._seats[a.id].team = RED
	_tap([a])
	_check(h.holder == 0, "a través de una valla, tampoco")
	_mode._seats[a.id].team = BLUE


func _let_go() -> void:
	_new_game()
	_clear()
	var a := _of(BLUE)
	var h := _mode.flock.all()[0]
	_put(a, Vector3(0, 0, 8), 0)
	_give(a, h)
	_tick(30)
	var input := PlayerInput.new()
	input.buttons = PlayerInput.PUSH
	_move(a, input)
	_check(a.motor.charge == 0, "con una en brazos no se empuja")
	input.buttons = PlayerInput.DOWN
	_move(a, input)
	var from := h.position
	_tick(30)
	_check(h.holder == 0 and not a.motor.carrying and h.position.z < from.z - 1 and _sane(), "se suelta queriendo, y corre hacia delante")


func _pushed() -> void:
	_new_game()
	_clear()
	var a := _of(BLUE)
	var b := _of(RED)
	_put(a, Vector3(0, 0, 8), 0)
	_put(b, Vector3(0, 0, 9), 0)
	_give(a, _mode.flock.all()[0])
	_tap([b])
	_check(not a.motor.carrying and _mode.flock.all()[0].holder == 0 and _sane(), "de un empujón se le escapa")


func _rooster_slips() -> void:
	_new_game()
	_clear()
	var a := _of(BLUE)
	var cock := _mode.flock.all()[HenYard.HENS]
	_give(a, cock)
	var ticks := 0
	while a.motor.carrying and ticks < 600:
		_tick(1)
		ticks += 1
	_check(cock.kind == Fauna.Kind.ROOSTER and absi(ticks - 360) < 3 and _sane(), "el gallo se escapa solo a los %.1f s" % (ticks * Protocol.DT))


func _steal() -> void:
	_new_game()
	_clear()
	var a := _of(BLUE)
	var h := _mode.flock.all()[0]
	_lay(h, Vector3(22, 0, 0))
	_tick(1)
	_check(_mode.count() == [0, 1, 0], "en el corral rojo, cuenta para el rojo")
	_put(a, Vector3(21, 0, 0), PI / 2)
	_give(a, h)
	_tick(1)
	_check(_mode.count() == [0, 0, 0] and _mode._seats[a.id].stolen == 0, "en brazos no cuenta")
	_put(a, Vector3(10, 0, 0), PI / 2)
	_tick(2)
	_check(_mode._seats[a.id].stolen == 1, "al cruzar la puerta, está robada")
	_put(a, Vector3(-22, 0, 0), PI / 2)
	_tick(1)
	_mode._drop_from(a)
	_tick(4)
	_check(_mode.count() == [1, 0, 0] and _mode._seats[a.id].brought == 1, "y en tu corral, metida")


func _carrier_disconnects() -> void:
	_new_game()
	_clear()
	var a := _of(BLUE)
	var h := _mode.flock.all()[0]
	_give(a, h)
	_tick(1)
	_mode._maker.left(a)
	_check(h.holder == 0 and _sane(), "se le corta al que la lleva: queda suelta")
	_check(_mode._count(BLUE) == 2 and _mode.players.size() == 4, "un bot ocupa su sitio")
	_tick(30, true)
	_mode._maker._bring(a, _mode)
	_mode._maker._on_loaded_by(a)
	_tick(70)
	_check(_mode._count(BLUE) == 2 and _mode.players.size() == 4 and _mode._seats[a.id].team == BLUE and not a.motor.held(), "vuelve y recupera su sitio")


func _time_up() -> void:
	_new_game()
	_clear()
	var a := _of(BLUE)
	_lay(_mode.flock.all()[1], Vector3(22, 0, 0))
	_put(a, Vector3(-22, 0, 0))
	_give(a, _mode.flock.all()[0])
	_give(_of(RED), _mode.flock.all()[HenYard.HENS])
	_put(_of(RED), Vector3(24, 0, 0))
	_tick(2)
	_mode._ends_at = _server._tick + 1
	_tick(1)
	_check(_mode.state == Match.State.RESULT and _mode.count() == [0, 1, 0] and _mode.winner() == RED and _sane(), "se acaba el tiempo con una en brazos: no cuenta")
	_tick(300)
	_check(_mode.count() == [0, 1, 0], "y el recuento ya no cambia")


func _draws() -> void:
	_check(HenYard.winner_of([4, 1, RED]) == RED and HenYard.winner_of([1, 4, BLUE]) == BLUE, "con empate gana quien tiene el gallo")
	_new_game()
	_clear()
	_mode._ends_at = _server._tick + 1
	_tick(1)
	_check(_mode.extra and _mode.state == Match.State.PLAYING, "sin gallo, un minuto más")
	_tick(HenMode.EXTRA_SECONDS * Protocol.TICK_RATE)
	_check(_mode.state == Match.State.RESULT and _mode.winner() == 0, "y si sigue igual, empate")


func _even_teams() -> void:
	for n: int in [1, 2, 3, 4]:
		_new_game(n)
		_check(absi(_mode._people_in(1) - _mode._people_in(2)) <= 1 and _mode._count(1) == _mode._count(2), "%d personas, repartidas en equipos iguales" % n)


## Partidas de bots con el reloj a dos minutos: que la cuenta de gallinas no cambie, y si el ultimo minuto decide.
func _whole_matches() -> void:
	const GAMES := 8
	var good := true
	var turned := 0
	var penned := 0
	var wins := [0, 0, 0]
	for i in GAMES:
		_new_game(1)
		await get_tree().physics_frame # suelta el mapa de la anterior: si no, cada una va mas lenta
		var me := _mode.people()[0]
		var brain := HenBrain.new()
		brain.enlist(_mode.yard, 1, me.id, _mode._seats[me.id].team)
		_mode._ends_at = _server._tick + 7200
		var before := 0
		while _mode.state == Match.State.PLAYING:
			_server._tick += 1
			_show(brain)
			for p: ServerPlayer in _mode.players.duplicate():
				_move(p, brain.think(p.motor) if p == me else p.brain.think(p.motor))
			if _mode._ends_at - _server._tick == 3600 and not _mode.extra:
				before = _mode.winner()
			_server._matches.step(_server._tick)
			good = good and _sane()
		if before != _mode.winner():
			turned += 1
		wins[_mode.winner()] += 1
		penned += _mode.count()[0] + _mode.count()[1]
	_check(good, "en %d partidas, siempre las mismas gallinas y cada una en un sitio" % GAMES)
	_check(penned > GAMES * 4, "acaban en algún corral %.1f por partida" % (penned / float(GAMES)))
	print("[prueba] el último minuto cambió %d de %d. Empates %d, azul %d, rojo %d" % [turned, GAMES, wins[0], wins[1], wins[2]])
