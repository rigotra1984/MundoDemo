class_name ArenaMode
extends Match
## Tirar al agua a los demas, por rondas. Todos contra todos o por equipos, al mejor de cinco; o una persona sola
## contra oleadas de bots, hasta que caiga. A quien alcanza cada golpe lo dice Combat; aqui, quien ha caido y quien gana.

const MAX_ROUNDS := 8          # con empates incluidos
const DECIDED_ROUNDS := 5
const OVER_TICKS := 150        # lo que se ve quien ha ganado antes de la ronda siguiente
const SWIM_TICKS := 60         # del chapuzon a la grada
const ROUND_LIMIT := 65 * Protocol.TICK_RATE # a los 57 s se hunde el centro: es solo por si acaso
const SILENT_TICKS := 2 * Protocol.TICK_RATE # sin mandar nada no se te mueve: quedarias a salvo en el aire
const BLAME_TICKS := 4 * Protocol.TICK_RATE  # cuanto dura la culpa de un empujon
const MOST_BOTS := Arena.MAX_FIGHTERS - 1

class Fighter:
	var team := 0       # 1 o 2; 0 si va por libre
	var wins := 0
	var knocks := 0     # a cuantos ha tirado
	var out := false
	var out_at := 0
	var seated := false
	var shoved_by := 0  # id
	var shoved_at := -BLAME_TICKS
	var heard := 0      # ultimo input procesado, y cuando
	var heard_at := 0
	var last_strike := 0
	var last_used := 0  # la habilidad

var arena: Arena

var _fighters: Dictionary[int, Fighter] = {}
var _combat := Combat.new()
var _bout := 0
var _decided := 0
var _started := 0
var _over_at := 0  # tick en que sigue la partida, o 0 si se esta peleando
var _winner := ""  # lado que gano la ronda; "" es empate
var _new := true   # la proxima cuenta atras empieza partida
var _best := 0     # record de oleadas antes de esta partida

# Para las pruebas.
var _falls_alone := 0
var _shoves := 0
var _blows := {} # Combat.Blow -> cuantos
var _shortest := 1 << 30 # menos ticks entre dos empujones de la misma persona
var _used := 0
var _hastiest := INF # menos entre dos habilidades de la misma persona, en recargas


func _on_setup() -> void:
	arena = Arena.of_map(map)


func _on_added(p: ServerPlayer) -> void:
	var f := Fighter.new()
	if alone:
		f.team = 2 if p.is_bot() else 1
	elif teams:
		f.team = 1 if _count_team(1) <= _count_team(2) else 2
	_fighters[p.id] = f


func _count_team(team: int) -> int:
	return _fighters.values().filter(func(f: Fighter) -> bool: return f.team == team).size()


func _on_removed(p: ServerPlayer) -> void:
	_fighters.erase(p.id)
	_combat.leave(p)
	if not p.is_bot():
		_send_free(p.id)
		if state == State.PLAYING or state == State.RESULT:
			_tell_again()


func _send_free(peer: int) -> void:
	_net.send_arena(peer, Arena.State.FREE, 0, "", [], 0, -1)


## Sigue donde estaba el otro, o en la grada si ya habia caido.
func _on_swapped(old: ServerPlayer, new: ServerPlayer) -> void:
	var f := _fighters[old.id]
	_fighters.erase(old.id)
	_fighters[new.id] = f
	_combat.leave(old)
	if _winner == str(old.id):
		_winner = str(new.id)
	f.heard_at = _tick
	f.heard = new.last_processed
	f.last_strike = 0
	f.last_used = 0
	var clock := new.motor.clock
	if f.out:
		f.seated = true
		new.place(arena.seat(players.find(new)), MotorState.FOREVER)
	elif state == State.WAITING:
		new.place(arena.spot(players.find(new), players.size()), MotorState.FOREVER)
	else: # el suelo se hunde segun hold: tiene que ser el principio de la ronda
		var at := Transform3D(Basis(Vector3.UP, old.motor.yaw), old.motor.global_position)
		new.place(at, clock + left() if state == State.COUNTDOWN else clock - (_tick - _started), _bout)
	if new.is_bot():
		(new.brain as FightBrain).start(arena, level, new.id, _side(new))
	else:
		_net.send_turned(new.id, new.motor.yaw)
	_tell(_now())


func _now() -> Arena.State:
	match state:
		State.WAITING: return Arena.State.WAITING
		State.COUNTDOWN: return Arena.State.COUNTDOWN
		State.RESULT: return Arena.State.RESULT
	return Arena.State.OVER if _over_at > 0 else Arena.State.FIGHT


func ranking() -> Array[ServerPlayer]:
	return _order()


func _deeds(p: ServerPlayer) -> Dictionary:
	if alone:
		return {oleada = _bout}
	return {arena_ganada = int(_winner != "" and _winner == _side(p))} # en el resultado, quien gana el combate


func stand() -> Transform3D:
	return arena.seat(0)


func show_to(p: ServerPlayer) -> void:
	_tell_one(p, _now())


func can_follow(p: ServerPlayer) -> bool:
	return not _fighters[p.id].out


func arrival(p: ServerPlayer) -> Transform3D:
	if not p.is_bot():
		_tell_one(p, Arena.State.WAITING)
	return arena.spot(players.find(p), players.size())


func make_brain() -> BotBrain:
	return FightBrain.new()


## Los de un mismo lado no se empujan, y gana el ultimo lado en pie.
func _side(p: ServerPlayer) -> String:
	var team := _fighters[p.id].team
	return Arena.TEAM_NAMES[team] if team > 0 else str(p.id)


func _standing() -> Array[ServerPlayer]:
	return players.filter(func(p: ServerPlayer) -> bool: return not _fighters[p.id].out)


func _sides(of: Array[ServerPlayer]) -> Dictionary:
	var sides := {}
	for p in of:
		sides[_side(p)] = true
	return sides


# ---------- Rondas ----------

func _on_countdown() -> void:
	if _new:
		_new = false
		_bout = 0
		_decided = 0
		for f: Fighter in _fighters.values():
			f.wins = 0
			f.knocks = 0
		if alone:
			_best = people()[0].character.records.get(arena.id, 0)
			for p: ServerPlayer in players.duplicate():
				if p.is_bot():
					_maker.expel(p)
	_bout = mini(_bout + 1, 255) # viaja en un byte
	if alone:
		level = 0 if _bout <= 2 else 1 if _bout <= 5 else 2
		if players.size() - 1 < mini(_bout, MOST_BOTS):
			_maker.add_bot(self)
	_combat.forget()
	_over_at = 0
	_winner = ""
	var order := players.duplicate()
	order.sort_custom(func(a: ServerPlayer, b: ServerPlayer) -> bool: return _fighters[a.id].team < _fighters[b.id].team)
	for i in order.size():
		var p: ServerPlayer = order[i]
		var f := _fighters[p.id]
		f.out = false
		f.seated = false
		f.shoved_at = -BLAME_TICKS
		f.last_strike = 0
		f.last_used = 0
		# Como en las carreras: se cuenta desde su reloj, para que lo prediga y todos arranquen a la vez.
		p.place(arena.spot(i, order.size()), p.motor.clock + COUNTDOWN_SECONDS * Protocol.TICK_RATE, _bout)
		if p.is_bot():
			(p.brain as FightBrain).start(arena, level, p.id, _side(p))
		else:
			_net.send_turned(p.id, p.motor.yaw)
	_tell(Arena.State.COUNTDOWN)


func _on_play() -> void:
	_started = _tick
	for p in players:
		_fighters[p.id].heard_at = _tick
	_tell(Arena.State.FIGHT)


func moved(p: ServerPlayer) -> void:
	if state == State.PLAYING and _over_at == 0 and not _fighters[p.id].out:
		_combat.add(p)
		_count(p)


func _on_step() -> void:
	if _over_at > 0:
		_seat_fallen()
		if _tick >= _over_at:
			_next()
		return
	var up := _standing()
	for h in _combat.step(_tick, up, _side):
		_landed(h)
	_combat.traps = _combat.traps.filter(func(t: Combat.Trap) -> bool: return arena.holds(t.position, _bout, _tick - _started))
	for p in up:
		_check(p)
	_seat_fallen()
	_show_rivals()
	var left := _sides(_standing())
	if left.size() <= 1 or _tick - _started > ROUND_LIMIT:
		_end_round("" if left.size() != 1 else str(left.keys()[0]))


func _landed(h: Combat.Hit) -> void:
	if h.blow == Combat.Blow.PUSH:
		_shoves += 1
	_blows[h.blow] = _blows.get(h.blow, 0) + 1
	var f := _fighters[h.to.id]
	f.shoved_by = h.by.id
	f.shoved_at = _tick
	if not h.by.is_bot():
		_net.send_push_landed(h.by.id, h.power)


func _count(p: ServerPlayer) -> void:
	var f := _fighters[p.id]
	if p.motor.struck >= 0:
		if f.last_strike > 0:
			_shortest = mini(_shortest, _tick - f.last_strike)
		f.last_strike = _tick
	if p.motor.used:
		_used += 1
		if f.last_used > 0:
			_hastiest = minf(_hastiest, (_tick - f.last_used) / float(Abilities.of(p.motor.kind).wait))
		f.last_used = _tick


func traps_for(p: ServerPlayer) -> Array[Snapshot.Trap]:
	return _combat.traps_for(p, _side(p))


## Si ha caido, o si ha dejado de responder.
func _check(p: ServerPlayer) -> void:
	var f := _fighters[p.id]
	if not p.is_bot():
		if p.last_processed != f.heard:
			f.heard = p.last_processed
			f.heard_at = _tick
		# Se quedo colgado en la cuenta atras y su reloj va por detras: que empiece ya, con el suelo de los demas.
		if p.motor.held() and _tick - _started > Protocol.MAX_CLOCK_DRIFT:
			p.motor.hold = p.motor.clock - (_tick - _started)
	if arena.is_out(p.motor.global_position) or p.motor.swimming or not p.is_bot() and _tick - f.heard_at > SILENT_TICKS:
		_fall(p, f)


func _fall(p: ServerPlayer, f: Fighter) -> void:
	f.out = true
	f.out_at = _tick
	if _tick - f.shoved_at < BLAME_TICKS and _fighters.has(f.shoved_by):
		_fighters[f.shoved_by].knocks += 1
	elif p.is_bot() and _tick - _started < arena.slabs[0].drops_at(_bout):
		_falls_alone += 1
	_tell(Arena.State.FIGHT)


## Los que han caido ven el resto desde la grada.
func _seat_fallen() -> void:
	for i in players.size():
		var p := players[i]
		var f := _fighters[p.id]
		if f.out and not f.seated and _tick - f.out_at >= SWIM_TICKS:
			f.seated = true
			p.place(arena.seat(i), MotorState.FOREVER)
			if not p.is_bot():
				_net.send_turned(p.id, p.motor.yaw)


func _show_rivals() -> void:
	var seen: Array[FightBrain.Rival] = []
	for p in _standing():
		seen.append(FightBrain.Rival.of(p.id, _side(p), p.motor))
	for p in players:
		if p.is_bot():
			(p.brain as FightBrain).rivals = seen
			(p.brain as FightBrain).traps = _combat.traps_for(p, _side(p))


func _end_round(side: String) -> void:
	_winner = side
	_over_at = _tick + OVER_TICKS
	_combat.forget()
	if side != "":
		_decided += 1
	for p in _standing():
		if side == _side(p) and p.is_bot():
			(p.brain as FightBrain).celebrate()
	for p in players:
		if side == _side(p):
			_fighters[p.id].wins += 1
	if alone and _survived():
		var p := people()[0]
		if _bout > p.character.records.get(arena.id, 0):
			p.character.records[arena.id] = _bout
			_maker.record_broken()
	print("[arena] ronda %d: %s en %d s. Empujones %d, caídas solas de bots %d" % [_bout, "empate" if side == "" else "gana " + _name_of(side),
		(_tick - _started) / Protocol.TICK_RATE, _shoves, _falls_alone])
	_tell(Arena.State.OVER)


func _survived() -> bool:
	return _winner == Arena.TEAM_NAMES[1]


func _name_of(side: String) -> String:
	for p in players:
		if _fighters[p.id].team == 0 and str(p.id) == side:
			return p.character.name
	return "el equipo " + side


## Otra ronda, o se acabo.
func _next() -> void:
	if _finished():
		finish()
	else:
		_begin()


func _finished() -> bool:
	if alone:
		return not _survived()
	if _sides(players).size() < 2 or _bout >= MAX_ROUNDS:
		return true
	var order := _order()
	var best := _fighters[order[0].id]
	if best.wins >= Arena.WINS:
		return true
	if _decided < DECIDED_ROUNDS:
		return false
	for p in order: # empatados a todo: otra ronda
		var f := _fighters[p.id]
		if _side(p) != _side(order[0]) and f.wins == best.wins and (best.team > 0 or f.knocks == best.knocks):
			return false
	return true


## De mejor a peor: rondas ganadas y, si empatan, rivales tirados.
func _order() -> Array[ServerPlayer]:
	var order := players.duplicate()
	order.sort_custom(func(a: ServerPlayer, b: ServerPlayer) -> bool:
		var x := _fighters[a.id]
		var y := _fighters[b.id]
		if x.wins != y.wins:
			return x.wins > y.wins
		if x.team != y.team:
			return x.team < y.team
		if x.knocks != y.knocks:
			return x.knocks > y.knocks
		return cup.seed_of(a) < cup.seed_of(b) if cup else a.id > b.id)
	return order


func _on_result() -> void:
	_new = true
	_over_at = 0
	if not alone:
		var order := _order()
		var top := _fighters[order[0].id]
		var tied := order.any(func(p: ServerPlayer) -> bool:
			var f := _fighters[p.id]
			return _side(p) != _side(order[0]) and f.wins == top.wins and (top.team > 0 or f.knocks == top.knocks))
		_winner = "" if tied else _side(order[0])
	for i in players.size():
		var p := players[i]
		p.place(arena.spot(i, players.size()), MotorState.FOREVER)
		if not p.is_bot():
			_net.send_turned(p.id, p.motor.yaw)
	var tally := PackedStringArray()
	for blow: int in _blows:
		tally.append("%s %d" % [Combat.Blow.find_key(blow), _blows[blow]])
	print("[arena] golpes: %s. Habilidades %d, la más seguida a %.2f recargas" % [", ".join(tally), _used, minf(_hastiest, 99)])
	print("[arena] fin: %s. Rondas %d, empujones %d, mínimo entre dos del mismo %.2f s" % ["empate" if _winner == "" else "gana " + _name_of(_winner),
		_bout, _shoves, _shortest * Protocol.DT if _shortest < 1 << 30 else 0.0])
	_tell(Arena.State.RESULT)


## Pedirlo no salva a nadie: solo recoge a quien se haya ido al fondo del mundo.
func rescue(p: ServerPlayer) -> void:
	if p.motor.global_position.y < -20:
		p.place(arena.seat(players.find(p)), MotorState.FOREVER)


# ---------- Avisos ----------

func _tell(what: Arena.State) -> void:
	for p in audience():
		_tell_one(p, what)


func _tell_again() -> void:
	_tell(_now())


func _tell_one(p: ServerPlayer, what: Arena.State) -> void:
	var rows := []
	for o in _order():
		var f := _fighters[o.id]
		rows.append([o.id, o.character.name, f.team, f.wins, f.knocks, f.out])
	var winner := "" if _winner == "" or what < Arena.State.OVER else _name_of(_winner)
	_net.send_arena(p.id, what, _bout, winner, rows, _tick - _started if what == Arena.State.FIGHT else left(), _best if alone else -1)
