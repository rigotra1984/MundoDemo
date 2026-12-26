class_name Snapshot
## La "foto" que el servidor manda a cada jugador 20 veces por segundo.

const SOFT := 0x80 # comparte byte con el gesto

## Como se ve OTRO jugador: menos datos que los tuyos, solo lo necesario para dibujarlo.
class Remote:
	var id := 0
	var position: Vector3
	var yaw := 0.0
	var pitch := 0.0
	var anim := 0
	var soft := false # se le puede atravesar: ver ServerPlayer.is_soft

## Una trampa que puedes ver. Van en la foto, y no en un mensaje aparte, para que quien llega tarde o vuelve de
## otro mapa las tenga sin mas, y para no contarle a nadie las que aun no ha visto.
class Trap:
	var id := 0
	var position: Vector3
	var own := false # tuya o de tu equipo: no te hace nada

var tick := 0
var ack_seq := 0         # ultimo input tuyo que el servidor ya aplico
var me: MotorState       # tu estado real segun el servidor
var others: Array[Remote] = []
var traps: Array[Trap] = []


func pack() -> PackedByteArray:
	var b := StreamPeerBuffer.new()
	b.put_u32(tick)
	b.put_u32(ack_seq)
	me.write(b)
	b.put_u16(others.size())
	for o in others:
		b.put_32(o.id)
		b.put_float(o.position.x)
		b.put_float(o.position.y)
		b.put_float(o.position.z)
		b.put_half(o.yaw)
		b.put_half(o.pitch)
		b.put_u8(o.anim | (SOFT if o.soft else 0))
	b.put_u8(traps.size())
	for t in traps:
		b.put_u16(t.id)
		b.put_float(t.position.x)
		b.put_float(t.position.y)
		b.put_float(t.position.z)
		b.put_u8(1 if t.own else 0)
	return b.data_array


static func unpack(data: PackedByteArray) -> Snapshot:
	var b := StreamPeerBuffer.new()
	b.data_array = data
	var s := Snapshot.new()
	s.tick = b.get_u32()
	s.ack_seq = b.get_u32()
	s.me = MotorState.read(b)
	for i in b.get_u16():
		var o := Remote.new()
		o.id = b.get_32()
		o.position = Vector3(b.get_float(), b.get_float(), b.get_float())
		o.yaw = b.get_half()
		o.pitch = b.get_half()
		var look := b.get_u8()
		o.anim = look & ~SOFT
		o.soft = look & SOFT != 0
		s.others.append(o)
	for i in b.get_u8():
		var t := Trap.new()
		t.id = b.get_u16()
		t.position = Vector3(b.get_float(), b.get_float(), b.get_float())
		t.own = b.get_u8() != 0
		s.traps.append(t)
	return s
