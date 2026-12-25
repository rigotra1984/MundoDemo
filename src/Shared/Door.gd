class_name Door
## Un sitio del valle por el que se entra a jugar: un portal o la salida de un circuito. Cliente y servidor los
## leen del mapa, asi que por la red solo viaja su id.

const APART := 3.5 # hay que alejarse esto para que una puerta vuelva a abrirse

var id := ""
var title := ""
var goal := ""
var mode := ""
## Escena del mapa propio, o "" si se juega aqui mismo.
var map := ""
## El que lleva a otro mapa, o null.
var portal: Portal
## El circuito, si se corre aqui mismo.
var track: RaceTrack


static func all_in(world: Node) -> Dictionary[String, Door]:
	var list: Dictionary[String, Door] = {}
	for t in RaceTrack.all_in(world):
		var d := Door.new()
		d.id = t.id
		d.title = t.title
		d.goal = t.goal
		d.mode = "carrera"
		d.track = t
		list[d.id] = d
	for p in Portal.all_in(world):
		var d := Door.new()
		d.id = p.id
		d.title = p.title
		d.goal = p.goal
		d.mode = p.mode
		d.map = p.map
		d.portal = p
		list[d.id] = d
	return list


## Cuantos caben en una partida.
func most() -> int:
	match mode:
		"arena": return Arena.MAX_FIGHTERS
		"banderas", "gallinero": return sizes()[-1]
	return RaceTrack.MAX_RACERS


func has_teams() -> bool:
	return mode == "arena" or always_teams()


## No se puede jugar cada uno por su cuenta.
func always_teams() -> bool:
	return mode == "banderas" or mode == "gallinero"


## Cuantos pueden ser en total, por equipos.
func sizes() -> Array:
	return FlagField.SIZES if mode == "banderas" else HenYard.SIZES if mode == "gallinero" else [4, 6]


func center() -> Vector3:
	return portal.global_position if portal else track.start.global_position


func crossed(feet: Vector3) -> bool:
	return portal.crossed(feet) if portal else track.start.contains(feet)


func is_apart(feet: Vector3) -> bool:
	return feet.distance_to(center()) > APART
