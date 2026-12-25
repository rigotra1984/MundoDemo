class_name RaceTrack
extends Node3D
## Un circuito, leido de los nodos del mapa: Salida, Punto1, Punto2... y Meta, todos RaceZone; y Ruta, el camino
## de los bots. El servidor decide con el si has pasado; el cliente, que punto señalar.

## Lo que vive cada corredor. WAITING: ya esta en la parrilla, pero falta gente.
enum State { FREE, COUNTDOWN, RUNNING, FINISHED, WAITING }

const MAX_RACERS := 8
const PER_ROW := 4

## Nombre con el que se guardan los records. No lo cambies: se perderian.
@export var id := ""
@export var title := ""
@export_multiline var goal := ""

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


## Sitio en la parrilla: dos filas de cuatro alrededor de la salida, mirando hacia donde mira ella.
func grid(slot: int) -> Transform3D:
	var column := slot % PER_ROW - (PER_ROW - 1) / 2.0
	var row := slot / PER_ROW - 0.5
	return start.global_transform * Transform3D(Basis.IDENTITY, Vector3(column * 0.95, 0, row * 1.2))


func obstacles(type: Obstacle.Type) -> Array[Obstacle]:
	var list: Array[Obstacle] = []
	for n in get_children():
		if n is Obstacle and n.type == type:
			list.append(n)
	return list


## Un numero que cambia si cambia el recorrido. Lo usa el fantasma para no correr por un circuito que ya no existe.
func fingerprint() -> int:
	var parts := PackedStringArray()
	for n in get_children():
		if n is RaceZone or n is Obstacle or n is Deck:
			var p: Vector3 = n.position
			parts.append("%s %.2f %.2f %.2f" % [n.name, p.x, p.y, p.z])
			if n is Obstacle:
				parts.append("%.2f %.2f %.2f" % [n.period, n.shift, n.reach])
	return ";".join(parts).hash()


## 3754 ticks -> "1:02,57"
static func format(ticks: int) -> String:
	var hundredths := ticks * 100 / Protocol.TICK_RATE
	return "%d:%02d,%02d" % [hundredths / 6000, hundredths / 100 % 60, hundredths % 100]
