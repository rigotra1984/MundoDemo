class_name Practice
## La zona de practica del valle: quien esta dentro del circulo puede probarlo todo, contra los demas que haya
## y contra un bot que no se mueve. No es una partida: no hay que apuntarse ni se gana nada.

const COME_BACK := 90 # ticks de pie fuera de su sitio hasta que el bot quieto vuelve

class Still extends BotBrain:
	func think(m: PlayerMotor) -> PlayerInput:
		var input := PlayerInput.new()
		input.yaw = m.yaw
		return input

var _net: NetApi
var _host: GameServer
var _zone: PracticeZone
var _dummy: ServerPlayer
var _home: Transform3D
var _astray := 0
var _combat := Combat.new()


func _init(host: GameServer, net: NetApi, world: Node3D) -> void:
	_host = host
	_net = net
	_zone = PracticeZone.of_map(world)
	if not _zone:
		return
	_dummy = ServerPlayer.new()
	_dummy.id = MatchMaker.DUMMY_ID
	_dummy.character = CharacterData.random("Paciencio")
	_dummy.brain = Still.new()
	_home = _zone.get_node("Muneco").global_transform
	host.add_bot(_dummy, _home)
	_dummy.motor.hold = 0


func moved(p: ServerPlayer) -> void:
	if _zone and not p.game and p.motor.can_fight():
		_combat.add(p)


func left(p: ServerPlayer) -> void:
	_combat.leave(p)


func step(tick: int) -> void:
	if not _zone:
		return
	var here: Array[ServerPlayer] = []
	for p in _host.people():
		if not p.game and p.motor.can_fight():
			here.append(p)
	if not here.is_empty() or not _combat.traps.is_empty():
		here.append(_dummy)
		for h in _combat.step(tick, here, _side):
			if not h.by.is_bot():
				_net.send_push_landed(h.by.id, h.power)
	var m := _dummy.motor
	var lost := m.stun == 0 and m.global_position.distance_to(_home.origin) > 0.4
	_astray = _astray + 1 if lost else 0
	if _astray > COME_BACK:
		_astray = 0
		_dummy.place(_home)


func traps_for(p: ServerPlayer) -> Array[Snapshot.Trap]:
	return _combat.traps_for(p, _side(p))


static func _side(p: ServerPlayer) -> String:
	return str(p.id)
