class_name AwardTrial
extends Node
## Comprueba los premios sin jugar las partidas: el guardado, con archivos de antes y dañados; que se den una sola vez y
## se conserven; que un cliente manipulado no consiga lo que no es suyo; y que cada modo cuente lo que debe.
## Lo ejecuta scripts/probar.sh:  godot --headless --path . -- --pruebas-premios
## Escribe una linea por prueba, "[prueba] bien ..." o "[prueba] MAL ...", y al final "[prueba] fin".

const TOKEN := "clave de la prueba de premios"

var _server: GameServer
var _net: NetApi       # el lado del cliente
var _dir := Platform.arg("data", "user://pruebas")
var _owned: Array = [] # lo que el cliente sabe
var _fresh: Array = []
var _list: Array = []
var _errors: Array = []
var _next_bot := -900


func _ready() -> void:
	_run.call_deferred()


func _check(good: bool, what: String) -> void:
	print("[prueba] %s %s" % ["bien" if good else "MAL ", what])


func _run() -> void:
	_table()
	_files()
	await _over_the_net()
	print("[prueba] fin")
	get_tree().quit()


# ---------- La tabla ----------

func _table() -> void:
	var ids := {}
	var looks := {}
	var good := true
	for a in Awards.ALL:
		ids[a.id] = true
		looks["%d.%s" % [a.type, a.get("look", a.id)]] = true
		good = good and Awards.FACTS.has(a.fact) and a.amount > 0
		match a.type:
			Awards.Type.COLOR: good = good and a.look >= CharacterOptions.FREE_CLOTHS and a.look < CharacterOptions.CLOTHS.size()
			Awards.Type.CAPE: good = good and a.look > 0 and a.look < CharacterOptions.CAPES.size()
			Awards.Type.EMOTE: good = good and a.look >= Emotes.FREE and a.look < Emotes.ALL.size()
	_check(ids.size() == Awards.ALL.size() and looks.size() == Awards.ALL.size() and good, "los %d premios son distintos y existen" % ids.size())
	var given := Awards.ALL.filter(func(a: Dictionary) -> bool: return a.has("look")).size()
	_check(given == CharacterOptions.CLOTHS.size() - CharacterOptions.FREE_CLOTHS + CharacterOptions.CAPES.size() - 1 + Emotes.ALL.size() - Emotes.FREE,
		"no hay nada bloqueado que no se pueda ganar")


# ---------- Archivos ----------

func _write(name: String, text: String) -> String:
	var path := ProjectSettings.globalize_path(_dir).path_join(name + "/personajes.json")
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	for f in DirAccess.get_files_at(path.get_base_dir()):
		DirAccess.remove_absolute(path.get_base_dir().path_join(f))
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()
	return path


func _files() -> void:
	# La primera version, sin tiempos ni marcas, y la de la Copa, con todo.
	var first := '{"CUENTA1": [{"Id": "a", "Name": "Vieja", "Class": 2, "Skin": 3, "Hair": 1, "Cloth": 4, "Cape": true, "HeadGear": false, "Height": 1.05, "HasPosition": true, "X": 1.0, "Y": 2.0, "Z": 3.0, "Yaw": 0.5}]}'
	var path := _write("primera", first)
	var store := CharacterStore.new(path)
	var c := store.list("CUENTA1")[0]
	_check(c.name == "Vieja" and c.kind == 2 and c.cloth == 4 and c.cape and c.position.is_equal_approx(Vector3(1, 2, 3)) and c.cape_style == 0 and c.emotes == CharacterData.default_emotes(),
		"un archivo de la primera versión se abre sin perder nada")
	_check(FileAccess.get_file_as_string(path + ".antes-de-premios") == first, "antes de convertirlo se guarda una copia igual")
	var cup := '{"CUENTA2": [{"Id": "b", "Name": "Campeona", "Class": 0, "Skin": 0, "Hair": 0, "Cloth": 0, "Cape": true, "HeadGear": true, "Height": 1.0, "BestTimes": {"valle": 1100, "grande": 5000}, "Records": {"arena": 5, "copa": 2}, "Portals": ["arena", "circuito", "banderas"], "Finished": ["circuito", "arena"]}], "CUENTA3": []}'
	store = CharacterStore.new(_write("copa", cup))
	c = store.list("CUENTA2")[0]
	_check(c.best_times == {"valle": 1100, "grande": 5000} and c.records == {"arena": 5, "copa": 2} and c.portals.size() == 3, "uno de la época de la Copa, tampoco")
	var desk := AwardDesk.new(NetApi.new(), store, ["arena", "circuito", "banderas", "gallinero"])
	desk.look_back("CUENTA2")
	var won := store.awards("CUENTA2").duplicate()
	won.sort()
	_check(won == ["aspirante", "caminante", "capa_copa", "color_circuito", "gesto_fuerza", "liebre"], "y sus récords valen premios: %s" % [won])
	var before := store.counts("CUENTA2").duplicate(true)
	desk.look_back("CUENTA2")
	_check(store.counts("CUENTA2") == before and store.awards("CUENTA2").size() == won.size(), "mirarlos otra vez no cambia nada")

	store = CharacterStore.new(store._path)
	_check(store.awards("CUENTA2").size() == won.size() and store.counts("CUENTA2") == before and store.list("CUENTA2")[0].name == "Campeona", "guardado en el formato nuevo, se vuelve a leer igual")
	_check(DirAccess.get_files_at(store._path.get_base_dir()).size() == 2, "y no se hace otra copia")

	print("(los dos avisos de archivo dañado que siguen son de la prueba)")
	path = _write("roto", '{"CUENTA": [{"Id"')
	store = CharacterStore.new(path)
	_check(store.list("CUENTA").is_empty() and FileAccess.file_exists(path + ".roto"), "un archivo dañado se aparta")
	path = _write("medio", '{"BUENA": {"Characters": [{"Id": "x", "Name": "Entera"}], "Awards": ["zorro", 7, "del_futuro"], "Counts": {"robadas": [3, 3], "gallo": "mal"}}, "MALA": 5}')
	store = CharacterStore.new(path)
	_check(store.list("BUENA").size() == 1 and store.awards("BUENA") == ["zorro", "del_futuro"] and store.counts("BUENA") == {"robadas": [3, 3]} and FileAccess.file_exists(path + ".roto"),
		"si solo está dañada una parte, se conserva el resto")


# ---------- Con el servidor ----------

func _open() -> void:
	_net = NetApi.new()
	add_child(_net)
	_net.characters_received.connect(func(list: Array) -> void: _list = list)
	_net.awards_received.connect(func(owned: Array, _counts: Dictionary, fresh: Array) -> void:
		_owned = owned.duplicate()
		_fresh.append_array(fresh))
	_net.error_received.connect(func(text: String) -> void: _errors.append(text))
	_server = GameServer.start_offline(self, _net, _dir.path_join("servidor"))
	_server.set_physics_process(false) # los ticks los da esta prueba
	_net.send_login(TOKEN)
	await _wait()


func _close() -> void:
	_server.stop_offline()
	_net.queue_free()
	await _wait()


func _wait() -> void:
	for i in 3:
		await get_tree().physics_frame


func _over_the_net() -> void:
	_write("servidor", "{}")
	await _open()
	var wanted := CharacterData.new()
	wanted.name = "Tramposa"
	_cheat(wanted)
	_net.send_create(wanted)
	await _wait()
	var mine := CharacterData.from_dict(_list[0])
	_check(mine.cloth < CharacterOptions.FREE_CLOTHS and mine.cape_style == 0 and mine.title == "" and mine.emotes == CharacterData.default_emotes(),
		"al crear un personaje, el servidor quita lo que no es tuyo")
	_cheat(mine)
	mine.skin = 5
	mine.name = "Otra"
	mine.kind = 3
	_net.send_restyle(mine)
	await _wait()
	mine = CharacterData.from_dict(_list[0])
	_check(mine.skin == 5 and mine.cloth == 0 and mine.cape_style == 0 and mine.title == "" and mine.emotes == CharacterData.default_emotes() and _errors.size() == 1,
		"al cambiarlo, tampoco; lo permitido sí se guarda, y avisa")
	_check(mine.name == "Tramposa" and mine.kind == 0, "el nombre y la clase no cambian")

	_net.send_enter(mine.id)
	await _wait()
	var p := _server.people()[0]
	_net.send_restyle(mine)
	await _wait()
	_check(_errors.size() == 2, "dentro del mundo no se cambia de aspecto")
	_ask(p, 2)
	_check(p.pending[-1].emote == 2, "un gesto de todos llega")
	_ask(p, 10)
	_check(p.pending[-1].emote == 0, "uno que no tiene, no")

	_fresh.clear()
	for i in 2:
		await _race(p, 2)
	_check(_fresh.size() == 3 and _fresh.has("color_carrera") and _fresh.has("capa_dorada") and _fresh.has("color_circuito"), "gana dos carreras y recibe cada premio una vez: %s" % [_fresh])
	_ask(p, 10)
	_check(p.pending[-1].emote == 0, "un premio no abre los demás")
	_modes(p)

	_net.send_leave()
	await _wait()
	mine.cloth = 9
	mine.cape_style = 2
	mine.cape = true
	mine.emotes[7] = 9
	_errors.clear()
	_net.send_restyle(mine)
	await _wait()
	mine = CharacterData.from_dict(_list[0])
	_check(mine.cloth == 9 and mine.cape_style == 2 and mine.emotes[7] == 9 and _errors.is_empty(), "lo ganado se puede llevar")
	var had := _owned.size()
	await _close()
	_owned = []
	_fresh.clear()
	await _open()
	mine = CharacterData.from_dict(_list[0])
	_check(_owned.size() == had and mine.cloth == 9 and mine.cape_style == 2 and _fresh.is_empty(), "sale, vuelve y lo conserva todo, sin que se lo den otra vez")
	_net.send_login("otra clave, de otra cuenta")
	_net.send_leave()
	await _wait()
	_check(_owned.is_empty() and _list.is_empty(), "otra cuenta no tiene nada de eso")
	await _close()


func _cheat(c: CharacterData) -> void:
	c.cloth = 9
	c.cape = true
	c.cape_style = 2
	c.title = "zorro"
	c.emotes[0] = 9


func _ask(p: ServerPlayer, emote: int) -> void:
	var input := PlayerInput.new()
	input.seq = p.last_received + 1
	input.emote = emote
	_server._on_input(1, PlayerInput.pack([input], 1, _server._tick))


## Una carrera en el valle contra bots, que gana.
func _race(p: ServerPlayer, level: int) -> void:
	var maker := _server._matches
	maker._start(maker.doors["valle"], [p], 2, level, false)
	var race: RaceMode = p.game
	var told := _fresh.size()
	for i in Match.COUNTDOWN_SECONDS * Protocol.TICK_RATE + 60:
		_tick()
	race._runs[p.id].next = race.track.points.size() - 1
	p.place(Transform3D(Basis.IDENTITY, race.track.points[-1].global_position), p.motor.clock)
	for i in 10:
		p.motor.simulate(PlayerInput.new())
		maker.moved(p)
	await _wait()
	_check(race._runs[p.id].ticks > 0 and race.state == Match.State.PLAYING and _fresh.size() == told, "ha llegado, pero mientras corren los demás no se le dice")
	race.finish()
	maker._on_quit(1)
	_tick()
	await _wait()


func _tick() -> void:
	_server._tick += 1
	_server._matches.step(_server._tick)


## Lo que cuenta cada modo, preguntado directamente: que pase de verdad ya lo prueban los suyos.
func _modes(p: ServerPlayer) -> void:
	var maker := _server._matches
	var flags: FlagMode = _open_match(p, "banderas")
	var team: int = flags._seats[p.id].team
	flags._seats[p.id].captures = 2
	flags.score[team] = 3
	_check(flags._deeds(p) == {bandera = 2, banderas_cero = 1}, "banderas: las capturas y ganar a cero")
	flags.score[FlagField.rival_of(team)] = 1
	_check(flags._deeds(p).banderas_cero == 0, "si capturan la tuya, no es a cero")
	_leave(p)
	var hens: HenMode = _open_match(p, "gallinero")
	hens._seats[p.id].stolen = 2
	hens._seats[p.id].roosters = 1
	maker.awards.report(p.account, hens._deeds(p))
	maker.awards.report(p.account, hens._deeds(p))
	_check(_server._store.awards(p.account).has("gesto_gallina") and not _server._store.awards(p.account).has("zorro"), "robar dos en dos partidas no es robar tres en una")
	_leave(p)
	var zones: DominionMode = _open_match(p, "dominio")
	team = zones._seats[p.id].team
	zones.state = Match.State.PLAYING
	for i in zones.status.size():
		_check(zones._deeds(p).tres_zonas == 0, "con %d zonas, aún no" % i)
		zones.status[i].tilt = (ControlZone.HOLD - 1) * (1 if team == 1 else -1)
		zones._step_zone(i, zones.players.filter(func(o: ServerPlayer) -> bool: return zones._seats[o.id].team == team))
	_check(zones._deeds(p).tres_zonas == 1, "con las tres a la vez, sí")
	_leave(p)
	var cave: CaveMode = _open_match(p, "cueva")
	cave.won = true
	cave._most = 1
	_check(cave._deeds(p) == {cueva = 1, cueva_solo = 1}, "la cueva, y en solitario")
	cave._most = 3
	_check(cave._deeds(p).cueva_solo == 0, "acompañado no es en solitario")
	_leave(p)
	var arena: ArenaMode = _open_match(p, "arena")
	arena.alone = true
	arena._bout = 5
	_check(arena._deeds(p) == {oleada = 5}, "la oleada a la que se llega")
	_leave(p)

	# El lago, buceando de lado a lado; y saliendo a mitad.
	_check(_dive(p, true) == 0, "sacar la cabeza a mitad del lago no vale")
	_check(_dive(p, false) == 1, "cruzarlo entero por debajo, sí")
	var portals := maker.awards._portals
	p.character.portals.assign(portals.slice(0, 2))
	maker.awards.found_portal(p)
	_check(not _server._store.awards(p.account).has("caminante"), "dos portales no bastan")
	p.character.portals.assign(portals)
	maker.awards.found_portal(p)
	_check(_server._store.awards(p.account).has("caminante") and _server._store.awards(p.account).has("capa_valle"), "todos los portales, los dos premios")


func _open_match(p: ServerPlayer, door: String) -> Match:
	var maker := _server._matches
	maker._start(maker.doors[door], [p], 3, 1, maker.doors[door].always_teams())
	return p.game


func _leave(p: ServerPlayer) -> void:
	_server._matches._on_quit(1)
	_tick()


## Cuantas veces cuenta ir de una orilla a otra bajo el agua. breathes: asoma la cabeza a mitad.
func _dive(p: ServerPlayer, breathes: bool) -> int:
	var before: int = _server._store.counts(p.account).get("lago", [0, 0])[0]
	for i in 480:
		var z := -19.0 + i * 0.1
		p.motor.global_position = Vector3(27, -0.5 if breathes and i == 240 else -2.6, z)
		_server._matches.moved(p)
	p.motor.global_position = Vector3(-31, 2.5, 17)
	_server._matches.moved(p)
	return _server._store.counts(p.account).get("lago", [0, 0])[0] - before
