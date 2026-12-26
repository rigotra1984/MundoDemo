class_name GameClient
extends Node
## Coordina el cliente: conexion, pantallas y jugadores del mundo.

const INTERPOLATION_DELAY := 0.1 # segundos que los demas van "en el pasado"
const FAUNA_DELAY := 0.1         # los animales llegan mas espaciados: un poco mas de margen
const SETTINGS_PATH := "user://cliente.cfg"
const OFFLINE_DATA := "user://offline"

var _net: NetApi
var _port := 0
var _token := ""
var _address := ""
var _bot := false
var _connected := false
var _connect_timeout := 0.0
var _offline: GameServer # la simulacion local cuando se juega sin conexion

var _world: Node3D
var _camera := FollowCamera.new()
var _preview := CharacterVisual.new()
var _preview_placed := false
var _preview_rest := 0 # cuando deja el muñeco el gesto que se le ha pedido
var _awards: Array = []     # ids de los premios de la cuenta
var _counts := {}           # y lo que lleva hecho
var _news: Array = []       # los que ha ganado y aun no ha visto
var _ambience: Ambience
var _race: RaceView
var _arena := ArenaView.new()
var _flags := FlagView.new()
var _hens := HenView.new()
var _dominion := DominionView.new()
var _cave := CaveView.new()
var _cup := CupView.new()
var _board: CupBoard # entre ronda y ronda; la borra la pantalla de carga que la lleva
var _journey: Journey
var _ghost: Ghost # null si no hay donde guardarlo
var _doors: Dictionary[String, Door] = {}
var _portals: Dictionary[String, PortalView] = {}
var _leaving := ""   # el ultimo portal del que ha salido
var _leaping := false # aun dentro de el, a la espera del salto
var _known_portals: Array = []
var _finished: Array = [] # puertas en las que has terminado una partida
var _birds := Birds.new()
var _animals: Dictionary[int, AnimalVisual] = {}
var _place := 0 # donde estan esos animales: ver Protocol.origin_of
var _traps: Dictionary[int, Node3D] = {}
var _ui := CanvasLayer.new()
var _pad := Gamepad.new()
var _screen: PadScreen
var _characters: Array[CharacterData] = []
var _last_character := ""

var _local: LocalPlayer
var _entering: CharacterData
var _remotes: Dictionary[int, RemotePlayer] = {}
var _last_tick := 0
var _clock := 0.0
var _ping_timer := 0.0
var _ping := 0
var _bot_seconds := 0
var _my_id := 0
var _trips_done := 0
var _landed := 0 # golpes tuyos que han llegado, para las pruebas
var _queued_at := "" # puerta en la que estas apuntado


func start(net: NetApi, port: int, bot: bool) -> void:
	_net = net
	_port = port
	_bot = bot
	Controls.register()
	Platform.apply(get_viewport())
	_load_settings()
	_address = Platform.arg("connect", _address)

	_camera.name = "Camara"
	_camera.fov = 65
	_camera.near = 0.1
	_camera.far = 600
	_preview.visible = false
	_preview.audible = false
	_birds.name = "Aves"
	_world = load("res://escenas/Mundo.tscn").instantiate()
	add_child(_world)
	add_child(_camera)
	add_child(_ui)
	add_child(_pad)
	_world.add_child(_preview)
	Sfx.setup(_world)
	_world.add_child(_birds)
	_ambience = Ambience.new(_world)
	add_child(_ambience)
	_race = RaceView.new(_world)
	_world.add_child(_race)
	_world.add_child(_arena)
	_world.add_child(_flags)
	_world.add_child(_hens)
	_world.add_child(_dominion)
	_world.add_child(_cave)
	_world.add_child(_cup)
	_add_ferrymen(_world)
	_add_hazard_sounds(_world)
	Greenery.dress(_world, "Mundo")
	Shoals.dress(_world, "Mundo")
	Shoals.dress(_world, "Laguna", _world.get_node("Cueva/Laguna").global_position)
	_doors = Door.all_in(_world)
	for d: Door in _doors.values():
		if d.portal and Platform.draws:
			_portals[d.id] = PortalView.new(d.portal)
			d.portal.add_child(_portals[d.id])
	_journey = Journey.new(_world, _load_seen(), _bot)
	add_child(_journey)
	_journey.map_added.connect(func(map: Node3D) -> void:
		_race.add_map(map)
		_arena.add_map(map)
		_flags.add_map(map)
		_hens.add_map(map)
		_dominion.add_map(map)
		_cave.add_map(map)
		_ambience.deep = _cave.field != null
		_cup.add_map(map)
		_add_ferrymen(map)
		_add_hazard_sounds(map)
		Greenery.dress(map)
		Shoals.dress(map))
	_journey.map_removed.connect(_race.remove_map)
	_journey.map_removed.connect(_arena.remove_map)
	_journey.map_removed.connect(_flags.remove_map)
	_journey.map_removed.connect(_hens.remove_map)
	_journey.map_removed.connect(_dominion.remove_map)
	_journey.map_removed.connect(_cave.remove_map)
	_journey.map_removed.connect(func() -> void: _ambience.deep = false)
	_journey.map_removed.connect(_cup.remove_map)
	_journey.covered.connect(func() -> void:
		if _local:
			_local.still_camera = false
			if _place == 0: # de vuelta: que se le vea salir del portal
				_camera.swing())
	_journey.loaded.connect(_on_map_loaded)
	_journey.failed.connect(_on_map_failed)
	if not _bot or Platform.arg("data") != "":
		_ghost = Ghost.new(Platform.arg("data", "user://"))
		_world.add_child(_ghost)
	_camera.make_current()

	net.characters_received.connect(_on_characters)
	net.error_received.connect(_on_error)
	net.entered_world.connect(_on_entered)
	net.left_world.connect(_clear_world)
	net.player_joined.connect(_on_player_joined)
	net.player_left.connect(_on_player_left)
	net.snapshot_received.connect(_on_snapshot)
	net.fauna_received.connect(_on_fauna)
	net.race_state_received.connect(_on_race_state)
	net.race_point_received.connect(_on_race_point)
	net.race_result_received.connect(_on_race_result)
	net.race_board_received.connect(_race.set_board)
	net.race_place_received.connect(func(place: int, of: int) -> void:
		_race.place = place
		_race.racers = of)
	net.race_table_received.connect(_on_race_table)
	net.arena_received.connect(_on_arena)
	net.flags_received.connect(_on_flags)
	net.flag_news_received.connect(_on_flag_news)
	net.call_heard.connect(_on_call)
	net.hens_received.connect(_on_hens)
	net.hen_news_received.connect(_on_hen_news)
	net.zones_received.connect(_on_zones)
	net.zone_news_received.connect(_on_zone_news)
	net.cave_received.connect(_on_cave)
	net.cave_news_received.connect(_on_cave_news)
	net.cave_mark_received.connect(_cave.mark)
	net.cup_received.connect(_on_cup)
	net.watch_received.connect(_on_watch)
	net.finished_received.connect(_on_finished)
	net.awards_received.connect(_on_awards)
	net.push_landed.connect(func(power: float) -> void:
		_landed += 1
		Gamepad.rumble(0.5, 0.2 + 0.5 * power, 0.12))
	net.door_opened.connect(_on_door)
	net.queue_received.connect(_on_queue)
	net.invited.connect(_on_invited)
	net.travel_received.connect(_on_travel)
	net.match_waiting_received.connect(_journey.set_missing)
	net.portals_received.connect(_on_portals)
	net.turned.connect(func(yaw: float) -> void:
		if _local:
			_local.face(yaw))
	net.pong_received.connect(func(ms: int) -> void: _ping = ms if _ping == 0 else (_ping * 3 + ms) / 4)

	multiplayer.connected_to_server.connect(_on_connected)
	multiplayer.connection_failed.connect(_drop.bind("No se pudo conectar con el servidor."))
	multiplayer.server_disconnected.connect(_drop.bind("Se perdió la conexión con el servidor."))

	_show_connect("")
	if _bot:
		if Platform.has_flag("offline"):
			_play_offline()
		else:
			_join(_address, 15)


# ---------- Conexion ----------

## Tu "cuenta" en esta demo es una clave aleatoria guardada en este equipo. Aqui iria un login de verdad.
func _load_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS_PATH)
	Sfx.set_volume(cfg.get_value("cliente", "volumen", 0.8))
	_address = cfg.get_value("cliente", "servidor", "" if Platform.console else "127.0.0.1")
	_token = Platform.random_hex(16) if _bot else str(cfg.get_value("cuenta", "clave", ""))
	if _token == "":
		_token = Platform.random_hex(24).to_upper()
		_save_setting("cuenta", "clave", _token)


## Sin permiso de escritura se puede jugar, pero la clave (y con ella tus personajes) se pierde al salir.
func _save_setting(section: String, key: String, value: Variant) -> void:
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS_PATH)
	cfg.set_value(section, key, value)
	var error := cfg.save(SETTINGS_PATH)
	if error != OK:
		push_warning("No se pudo guardar %s: %s" % [ProjectSettings.globalize_path(SETTINGS_PATH), error_string(error)])


## Las pantallas de carga que ya se leyeron alguna vez.
func _load_seen() -> Dictionary:
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS_PATH)
	var seen := {}
	for id in cfg.get_section_keys("vistos") if cfg.has_section("vistos") else PackedStringArray():
		seen[id] = true
	return seen


func _save_volume(volume: float) -> void:
	Sfx.set_volume(volume)
	_save_setting("cliente", "volumen", volume)


func _on_connected() -> void:
	print("[cliente] Conectado.")
	_connected = true
	_net.send_login(_token)


func _status(text: String, busy: bool) -> void:
	if _screen is ConnectScreen:
		_screen.set_status(text, busy)


func _join(address: String, timeout: float) -> void:
	address = address.strip_edges()
	var port := _port
	if address.count(":") == 1 and address.get_slice(":", 1).is_valid_int():
		port = address.get_slice(":", 1).to_int()
		address = address.get_slice(":", 0)
	print("[cliente] Conectando con %s, puerto %d." % [address, port])
	var peer := ENetMultiplayerPeer.new()
	if address == "" or peer.create_client(address, port) != OK:
		_status("Esa dirección no es válida.", false)
		return
	multiplayer.multiplayer_peer = peer
	_connect_timeout = timeout
	_status("Conectando…", true)


## Lo que se escribe a mano se recuerda para la proxima vez.
func _join_typed(address: String) -> void:
	_address = address.strip_edges()
	_save_setting("cliente", "servidor", _address)
	_join(_address, 8)


## Sin red: el mundo se simula aqui mismo y nadie mas puede entrar.
func _play_offline() -> void:
	_status("Preparando el mundo…", true)
	await get_tree().create_timer(0.1).timeout # para que se vea el aviso antes de ponerse a trabajar
	print("[cliente] Partida sin conexión.")
	_offline = GameServer.start_offline(self, _net, _offline_data())
	_on_connected()


## No comparte carpeta con el servidor: dos programas escribiendo el mismo archivo se pisarian.
static func _offline_data() -> String:
	var data := Platform.arg("data", OFFLINE_DATA)
	var old := "user://servidor/personajes.json" # de cuando el juego arrancaba su propio servidor
	var file := OFFLINE_DATA.path_join("personajes.json")
	if data == OFFLINE_DATA and FileAccess.file_exists(old) and not FileAccess.file_exists(file):
		DirAccess.make_dir_recursive_absolute(OFFLINE_DATA)
		DirAccess.copy_absolute(old, file)
	return data


func _drop(reason: String) -> void:
	_connected = false
	_connect_timeout = 0
	_characters.clear()
	_clear_world()
	if multiplayer.multiplayer_peer:
		multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = null
	_stop_offline()
	if reason != "":
		print("[cliente] ", reason)
	_show_connect(reason)


func _stop_offline() -> void:
	if _offline:
		_offline.stop_offline()
		_offline = null


func _quit() -> void:
	_stop_offline()
	get_tree().quit()


# ---------- Pantallas ----------

func _set_screen(next: PadScreen) -> void:
	if _screen:
		_screen.queue_free()
	_screen = next
	_ui.add_child(next)
	_pad.screen = next
	_pad.focus_screen()


func _show_connect(status: String) -> void:
	_preview.visible = false
	var s := ConnectScreen.new(_address)
	s.join.connect(_join_typed)
	s.offline.connect(_play_offline)
	_set_screen(s)
	s.set_status(status, false)


func _on_characters(list: Array) -> void:
	_connect_timeout = 0
	var created := not _characters.is_empty() or _screen is CreateScreen
	var old := _characters.map(func(c: CharacterData) -> String: return c.id)
	_characters.clear()
	for d: Dictionary in list:
		var c := CharacterData.from_dict(d)
		_characters.append(c)
		if created and not old.has(c.id):
			_last_character = c.id

	if _bot:
		if _characters.is_empty():
			var letters := "" # los nombres no admiten numeros
			for i in 6:
				letters += char(97 + randi() % 26)
			var c := CharacterData.random("Bot" + letters)
			c.kind = clampi(Platform.arg("clase", str(c.kind)).to_int(), 0, CharacterOptions.CLASSES.size() - 1)
			_net.send_create(c)
		else:
			_enter(_characters[0])
	elif _characters.is_empty():
		_show_create()
	else:
		_show_select()


func _show_select() -> void:
	var current := _characters[0]
	for c in _characters:
		if c.id == _last_character:
			current = c
	var names := PackedStringArray(_news.map(func(id: String) -> String: return Awards.find(id).get("name", "")))
	_news.clear()
	var s := SelectScreen.new(_characters.duplicate(), current, _awards.filter(func(id: String) -> bool: return not Awards.find(id).is_empty()).size(), names)
	s.wardrobe.connect(_show_wardrobe)
	s.selected.connect(func(c: CharacterData) -> void:
		_last_character = c.id
		_show_preview(c))
	s.enter.connect(_enter)
	s.delete.connect(func(c: CharacterData) -> void: _net.send_delete(c.id))
	s.create.connect(_show_create)
	s.back.connect(_drop.bind(""))
	_set_screen(s)
	_show_preview(current)


func _show_create() -> void:
	var s := CreateScreen.new(not _characters.is_empty())
	s.changed.connect(_show_preview)
	s.create.connect(_net.send_create)
	s.back.connect(_show_select)
	_set_screen(s)


func _show_wardrobe(c: CharacterData) -> void:
	var s := WardrobeScreen.new(c, _awards, _counts)
	s.changed.connect(_show_preview.bind(true))
	s.gesture.connect(func(anim: int) -> void:
		_preview.play(PlayerMotor.Anim.IDLE) # por si es el mismo otra vez
		_preview.play(anim)
		var seconds: float = Emotes.ALL[Emotes.index_of(anim)][2]
		_preview_rest = Time.get_ticks_msec() + int(1000 * (seconds if seconds > 0 else 4.0)))
	s.turned.connect(_turn_preview)
	s.tree_exited.connect(_turn_preview.bind(false))
	s.save.connect(_net.send_restyle) # el servidor contesta con la lista de personajes
	s.back.connect(_show_select)
	_set_screen(s)


func _turn_preview(back: bool) -> void:
	if not is_inside_tree():
		return
	var yaw: float = _world.get_node("EscenarioDePersonaje").rotation.y + (2.5 if back else 0.0)
	_preview.create_tween().tween_property(_preview, "rotation:y", _preview.rotation.y + angle_difference(_preview.rotation.y, yaw), 0.35).set_ease(Tween.EASE_OUT)


## Los premios de la cuenta, y los nuevos si los hay.
func _on_awards(owned: Array, counts: Dictionary, fresh: Array) -> void:
	_awards = owned
	_counts = counts
	for id: String in fresh:
		if _bot:
			print("[premio] recibe %s, y tiene %d" % [id, owned.size()])
		var a := Awards.find(id)
		if a.is_empty():
			continue
		if _screen is Hud:
			_screen.show_award(a)
		else:
			_news.append(id)


func _show_preview(c: CharacterData, named := false) -> void:
	_preview.visible = true
	_preview.apply(c, named)


func _on_error(message: String) -> void:
	print("[cliente] ", message)
	if _screen is ConnectScreen:
		_drop(message)
	elif _screen:
		_screen.show_error(message)


# ---------- Mundo ----------

func _enter(c: CharacterData) -> void:
	_entering = c
	_last_character = c.id
	_net.send_enter(c.id)


func _on_entered(id: int, at: Vector3, yaw: float, tick: int) -> void:
	if not _entering:
		return
	_preview.visible = false
	_my_id = id
	_queued_at = ""
	_last_tick = tick # las fotos de una visita anterior ya no valen
	_local = LocalPlayer.new(_net, _camera)
	if _bot:
		var race := Platform.has_flag("race") or Platform.arg("race") != ""
		_local.brain = RunnerBot.new(_race, _arena, _flags, _hens, _dominion, _cave, Platform.arg("race")) if race else BotBrain.new()
		if race:
			_local.brain.runner.lost.connect(_net.send_race_return)
			_local.brain.show_rivals = _rivals
			_local.brain.show_players = _team_players
		print("[bot] entra en %.1v" % at)
	_world.add_child(_local)
	_local.spawn(_entering, at, yaw, tick)
	_local.shoved.connect(func() -> void: Gamepad.rumble(0.8, 1.0, 0.3))
	if _ghost:
		_local.stepped.connect(func() -> void:
			var elapsed := _race.run_clock(_local.motor.clock)
			if elapsed >= 0 and _race.racers == 1:
				_ghost.record(_local.motor, int(elapsed)))
	_camera.enabled = true

	var hud := Hud.new(_entering)
	hud.leave.connect(_net.send_leave)
	hud.resume.connect(_toggle_menu)
	hud.quit.connect(_quit)
	hud.emote.connect(_emote)
	hud.wheel_toggled.connect(_on_wheel_toggled)
	hud.volume_changed.connect(_save_volume)
	hud.race_return.connect(_race_return)
	hud.race_quit.connect(_race_quit)
	hud.rematch.connect(_rematch)
	hud.queue_left.connect(func() -> void:
		_net.send_quit()
		_toggle_menu())
	hud.match_chosen.connect(_on_match_chosen)
	hud.match_cancelled.connect(_close_match)
	_set_screen(hud)
	_show_portals()


## Los avisos de equipo del modo que se juega, o ninguno.
func _call_names() -> Array:
	return FlagField.CALL_NAMES if _flags.on() else DominionField.CALL_NAMES if _dominion.on() else []


## Un gesto o, si el modo los tiene, primero los avisos al equipo: el mismo orden que la rueda.
func _emote(index: int) -> void:
	var calls := _call_names().size()
	if index < calls:
		_net.send_call_out(index)
		return
	index -= calls
	if _local:
		_local.emote(_entering.emotes[index])


func _on_wheel_toggled(open: bool) -> void:
	_camera.look_blocked = open
	if _local and not open:
		_local.ignore_held_buttons() # Circulo cancela la rueda, y tambien bucea


# ---------- Puertas y viajes ----------

static func _add_ferrymen(map: Node3D) -> void:
	for boat in Obstacle.boats():
		if map.is_ancestor_of(boat):
			boat.ride(Ferryman.new(boat))


## Que suenen las trampas del mapa.
static func _add_hazard_sounds(map: Node3D) -> void:
	const SOUNDS := {Hazard.Kind.FIRE: "llamarada", Hazard.Kind.JET: "chorro", Hazard.Kind.LASER: "laser", Hazard.Kind.CANNON: "canonazo", Hazard.Kind.FISH: "chapuzon"}
	for h in map.find_children("*", "StaticBody3D", true, false):
		if h is Hazard:
			h.fired.connect(func() -> void: Sfx.play(SOUNDS[h.kind], h.global_position, -7, 1.0, 22))


func _title_of(door: String) -> String:
	return _doors[door].title if _doors.has(door) else ""


func _on_door(door: String) -> void:
	if not _local or _screen is not Hud or not _doors.has(door) or _journey.busy():
		return
	if _bot:
		if _local.brain is RunnerBot and _local.brain.door == door:
			_local.brain.stop_here()
			_net.send_join(door, _local.brain.kind, _local.brain.bots, _local.brain.level, _local.brain.teams)
		return
	if _screen.menu_open():
		_toggle_menu()
	Sfx.play_ui("rueda_elegir", -6)
	_screen.open_match(_doors[door], _offline == null)
	_camera.disable()
	_pad.focus_screen()


func _on_match_chosen(door: String, kind: NetApi.Join, bots: int, level: int, teams: bool) -> void:
	_net.send_join(door, kind, bots, level, teams)
	_close_match()


func _close_match() -> void:
	if _screen is Hud and _screen.match_open():
		_screen.close_match()
		_camera.enabled = true


func _on_queue(door: String, people: int, seconds: int, mine: bool) -> void:
	if _portals.has(door):
		_portals[door].waiting = people
		_portals[door].until = Time.get_ticks_msec() + seconds * 1000 if seconds >= 0 else 0
	if not _screen is Hud:
		return
	if mine:
		_queued_at = door
		_screen.set_queue(_title_of(door), people, seconds)
	elif _queued_at == door:
		_queued_at = ""
		_screen.set_queue("", 0, 0)


func _on_invited(door: String, seconds: int) -> void:
	if _screen is not Hud:
		return
	_screen.set_invite(_title_of(door), seconds)
	if seconds > 0:
		Sfx.play_ui("carrera_punto", -4)
		if _bot:
			_net.send_accept()


func _on_travel(door: String, at: Vector3) -> void:
	if not _local or _screen is not Hud:
		return
	_close_match()
	_close_result()
	if _screen.menu_open():
		_toggle_menu()
	_camera.disable()
	_local.still_camera = true
	Sfx.play_ui("portal_cruzar", -6)
	_place = Protocol.place_at(at)
	_leaping = false
	_forget_animals()
	if door == "":
		await _journey.go_home()
		if _local and not _journey.busy():
			_leaving = _nearest_portal(_local.motor.global_position)
			_leaping = true
			_net.send_loaded() # y el servidor nos hace salir del portal de un salto
	elif _doors.has(door):
		if _cup.on():
			_board = CupBoard.new()
			# La primera vez, el cartel de la Copa; despues, el mapa que viene.
			_journey.go(_doors[door], at, _board, _cup.msec_left(), _doors["copa"].portal.image if _cup.number == 0 else "")
			_board.refresh(_cup, _my_id)
		else:
			_journey.go(_doors[door], at)


## El portal en el que cabe ese punto, o "".
func _nearest_portal(at: Vector3) -> String:
	for d: Door in _doors.values():
		if d.portal and d.portal.global_position.distance_to(at) < 1.6:
			return d.id
	return ""


## Ya en el valle, dentro del portal, a la espera del salto.
func _watch_leap() -> void:
	if not _leaping or _local.motor.held():
		return
	_leaping = false
	if _screen is Hud and not _screen.menu_open():
		_camera.enabled = true
	_camera.release_swing()
	if _portals.has(_leaving):
		_portals[_leaving].burst()
		Gamepad.rumble(0.4, 0.6, 0.18)


func _on_map_loaded() -> void:
	if not _bot and _local:
		for id: String in _doors:
			if _journey.has_seen(id):
				_save_setting("vistos", id, true)
	_net.send_loaded()


func _on_map_failed() -> void:
	_net.send_quit()
	_camera.enabled = _local != null
	_on_error("No se pudo cargar el mapa.")


func _on_portals(known: Array, found: String) -> void:
	_known_portals = known
	_show_portals()
	if found != "" and _screen is Hud:
		_screen.notify_player("Portal descubierto: %s" % _title_of(found))
		Sfx.play_ui("carrera_record", -10)


func _show_portals() -> void:
	if _screen is not Hud:
		return
	var names := PackedStringArray()
	for d: Door in _doors.values():
		if d.portal:
			names.append(d.title if _known_portals.has(d.id) else "???")
	_screen.set_portals(names)


# ---------- Carrera ----------

func _on_race_state(track: String, state: int, racers: int) -> void:
	if not _local:
		return
	var before := _race.state
	_race.change(track, state, racers)
	match state:
		RaceTrack.State.COUNTDOWN:
			_begin_match()
			if _ghost:
				if racers == 1:
					_ghost.start(_race.track, _entering)
				else:
					_ghost.stop()
		RaceTrack.State.FREE:
			_close_result()
			if _ghost:
				_ghost.stop()
		RaceTrack.State.FINISHED:
			if before == RaceTrack.State.RUNNING:
				_open_result(0, 0) # si has llegado, el tiempo viene en el mensaje siguiente
	if _bot:
		print("[carrera] %s en «%s» con %d" % [RaceTrack.State.find_key(state), track, racers])
		if state == RaceTrack.State.RUNNING and _local.brain is RunnerBot and _local.brain.trips:
			_trips_done += 1
			print("[viaje] %d, correcciones %d, %d nodos, %.1f MB" % [_trips_done, _local.corrections, get_tree().get_node_count(), OS.get_static_memory_usage() / 1e6])
			_net.send_quit()


## Empieza la cuenta atras de lo que sea: fuera la pantalla de carga y los paneles.
func _begin_match() -> void:
	_close_result()
	if _journey.busy():
		_journey.arrive()
		_camera.enabled = true
	_close_match()


func _on_race_point(next: int, ticks: int) -> void:
	_race.reach(next, ticks)
	if _bot:
		print("[carrera] punto %d en %s" % [next, RaceTrack.format(ticks)])


func _on_race_result(_track: String, ticks: int, previous_best: int) -> void:
	if not _local or _screen is not Hud:
		return
	Sfx.play_ui("carrera_record" if previous_best == 0 or ticks < previous_best else "carrera_meta", -6)
	_local.celebrate()
	_open_result(ticks, previous_best)
	if _ghost and _race.racers == 1:
		_ghost.finish(ticks)
	if _bot:
		print("[carrera] meta en %s, récord anterior %s, correcciones %d" % [RaceTrack.format(ticks), RaceTrack.format(previous_best), _local.corrections])
		if _race.racers == 1:
			get_tree().create_timer(2.5).timeout.connect(_rematch)


func _open_result(ticks: int, previous_best: int) -> void:
	if _screen is not Hud:
		return
	if _screen.menu_open():
		_toggle_menu()
	_screen.show_result(ticks, previous_best, _race.racers == 1)
	_camera.disable() # quieto mientras elige
	_pad.focus_screen()


func _on_race_table(rows: Array, ticks_left: int, final: bool) -> void:
	if _screen is not Hud or not _screen.result_open():
		return
	_screen.show_table(rows, _my_id, ticks_left, final)
	if _bot and final:
		var line := rows.map(func(r: Array) -> String: return "%s %s" % [r[1], RaceTrack.format(r[2])])
		print("[carrera] clasificacion: ", ", ".join(PackedStringArray(line)))
		get_tree().create_timer(1.5).timeout.connect(_rematch)


func _close_result() -> void:
	if _screen is Hud and _screen.result_open():
		_screen.hide_result()
		_camera.enabled = not _journey.busy()


## Volver al punto de control. Decide el servidor.
func _race_return() -> void:
	_net.send_race_return()
	_leave_race_menu()


func _rematch() -> void:
	if not _local:
		return
	_net.send_rematch()
	if _screen is Hud and _screen.result_open():
		_screen.rematch_asked()


func _race_quit() -> void:
	_net.send_quit()
	_leave_race_menu()


func _leave_race_menu() -> void:
	_close_result()
	if _screen is Hud and _screen.menu_open():
		_toggle_menu()


# ---------- Arena ----------

func _on_arena(state: int, bout: int, winner: String, rows: Array, ticks_left: int, best: int) -> void:
	if not _local:
		return
	var before := _arena.state
	_arena.change(state, bout, winner, rows, ticks_left, best)
	_local.watching = null
	_mark_teams()
	match state:
		Arena.State.COUNTDOWN:
			_begin_match()
		Arena.State.FREE:
			_close_result()
		Arena.State.OVER:
			if not _arena.is_out(_my_id) and not _cup.watching():
				_local.celebrate()
		Arena.State.RESULT:
			_open_arena_result(ticks_left, before != Arena.State.RESULT)
	if _bot:
		print("[arena] %s, ronda %d, quedan %d, ganador «%s», empujones recibidos %d, habilidades %d, correcciones %d" % [Arena.State.find_key(state), bout,
			_arena.standing(), winner, _local.shoves, _local.abilities, _local.corrections])
		if _local.brain is RunnerBot:
			if (state == Arena.State.COUNTDOWN or state == Arena.State.FIGHT and before != Arena.State.FIGHT) and not _arena.row_of(_my_id).is_empty():
				_local.brain.fight(_my_id)
			elif state == Arena.State.FIGHT and _local.brain.leaves:
				RunnerBot.came_back = true
				_net.send_leave()


## Con equipos, cada uno con su marca; en supervivencia no hace falta.
func _mark_teams() -> void:
	_local.visual.mark(0)
	for r: RemotePlayer in _remotes.values():
		r.mark(0)
	if _arena.is_survival():
		return
	for row: Array in _arena.rows:
		if row[0] == _my_id:
			_local.visual.mark(row[2])
		elif _remotes.has(row[0]):
			_remotes[row[0]].mark(row[2])


func _open_arena_result(ticks_left: int, fresh: bool) -> void:
	if _screen is not Hud:
		return
	if fresh:
		if _screen.menu_open():
			_toggle_menu()
		var record := _arena.is_survival() and _arena.bout - 1 > _arena.best
		Sfx.play_ui("carrera_record" if record or _arena.won(_my_id) else "carrera_meta", -6)
	_screen.show_arena_result(_arena, _my_id, ticks_left, fresh)
	if fresh:
		_camera.disable()
		_pad.focus_screen()


# ---------- Gallinero ----------

func _on_hens(state: int, score: Array, held: Array, rows: Array, ticks_left: int) -> void:
	if not _local:
		return
	var before := _hens.state
	_hens.change(state, score, held, rows, ticks_left)
	_mark_herders()
	match state:
		HenYard.State.FREE:
			_close_result()
		HenYard.State.COUNTDOWN, HenYard.State.PLAY, HenYard.State.EXTRA:
			if before != state and (state == HenYard.State.COUNTDOWN or _journey.busy()): # o ha llegado a mitad
				_begin_match()
		HenYard.State.RESULT:
			if _journey.busy():
				_begin_match()
			if before != state:
				_open_hens_result()
			_screen.show_hens_result(_hens, _my_id, ticks_left, before != state)
	if _bot and before != state:
		print("[gallinero] %s, azul %d, rojo %d, gallo %d, empujones recibidos %d, habilidades %d, correcciones %d" % [HenYard.State.find_key(state), score[0] if score else 0, score[1] if score else 0,
			score[2] if score else 0, _local.shoves, _local.abilities, _local.corrections])
	if _bot and _local.brain is RunnerBot and state == HenYard.State.PLAY and before != state and _hens.team_of(_my_id) > 0:
		_local.brain.herd(_my_id)
		if _local.brain.leaves and not RunnerBot.came_back:
			RunnerBot.came_back = true
			get_tree().create_timer(4).timeout.connect(_net.send_leave)


func _open_hens_result() -> void:
	if _screen.menu_open():
		_toggle_menu()
	_camera.disable()
	_pad.focus_screen.call_deferred()


## El equipo de cada uno y la gallina que lleva. Las que van en brazos dejan de verse en el suelo.
func _mark_herders() -> void:
	_local.visual.mark(_hens.team_of(_my_id))
	_local.visual.hold(_hens.carried_by(_my_id))
	for id: int in _remotes:
		_remotes[id].mark(_hens.team_of(id))
		_remotes[id].hold(_hens.carried_by(id))
	for id: int in _hens.held:
		if _animals.has(id):
			_animals[id].forget()


func _on_hen_news(what: int, team: int, who: String, rooster: bool) -> void:
	if not _local or _screen is not Hud:
		return
	var mine := _hens.team_of(_my_id) == team
	var bird := "el gallo" if rooster else "una gallina"
	var me := who == _entering.name
	match what:
		HenYard.News.IN:
			if mine:
				_screen.notify_player("¡%s en tu corral!" % bird.capitalize() if who == "" else "¡Has metido %s!" % bird if me else "%s ha metido %s" % [who, bird])
			elif rooster:
				_screen.notify_player("El gallo está en el corral %s" % Arena.TEAM_NAMES[team])
			if mine or rooster:
				Sfx.play_ui("gallo" if rooster else "gallinero_dentro", -8, 1.0 if mine else 0.85)
			if me:
				Gamepad.rumble(0.3, 0.3, 0.15)
		HenYard.News.OUT:
			if mine:
				_screen.notify_player("¡Se escapa %s de tu corral!" % bird if who == "" else "¡%s os roba %s!" % [who, bird])
				Sfx.play_ui("gallinero_robo", -5)
				Gamepad.rumble(0.5, 0.4, 0.25)
			elif who != "":
				_screen.notify_player("¡Has robado %s!" % bird if me else "¡%s ha robado %s!" % [who, bird])
				Sfx.play_ui("gallinero_dentro", -9, 1.2)
		HenYard.News.SLIPPED:
			_screen.notify_player("¡Se te ha escapado el gallo!" if me else "A %s se le ha escapado el gallo" % who)
		HenYard.News.LAST:
			_screen.notify_player("¡Último minuto!")
			Sfx.play_ui("gallo", -5)
		HenYard.News.EXTRA:
			_screen.notify_player("Empate, y el gallo suelto: ¡un minuto más!")
			Sfx.play_ui("carrera_ya", -6, 0.8)


# ---------- Banderas ----------

func _on_flags(state: int, score: Array, flags: Array, rows: Array, ticks_left: int) -> void:
	if not _local:
		return
	var before := _flags.state
	_flags.change(state, score, flags, rows, ticks_left)
	_mark_sides()
	match state:
		FlagField.State.FREE:
			_close_result()
		FlagField.State.COUNTDOWN, FlagField.State.PLAY, FlagField.State.SUDDEN:
			if before != state and (state == FlagField.State.COUNTDOWN or _journey.busy()): # o ha llegado a mitad
				_begin_match()
		FlagField.State.RESULT:
			if _journey.busy():
				_begin_match()
			_open_flags_result(ticks_left, before != FlagField.State.RESULT)
	if _bot and before != state:
		print("[banderas] %s, %d a %d, empujones recibidos %d, habilidades %d, correcciones %d" % [FlagField.State.find_key(state), _flags.score[0], _flags.score[1],
			_local.shoves, _local.abilities, _local.corrections])
	if _bot and _local.brain is RunnerBot:
		if state == FlagField.State.PLAY and before != state:
			_local.brain.enlist(_my_id)
			if _local.brain.leaves and not RunnerBot.came_back:
				RunnerBot.came_back = true
				get_tree().create_timer(4).timeout.connect(_net.send_leave)


func _mark_sides() -> void:
	var held := {} # quien lleva cada bandera
	for team: int in [1, 2]:
		if _flags.flags[team].state == FlagField.FlagState.CARRIED:
			held[_flags.flags[team].carrier] = team
	_local.visual.mark(_flags.team_of(_my_id))
	_local.visual.carry(held.get(_my_id, 0))
	for id: int in _remotes:
		_remotes[id].mark(_flags.team_of(id))
		_remotes[id].carry(held.get(id, 0))


func _on_flag_news(what: int, team: int, who: String) -> void:
	if not _local or _screen is not Hud:
		return
	var mine := _flags.team_of(_my_id) == team # le ha pasado a tu bandera
	var flag := "vuestra bandera" if mine else "la bandera rival"
	match what:
		FlagField.News.TAKEN:
			_screen.notify_player("%s tiene %s" % [who, flag])
			Sfx.play_ui("bandera_cogida", -6, 0.8 if mine else 1.0)
		FlagField.News.DROPPED:
			_screen.notify_player("%s ha soltado %s" % [who, flag])
			Sfx.play_ui("bandera_soltada", -6)
		FlagField.News.RETURNED:
			_screen.notify_player("%s ha vuelto a su base" % flag.capitalize() if who == "" else "%s ha devuelto %s" % [who, flag])
			Sfx.play_ui("bandera_devuelta", -7)
		FlagField.News.CAPTURED:
			_screen.notify_player("¡%s captura %s!" % [who, flag])
			Sfx.play_ui("bandera_perdida" if mine else "bandera_capturada", -4)
			if who == _entering.name:
				_local.celebrate()
				Gamepad.rumble(0.4, 0.6, 0.4)
		FlagField.News.SUDDEN:
			_screen.notify_player("¡Muerte súbita! Gana la próxima captura")
			Sfx.play_ui("carrera_ya", -6, 0.8)


func _on_call(id: int, what: int) -> void:
	if _screen is not Hud or what < 0 or what >= _call_names().size():
		return
	var line: String = DominionField.CALL_LINES[what] if _dominion.on() else FlagField.CALL_NAMES[what]
	_screen.notify_player("%s: %s" % ["Tú" if id == _my_id else _dominion.name_of(id) if _dominion.on() else _flags.name_of(id), line])
	Sfx.play_ui("bandera_aviso", -8, 1.25 if _flags.on() and what == FlagField.Call.HELP else 1.0)


func _open_flags_result(ticks_left: int, fresh: bool) -> void:
	if _screen is not Hud:
		return
	if fresh:
		if _screen.menu_open():
			_toggle_menu()
		var won := _flags.winner() == _flags.team_of(_my_id)
		Sfx.play_ui("carrera_record" if won else "carrera_meta", -6)
		if won:
			_local.celebrate()
	_screen.show_flags_result(_flags, _my_id, ticks_left, fresh)
	if fresh:
		_camera.disable()
		_pad.focus_screen()


# ---------- Dominio ----------

func _on_zones(state: int, score: Array, zones: Array, rows: Array, ticks_left: int) -> void:
	if not _local:
		return
	var before := _dominion.state
	_dominion.change(state, score, zones, rows, ticks_left)
	_mark_owners()
	match state:
		DominionField.State.FREE:
			_close_result()
		DominionField.State.COUNTDOWN, DominionField.State.PLAY, DominionField.State.SUDDEN:
			if before != state and (state == DominionField.State.COUNTDOWN or _journey.busy()): # o ha llegado a mitad
				_begin_match()
		DominionField.State.RESULT:
			if _journey.busy():
				_begin_match()
			_open_dominion_result(ticks_left, before != DominionField.State.RESULT)
	if _bot and before != state:
		print("[dominio] %s, %d a %d, empujones recibidos %d, habilidades %d, correcciones %d" % [DominionField.State.find_key(state), _dominion.points(1), _dominion.points(2),
			_local.shoves, _local.abilities, _local.corrections])
	if _bot and _local.brain is RunnerBot and state == DominionField.State.PLAY and before != state:
		_local.brain.rule(_my_id)
		if _local.brain.leaves and not RunnerBot.came_back:
			RunnerBot.came_back = true
			get_tree().create_timer(4).timeout.connect(_net.send_leave)


func _mark_owners() -> void:
	_local.visual.mark(_dominion.team_of(_my_id))
	for id: int in _remotes:
		_remotes[id].mark(_dominion.team_of(id))


func _on_zone_news(what: int, zone: int, team: int, who: String) -> void:
	if not _local or _screen is not Hud:
		return
	var own := _dominion.team_of(_my_id)
	var mine := own == team
	var place: String = ["vuestra zona", "el centro", "la zona rival"][DominionField.seen_by(own, zone)]
	match what:
		DominionField.News.TAKEN:
			var me := who == _entering.name
			_screen.notify_player("¡Has capturado %s!" % place if me else "%s captura %s" % [who if who != "" else "Tu equipo" if mine else "El rival", place])
			Sfx.play_ui("dominio_capturada" if mine else "dominio_perdida", -5)
			if me:
				Gamepad.rumble(0.3, 0.4, 0.25)
		DominionField.News.LOST:
			_screen.notify_player("Perdéis %s: nadie la controla" % place if mine and zone != 1 else "Perdéis el centro: nadie lo controla" if mine else "El rival pierde %s" % place)
			Sfx.play_ui("dominio_perdida" if mine else "dominio_capturada", -9, 1.15)
		DominionField.News.CONTESTED:
			_screen.notify_player("Os disputan %s" % place)
			Sfx.play_ui("dominio_disputa", -7)
		DominionField.News.NEARLY:
			_screen.notify_player("¡Os faltan %d puntos!" % DominionField.NEARLY if mine else "¡Al rival le faltan %d puntos!" % DominionField.NEARLY)
			Sfx.play_ui("dominio_final", -5, 1.0 if mine else 0.8)
		DominionField.News.SUDDEN:
			_screen.notify_player("¡Muerte súbita! Gana la próxima zona capturada")
			Sfx.play_ui("carrera_ya", -6, 0.8)


func _open_dominion_result(ticks_left: int, fresh: bool) -> void:
	if _screen is not Hud:
		return
	if fresh:
		if _screen.menu_open():
			_toggle_menu()
		var won := _dominion.winner() == _dominion.team_of(_my_id)
		Sfx.play_ui("carrera_record" if won else "carrera_meta", -6)
		if won:
			_local.celebrate()
	_screen.show_dominion_result(_dominion, _my_id, ticks_left, fresh)
	if fresh:
		_camera.disable()
		_pad.focus_screen()


# ---------- Asalto a la Cueva ----------

func _on_cave(state: int, stage: int, info: Array, rows: Array, ticks: int) -> void:
	if not _local:
		return
	var before := _cave.state
	_cave.change(state, stage, info, rows, ticks)
	match state:
		CaveField.State.FREE:
			_close_result()
		CaveField.State.COUNTDOWN, CaveField.State.PLAY:
			if before != state and (state == CaveField.State.COUNTDOWN or _journey.busy()): # o ha llegado a mitad
				_begin_match()
		CaveField.State.RESULT:
			if _journey.busy():
				_begin_match()
			_open_cave_result(before != CaveField.State.RESULT)
	if _bot and before != state:
		print("[cueva] %s, tramo %d, empujones recibidos %d, habilidades %d, correcciones %d" % [CaveField.State.find_key(state), stage, _local.shoves, _local.abilities, _local.corrections])
	if _bot and _local.brain is RunnerBot and state == CaveField.State.PLAY and before != state:
		_local.brain.explore(_my_id)
		if _local.brain.leaves and not RunnerBot.came_back:
			RunnerBot.came_back = true
			get_tree().create_timer(4).timeout.connect(_net.send_leave)


func _on_cave_news(what: int, who: String) -> void:
	if not _local or _screen is not Hud:
		return
	var me := who == _entering.name
	match what:
		CaveField.News.CHECKPOINT:
			_screen.notify_player("Punto de control: de aquí no se retrocede")
			Sfx.play_ui("carrera_punto", -4)
		CaveField.News.NEST_CLEAR:
			_screen.notify_player("¡Nido limpio!")
			Sfx.play_ui("dominio_capturada", -7)
		CaveField.News.SPIDERS_LEFT:
			_screen.notify_player("Aún quedan arañas en los nidos: hay que echarlas a todas")
			Sfx.play_ui("dominio_disputa", -7)
		CaveField.News.DOWN:
			if not me:
				_screen.notify_player("%s ha caído: recupéralo en su cristal" % who)
			Sfx.play_ui("bandera_soltada", -6, 0.8)
			if me:
				Gamepad.rumble(0.6, 0.8, 0.4)
		CaveField.News.BACK:
			_screen.notify_player("¡Te han recuperado!" if me else "%s ha vuelto" % who)
			Sfx.play_ui("recuperado", -5)
		CaveField.News.RETURN:
			Sfx.play_ui("recuperado", -7, 0.85)
		CaveField.News.REPEAT:
			_screen.notify_player("Se repite el tramo")
			Sfx.play_ui("bandera_perdida", -5, 0.8)
		CaveField.News.QUEEN:
			if _cave.phase <= 1:
				_screen.notify_player("¡La araña grande!")
			Sfx.play_ui("arana_grande", -2, 0.85)
			Gamepad.rumble(0.8, 1.0, 0.5)
		CaveField.News.PHASE:
			_screen.notify_player("¡Al pozo! Pero vuelve a subir…" if _cave.phase < CaveField.PHASES - 1 else "¡Al pozo! El suelo se resquebraja: buscad el centro")
			Sfx.play_ui("carrera_record", -6)
		CaveField.News.COLUMNS:
			_screen.notify_player("Salen columnas nuevas")


func _open_cave_result(fresh: bool) -> void:
	if _screen is not Hud:
		return
	if fresh:
		if _screen.menu_open():
			_toggle_menu()
		Sfx.play_ui("copa_victoria" if _cave.won else "bandera_perdida", -6)
		if _cave.won:
			_local.celebrate()
	_screen.show_cave_result(_cave, _my_id, CaveField.RESULT_SECONDS * Protocol.TICK_RATE, fresh)
	if fresh:
		_camera.disable()
		_pad.focus_screen()


## El personaje de alguien, o null si no se le ve.
func _body_of(id: int) -> Node3D:
	return _local if id == _my_id else _remotes.get(id)


## Los demas jugadores de una partida por equipos, para el bot de las pruebas.
func _team_players() -> Array[FightBrain.Rival]:
	var list: Array[FightBrain.Rival] = []
	for id: int in _remotes:
		var shown := _remotes[id].shown()
		var team := maxi(_flags.team_of(id), maxi(_hens.team_of(id), _dominion.team_of(id)))
		if not shown or team == 0 and not _cave.on():
			continue
		var r := FightBrain.Rival.new()
		r.id = id
		r.side = CaveBrain.BOT if _cave.on() else Arena.TEAM_NAMES[team]
		r.position = shown.position
		r.yaw = shown.yaw
		r.anim = shown.anim
		list.append(r)
	return list


## Lo que ve un bot de las pruebas: lo mismo que una persona, 100 ms en el pasado.
func _rivals() -> Array[FightBrain.Rival]:
	var list: Array[FightBrain.Rival] = []
	for id: int in _remotes:
		var row := _arena.row_of(id)
		var shown := _remotes[id].shown()
		if row.is_empty() or row[5] or not shown:
			continue
		var r := FightBrain.Rival.new()
		r.id = id
		r.side = Arena.TEAM_NAMES[row[2]] if row[2] > 0 else str(id)
		r.position = shown.position
		r.yaw = shown.yaw
		r.anim = shown.anim
		list.append(r)
	return list


## Quien ha caido mira a otro. Saltar cambia de persona.
func _watch() -> void:
	var next := _camera.enabled and Input.is_action_just_pressed("jump")
	_local.visual.visible = not _cup.watching()
	if _cup.state == CupPlan.State.PODIUM and _cup.podium:
		_local.watching = _cup.podium
		return
	if _cup.watching():
		if next and _cup.state == CupPlan.State.PLAY:
			_net.send_follow()
		_local.watching = _remotes.get(_cup.watched)
		return
	if _cave.playing() and _cave.is_down(_my_id):
		var friend: Node3D = _remotes.get(_cave.watched(_my_id, next))
		_local.watching = friend if friend and friend.visible else _cave.where_fell(_my_id)
		_local.visual.visible = false # espera fuera de la cueva
		return
	var id := _arena.watched(_my_id, next)
	_local.watching = _remotes.get(id)


# ---------- La Copa ----------

func _on_cup(state: int, number: int, rows: Array, ticks_left: int, bet: int, tips: Array, won: int) -> void:
	if not _local or _screen is not Hud:
		return
	var before := _cup.state
	_cup.change(state, number, rows, ticks_left, bet, tips, won)
	_screen.set_cup(_cup)
	if _local.brain is RunnerBot:
		_local.brain.watching = _cup.on() and _cup.is_out(_my_id)
	match state:
		CupPlan.State.BETWEEN:
			if is_instance_valid(_board) and _journey.busy():
				_board.refresh(_cup, _my_id)
		CupPlan.State.PLAY:
			if _journey.busy(): # llega a mitad
				_begin_match()
		CupPlan.State.PODIUM:
			_close_result()
			_close_wheel_and_menu()
			_camera.enabled = true
			_camera.yaw = _cup.podium.global_rotation.y if _cup.podium else _camera.yaw # de frente a ellos
			_camera.pitch = -0.12
		CupPlan.State.RESULT:
			if before != state:
				_close_wheel_and_menu()
				_camera.disable()
			_screen.show_cup_result(_cup, _my_id, ticks_left, before != state)
			if before != state:
				_pad.focus_screen()
		CupPlan.State.FREE:
			_close_result()
	if _bot and before != state:
		print("[copa] %s, ronda %d, %s, correcciones %d" % [CupPlan.State.find_key(state), number + 1, "eliminado" if _cup.is_out(_my_id) else "dentro", _local.corrections])
		if _cup.can_bet(_my_id):
			_net.send_bet()
		elif state == CupPlan.State.RESULT:
			print("[copa] campeón %s, apuestas %s" % [_cup.champion()[2], tips])


func _close_wheel_and_menu() -> void:
	if _screen is Hud and _screen.menu_open():
		_toggle_menu()


func _on_watch(id: int, who: String) -> void:
	if not _local:
		return
	var first := not _cup.watching()
	_cup.watch(id, who)
	if _bot:
		print("[copa] mira a %s" % who)
		if first:
			get_tree().create_timer(4).timeout.connect(_net.send_follow)


## Lo que ya has terminado: abre los portales cerrados.
func _on_finished(doors: Array) -> void:
	var fresh := not _finished.is_empty()
	for d: Door in _doors.values():
		if not d.portal or d.portal.needs.is_empty():
			continue
		var left := d.missing(doors)
		if left.is_empty() and fresh and not d.missing(_finished).is_empty() and _screen is Hud:
			_screen.notify_player("¡Se ha abierto el portal «%s»!" % d.title)
			Sfx.play_ui("carrera_record", -8)
		if _portals.has(d.id):
			_portals[d.id].missing = PackedStringArray(left.map(_title_of))
	_finished = doors


func _on_player_joined(id: int, c: CharacterData) -> void:
	_on_player_left(id)
	var r := RemotePlayer.new()
	_world.add_child(r)
	r.setup(c)
	_remotes[id] = r
	if _flags.on():
		_mark_sides()
	if _hens.on():
		_mark_herders()
	if _dominion.on():
		_mark_owners()


func _on_player_left(id: int) -> void:
	if _remotes.has(id):
		_remotes[id].queue_free()
		_remotes.erase(id)


func _clear_world() -> void:
	_camera.disable()
	_journey.cancel()
	_race.reset()
	_arena.reset()
	_flags.reset()
	_hens.reset()
	_dominion.reset()
	_cave.reset()
	_ambience.deep = false
	_cup.reset()
	_finished = []
	if _ghost:
		_ghost.stop()
	if _local:
		_local.queue_free()
		_local = null
	_entering = null
	for r: RemotePlayer in _remotes.values():
		r.queue_free()
	_remotes.clear()
	_place = 0
	_leaping = false
	_forget_animals()
	_show_traps([])


## Al cambiar de sitio: los de alli son otros, aunque repitan numero.
func _forget_animals() -> void:
	for a: AnimalVisual in _animals.values():
		a.queue_free()
	_animals.clear()


func _toggle_menu() -> void:
	if _screen is not Hud or _journey.busy():
		return
	if _screen.match_open():
		_close_match()
		return
	if _screen.result_open():
		if _cup.on() and _cup.state != CupPlan.State.RESULT:
			_close_result() # entre rondas no se sale por descuido: para eso esta el menu
			return
		_race_quit()
		return
	var open: bool = not _screen.menu_open()
	_screen.set_menu_open(open)
	if open:
		_camera.disable()
	else:
		_camera.enabled = true
	_pad.focus_screen()


func _on_snapshot(data: PackedByteArray) -> void:
	if not _local:
		return
	var s := Snapshot.unpack(data)
	if s.tick <= _last_tick:
		return # UDP puede desordenar: ignora fotos viejas
	_last_tick = s.tick
	_local.receive(s)
	var time := s.tick / float(Protocol.TICK_RATE)
	# Reloj suave que persigue al del servidor; si se separa mucho, salta.
	var target := time - INTERPOLATION_DELAY
	_clock = target if absf(target - _clock) > 0.5 else lerpf(_clock, target, 0.1)
	for o in s.others:
		if _remotes.has(o.id):
			_remotes[o.id].push(time, o)
	_show_traps(s.traps)
	if _local.brain is RunnerBot:
		_local.brain.fighter.traps = s.traps
		_local.brain.captain.traps = s.traps
		_local.brain.herder.traps = s.traps
		_local.brain.ruler.traps = s.traps
		_local.brain.explorer.traps = s.traps


## Los cepos que dice la foto, ni uno mas.
func _show_traps(list: Array[Snapshot.Trap]) -> void:
	if not Platform.draws:
		return
	var seen := {}
	for t in list:
		seen[t.id] = true
		if not _traps.has(t.id):
			_traps[t.id] = AbilityFx.snare(t.own)
			_world.add_child(_traps[t.id])
			_traps[t.id].global_position = t.position
	for id: int in _traps.keys():
		if not seen.has(id):
			_traps[id].queue_free()
			_traps.erase(id)


func _on_fauna(data: PackedByteArray) -> void:
	if not _local or Fauna.place_of(data) != _place: # una de antes del viaje, que llega tarde
		return
	if _hens.on():
		_hens.seen = Fauna.unpack(data)
	if _cave.on():
		_cave.seen = Fauna.unpack(data)
	if not Platform.draws:
		return
	var time := Fauna.tick_of(data) / float(Protocol.TICK_RATE)
	for s in Fauna.unpack(data):
		if _hens.held.has(s.id):
			continue
		if _animals.has(s.id) and _animals[s.id].is_other(s.kind): # en la cueva, los numeros se repiten
			_animals[s.id].queue_free()
			_animals.erase(s.id)
		if not _animals.has(s.id):
			_animals[s.id] = AnimalVisual.new()
			_world.add_child(_animals[s.id])
			_animals[s.id].setup(s)
		if time > _animals[s.id].last_seen():
			_animals[s.id].push(time, s)


func _unhandled_input(e: InputEvent) -> void:
	if _journey.busy() and _cup.can_bet(_my_id):
		if e.is_action_pressed("push"):
			_net.send_bet()
		elif e.is_action_pressed("pad_back") or e.is_action_pressed("menu"):
			_net.send_quit()
		return
	if _camera.enabled:
		var extra := 4 if e is InputEventJoypadButton and Input.is_action_pressed("pad_more_emotes") else 0
		for i in Emotes.CARRIED:
			if e.is_action_pressed("emote_%d" % (i + 1)):
				_emote(i + extra)
		if _screen is Hud and e.is_action_pressed("wheel"):
			_screen.open_wheel(e is InputEventJoypadButton)
		if _screen is Hud and _screen.invite_open() and e.is_action_pressed("enter_match"):
			_net.send_accept()
			_screen.set_invite("", 0)
			_screen.notify_player("Esperando a los demás…")
		if _local and e.is_action_pressed("pad_recenter"):
			_camera.recenter(_local.motor.yaw)
	if e.is_action_pressed("menu"):
		_toggle_menu()
	elif e.is_action_pressed("pad_back"):
		if _screen is Hud and (_screen.menu_open() or _screen.result_open() or _screen.match_open()):
			_toggle_menu()
		elif _screen is CreateScreen and not _characters.is_empty():
			_show_select()
		elif _screen is SelectScreen:
			_drop("")
	# Girar el personaje en las pantallas de seleccion y creacion.
	if _preview.visible and e is InputEventMouseMotion and e.button_mask != 0:
		_preview.rotate_y(e.relative.x * 0.01)


func _process(delta: float) -> void:
	if _connect_timeout > 0:
		_connect_timeout -= delta
		if _connect_timeout <= 0:
			_drop("El servidor no responde. Revisa la dirección y que esté encendido.")

	var people := PackedVector3Array()
	if _local:
		people.append(_local.global_position)
	var visible_remotes := 0
	for r: RemotePlayer in _remotes.values():
		if r.visible:
			people.append(r.global_position)
			visible_remotes += 1
	_birds.update(people, delta)
	_ambience.update(_camera.global_position, delta)

	# En los menus no hay partida, pero el lago se ve de fondo: que se mueva igual.
	var clock := _local.drawn_clock() if _local else Time.get_ticks_msec() * 0.001 * Protocol.TICK_RATE
	Obstacle.draw_all(clock, _cave.drawn_bout() if _cave.on() else _arena.drawn_bout(), _cave.elapsed(clock) if _cave.on() else _arena.elapsed(clock))
	_arena.update(_local.motor if _local else null)
	_race.update(_local.motor if _local else null)
	_flags.update(_local.motor if _local else null, _body_of)
	_hens.update(_local.motor if _local else null)
	_dominion.update(_local.motor if _local else null)
	_cave.update(_local.motor if _local else null)

	if not _local:
		_menu_camera()
		_preview.rotate_y(Controls.look_stick().x * 3 * delta)
		_preview.animate(delta)
		if _preview_rest > 0 and Time.get_ticks_msec() > _preview_rest:
			_preview_rest = 0
			_preview.play(PlayerMotor.Anim.IDLE)
		return

	_clock += delta
	_local.seen = maxi(0, int(_clock * Protocol.TICK_RATE))
	_watch()
	_watch_leap()
	for r: RemotePlayer in _remotes.values():
		r.arm(_arena.state != Arena.State.FREE or _flags.on() or _hens.on() or _dominion.on() or _cave.on() or PracticeZone.contains(r.global_position))
		var was_there := r.visible
		r.render(_clock, _last_tick / float(Protocol.TICK_RATE), delta)
		if r.visible and not was_there and _place == 0: # vuelve de una partida
			var portal := _nearest_portal(r.global_position)
			if _portals.has(portal):
				_portals[portal].burst()
	if _ghost:
		_ghost.draw(_race.run_clock(_local.drawn_clock()), delta)
	for a: AnimalVisual in _animals.values():
		a.render(_clock if _cave.on() else _clock - FAUNA_DELAY, delta) # a los que atacan se les ve a la vez que a los jugadores

	_ping_timer -= delta
	if _connected and _ping_timer <= 0:
		_ping_timer = 1
		_net.send_ping()
		_bot_seconds += 1
		if _bot and _bot_seconds % 10 == 0:
			print("[bot] %d s, ping %d ms, correcciones %d, empujones %d, habilidades %d, golpes %d, ve a %d, %s en %.1v" % [_bot_seconds, _ping, _local.corrections, _local.shoves, _local.abilities, _landed,
				visible_remotes, PlayerMotor.Anim.find_key(_local.motor.anim), _local.motor.global_position])
	if _screen is Hud:
		_screen.refresh(_local.motor.anim, _remotes.keys().filter(func(id: int) -> bool: return id > 0).size() + 1, -1 if _offline else _ping, _local.corrections, WaterVolume.depth_at(_camera.global_position) > 0)
		_screen.refresh_race(_race)
		_screen.refresh_arena(_arena, _my_id)
		_screen.set_calls(_call_names())
		_screen.refresh_flags(_flags, _my_id, _local.motor)
		_screen.refresh_hens(_hens, _my_id, _local.motor)
		_screen.refresh_dominion(_dominion, _my_id, _local.motor)
		_screen.refresh_cave(_cave, _my_id, _local.motor)
		_screen.refresh_cup(_cup, _my_id)
		_screen.refresh_moves(_local.motor, _local.motor.can_fight() and not _arena.is_out(_my_id) and _arena.state != Arena.State.RESULT)


## Camara de los menus: panoramica del lago, o primer plano del personaje.
func _menu_camera() -> void:
	if _preview.visible:
		var spot: Marker3D = _world.get_node("EscenarioDePersonaje")
		_preview.position = spot.position
		_camera.global_position = spot.global_transform * Vector3(0, 1.25, -4.3)
		_camera.look_at(spot.global_position + Vector3.UP * 0.95, Vector3.UP)
		if not _preview_placed:
			_preview_placed = true
			_preview.rotation = spot.rotation
		return
	var a := Time.get_ticks_msec() * 0.00004 + 2.5
	_camera.global_position = Vector3(20 + cos(a) * 46, 15, 6 + sin(a) * 40)
	_camera.look_at(Vector3(14, 1, 6), Vector3.UP)
