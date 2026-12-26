class_name Journey
extends CanvasLayer
## El viaje a un mapa aparte y la vuelta: enseña la pantalla de carga, carga la escena en segundo plano, la pone
## donde dice el servidor y avisa. Mientras dura, el jugador no controla nada.

signal loaded                     # el mapa esta puesto y ya se ha podido leer la pantalla
signal failed
signal covered                    # la pantalla ya lo tapa todo
signal map_added(map: Node3D)
signal map_removed

const READ_MSEC := 3000
const VALLEY_IMAGE := "res://assets/cargas/valle.webp"

enum Phase { IDLE, LOADING, READING, WAITING }

var _world: Node3D
var _map: Node3D
var _screen: LoadingScreen
var _phase := Phase.IDLE
var _door: Door
var _at: Vector3
var _opened := 0
var _missing := []
var _starts := 0     # msec antes de los que no empieza, aunque esten todos
var _known := {}     # puertas cuya pantalla ya se vio: se puede saltar
var _instant := false # los bots no leen
var _trip := 0        # para descartar lo que quedo a medias de un viaje anterior


func _init(world: Node3D, known: Dictionary, instant: bool) -> void:
	_world = world
	_known = known
	_instant = instant
	layer = 5 # por encima del Hud


## Los controles y los menus no deben responder.
func busy() -> bool:
	return _phase != Phase.IDLE


func has_seen(door: String) -> bool:
	return _known.has(door)


## board: algo mas que enseñar encima de la imagen, y wait_msec, lo que se va a ver como poco. image, si no es la de
## la puerta.
func go(door: Door, at: Vector3, board: Control = null, wait_msec := 0, image := "") -> void:
	_trip += 1
	var trip := _trip
	_opened = 0 # si viene de otro mapa: hasta pedir este, no hay carga que mirar
	_door = door
	_at = at
	_missing = []
	_starts = Time.get_ticks_msec() + wait_msec
	_phase = Phase.LOADING
	var p := door.portal
	var tip := p.tips[randi() % p.tips.size()] if not p.tips.is_empty() else ""
	_show(LoadingScreen.new(p.title, p.goal, tip, _picture(image if image != "" else p.image), p.color))
	if board:
		_screen.add_board(board)
	await _screen.open()
	if trip != _trip:
		return
	covered.emit()
	_remove_map()
	_opened = Time.get_ticks_msec()
	if ResourceLoader.load_threaded_request(door.map) != OK:
		_fail()


## De vuelta en el valle, que nunca se descarga: solo hay que tapar el salto.
func go_home() -> void:
	_trip += 1
	var trip := _trip
	var color := _door.portal.color if _door else Color.BLACK
	_door = null
	_phase = Phase.WAITING
	_show(LoadingScreen.new("Valle del Lago", "", "", _picture(VALLEY_IMAGE), color))
	await _screen.open()
	if trip != _trip:
		return
	covered.emit()
	_remove_map()
	await get_tree().create_timer(0.6).timeout
	if trip == _trip:
		arrive()


## Todo listo: fuera la pantalla. En una partida, cuando el servidor empieza la cuenta atras.
func arrive() -> void:
	if _phase == Phase.IDLE:
		return
	_phase = Phase.IDLE
	if _screen:
		_screen.close()
		_screen = null


## Se corta todo: desconexion o salida al menu.
func cancel() -> void:
	_trip += 1
	_phase = Phase.IDLE
	_door = null
	if _screen:
		_screen.queue_free()
		_screen = null
	_remove_map()


func set_missing(names: Array) -> void:
	_missing = names


func _show(screen: LoadingScreen) -> void:
	if _screen:
		_screen.queue_free()
	_screen = screen
	add_child(screen)


static func _picture(path: String) -> Texture2D:
	return load(path) if Platform.draws and path != "" and ResourceLoader.exists(path) else null


func _process(_delta: float) -> void:
	if _opened == 0 or not _door or not _screen:
		return
	match _phase:
		Phase.LOADING:
			var progress := []
			match ResourceLoader.load_threaded_get_status(_door.map, progress):
				ResourceLoader.THREAD_LOAD_IN_PROGRESS:
					_screen.show_progress(progress[0] * 0.9, "Cargando el mapa…", false)
				ResourceLoader.THREAD_LOAD_LOADED:
					_add_map(ResourceLoader.load_threaded_get(_door.map))
				_:
					_fail()
		Phase.READING:
			var skip: bool = _known.has(_door.id)
			_screen.show_progress(1, "Listo", skip)
			if _instant or Time.get_ticks_msec() - _opened > READ_MSEC or skip and Input.is_action_just_pressed("jump"):
				_phase = Phase.WAITING
				_known[_door.id] = true
				loaded.emit()
		Phase.WAITING:
			var wait := _starts - Time.get_ticks_msec()
			if wait > 0:
				_screen.show_progress(1, "Empieza en %d s" % (wait / 1000 + 1), false)
				return
			_screen.show_progress(1, "Esperando a %s…" % ", ".join(PackedStringArray(_missing)) if not _missing.is_empty() else "Preparando la salida…", false)


func _add_map(scene: PackedScene) -> void:
	if not scene:
		_fail()
		return
	_map = scene.instantiate()
	_map.position = _at # antes de entrar en el arbol: los obstaculos apuntan de donde salen
	_world.add_child(_map)
	_phase = Phase.READING
	map_added.emit(_map)


func _remove_map() -> void:
	_opened = 0
	if _map:
		map_removed.emit()
		_map.free()
		_map = null


func _fail() -> void:
	cancel()
	failed.emit()
