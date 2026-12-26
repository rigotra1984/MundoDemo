class_name NetApi
extends Node
## TODOS los mensajes entre cliente y servidor, en un solo sitio. Existe en ambos lados con la
## misma ruta (Main/Net), que es lo que Godot exige para los RPC.
## ToServer... lo manda el cliente; ToClient... lo manda el servidor.
## Sin conexion no hay red: los dos extremos viven en el juego y se entregan los mensajes en mano.

## Formas de jugar en una puerta: contra el reloj (o las oleadas), solo con bots, o esperando a mas gente.
enum Join { SOLO, BOTS, SEEK }

# ---------- Cliente -> Servidor ----------
signal login_received(peer: int, version: int, token: String)
signal create_received(peer: int, character: CharacterData)
signal delete_received(peer: int, id: String)
signal restyle_received(peer: int, character: CharacterData)
signal enter_received(peer: int, id: String)
signal leave_received(peer: int)
signal input_received(peer: int, data: PackedByteArray)
signal join_received(peer: int, door: String, kind: int, bots: int, level: int, teams: bool)
signal accept_received(peer: int)
signal loaded_received(peer: int)
signal rematch_received(peer: int)
signal quit_received(peer: int)
signal race_return_received(peer: int)
signal call_received(peer: int, what: int)
signal bet_received(peer: int)
signal follow_received(peer: int)

@rpc("any_peer") func ToServerLogin(version: int, token: String) -> void:
	if _serves(): login_received.emit(_sender(), version, token)
@rpc("any_peer") func ToServerCreate(character: Dictionary) -> void:
	if _serves(): create_received.emit(_sender(), CharacterData.from_dict(character))
@rpc("any_peer") func ToServerDelete(id: String) -> void:
	if _serves(): delete_received.emit(_sender(), id)
## Otro aspecto para un personaje que ya existe. El nombre y la clase no se miran.
@rpc("any_peer") func ToServerRestyle(character: Dictionary) -> void:
	if _serves(): restyle_received.emit(_sender(), CharacterData.from_dict(character))
@rpc("any_peer") func ToServerEnter(id: String) -> void:
	if _serves(): enter_received.emit(_sender(), id)
@rpc("any_peer") func ToServerLeave() -> void:
	if _serves(): leave_received.emit(_sender())
## Jugar en la puerta en la que estas. kind es un Join.
@rpc("any_peer") func ToServerJoin(door: String, kind: int, bots: int, level: int, teams: bool) -> void:
	if _serves(): join_received.emit(_sender(), door, kind, bots, level, teams)
## La partida a la que te apuntaste esta lista: entras.
@rpc("any_peer") func ToServerAccept() -> void:
	if _serves(): accept_received.emit(_sender())
## El mapa de la partida ya esta cargado.
@rpc("any_peer") func ToServerLoaded() -> void:
	if _serves(): loaded_received.emit(_sender())
@rpc("any_peer") func ToServerRematch() -> void:
	if _serves(): rematch_received.emit(_sender())
## Salir de donde estes: la espera, el aviso o la partida.
@rpc("any_peer") func ToServerQuit() -> void:
	if _serves(): quit_received.emit(_sender())
## Corriendo, volver al ultimo punto de control.
@rpc("any_peer") func ToServerRaceReturn() -> void:
	if _serves(): race_return_received.emit(_sender())
## Un aviso rapido a tu equipo. what es un FlagField.Call.
@rpc("any_peer") func ToServerCall(what: int) -> void:
	if _serves(): call_received.emit(_sender(), what)
## En la Copa, quien ya no juega: apostar por el siguiente de la lista, y mirar al siguiente. Sin datos: no hay en que mentir.
@rpc("any_peer") func ToServerBet() -> void:
	if _serves(): bet_received.emit(_sender())
@rpc("any_peer") func ToServerFollow() -> void:
	if _serves(): follow_received.emit(_sender())
# Los datos que cambian 60 veces por segundo van sin garantia de entrega: si uno se pierde, ya viene otro.
@rpc("any_peer", "call_remote", "unreliable", 1) func ToServerInput(data: PackedByteArray) -> void:
	if _serves(): input_received.emit(_sender(), data)
@rpc("any_peer", "call_remote", "unreliable", 1) func ToServerPing(sent_at: int) -> void:
	if _serves(): _send(_sender(), ToClientPong, [sent_at])

func send_login(token: String) -> void: _send(1, ToServerLogin, [Protocol.VERSION, token])
func send_create(c: CharacterData) -> void: _send(1, ToServerCreate, [c.to_dict()])
func send_delete(id: String) -> void: _send(1, ToServerDelete, [id])
func send_restyle(c: CharacterData) -> void: _send(1, ToServerRestyle, [c.to_dict()])
func send_enter(id: String) -> void: _send(1, ToServerEnter, [id])
func send_leave() -> void: _send(1, ToServerLeave, [])
func send_call_out(what: int) -> void: _send(1, ToServerCall, [what])
func send_bet() -> void: _send(1, ToServerBet, [])
func send_follow() -> void: _send(1, ToServerFollow, [])
func send_race_return() -> void: _send(1, ToServerRaceReturn, [])
func send_join(door: String, kind: Join, bots: int, level: int, teams: bool) -> void: _send(1, ToServerJoin, [door, kind, bots, level, teams])
func send_accept() -> void: _send(1, ToServerAccept, [])
func send_loaded() -> void: _send(1, ToServerLoaded, [])
func send_rematch() -> void: _send(1, ToServerRematch, [])
func send_quit() -> void: _send(1, ToServerQuit, [])
func send_input(data: PackedByteArray) -> void: _delayed(_send.bind(1, ToServerInput, [data]))
func send_ping() -> void: _delayed(_send.bind(1, ToServerPing, [Time.get_ticks_msec()]))

# ---------- Servidor -> Cliente ----------
signal characters_received(list: Array)
signal awards_received(owned: Array, counts: Dictionary, fresh: Array)
signal error_received(message: String)
signal entered_world(id: int, position: Vector3, yaw: float, tick: int)
signal left_world
signal player_joined(id: int, character: CharacterData)
signal player_left(id: int)
signal snapshot_received(data: PackedByteArray)
signal fauna_received(data: PackedByteArray)
signal pong_received(ms: int)
signal race_state_received(track: String, state: int, racers: int)
signal race_point_received(next: int, ticks: int)
signal race_result_received(track: String, ticks: int, previous_best: int)
signal race_board_received(track: String, mine: int, top: Array)
signal turned(yaw: float)
signal race_place_received(place: int, of: int)
signal race_table_received(rows: Array, ticks_left: int, final: bool)
signal door_opened(door: String)
signal queue_received(door: String, people: int, seconds: int, mine: bool)
signal invited(door: String, seconds: int)
signal travel_received(door: String, at: Vector3)
signal match_waiting_received(missing: Array)
signal portals_received(known: Array, found: String)
signal arena_received(state: int, bout: int, winner: String, rows: Array, ticks_left: int, best: int)
signal push_landed(power: float)
signal flags_received(state: int, score: Array, flags: Array, rows: Array, ticks_left: int)
signal flag_news_received(what: int, team: int, who: String)
signal hens_received(state: int, score: Array, held: Array, rows: Array, ticks_left: int)
signal hen_news_received(what: int, team: int, who: String, rooster: bool)
signal zones_received(state: int, score: Array, zones: Array, rows: Array, ticks_left: int)
signal zone_news_received(what: int, zone: int, team: int, who: String)
signal call_heard(id: int, what: int)
signal finished_received(doors: Array)
signal cup_received(state: int, number: int, rows: Array, ticks_left: int, bet: int, tips: Array, won: int)
signal watch_received(id: int, who: String)
signal cave_received(state: int, stage: int, info: Array, rows: Array, ticks: int)
signal cave_news_received(what: int, who: String)
signal cave_mark_received(kind: int, at: Vector3, yaw: float, ticks: int)

@rpc func ToClientCharacters(list: Array) -> void: characters_received.emit(list)
@rpc func ToClientAwards(owned: Array, counts: Dictionary, fresh: Array) -> void: awards_received.emit(owned, counts, fresh)
@rpc func ToClientError(message: String) -> void: error_received.emit(message)
@rpc func ToClientEntered(id: int, pos: Vector3, yaw: float, tick: int) -> void: entered_world.emit(id, pos, yaw, tick)
@rpc func ToClientLeft() -> void: left_world.emit()
@rpc func ToClientPlayerJoined(id: int, c: Dictionary) -> void: player_joined.emit(id, CharacterData.from_dict(c))
@rpc func ToClientPlayerLeft(id: int) -> void: player_left.emit(id)
@rpc func ToClientRaceState(track: String, state: int, racers: int) -> void: race_state_received.emit(track, state, racers)
@rpc func ToClientRacePoint(next: int, ticks: int) -> void: race_point_received.emit(next, ticks)
@rpc func ToClientRaceResult(track: String, ticks: int, previous_best: int) -> void: race_result_received.emit(track, ticks, previous_best)
@rpc func ToClientRaceBoard(track: String, mine: int, top: Array) -> void: race_board_received.emit(track, mine, top)
## El servidor te ha movido de sitio: mira hacia aqui. La posicion llega en la foto, como siempre.
@rpc func ToClientTurned(yaw: float) -> void: turned.emit(yaw)
@rpc func ToClientRacePlace(place: int, of: int) -> void: race_place_received.emit(place, of)
@rpc func ToClientRaceTable(rows: Array, ticks_left: int, final: bool) -> void: race_table_received.emit(rows, ticks_left, final)
@rpc func ToClientDoor(door: String) -> void: door_opened.emit(door)
@rpc func ToClientQueue(door: String, people: int, seconds: int, mine: bool) -> void: queue_received.emit(door, people, seconds, mine)
@rpc func ToClientInvite(door: String, seconds: int) -> void: invited.emit(door, seconds)
@rpc func ToClientTravel(door: String, at: Vector3) -> void: travel_received.emit(door, at)
@rpc func ToClientMatchWaiting(missing: Array) -> void: match_waiting_received.emit(missing)
@rpc func ToClientPortals(known: Array, found: String) -> void: portals_received.emit(known, found)
@rpc func ToClientArena(state: int, bout: int, winner: String, rows: Array, ticks_left: int, best: int) -> void:
	arena_received.emit(state, bout, winner, rows, ticks_left, best)
@rpc func ToClientPushLanded(power: float) -> void: push_landed.emit(power)
@rpc func ToClientFlags(state: int, score: Array, flags: Array, rows: Array, ticks_left: int) -> void:
	flags_received.emit(state, score, flags, rows, ticks_left)
@rpc func ToClientFlagNews(what: int, team: int, who: String) -> void: flag_news_received.emit(what, team, who)
@rpc func ToClientHens(state: int, score: Array, held: Array, rows: Array, ticks_left: int) -> void:
	hens_received.emit(state, score, held, rows, ticks_left)
@rpc func ToClientHenNews(what: int, team: int, who: String, rooster: bool) -> void: hen_news_received.emit(what, team, who, rooster)
@rpc func ToClientZones(state: int, score: Array, zones: Array, rows: Array, ticks_left: int) -> void:
	zones_received.emit(state, score, zones, rows, ticks_left)
@rpc func ToClientZoneNews(what: int, zone: int, team: int, who: String) -> void: zone_news_received.emit(what, zone, team, who)
@rpc func ToClientCall(id: int, what: int) -> void: call_heard.emit(id, what)
@rpc func ToClientFinished(doors: Array) -> void: finished_received.emit(doors)
@rpc func ToClientCup(state: int, number: int, rows: Array, ticks_left: int, bet: int, tips: Array, won: int) -> void:
	cup_received.emit(state, number, rows, ticks_left, bet, tips, won)
@rpc func ToClientWatch(id: int, who: String) -> void: watch_received.emit(id, who)
@rpc func ToClientCave(state: int, stage: int, info: Array, rows: Array, ticks: int) -> void: cave_received.emit(state, stage, info, rows, ticks)
@rpc func ToClientCaveNews(what: int, who: String) -> void: cave_news_received.emit(what, who)
@rpc func ToClientCaveMark(kind: int, at: Vector3, yaw: float, ticks: int) -> void: cave_mark_received.emit(kind, at, yaw, ticks)
@rpc("authority", "call_remote", "unreliable", 1) func ToClientSnapshot(data: PackedByteArray) -> void:
	_delayed(snapshot_received.emit.bind(data))
@rpc("authority", "call_remote", "unreliable", 1) func ToClientFauna(data: PackedByteArray) -> void:
	_delayed(fauna_received.emit.bind(data))
@rpc("authority", "call_remote", "unreliable", 1) func ToClientPong(sent_at: int) -> void:
	_delayed(func() -> void: pong_received.emit(Time.get_ticks_msec() - sent_at))

func send_characters(peer: int, list: Array[Dictionary]) -> void: _send(peer, ToClientCharacters, [list])
## Los premios de tu cuenta: los ids que tienes; lo que llevas hecho, hecho -> [suma, lo mas de una vez]; y los nuevos.
func send_awards(peer: int, owned: Array, counts: Dictionary, fresh: Array) -> void: _send(peer, ToClientAwards, [owned, counts, fresh])
func send_error(peer: int, message: String) -> void: _send(peer, ToClientError, [message])
func send_entered(peer: int, pos: Vector3, yaw: float, tick: int) -> void: _send(peer, ToClientEntered, [peer, pos, yaw, tick])
func send_left(peer: int) -> void: _send(peer, ToClientLeft, [])
func send_player_joined(peer: int, id: int, c: CharacterData) -> void: _send(peer, ToClientPlayerJoined, [id, c.to_dict()])
func send_player_left(peer: int, id: int) -> void: _send(peer, ToClientPlayerLeft, [id])
## state es un RaceTrack.State; racers, cuantos corren (1 en contrarreloj).
func send_race_state(peer: int, track: String, state: int, racers: int) -> void: _send(peer, ToClientRaceState, [track, state, racers])
## next es la posicion del punto que toca ahora; ticks, lo que marca el reloj oficial.
func send_race_point(peer: int, next: int, ticks: int) -> void: _send(peer, ToClientRacePoint, [next, ticks])
## previous_best es tu record antes de esta carrera, o 0 si no tenias.
func send_race_result(peer: int, track: String, ticks: int, previous_best: int) -> void: _send(peer, ToClientRaceResult, [track, ticks, previous_best])
## top: lista de [nombre, ticks], de mejor a peor.
func send_race_board(peer: int, track: String, mine: int, top: Array) -> void: _send(peer, ToClientRaceBoard, [track, mine, top])
func send_turned(peer: int, yaw: float) -> void: _send(peer, ToClientTurned, [yaw])
func send_race_place(peer: int, place: int, of: int) -> void: _send(peer, ToClientRacePlace, [place, of])
## rows: lista de [id, nombre, ticks], de primero a ultimo; 0 ticks es que aun no ha llegado. final: ya no cambia.
func send_race_table(peer: int, rows: Array, ticks_left: int, final: bool) -> void: _send(peer, ToClientRaceTable, [rows, ticks_left, final])
## Has cruzado una puerta: elige a que juegas.
func send_door(peer: int, door: String) -> void: _send(peer, ToClientDoor, [door])
## Cuanta gente espera en una puerta y cuanto queda; mine: tu eres uno. Segundos -1: esperando a que acabe la carrera.
func send_queue(peer: int, door: String, people: int, seconds: int, mine: bool) -> void: _send(peer, ToClientQueue, [door, people, seconds, mine])
## Tu partida esta lista y puedes entrar. Con 0 segundos, el aviso se retira.
func send_invite(peer: int, door: String, seconds: int) -> void: _send(peer, ToClientInvite, [door, seconds])
## Carga el mapa de esa puerta en ese sitio y avisa. Con "" se vuelve al valle.
func send_travel(peer: int, door: String, at: Vector3) -> void: _send(peer, ToClientTravel, [door, at])
## Los nombres de quienes faltan por cargar.
func send_match_waiting(peer: int, missing: Array) -> void: _send(peer, ToClientMatchWaiting, [missing])
## Los portales que conoces; found es el que acabas de descubrir, o "".
func send_portals(peer: int, known: Array, found: String) -> void: _send(peer, ToClientPortals, [known, found])
## state es un Arena.State. rows: lista de [id, nombre, equipo, rondas ganadas, rivales tirados, ha caido], de mejor a peor.
## En FIGHT, ticks_left son los que lleva la ronda. winner: quien gana la ronda o la partida, o "" si hay empate. best: record de oleadas, o -1 si no es supervivencia.
func send_arena(peer: int, state: int, bout: int, winner: String, rows: Array, ticks_left: int, best: int) -> void:
	_send(peer, ToClientArena, [state, bout, winner, rows, ticks_left, best])
## Tu empujon ha dado a alguien. Al empujado se lo dice su foto.
func send_push_landed(peer: int, power: float) -> void: _send(peer, ToClientPushLanded, [power])
## Todo el estado de la Guerra de Banderas, cada vez que algo cambia. state es un FlagField.State; score, [azul, rojo];
## flags, la azul y la roja: [FlagField.FlagState, donde, quien la lleva, ticks para volver sola];
## rows: [id, nombre, equipo, capturas, devoluciones, derribos], de mejor a peor.
func send_flags(peer: int, state: int, score: Array, flags: Array, rows: Array, ticks_left: int) -> void:
	_send(peer, ToClientFlags, [state, score, flags, rows, ticks_left])
## Para el rotulo y el sonido. what es un FlagField.News; team, de quien es la bandera; who, quien lo ha hecho, o "".
func send_flag_news(peer: int, what: int, team: int, who: String) -> void: _send(peer, ToClientFlagNews, [what, team, who])
## Todo el estado del Gran Gallinero, cada vez que algo cambia. state es un HenYard.State; score, [gallinas del corral
## azul, del rojo, en cual esta el gallo o 0]; held, las que van en brazos: [id del animal, especie, quien la lleva];
## rows: [id, nombre, equipo, metidas, robadas], de mejor a peor. Donde esta cada una suelta va con los animales.
func send_hens(peer: int, state: int, score: Array, held: Array, rows: Array, ticks_left: int) -> void:
	_send(peer, ToClientHens, [state, score, held, rows, ticks_left])
## Para el rotulo y el sonido. what es un HenYard.News; team, de quien es el corral; who, quien lo ha hecho, o "".
func send_hen_news(peer: int, what: int, team: int, who: String, rooster: bool) -> void: _send(peer, ToClientHenNews, [what, team, who, rooster])
## Todo el estado de Dominio, cada vez que cambia el dueño de una zona o quien hay dentro; lo de en medio lo calcula el
## cliente. state es un DominionField.State; score, ticks de zona de [azul, rojo]; zones, como ControlZone.Status:
## [dueño, tilt, inside]; rows: [id, nombre, equipo, capturas, segundos en zona, derribos], de mejor a peor.
func send_zones(peer: int, state: int, score: Array, zones: Array, rows: Array, ticks_left: int) -> void:
	_send(peer, ToClientZones, [state, score, zones, rows, ticks_left])
## Para el rotulo y el sonido. what es un DominionField.News; team, el equipo del que se habla; who, quien ha capturado
## solo, o "".
func send_zone_news(peer: int, what: int, zone: int, team: int, who: String) -> void: _send(peer, ToClientZoneNews, [what, zone, team, who])
## Alguien de tu equipo avisa.
func send_call(peer: int, id: int, what: int) -> void: _send(peer, ToClientCall, [id, what])
## Las puertas en las que ya has terminado una partida: abren los portales cerrados.
func send_finished(peer: int, doors: Array) -> void: _send(peer, ToClientFinished, [doors])
## Como va la Copa, cada vez que algo cambia. state es un CupPlan.State; number, la ronda, desde 0; rows, lista de
## [sitio, id de quien lo ocupa, nombre, ronda en la que cayo o -1, puesto], de mejor a peor; bet, el sitio por el que
## apuestas, o -1; tips, al final, [nombre, aciertos, apuestas]; won, las Copas que has ganado.
func send_cup(peer: int, state: int, number: int, rows: Array, ticks_left: int, bet: int, tips: Array, won: int) -> void:
	_send(peer, ToClientCup, [state, number, rows, ticks_left, bet, tips, won])
## A quien estas mirando.
func send_watch(peer: int, id: int, who: String) -> void: _send(peer, ToClientWatch, [id, who])
## Todo el estado del Asalto a la Cueva, dos veces por segundo y cada vez que algo cambia. state es un CaveField.State;
## stage, un CaveField.Stage; info, [fase de la araña grande, arañas que quedan en los nidos, columnas rotas (un bit por
## cada una), recuperaciones que te quedan o -1 si vas acompañado, ticks que lleva hundiendose el suelo o -1, si se ha
## conquistado, tu record o 0, si hay bots, cuantos sois]; rows, [id, nombre, ha caido, donde esta su cristal, cuanto
## lleva recuperado de 0 a 100, a cuantos ha recuperado, caidas]; ticks, los que se llevan jugados.
func send_cave(peer: int, state: int, stage: int, info: Array, rows: Array, ticks: int) -> void:
	_send(peer, ToClientCave, [state, stage, info, rows, ticks])
## Para el rotulo y el sonido. what es un CaveField.News; who, de quien se habla, o "".
func send_cave_news(peer: int, what: int, who: String) -> void: _send(peer, ToClientCaveNews, [what, who])
## Lo que se marca en el suelo antes de un ataque. kind es un CaveField.Mark; ticks, lo que falta para el golpe.
func send_cave_mark(peer: int, kind: int, at: Vector3, yaw: float, ticks: int) -> void: _send(peer, ToClientCaveMark, [kind, at, yaw, ticks])
func send_snapshot(peer: int, data: PackedByteArray) -> void: _send(peer, ToClientSnapshot, [data])
func send_fauna(peer: int, data: PackedByteArray) -> void: _send(peer, ToClientFauna, [data])

# ---------- Utilidades ----------
## Latencia artificial de ida y vuelta (argumento --lag=150) para probar como en internet.
var fake_lag_ms := 0
## El otro extremo cuando se juega sin conexion; null si se juega por red.
var local: NetApi


## Une dos extremos dentro del mismo programa.
func link(other: NetApi) -> void:
	local = other
	other.local = self


func unlink() -> void:
	if local:
		local.local = null
	local = null


func _send(peer: int, message: Callable, args: Array) -> void:
	if local:
		# Al final del fotograma y en orden, para que nadie reciba una respuesta a medio preguntar.
		local._deliver.call_deferred(self, message.get_method(), args)
	elif multiplayer.get_peers().has(peer): # al que se acaba de desconectar ya no se le puede avisar de nada
		message.rpc_id.callv([peer] + args)


func _deliver(from: NetApi, message: StringName, args: Array) -> void:
	if local == from: # si no, la partida se cerro con el mensaje en camino
		callv(message, args)


func _serves() -> bool:
	return local != null or multiplayer.is_server()


func _sender() -> int:
	return 1 if local else multiplayer.get_remote_sender_id()


func _delayed(action: Callable) -> void:
	if fake_lag_ms <= 0:
		action.call()
		return
	await get_tree().create_timer(fake_lag_ms / 2000.0).timeout
	if local:
		action.call()
		return
	var peer := multiplayer.multiplayer_peer
	if peer and peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED:
		action.call()
