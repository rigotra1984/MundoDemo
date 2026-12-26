class_name AwardDesk
## El unico sitio que concede premios. Los modos le cuentan lo que ha hecho cada uno (report); aqui se suma a su cuenta,
## se mira la tabla de Awards y se guarda en el momento. Contarselo al jugador es aparte (tell): nunca en mitad de una
## partida. Los bots no tienen cuenta.

const LAKE_ACROSS := 42.0 # metros seguidos con la cabeza dentro: de una orilla a otra
const LEAP := 2.0         # en un tick nadie se mueve tanto: lo han cambiado de sitio

var _net: NetApi
var _store: CharacterStore
var _portals: Array = []  # los que hay en el mapa
var _untold := {}         # cuenta -> ids ganados que aun no sabe
var _dives := {}          # id de la persona -> [donde metio la cabeza, donde estaba en el tick anterior]


func _init(net: NetApi, store: CharacterStore, portals: Array) -> void:
	_net = net
	_store = store
	_portals = portals


## Lo que ha hecho: hecho de Awards.FACTS -> cuanto. Se suma a lo que ya llevaba.
func report(account: String, deeds: Dictionary) -> void:
	if account == "" or deeds.is_empty():
		return
	var counts := _store.counts(account)
	for fact: String in deeds:
		if deeds[fact] <= 0:
			continue
		var c: Array = counts.get(fact, [0, 0])
		counts[fact] = [c[0] + deeds[fact], maxi(c[1], deeds[fact])]
	_grant(account)


## Lo que ya demuestran los personajes de la cuenta, por ejemplo los de antes de que hubiera premios. No suma: como
## mucho, sube hasta ahi, asi que repetirlo no cambia nada.
func look_back(account: String) -> void:
	var proven := {}
	var known := {}
	for c in _store.list(account):
		for id in c.portals:
			if _portals.has(id):
				known[id] = true
		if c.best_times.has("valle"):
			proven["circuito_valle"] = 1
		if c.finished.has("circuito"):
			proven["circuito_grande"] = 1
		if c.finished.has("cueva"):
			proven["cueva"] = 1
		if c.best_times.has("cueva1"):
			proven["cueva_solo"] = 1
		if c.records.has("arena"): # la marca es la ultima superada: llego a la siguiente
			proven["oleada"] = maxi(proven.get("oleada", 0), c.records["arena"] + 1)
		if c.records.get(CupPlan.RECORD, 0) > 0:
			proven["copa"] = 1
			proven["copa_ganada"] = 1
	proven["portales"] = known.size()
	proven["todos_los_portales"] = 1 if known.size() == _portals.size() and not known.is_empty() else 0
	var counts := _store.counts(account)
	for fact: String in proven:
		if proven[fact] > 0:
			var c: Array = counts.get(fact, [0, 0])
			counts[fact] = [maxi(c[0], proven[fact]), maxi(c[1], proven[fact])]
	_grant(account)


func _grant(account: String) -> void:
	var owned := _store.awards(account)
	var counts := _store.counts(account)
	for a in Awards.ALL:
		if owned.has(a.id) or not Awards.reached(a, counts):
			continue
		owned.append(a.id)
		_untold.get_or_add(account, []).append(a.id)
		print("[premio] %s" % a.id)
	_store.save()


## Lo que tiene y, si hay algo nuevo, tambien eso.
func tell(peer: int, account: String) -> void:
	if account == "":
		return
	_net.send_awards(peer, _store.awards(account), _store.counts(account), _untold.get(account, []))
	_untold.erase(account)


## Solo si hay algo nuevo que contar.
func tell_news(p: ServerPlayer) -> void:
	if _untold.has(p.account):
		tell(p.id, p.account)


## Ha descubierto un portal.
func found_portal(p: ServerPlayer) -> void:
	look_back(p.account)
	tell_news(p)


# ---------- El lago ----------

## Tras cada input, en el valle y sin estar en una partida.
func moved(p: ServerPlayer) -> void:
	var here := p.motor.global_position
	if p.account == "" or WaterVolume.depth_at(here) < PlayerMotor.BODY_HEIGHT:
		_dives.erase(p.id)
		return
	var dive: Array = _dives.get_or_add(p.id, [here, here])
	if here.distance_to(dive[1]) > LEAP:
		dive[0] = here
	dive[1] = here
	if Vector2(here.x - dive[0].x, here.z - dive[0].z).length() < LAKE_ACROSS:
		return
	_dives.erase(p.id)
	report(p.account, {lago = 1})
	tell_news(p)


func left(p: ServerPlayer) -> void:
	_dives.erase(p.id)
