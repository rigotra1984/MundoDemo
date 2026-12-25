class_name MotorState
## Todo lo necesario para reanudar la simulacion de un jugador desde un punto exacto.

const SIZE := 29

var position: Vector3
var velocity: Vector3
var grounded := false
var swimming := false
var jump_held := false
var clock := 0 # tick del jugador: dice donde estan los obstaculos moviles


static func at(p: Vector3, tick: int) -> MotorState:
	var s := MotorState.new()
	s.position = p
	s.clock = tick
	return s


func write(b: StreamPeerBuffer) -> void:
	for v: Vector3 in [position, velocity]:
		b.put_float(v.x)
		b.put_float(v.y)
		b.put_float(v.z)
	b.put_u8((1 if grounded else 0) | (2 if swimming else 0) | (4 if jump_held else 0))
	b.put_u32(clock)


static func read(b: StreamPeerBuffer) -> MotorState:
	var s := MotorState.new()
	s.position = Vector3(b.get_float(), b.get_float(), b.get_float())
	s.velocity = Vector3(b.get_float(), b.get_float(), b.get_float())
	var f := b.get_u8()
	s.grounded = f & 1 != 0
	s.swimming = f & 2 != 0
	s.jump_held = f & 4 != 0
	s.clock = b.get_u32()
	return s
