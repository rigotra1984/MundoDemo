class_name CharacterData
## Un personaje: lo que se elige al crearlo y donde se quedo.

var id := ""
var name := ""
var kind := 0 # posicion en CharacterOptions.CLASSES
var skin := 0
var hair := 0
var cloth := 0
var cape := true
var cape_style := 0 # posicion en CharacterOptions.CAPES
var title := ""     # id del premio, o "" si no lleva
var emotes: Array[int] = default_emotes() # los que lleva en la rueda: posiciones en Emotes.ALL
var head_gear := true
var height := 1.0

# Estado en el mundo. Solo lo escribe el servidor.
var has_position := false
var position: Vector3
var yaw := 0.0
var best_times := {} # id del circuito -> ticks
var records := {} # id del reto -> marca, cuanto mas alta mejor: oleadas de la arena
var portals: Array[String] = [] # id de los que ha descubierto
var finished: Array[String] = [] # id de las puertas en las que ha terminado una partida


static func default_emotes() -> Array[int]:
	var list: Array[int] = []
	list.assign(range(Emotes.CARRIED))
	return list


## Un personaje cualquiera, para bots.
static func random(called: String) -> CharacterData:
	var c := CharacterData.new()
	c.name = called
	c.kind = randi() % CharacterOptions.CLASSES.size()
	c.skin = randi() % 6
	c.hair = randi() % CharacterOptions.HAIRS.size()
	c.cloth = randi() % CharacterOptions.FREE_CLOTHS
	c.cape = randf() < 0.5
	c.head_gear = randf() < 0.5
	return c


func to_dict() -> Dictionary:
	return {"id": id, "name": name, "class": kind, "skin": skin, "hair": hair,
		"cloth": cloth, "cape": cape, "cape_style": cape_style, "gear": head_gear, "height": height, "title": title, "emotes": emotes}


## Lee un personaje de la red y recorta cualquier valor fuera de rango.
static func from_dict(d: Dictionary) -> CharacterData:
	var c := CharacterData.new()
	c.id = _typed(d, "id", "")
	c.name = _typed(d, "name", "")
	c.kind = clampi(_typed(d, "class", 0), 0, CharacterOptions.CLASSES.size() - 1)
	c.skin = clampi(_typed(d, "skin", 0), 0, CharacterOptions.SKINS.size() - 1)
	c.hair = clampi(_typed(d, "hair", 0), 0, CharacterOptions.HAIRS.size() - 1)
	c.cloth = clampi(_typed(d, "cloth", 0), 0, CharacterOptions.CLOTHS.size() - 1)
	c.cape = _typed(d, "cape", false)
	c.cape_style = clampi(_typed(d, "cape_style", 0), 0, CharacterOptions.CAPES.size() - 1)
	var wanted: String = _typed(d, "title", "")
	c.title = wanted if Awards.title_of(wanted) != "" else ""
	c.emotes = _read_emotes(_typed(d, "emotes", []))
	c.head_gear = _typed(d, "gear", false)
	var h: float = _typed(d, "height", 1.0)
	c.height = clampf(h, 0.9, 1.1) if is_finite(h) else 1.0
	return c


## Ocho distintos y que existan o, si no, los de siempre.
static func _read_emotes(from: Array) -> Array[int]:
	var list: Array[int] = []
	for e: Variant in from:
		if (e is int or e is float) and int(e) >= 0 and int(e) < Emotes.ALL.size() and not list.has(int(e)):
			list.append(int(e))
	return list if list.size() == Emotes.CARRIED and from.size() == Emotes.CARRIED else default_emotes()


## El valor, o el de por defecto si falta o es de otro tipo.
static func _typed(d: Dictionary, key: String, default: Variant) -> Variant:
	var v: Variant = d.get(key)
	return v if typeof(v) == typeof(default) else default


# Los nombres de los campos en disco son los de la primera version del servidor: las partidas viejas siguen valiendo.
func to_save() -> Dictionary:
	return {"Id": id, "Name": name, "Class": kind, "Skin": skin, "Hair": hair, "Cloth": cloth, "Cape": cape,
		"CapeStyle": cape_style, "HeadGear": head_gear, "Height": height, "Title": title, "Emotes": emotes, "HasPosition": has_position,
		"X": position.x, "Y": position.y, "Z": position.z, "Yaw": yaw, "BestTimes": best_times, "Records": records, "Portals": portals, "Finished": finished}


static func from_save(d: Dictionary) -> CharacterData:
	var c := from_dict({"id": d.get("Id"), "name": d.get("Name"), "class": int(d.get("Class", 0)), "skin": int(d.get("Skin", 0)),
		"hair": int(d.get("Hair", 0)), "cloth": int(d.get("Cloth", 0)), "cape": d.get("Cape"), "cape_style": int(d.get("CapeStyle", 0)), "title": d.get("Title"), "emotes": d.get("Emotes"), "gear": d.get("HeadGear"),
		"height": float(d.get("Height", 1.0))})
	c.has_position = d.get("HasPosition", false)
	c.position = Vector3(d.get("X", 0.0), d.get("Y", 0.0), d.get("Z", 0.0))
	c.yaw = d.get("Yaw", 0.0)
	var times: Dictionary = _typed(d, "BestTimes", {}) # los guardados antiguos no lo tienen
	for track: String in times:
		if int(times[track]) > 0:
			c.best_times[track] = int(times[track]) # JSON devuelve decimales
	var marks: Dictionary = _typed(d, "Records", {})
	for what: String in marks:
		if int(marks[what]) > 0:
			c.records[what] = int(marks[what])
	for portal: Variant in _typed(d, "Portals", []):
		if portal is String and not c.portals.has(portal):
			c.portals.append(portal)
	for door: Variant in _typed(d, "Finished", []):
		if door is String and not c.finished.has(door):
			c.finished.append(door)
	# Los de antes de la Copa no lo apuntaban, pero sus marcas lo demuestran.
	if c.best_times.has("grande") and not c.finished.has("circuito"):
		c.finished.append("circuito")
	if c.records.has("arena") and not c.finished.has("arena"):
		c.finished.append("arena")
	return c


## Devuelve "" si el nombre es valido, o el motivo si no lo es.
static func validate_name(text: String) -> String:
	if text.length() < 3 or text.length() > 14:
		return "El nombre debe tener entre 3 y 14 letras."
	for ch in text:
		if ch.to_upper() == ch.to_lower(): # solo las letras tienen mayuscula y minuscula
			return "El nombre solo puede llevar letras, sin espacios ni números."
	return ""
