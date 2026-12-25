class_name NetApi
extends Node
## TODOS los mensajes entre cliente y servidor, en un solo sitio. Existe en ambos lados con la
## misma ruta (Main/Net), que es lo que Godot exige para los RPC.
## ToServer... lo manda el cliente; ToClient... lo manda el servidor.

# ---------- Cliente -> Servidor ----------
signal login_received(peer: int, version: int, token: String)
signal create_received(peer: int, character: CharacterData)
signal delete_received(peer: int, id: String)
signal enter_received(peer: int, id: String)
signal leave_received(peer: int)
signal input_received(peer: int, data: PackedByteArray)

@rpc("any_peer") func ToServerLogin(version: int, token: String) -> void:
	if multiplayer.is_server(): login_received.emit(_sender(), version, token)
@rpc("any_peer") func ToServerCreate(character: Dictionary) -> void:
	if multiplayer.is_server(): create_received.emit(_sender(), CharacterData.from_dict(character))
@rpc("any_peer") func ToServerDelete(id: String) -> void:
	if multiplayer.is_server(): delete_received.emit(_sender(), id)
@rpc("any_peer") func ToServerEnter(id: String) -> void:
	if multiplayer.is_server(): enter_received.emit(_sender(), id)
@rpc("any_peer") func ToServerLeave() -> void:
	if multiplayer.is_server(): leave_received.emit(_sender())
# Los datos que cambian 60 veces por segundo van sin garantia de entrega: si uno se pierde, ya viene otro.
@rpc("any_peer", "call_remote", "unreliable", 1) func ToServerInput(data: PackedByteArray) -> void:
	if multiplayer.is_server(): input_received.emit(_sender(), data)
@rpc("any_peer", "call_remote", "unreliable", 1) func ToServerPing(sent_at: int) -> void:
	if multiplayer.is_server(): ToClientPong.rpc_id(_sender(), sent_at)

func send_login(token: String) -> void: ToServerLogin.rpc_id(1, Protocol.VERSION, token)
func send_create(c: CharacterData) -> void: ToServerCreate.rpc_id(1, c.to_dict())
func send_delete(id: String) -> void: ToServerDelete.rpc_id(1, id)
func send_enter(id: String) -> void: ToServerEnter.rpc_id(1, id)
func send_leave() -> void: ToServerLeave.rpc_id(1)
func send_input(data: PackedByteArray) -> void: _delayed(ToServerInput.rpc_id.bind(1, data))
func send_ping() -> void: _delayed(ToServerPing.rpc_id.bind(1, Time.get_ticks_msec()))

# ---------- Servidor -> Cliente ----------
signal characters_received(list: Array)
signal error_received(message: String)
signal entered_world(id: int, position: Vector3, yaw: float)
signal left_world
signal player_joined(id: int, character: CharacterData)
signal player_left(id: int)
signal snapshot_received(data: PackedByteArray)
signal fauna_received(data: PackedByteArray)
signal pong_received(ms: int)

@rpc func ToClientCharacters(list: Array) -> void: characters_received.emit(list)
@rpc func ToClientError(message: String) -> void: error_received.emit(message)
@rpc func ToClientEntered(id: int, pos: Vector3, yaw: float) -> void: entered_world.emit(id, pos, yaw)
@rpc func ToClientLeft() -> void: left_world.emit()
@rpc func ToClientPlayerJoined(id: int, c: Dictionary) -> void: player_joined.emit(id, CharacterData.from_dict(c))
@rpc func ToClientPlayerLeft(id: int) -> void: player_left.emit(id)
@rpc("authority", "call_remote", "unreliable", 1) func ToClientSnapshot(data: PackedByteArray) -> void:
	_delayed(snapshot_received.emit.bind(data))
@rpc("authority", "call_remote", "unreliable", 1) func ToClientFauna(data: PackedByteArray) -> void:
	_delayed(fauna_received.emit.bind(data))
@rpc("authority", "call_remote", "unreliable", 1) func ToClientPong(sent_at: int) -> void:
	_delayed(func() -> void: pong_received.emit(Time.get_ticks_msec() - sent_at))

func send_characters(peer: int, list: Array[Dictionary]) -> void: ToClientCharacters.rpc_id(peer, list)
func send_error(peer: int, message: String) -> void: ToClientError.rpc_id(peer, message)
func send_entered(peer: int, pos: Vector3, yaw: float) -> void: ToClientEntered.rpc_id(peer, peer, pos, yaw)
func send_left(peer: int) -> void: ToClientLeft.rpc_id(peer)
func send_player_joined(peer: int, id: int, c: CharacterData) -> void: ToClientPlayerJoined.rpc_id(peer, id, c.to_dict())
func send_player_left(peer: int, id: int) -> void: ToClientPlayerLeft.rpc_id(peer, id)
func send_snapshot(peer: int, data: PackedByteArray) -> void: ToClientSnapshot.rpc_id(peer, data)
func send_fauna(peer: int, data: PackedByteArray) -> void: ToClientFauna.rpc_id(peer, data)

# ---------- Utilidades ----------
## Latencia artificial de ida y vuelta (argumento --lag=150) para probar como en internet.
var fake_lag_ms := 0


func _sender() -> int:
	return multiplayer.get_remote_sender_id()


func _delayed(action: Callable) -> void:
	if fake_lag_ms <= 0:
		action.call()
		return
	await get_tree().create_timer(fake_lag_ms / 2000.0).timeout
	var peer := multiplayer.multiplayer_peer
	if peer and peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED:
		action.call()
