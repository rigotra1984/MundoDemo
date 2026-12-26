class_name Fauna
## Los animales tal como viajan por la red: la "foto" de los cercanos, 10 veces por segundo.
## Los simula el servidor, asi que todos ven los mismos.

enum Kind { HEN, CHICK, HUSKY, SHIBA, CAT, STAG, DOE, FOX, ROOSTER, FROG, TROUT, BLUE_FISH, ORANGE_FISH, BIG_SPIDER, SMALL_SPIDER, BAT, RAT,
	CAVE_SPIDER, WEAVER, QUEEN }

## Lo que esta haciendo un animal. El servidor lo decide; el cliente elige la animacion y el sonido.
## Desde WARN, solo los enemigos de la cueva: avisa, ataca, patas arriba, aturdida, cayendo y a punto de dar un pisoton.
enum Act { IDLE, LOOK, EAT, WALK, RUN, JUMP, ALERT, WARN, ATTACK, FLIPPED, DAZED, FALL, STOMP }

const CM := 100.0 # las posiciones viajan en centimetros enteros
const SIZE := 11
const HEADER := 6

## Un animal visto desde fuera.
class State:
	var id := 0
	var kind := 0
	var act := 0
	var position: Vector3
	var yaw := 0.0


## Empaqueta cualquier lista de objetos con los campos de State. place: en que sitio estan (Protocol.origin_of). Las
## posiciones van medidas desde alli, porque en 16 bits solo caben 327 m.
static func pack(tick: int, place: int, list: Array) -> PackedByteArray:
	var origin := Protocol.origin_of(place)
	var b := PackedByteArray()
	b.resize(HEADER + list.size() * SIZE)
	b.encode_u32(0, tick)
	b[4] = list.size()
	b[5] = place
	var at := HEADER
	for a in list:
		b[at] = a.id
		b[at + 1] = a.kind
		b[at + 2] = a.act
		b.encode_s16(at + 3, int((a.position.x - origin.x) * CM))
		b.encode_s16(at + 5, int((a.position.y - origin.y) * CM))
		b.encode_s16(at + 7, int((a.position.z - origin.z) * CM))
		b.encode_u16(at + 9, int(fposmod(a.yaw, TAU) / TAU * 65535))
		at += SIZE
	return b


static func tick_of(b: PackedByteArray) -> int:
	return b.decode_u32(0)


static func place_of(b: PackedByteArray) -> int:
	return b[5]


static func unpack(b: PackedByteArray) -> Array[State]:
	var list: Array[State] = []
	var origin := Protocol.origin_of(b[5])
	for i in b[4]:
		var at := HEADER + i * SIZE
		var s := State.new()
		s.id = b[at]
		s.kind = b[at + 1]
		s.act = b[at + 2]
		s.position = Vector3(b.decode_s16(at + 3), b.decode_s16(at + 5), b.decode_s16(at + 7)) / CM + origin
		s.yaw = b.decode_u16(at + 9) / 65535.0 * TAU
		list.append(s)
	return list
