class_name Awards
## Los premios: que son, con que se ganan y si algo es tuyo. Son de la cuenta, no de cada personaje, y ninguno da
## ventaja. Un premio nuevo que use algo existente es una linea en ALL. Quien los concede es AwardDesk, en el servidor.

enum Type { COLOR, CAPE, EMOTE, TITLE }

const TYPE_NAMES := ["Color", "Capa", "Gesto", "Título"]

## Lo que los modos cuentan. De cada hecho se guarda la suma y lo mas que se ha hecho de una vez.
const FACTS := ["portales", "todos_los_portales", "circuito_valle", "circuito_grande", "carrera_ganada", "carrera_dificil",
	"arena_ganada", "oleada", "bandera", "banderas_cero", "gallo", "robadas", "tres_zonas", "copa", "copa_ganada",
	"cueva", "cueva_solo", "lago"]

## id: se guarda en disco, asi que no se cambia nunca. look: posicion en CharacterOptions.CLOTHS, CharacterOptions.CAPES
## o Emotes.ALL; un titulo no lo lleva. fact y amount: cuanto hace falta de ese hecho; con at_once, de una sola vez.
## secret: hasta ganarlo sale como "???".
const ALL: Array[Dictionary] = [
	{id = "caminante", type = Type.TITLE, name = "Caminante", fact = "portales", amount = 3, goal = "Descubre 3 portales"},
	{id = "capa_valle", type = Type.CAPE, look = 1, name = "Del valle", fact = "todos_los_portales", amount = 1, goal = "Descubre todos los portales"},
	{id = "color_circuito", type = Type.COLOR, look = 8, name = "Turquesa", fact = "circuito_valle", amount = 1, goal = "Termina el circuito del valle"},
	{id = "liebre", type = Type.TITLE, name = "Liebre", fact = "circuito_grande", amount = 1, goal = "Termina el Gran Circuito"},
	{id = "color_carrera", type = Type.COLOR, look = 9, name = "Lima", fact = "carrera_ganada", amount = 1, goal = "Gana una carrera"},
	{id = "capa_dorada", type = Type.CAPE, look = 2, name = "Dorada", fact = "carrera_dificil", amount = 1, goal = "Gana una carrera con bots difíciles"},
	{id = "color_arena", type = Type.COLOR, look = 10, name = "Naranja", fact = "arena_ganada", amount = 1, goal = "Gana un combate en la Arena del Lago"},
	{id = "gesto_fuerza", type = Type.EMOTE, look = 8, name = "Sacar músculo", fact = "oleada", amount = 5, at_once = true, goal = "Llega a la oleada 5 en la Arena del Lago"},
	{id = "inamovible", type = Type.TITLE, name = "Inamovible", fact = "oleada", amount = 8, at_once = true, goal = "Llega a la oleada 8 en la Arena del Lago"},
	{id = "color_bandera", type = Type.COLOR, look = 11, name = "Rosa", fact = "bandera", amount = 1, goal = "Captura una bandera"},
	{id = "capa_banderas", type = Type.CAPE, look = 3, name = "Roja y azul", fact = "banderas_cero", amount = 1, goal = "Gana en las banderas sin que capturen la tuya"},
	{id = "gesto_gallina", type = Type.EMOTE, look = 9, name = "Hacer la gallina", fact = "gallo", amount = 1, goal = "Mete el gallo en tu corral"},
	{id = "zorro", type = Type.TITLE, name = "Zorro", fact = "robadas", amount = 3, at_once = true, goal = "Roba 3 animales en una partida del Gran Gallinero"},
	{id = "capa_blanca", type = Type.CAPE, look = 4, name = "Blanca", fact = "tres_zonas", amount = 1, goal = "En Dominio, tened las tres zonas a la vez"},
	{id = "aspirante", type = Type.TITLE, name = "Aspirante", fact = "copa", amount = 1, goal = "Termina una Copa del Valle"},
	{id = "capa_copa", type = Type.CAPE, look = 5, name = "Violeta", fact = "copa_ganada", amount = 1, goal = "Gana una Copa del Valle"},
	{id = "color_cueva", type = Type.COLOR, look = 12, name = "Azul cielo", fact = "cueva", amount = 1, goal = "Conquista la cueva"},
	{id = "capa_telarana", type = Type.CAPE, look = 6, name = "De telaraña", fact = "cueva_solo", amount = 1, goal = "Conquista la cueva en solitario"},
	{id = "pez", type = Type.TITLE, name = "Pez", fact = "lago", amount = 1, goal = "Cruza el lago entero sin asomar la cabeza", secret = true},
]


static func find(id: String) -> Dictionary:
	for a in ALL:
		if a.id == id:
			return a
	return {}


static func of_type(type: Type) -> Array[Dictionary]:
	return ALL.filter(func(a: Dictionary) -> bool: return a.type == type)


## El premio que hace falta para llevar eso, o "" si es de todos.
static func needed(type: Type, look: int) -> String:
	for a in ALL:
		if a.type == type and a.get("look", -1) == look:
			return a.id
	return ""


## Si ya se ha cumplido. counts: hecho -> [suma, lo mas de una vez].
static func reached(a: Dictionary, counts: Dictionary) -> bool:
	return progress(a, counts) >= a.amount


static func progress(a: Dictionary, counts: Dictionary) -> int:
	var c: Array = counts.get(a.fact, [0, 0])
	return mini(c[1 if a.get("at_once", false) else 0], a.amount)


static func title_of(id: String) -> String:
	var a := find(id)
	return a.name if not a.is_empty() and a.type == Type.TITLE else ""


## El nombre que se puede enseñar, y como se gana.
static func shown_name(a: Dictionary, owned: Array) -> String:
	return "???" if a.get("secret", false) and not owned.has(a.id) else a.name


static func shown_goal(a: Dictionary, owned: Array, counts: Dictionary) -> String:
	if a.get("secret", false) and not owned.has(a.id):
		return "Es un secreto."
	if a.amount > 1 and not owned.has(a.id):
		return "%s (%d de %d)." % [a.goal, progress(a, counts), a.amount]
	return a.goal + "."


static func can_use(type: Type, look: int, owned: Array) -> bool:
	var id := needed(type, look)
	return id == "" or owned.has(id)


## Quita de c lo que no es de la cuenta y deja en su lugar lo de before. Devuelve si ha quitado algo.
static func strip(c: CharacterData, before: CharacterData, owned: Array) -> bool:
	var clean := true
	if not can_use(Type.COLOR, c.cloth, owned):
		c.cloth = before.cloth
		clean = false
	if not can_use(Type.CAPE, c.cape_style, owned):
		c.cape_style = before.cape_style
		clean = false
	if c.title != "" and not owned.has(c.title):
		c.title = before.title
		clean = false
	if c.emotes.any(func(e: int) -> bool: return not can_use(Type.EMOTE, e, owned)):
		c.emotes = before.emotes.duplicate()
		clean = false
	return not clean
