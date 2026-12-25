class_name RaceTrack
extends Node3D
## Un circuito, leido de los nodos del mapa: Salida, Punto1, Punto2... y Meta, todos RaceZone.
## El servidor decide con el si has pasado; el cliente, que punto señalar.

enum State { FREE, COUNTDOWN, RUNNING, FINISHED }

const COUNTDOWN_SECONDS := 3

## Nombre con el que se guardan los records. No lo cambies: se perderian.
@export var id := ""

var start: RaceZone
## En orden. El ultimo es la meta.
var points: Array[RaceZone] = []


func _ready() -> void:
	start = $Salida
	while has_node("Punto%d" % (points.size() + 1)):
		points.append(get_node("Punto%d" % (points.size() + 1)))
	points.append($Meta)


static func all_in(world: Node) -> Array[RaceTrack]:
	var list: Array[RaceTrack] = []
	for n in world.get_children():
		if n is RaceTrack:
			list.append(n)
	return list


## 3754 ticks -> "1:02,57"
static func format(ticks: int) -> String:
	var hundredths := ticks * 100 / Protocol.TICK_RATE
	return "%d:%02d,%02d" % [hundredths / 6000, hundredths / 100 % 60, hundredths % 100]
