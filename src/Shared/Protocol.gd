class_name Protocol
## Constantes que cliente y servidor deben compartir. Si cambias el formato de un mensaje, sube VERSION.

const VERSION := 11
const DEFAULT_PORT := 7777
const MAX_PEERS := 64

## Pasos de simulacion por segundo (igual que physics_ticks_per_second en project.godot).
const TICK_RATE := 60
const DT := 1.0 / TICK_RATE

## Lo que puede separarse el reloj de un jugador del reloj del servidor antes de ponerlo en hora: medio segundo.
const MAX_CLOCK_DRIFT := 30

## El servidor manda una "foto" del mundo cada N ticks: 60 / 3 = 20 por segundo.
const TICKS_PER_SNAPSHOT := 3

## Solo recibes datos de jugadores a esta distancia (interest management).
const INTEREST_RADIUS := 90.0

## Los animales van aparte y mas despacio: 60 / 6 = 10 veces por segundo, y solo los cercanos.
const TICKS_PER_FAUNA := 6
const FAUNA_RADIUS := 80.0

## Los mapas aparte se cargan en huecos lejos del valle y entre si: nadie ve ni oye a quien juega en otro.
const MAPS_AT := Vector3(2000, 0, 0)
const MAP_SPACING := 600.0
const MAP_SLOTS := 16

const MAX_CHARACTERS_PER_ACCOUNT := 6


## Donde esta cada sitio: 0 es el valle y desde 1, los huecos de los mapas aparte.
static func origin_of(place: int) -> Vector3:
	return MAPS_AT + Vector3((place - 1) % 4, 0, (place - 1) / 4) * MAP_SPACING if place > 0 else Vector3.ZERO


## Al reves: que sitio empieza ahi.
static func place_at(origin: Vector3) -> int:
	for place in range(1, MAP_SLOTS + 1):
		if origin_of(place) == origin:
			return place
	return 0
