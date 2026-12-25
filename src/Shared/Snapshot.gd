class_name Snapshot
## La "foto" que el servidor manda a cada jugador 20 veces por segundo.

## Como se ve OTRO jugador: menos datos que los tuyos, solo lo necesario para dibujarlo.
class Remote:
	var id := 0
	var position: Vector3
	var yaw := 0.0
	var pitch := 0.0
	var anim := 0

var tick := 0
var ack_seq := 0         # ultimo input tuyo que el servidor ya aplico
var me: MotorState       # tu estado real segun el servidor
var others: Array[Remote] = []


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
		b.put_u8(o.anim)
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
		o.anim = b.get_u8()
		s.others.append(o)
	return s
