class_name CaveTrial
extends Node
## Comprueba el Asalto a la Cueva sin jugarlo: que se recorra entera, los casos que en una partida casi nunca salen, y
## partidas enteras de bots con 1, 2, 3 y 4 para saber si la araña grande siempre acaba vencida o venciendo.
## Lo ejecuta scripts/probar.sh:  godot --headless --path . -- --pruebas-cueva
## Con --parte=casos o partidas hace solo eso; --partidas=5 --nivel=1, cuantas y con que nivel; --gente=2, solo con esos.
## Escribe una linea por prueba, "[prueba] bien ..." o "[prueba] MAL ...", y al final "[prueba] fin".

const NESTS := CaveField.Stage.NESTS
const QUEEN := CaveField.Stage.QUEEN
const Mood := EnemySim.Mood

var _server: GameServer
var _mode: CaveMode
var _next_id := 500
var _brains := {} # persona -> CaveBrain, en las partidas enteras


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
	var part := Platform.arg("parte")
	if part != "partidas":
		_cases()
	if part != "casos":
		_whole_games()
	print("[prueba] fin")
	get_tree().quit()


# ---------- Piezas ----------

func _new_game(people: int, bots := 0) -> void:
	if _mode:
		for p in _mode.people():
			_mode._maker.left(p)
			p.motor.queue_free()
		_mode._kept.clear()
		_server._matches.step(_server._tick)
	_brains.clear()
	var who: Array[ServerPlayer] = []
	for i in people:
		who.append(_person(i))
	var maker := _server._matches
	maker._start(maker.doors["cueva"], who, bots, Platform.arg("nivel", "1").to_int(), false)
	_mode = maker._matches[-1]
	for p in who:
		maker._on_loaded_by(p)
	_tick(1)
	_tick(Match.COUNTDOWN_SECONDS * Protocol.TICK_RATE + 1)


func _person(i: int) -> ServerPlayer:
	var p := ServerPlayer.new()
	p.id = _next_id
	_next_id += 1
	p.character = CharacterData.random("Prueba" + char(65 + i))
	p.character.kind = (_next_id + i) % CharacterOptions.CLASSES.size()
	p.character.id = str(p.id)
	_server._add_motor(p, Transform3D(Basis.IDENTITY, Vector3(0, 3, 50)))
	return p


## Un tick. Las personas estan quietas, salvo las que tienen cerebro.
func _tick(times: int, bots := false) -> void:
	for i in times:
		_server._tick += 1
		for p: ServerPlayer in _mode.players.duplicate():
			var input := PlayerInput.new()
			input.yaw = p.motor.yaw
			if _brains.has(p):
				_brains[p].see(_mode.stage, _mode.enemies.left_in_nests(), _mode.enemies.shown(), _mates(p), _crystals(), _mode.enemies.broken)
				input = _brains[p].think(p.motor)
			elif p.is_bot() and bots:
				input = p.brain.think(p.motor)
			_move(p, input)
		_server._matches.step(_server._tick)


func _move(p: ServerPlayer, input: PlayerInput) -> void:
	if not p.is_bot():
		p.last_processed += 1
		p.seen = _server._tick
	p.motor.simulate(input)
	_server._matches.moved(p)
	_server._catch(p)


func _mates(me: ServerPlayer) -> Array[FightBrain.Rival]:
	var list: Array[FightBrain.Rival] = []
	for p in _mode._up():
		if p != me:
			list.append(FightBrain.Rival.of(p.id, CaveBrain.BOT, p.motor)) # sin nadie a quien seguir, se reparten como bots
	return list


func _crystals() -> Array:
	var list := []
	for p in _mode.players:
		if _mode._seats[p.id].down:
			list.append([p.id, _mode._seats[p.id].crystal])
	return list


func _put(p: ServerPlayer, at: Vector3, yaw := 0.0) -> void:
	p.place(Transform3D(Basis(Vector3.UP, yaw), _mode.field.global_position + at), p.motor.clock, 1)


## Al vacio, junto a la salida.
func _throw(p: ServerPlayer) -> void:
	_put(p, Vector3(16, -1, -3))


func _down(p: ServerPlayer) -> bool:
	return _mode._seats[p.id].down


## Solo esa araña, y donde diga la prueba.
func _only(kind: int, at: Vector3, room: int) -> EnemySim.Enemy:
	_mode.enemies._enemies.clear()
	var e := _mode.enemies._add(kind, room)
	e.position = _mode.field.global_position + at
	e.home = e.position
	return e


func _push(p: ServerPlayer, ticks := PlayerMotor.CHARGE_TICKS) -> void:
	for i in ticks + 1:
		_server._tick += 1
		for o in _mode.players:
			var input := PlayerInput.new()
			input.yaw = o.motor.yaw
			input.buttons = PlayerInput.PUSH if o == p and i < ticks else 0
			_move(o, input)
		_server._matches.step(_server._tick)


# ---------- Casos ----------

func _cases() -> void:
	_walkable()
	_rescue()
	_all_at_once()
	_rescuer_leaves()
	_alone()
	_checkpoints()
	_spider()
	_weaver()
	_queen()
	_on_the_edge()
	_bodies()
	_stomp()
	_rain()
	_sinking()
	_comes_back()
	_scale()
	_everyone_leaves()


func _walkable() -> void:
	_new_game(4)
	_mode.enemies._enemies.clear()
	for p in _mode.players:
		_brain(p, RaceBrain.Level.HARD)
	var limit := 100 * Protocol.TICK_RATE
	while limit > 0 and _mode.stage < QUEEN:
		_tick(1)
		limit -= 1
	_check(_mode.stage == QUEEN, "sin enemigos se recorre entera, en %s" % RaceTrack.format(_server._tick - _mode._started))
	_check(not _mode._reached.is_empty() and _mode._reached.size() == 2, "pasa por los dos puntos de control")


func _rescue() -> void:
	_new_game(2)
	var a := _mode.players[0]
	var b := _mode.players[1]
	_put(a, Vector3(3, 0, -2))
	_tick(5)
	_throw(a)
	_tick(40)
	_check(_down(a) and not _down(b), "quien cae queda fuera")
	var crystal := _mode._seats[a.id].crystal
	_check(_mode.field.is_firm(crystal) and crystal.distance_to(_mode.field.global_position + Vector3(3, 0, -2)) < 0.5, "su cristal queda en el último suelo firme")
	_put(b, Vector3(3.5, 0, -2.5))
	_tick(CaveField.RESCUE_TICKS - 20)
	_check(_down(a), "antes de tres segundos, no vuelve")
	_put(b, Vector3(-4, 0, -2))
	_tick(30)
	_check(_mode._seats[a.id].progress < CaveField.RESCUE_TICKS - 40, "si te apartas, se pierde lo que llevabas")
	_put(b, Vector3(3.5, 0, -2.5))
	_tick(CaveField.RESCUE_TICKS + 5)
	_check(not _down(a) and a.motor.global_position.distance_to(crystal) < 0.5 and a.motor.bout > 0, "con tres segundos, vuelve en su cristal")
	_check(_mode._seats[b.id].rescues == 1, "y se le apunta a quien lo ha recuperado")


func _all_at_once() -> void:
	_new_game(3)
	_mode.stage = NESTS
	for p in _mode.players:
		_throw(p)
	_tick(40)
	_check(_mode.players.all(_down), "caen todos en el mismo tick")
	_tick(CaveMode.REPEAT_TICKS)
	_check(not _mode.players.any(_down) and _mode.stage == NESTS and _mode._repeats == 1, "se repite el tramo, una sola vez")
	_check(_mode.players.all(func(p: ServerPlayer) -> bool: return _mode.field.stage_at(p.motor.global_position) == NESTS), "desde su punto de control")


func _rescuer_leaves() -> void:
	_new_game(3)
	var a := _mode.players[0]
	var b := _mode.players[1]
	_tick(2)
	_throw(a)
	_tick(40)
	var crystal := _mode._seats[a.id].crystal - _mode.field.global_position
	_put(b, crystal)
	_put(_mode.players[2], Vector3(0, 0, -20))
	_tick(90)
	var halfway := _mode._seats[a.id].progress
	_mode._maker.left(b)
	b.motor.queue_free()
	_tick(30)
	_check(halfway > 60 and _down(a) and _mode._seats[a.id].progress < halfway, "se desconecta quien recuperaba a otro: el cristal sigue ahí")
	var c := _mode.players[1]
	_put(c, crystal)
	_tick(CaveField.RESCUE_TICKS + 5)
	_check(not _down(a), "y otro lo puede recuperar")


func _alone() -> void:
	_new_game(1)
	var p := _mode.players[0]
	for i in CaveField.RECOVERIES:
		_tick(5)
		_throw(p)
		_tick(40 + CaveMode.ALONE_BACK)
	_check(not _down(p) and _mode._recoveries == 0 and _mode._repeats == 0, "solo, tres recuperaciones")
	_tick(5)
	_throw(p)
	_tick(40 + CaveMode.REPEAT_TICKS)
	_check(not _down(p) and _mode._repeats == 1, "sin ninguna, se repite el tramo")


func _checkpoints() -> void:
	_new_game(2)
	var a := _mode.players[0]
	var b := _mode.players[1]
	_tick(2)
	_throw(b)
	_tick(60)
	_put(a, Vector3(0, 0, -66))
	_tick(10)
	_check(_mode.stage == NESTS and not _down(b) and _mode.field.stage_at(b.motor.global_position) == NESTS, "en el punto de control vuelven los caídos")
	_put(a, Vector3(0, 0, -146))
	_tick(10)
	_check(_mode.stage == NESTS, "con arañas en los nidos no se pasa del segundo")
	_mode.enemies._enemies.clear()
	_put(a, Vector3(0, 0, -146))
	_tick(10)
	_check(_mode.stage == QUEEN, "sin ellas, sí")


func _spider() -> void:
	_new_game(1)
	_mode.stage = NESTS
	var p := _mode.players[0]
	var e := _only(Fauna.Kind.CAVE_SPIDER, Vector3(0, 0, -92), 0)
	_put(p, Vector3(0, 0, -87))
	var warned := -1
	var hit := -1
	for i in 400:
		_tick(1)
		if warned < 0 and e.mood == Mood.WARN:
			warned = i
		if p.motor.stun > 0:
			hit = i
			break
	_check(warned >= 0 and hit - warned >= 30, "la araña pequeña avisa %d ticks antes de dar" % (hit - warned))
	_check(p.motor.pushes > 0, "y al golpeado le sube pushes")
	e = _only(Fauna.Kind.CAVE_SPIDER, Vector3(0, 0, -90), 0)
	_put(p, Vector3(0, 0, -88.6))
	_push(p, 12)
	_check(e.mood == Mood.FLIPPED, "un empujón la deja patas arriba")
	e.position = p.motor.global_position + Vector3(0, 0, -1.4)
	_tick(60)
	e.position = p.motor.global_position + Vector3(0, 0, -1.4)
	_push(p, 12)
	_check(e.mood == Mood.FALL, "y otro la echa")
	e = _only(Fauna.Kind.CAVE_SPIDER, Vector3(9.6, 0, -90), 0)
	_put(p, Vector3(8.2, 0, -90), -PI / 2)
	_tick(60)
	e.position = _mode.field.global_position + Vector3(9.6, 0, -90)
	e.mood = Mood.REST
	e.until = _server._tick + 200
	_put(p, Vector3(8.2, 0, -90), -PI / 2)
	_push(p)
	_tick(60)
	_check(e.mood == Mood.FALL or not _mode.enemies._enemies.has(e), "junto al borde, la tira a la primera")
	# Ninguna se cae sola ni sale de su nido, aunque la gente corra por el borde.
	_new_game(2)
	_mode.stage = NESTS
	var seen := 0
	for i in 60 * 40:
		var t := i / 60.0
		for k in 2:
			var q := _mode.players[k]
			q.motor.shield = 255
			_put(q, Vector3(sin(t * 0.7 + k * 2) * 10.8, 0, -90 + cos(t * 0.9 + k) * 9.8 - (28 if k == 1 else 0)))
		_tick(1)
		seen = maxi(seen, _mode.enemies.all().filter(func(o: EnemySim.Enemy) -> bool: return o.mood == Mood.FALL).size())
	_check(seen == 0 and _mode.enemies.left_in_nests() == 6 + 5, "ninguna se cae sola en 40 s de persecución")


func _weaver() -> void:
	_new_game(1)
	_mode.stage = NESTS
	var p := _mode.players[0]
	var e := _only(Fauna.Kind.WEAVER, Vector3(0, 0, -128), 1)
	_put(p, Vector3(0, 0, -117))
	var warned := -1
	var hit := -1
	for i in 600:
		_tick(1)
		if warned < 0 and e.mood == Mood.WARN:
			warned = i
		if p.motor.slow > 0:
			hit = i
			break
	_check(warned >= 0 and hit - warned >= 30, "la tejedora avisa %d ticks antes de que caiga la tela" % (hit - warned))
	var caught := false
	_put(p, Vector3(0, 0, -112))
	_brain(p, 2)
	for i in 60 * 40:
		_tick(1)
		if _mode.enemies.left_in_nests() == 0:
			caught = true
			break
	_check(caught, "huye, pero se la alcanza")


func _queen() -> void:
	_new_game(1)
	_mode.stage = QUEEN
	_mode.enemies.reset(QUEEN, 1)
	var p := _mode.players[0]
	_put(p, Vector3(0, 0, -169))
	_tick(10)
	var e := _mode.enemies.queen()
	_check(e != null and _mode.enemies.phase == 1, "al entrar en su sala, aparece la araña grande")
	# Se la deja en linea con una columna y alguien detras.
	_tick(200)
	e.position = _mode.field.center + Vector3(8, 0, -3)
	e.mood = Mood.CHASE
	e.until = 0
	e.target = p
	_put(p, Vector3(8, 0, -177 + 9.4))
	var warned := -1
	var ran := -1
	for i in 400:
		p.motor.shield = 10
		_tick(1)
		if warned < 0 and e.mood == Mood.WARN:
			warned = i
		if ran < 0 and e.mood == Mood.ATTACK:
			ran = i
		if e.mood == Mood.DAZED:
			break
	_check(ran - warned >= 60, "avisa %d ticks antes de embestir" % (ran - warned))
	_check(e.mood == Mood.DAZED and _mode.enemies.broken.count(true) == 1, "choca con la columna: la rompe y queda aturdida")
	var from := e.position
	e.position = _mode.field.center + Vector3(6, 0, 0)
	_put(p, Vector3(8.4, 0, -177), PI / 2)
	_push(p)
	_tick(40)
	_check(e.position.x < from.x and _mode.enemies.phase == 1, "un empujón la acerca al pozo")
	e.mood = Mood.DAZED
	e.until = _server._tick + 200
	e.position = _mode.field.center + Vector3(4.3, 0, 0)
	_put(p, Vector3(6.6, 0, -177), PI / 2)
	_push(p)
	_tick(5)
	_check(e.mood == Mood.FALL, "y cae")
	_tick(120)
	_check(_mode.enemies.phase == 2 and not _mode.enemies.broken.has(true), "cada caída termina una fase, y vuelven las columnas")
	_tick(400)
	_check(_mode.enemies.queen().mood < Mood.FALL, "vuelve a salir")
	_mode.enemies.broken.fill(true)
	for i in EnemySim.COLUMNS_BACK + 700:
		p.motor.shield = 10
		_put(p, Vector3(7, 0, -170))
		_tick(1)
		if not _mode.enemies.broken.has(true):
			break
	_check(not _mode.enemies.broken.has(true), "si se acaban las columnas, vuelven a salir")


## Nadie pasa por dentro de otro, salvo de quien no estorba.
func _bodies() -> void:
	_new_game(2)
	var a := _mode.players[0]
	var b := _mode.players[1]
	var nearest := INF
	for solid: bool in [true, false]:
		_put(a, Vector3(0, 0, 2))
		_put(b, Vector3(0, 0, 0))
		nearest = INF
		if solid:
			_check(b.is_soft(), "quien acaba de aparecer no estorba")
		for i in 60:
			var input := PlayerInput.new()
			input.move_z = 1
			if solid:
				input.crowd = [Crowd.Body.at(b.id, b.motor.global_position)]
			a.motor.simulate(input)
			nearest = minf(nearest, a.motor.global_position.distance_to(b.motor.global_position))
		_check((nearest > PlayerMotor.BODIES_APART - 0.05) == solid, "dos personajes chocan: %.2f m" % nearest if solid else "y a quien no estorba se le atraviesa")


## El pisoton: tira a quien esta en el suelo y no a quien salta.
func _stomp() -> void:
	for jumps: bool in [false, true]:
		_new_game(1)
		_mode.stage = QUEEN
		_mode.enemies.reset(QUEEN, 1)
		_mode.enemies.wake_queen()
		var p := _mode.players[0]
		var e := _mode.enemies.queen()
		e.position = _mode.field.center + Vector3(0, 0, -7)
		e.mood = Mood.STOMP
		e.act = Fauna.Act.STOMP
		e.until = _server._tick + EnemySim.STOMP_WARN
		_put(p, Vector3(6, 0, -184))
		p.motor.shield = 0
		_tick(EnemySim.STOMP_WARN)
		var before := p.motor.pushes
		for i in 80:
			var input := PlayerInput.new()
			if jumps and i == 28:
				input.buttons = PlayerInput.JUMP
			_move(p, input)
			_tick(1)
		_check((p.motor.pushes == before) == jumps, "la onda del pisotón no toca a quien salta" if jumps else "la onda del pisotón tira a quien tiene los pies en el suelo")


## Desde la segunda fase caen telas del techo encima de cada uno, con aviso.
func _rain() -> void:
	_new_game(2)
	_mode.stage = QUEEN
	_mode.enemies.reset(QUEEN, 2, 2)
	_mode.enemies.wake_queen()
	_check(_mode.enemies.phase == 2, "al repetir, la araña empieza en la fase a la que se llegó")
	var a := _mode.players[0]
	var b := _mode.players[1]
	_put(a, Vector3(7, 0, -170))
	_put(b, Vector3(-7, 0, -170))
	_mode.enemies._call_rain(_mode.people())
	var webs := _mode.enemies._webs.size()
	_put(b, Vector3(-7, 0, -174))
	_mode.enemies.queen().until = _server._tick + 10000
	_tick(EnemySim.RAIN_WARN + 1)
	_check(webs == 2 and a.motor.slow > 0 and b.motor.slow == 0, "las telas del techo atrapan a quien no se aparta")


## En el filo de la sala, con medio cuerpo fuera: la araña lo ve y un bot sabe volver.
func _on_the_edge() -> void:
	_new_game(1)
	_mode.stage = QUEEN
	_mode.enemies.reset(QUEEN, 1)
	_mode.enemies.wake_queen()
	var p := _mode.players[0]
	_put(p, Vector3(0.1, 0.05, -177 - CaveField.RIM - 0.25))
	_check(_mode.enemies._choose(_mode.enemies.queen(), _mode.people()) == p, "la araña grande también ve a quien se queda en el filo")
	_brain(p, 1)
	_tick(60)
	_check(p.motor.global_position.z > _mode.field.center.z - CaveField.RIM + 0.5, "y un bot sale del filo")
	_brains.clear()


func _sinking() -> void:
	_new_game(2)
	_mode.stage = QUEEN
	_mode.enemies.reset(QUEEN, 2)
	var a := _mode.players[0]
	var b := _mode.players[1]
	_put(a, Vector3(0, 0, -169))
	_put(b, Vector3(14, 0, -163))
	_tick(150)
	var e := _mode.enemies.queen()
	_mode.enemies.phase = 2
	e.mood = Mood.FALL
	e.until = _server._tick + 1
	_tick(3)
	_check(_mode.enemies.phase == 3 and a.motor.bout == CaveField.SINK_BOUT and b.motor.bout == CaveField.SINK_BOUT, "en la tercera fase el suelo empieza a hundirse")
	e.mood = Mood.GONE # solo interesa el suelo
	e.until = _server._tick + 100000
	_tick(60 * 50)
	_check(not _down(a) and _down(b), "se hunde la corona, con quien esté encima; el núcleo aguanta")
	_check(_mode.field.is_firm(_mode._seats[b.id].crystal), "su cristal queda en suelo firme")
	var sunk := a.motor.bout_ticks()
	_put_down(b)
	var crystal := _mode._seats[b.id].crystal - _mode.field.global_position
	a.place(Transform3D(Basis.IDENTITY, _mode.field.global_position + crystal), a.motor.hold, a.motor.bout)
	_tick(CaveField.RESCUE_TICKS + 5)
	_check(not _down(b) and absi(b.motor.bout_ticks() - a.motor.bout_ticks()) < 3 and a.motor.bout_ticks() > sunk, "a quien vuelve se le hunde el suelo igual que a los demás")


func _put_down(p: ServerPlayer) -> void:
	if not _down(p):
		_mode._fall(p)


func _comes_back() -> void:
	_new_game(2)
	_mode.stage = QUEEN
	_mode.enemies.reset(QUEEN, 2)
	_mode.enemies.wake_queen()
	_mode.enemies.phase = 2
	var a := _mode.players[0]
	_mode._maker.left(a)
	_check(_mode.has_seat(a) and _mode.players.size() == 1, "a quien se le corta se le guarda el sitio")
	a.away = false
	a.game = null
	_mode._maker._bring(a, _mode)
	_check(not _mode._informed().has(a), "mientras carga el mapa no se le cuenta la partida")
	_mode._maker._on_loaded_by(a)
	_tick(2)
	_check(_mode.players.has(a) and not _down(a) and _mode.field.stage_at(a.motor.global_position) == QUEEN and _mode.enemies.phase == 2, "vuelve al último punto de control, con la fase que tocaba")


func _scale() -> void:
	var counts := []
	for n: int in [1, 2, 3, 4]:
		_new_game(n)
		counts.append(_mode.enemies.left_in_nests())
	_check(counts[0] < counts[1] and counts[1] < counts[2] and counts[2] < counts[3], "cuantos más sois, más arañas: %s" % [counts])


func _everyone_leaves() -> void:
	_new_game(3)
	var before := _server._matches._matches.size()
	for p: ServerPlayer in _mode.people():
		_mode._maker.left(p)
		p.motor.queue_free()
	_server._matches.step(_server._tick)
	_check(_server._matches._matches.size() == before - 1, "si se va todo el mundo, la partida se cierra")
	_mode = null


# ---------- Partidas enteras ----------

func _brain(p: ServerPlayer, level: int) -> void:
	var b := CaveBrain.new()
	b.begin(_mode.field, level, p.id, true)
	_brains[p] = b


## Bots con 1, 2, 3 y 4. Aqui todos cuentan como personas: van delante y pelean igual.
func _whole_games() -> void:
	var times := Platform.arg("partidas", "1").to_int()
	var level := Platform.arg("nivel", "1").to_int()
	var only := Platform.arg("gente", "0").to_int()
	for n: int in [1, 2, 3, 4]:
		if only > 0 and n != only:
			continue
		var wins := 0
		var first := 0 # sin repetir el tramo de la araña grande
		var ticks := 0
		var stuck := 0
		for i in times:
			_new_game(n)
			for p in _mode.players:
				_brain(p, level)
			var quiet := 0
			var last := ""
			while _mode.state == Match.State.PLAYING:
				var fresh := {} # tras repetir un tramo hay que volver a empezar el recorrido
				for p in _mode.players:
					fresh[p] = _down(p)
				_tick(1)
				for p in _mode.players:
					if fresh[p] and not _down(p):
						_brains[p]._place_runner = true
				var now := "%d %d %d %d %d" % [_mode.stage, _mode.enemies.left_in_nests(), _mode.enemies.phase, _mode.enemies.broken.count(true), _mode._repeats]
				quiet = quiet + 1 if now == last else 0
				last = now
				stuck = maxi(stuck, quiet)
				if quiet > 180 * Protocol.TICK_RATE:
					print("[cueva] parada: %s. %s" % [now, _mode.players.map(func(p: ServerPlayer) -> String: return "%.1v" % (p.motor.global_position - _mode.field.global_position))])
					break
			if _mode.won:
				wins += 1
				first += 1 if _mode._repeats_by[QUEEN] == 0 else 0
				ticks += _mode._time
			print("[cueva] con %d: tramos %s, repeticiones %s" % [n, _mode._reached.values().map(func(t: int) -> String: return RaceTrack.format(t - _mode._started)), _mode._repeats_by])
		print("[cueva] %d jugadores: ganan %d de %d, %d a la primera; media %s, lo más parado %d s" % [n, wins, times, first, RaceTrack.format(ticks / maxi(1, wins)), stuck / Protocol.TICK_RATE])
		_check(stuck < 180 * Protocol.TICK_RATE, "con %d, la partida nunca se queda parada" % n)
		_check(wins > 0, "con %d se puede terminar" % n)
