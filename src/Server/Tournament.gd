class_name Tournament
extends Node
## Mide el equilibrio entre clases: miles de rondas de uno contra uno entre bots, sin red y tan rapido como se
## pueda. Usa el mismo motor, el mismo Combat y los mismos bots que la arena. Lo reparte en procesos
## scripts/torneo.sh:  godot --headless --path . -- --torneo --rondas=200 --parte=0 --partes=10
## Cada pareja la juega un solo proceso, y al final escribe una linea por pareja: "[torneo] 0 1 104 96 2".

const LIMIT := 65 * Protocol.TICK_RATE
const BATCH_MSEC := 200 # lo que calcula de un tiron antes de dejar respirar al motor

var _arena: Arena
var _pair: Array[ServerPlayer] = []
var _combat := Combat.new()
var _level := Platform.arg("nivel", "1").to_int()
var _rounds := Platform.arg("rondas", "200").to_int()
var _games: Array[Vector2i] = [] # parejas que le tocan a este proceso


func _ready() -> void:
	var part := Platform.arg("parte", "0").to_int()
	var parts := maxi(1, Platform.arg("partes", "1").to_int())
	var n := 0
	for a in Abilities.ALL.size():
		for b in range(a + 1, Abilities.ALL.size()):
			if n % parts == part:
				_games.append(Vector2i(a, b))
			n += 1
	var map: Node3D = load("res://escenas/mapas/ArenaDelLago.tscn").instantiate()
	add_child(map)
	_arena = Arena.of_map(map)
	for i in 2:
		var p := ServerPlayer.new()
		p.id = -1 - i
		p.motor = PlayerMotor.new()
		p.brain = FightBrain.new()
		map.add_child(p.motor)
		_pair.append(p)
	_play.call_deferred()


func _play() -> void:
	await get_tree().physics_frame
	var rested := Time.get_ticks_msec()
	for g in _games:
		var wins := [0, 0]
		var ties := 0
		var ticks := 0
		var bout := 0
		while wins[0] + wins[1] < _rounds:
			bout += 1
			var swap := bout % 2 # que el sitio de salida no cuente
			_start([g.x, g.y][swap], [g.x, g.y][1 - swap], bout % 200 + 1)
			var winner := -1
			var tick := 0
			while winner < 0 and tick < LIMIT:
				tick += 1
				winner = _step(tick)
				if Time.get_ticks_msec() - rested > BATCH_MSEC:
					await get_tree().physics_frame
					rested = Time.get_ticks_msec()
			ticks += tick
			if winner == 0 or winner == 1:
				wins[winner if swap == 0 else 1 - winner] += 1
			else:
				ties += 1
				if ties > _rounds:
					break
		print("[torneo] %d %d %d %d %d %.1f" % [g.x, g.y, wins[0], wins[1], ties, ticks * Protocol.DT / bout])
	get_tree().quit()


func _start(first: int, second: int, bout: int) -> void:
	_combat.forget()
	for i in 2:
		var p := _pair[i]
		p.motor.kind = [first, second][i]
		p.motor.clock = 0
		p.place(_arena.spot(i, 2), 1, bout)
		(p.brain as FightBrain).start(_arena, _level, p.id, str(p.id))


## Quien gana en este tick: 0 o 1; 2 si caen a la vez, o -1 si sigue la pelea.
func _step(tick: int) -> int:
	var seen: Array[FightBrain.Rival] = []
	for p in _pair:
		seen.append(FightBrain.Rival.of(p.id, str(p.id), p.motor))
	var bodies: Array[Crowd.Body] = []
	for p in _pair:
		bodies.append(Crowd.Body.at(p.id, p.motor.global_position))
	for p in _pair:
		var brain: FightBrain = p.brain
		brain.rivals = seen
		brain.traps = _combat.traps_for(p, str(p.id))
		GameServer.think_and_move(p, bodies)
		_combat.add(p)
	_combat.step(tick, _pair, func(p: ServerPlayer) -> String: return str(p.id))
	var fallen := _pair.map(func(p: ServerPlayer) -> bool: return p.motor.swimming or _arena.is_out(p.motor.global_position))
	if fallen[0] and fallen[1]:
		return 2
	return 1 if fallen[0] else 0 if fallen[1] else -1
