class_name PlayerInput
## Lo UNICO que el cliente le dice al servidor sobre su movimiento: que teclas tiene pulsadas
## y hacia donde mira. Nunca manda su posicion: esa la decide el servidor.

const JUMP := 1
const DOWN := 2
const WALK := 4

const SIZE := 16 # bytes de cada input en la red

var seq := 0        # numero de orden, para saber cuales ya proceso el servidor
var move_x := 0     # -1 izquierda, +1 derecha
var move_z := 0     # +1 adelante, -1 atras
var buttons := 0
var yaw := 0.0      # giro horizontal, en radianes
var pitch := 0.0    # inclinacion (solo importa al nadar)
var emote := 0      # gesto que se acaba de pedir: posicion en Emotes.ALL + 1, o 0


func has(button: int) -> bool:
	return buttons & button != 0


## Empaqueta los ultimos inputs. Se repiten varios por si se pierde un paquete UDP.
static func pack(list: Array[PlayerInput], most: int) -> PackedByteArray:
	var start := maxi(0, list.size() - most)
	var b := PackedByteArray()
	b.resize(1 + (list.size() - start) * SIZE)
	b[0] = list.size() - start
	var at := 1
	for i in range(start, list.size()):
		var p := list[i]
		b.encode_u32(at, p.seq)
		b.encode_s8(at + 4, p.move_x)
		b.encode_s8(at + 5, p.move_z)
		b[at + 6] = p.buttons
		b.encode_float(at + 7, p.yaw)
		b.encode_float(at + 11, p.pitch)
		b[at + 15] = p.emote
		at += SIZE
	return b


## Lee inputs de la red. Todo lo que llega de un cliente se valida: puede estar manipulado.
static func unpack(b: PackedByteArray) -> Array[PlayerInput]:
	var list: Array[PlayerInput] = []
	if b.size() < 1 or b[0] > 16 or b.size() != 1 + b[0] * SIZE:
		return list
	for i in b[0]:
		var at := 1 + i * SIZE
		var p := PlayerInput.new()
		p.seq = b.decode_u32(at)
		p.move_x = clampi(b.decode_s8(at + 4), -1, 1)
		p.move_z = clampi(b.decode_s8(at + 5), -1, 1)
		p.buttons = b[at + 6]
		p.yaw = b.decode_float(at + 7)
		p.pitch = b.decode_float(at + 11)
		p.emote = b[at + 15]
		if not is_finite(p.yaw) or not is_finite(p.pitch):
			continue
		if p.emote > Emotes.ALL.size():
			p.emote = 0
		p.yaw = wrapf(p.yaw, -PI, PI)
		p.pitch = clampf(p.pitch, -1.4, 1.4)
		list.append(p)
	return list
