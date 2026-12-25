class_name MotorState
## Todo lo necesario para reanudar la simulacion de un jugador desde un punto exacto.

const SIZE := 50
const FOREVER := 0xFFFFFFFF

var position: Vector3
var velocity: Vector3
var grounded := false
var swimming := false
var jump_held := false
var clock := 0 # tick del jugador: dice donde estan los obstaculos moviles
var hold := 0  # mientras clock no llegue aqui, los controles no le mueven: es la parrilla de salida
var trips := 0 # veces que el servidor lo ha cambiado de sitio (vuelve a 0 tras 255): asi no parece una correccion

# Pelea. Todo en ticks que faltan, salvo charge, que sube.
var bout := 0       # ronda de la arena, desde 1; con 0 no se puede empujar ni esquivar
var charge := 0     # lo que lleva cargando el empujon
var push_wait := 0  # para poder volver a empujar
var dodge_wait := 0
var dodge := 0      # de esquiva: nadie le alcanza
var stun := 0       # sin control
var shield := 0     # a salvo de otro empujon, para que no lo encadenen
var pushes := 0     # veces que otro le ha hecho algo (vuelve a 0 tras 255): asi no parece una correccion
var dodge_held := false

# Habilidades: ver Abilities.
var ability_wait := 0
var ability := 0    # lo que le queda a la que esta usando
var slow := 0       # frenado por una trampa
var parry := 0      # acaba de parar un golpe con el escudo; solo cambia como se le ve
var fallen := false # el aturdimiento es de estar tirado en el suelo
var ability_held := false

# Llevar algo encima
var carrying := false  # lleva una bandera o una gallina: mas lento y sin habilidad
var full_hands := false # la lleva en brazos: tampoco empuja
var lift := 0          # ticks que le quedan agachado, cogiendola
var loads := 0         # veces que el servidor se la ha dado o quitado (vuelve a 0 tras 255): no es una correccion
var drop_held := false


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
	b.put_u8((1 if grounded else 0) | (2 if swimming else 0) | (4 if jump_held else 0) | (8 if dodge_held else 0)
			| (16 if ability_held else 0) | (32 if fallen else 0) | (64 if carrying else 0) | (128 if drop_held else 0))
	b.put_u32(clock)
	b.put_u32(hold)
	b.put_u8(trips)
	for v: int in [bout, charge, push_wait, dodge_wait, dodge, stun, shield, pushes, ability, slow, parry, loads]:
		b.put_u8(v)
	b.put_u16(ability_wait)
	b.put_u8(1 if full_hands else 0)
	b.put_u8(lift)


static func read(b: StreamPeerBuffer) -> MotorState:
	var s := MotorState.new()
	s.position = Vector3(b.get_float(), b.get_float(), b.get_float())
	s.velocity = Vector3(b.get_float(), b.get_float(), b.get_float())
	var f := b.get_u8()
	s.grounded = f & 1 != 0
	s.swimming = f & 2 != 0
	s.jump_held = f & 4 != 0
	s.dodge_held = f & 8 != 0
	s.ability_held = f & 16 != 0
	s.fallen = f & 32 != 0
	s.carrying = f & 64 != 0
	s.drop_held = f & 128 != 0
	s.clock = b.get_u32()
	s.hold = b.get_u32()
	s.trips = b.get_u8()
	s.bout = b.get_u8()
	s.charge = b.get_u8()
	s.push_wait = b.get_u8()
	s.dodge_wait = b.get_u8()
	s.dodge = b.get_u8()
	s.stun = b.get_u8()
	s.shield = b.get_u8()
	s.pushes = b.get_u8()
	s.ability = b.get_u8()
	s.slow = b.get_u8()
	s.parry = b.get_u8()
	s.loads = b.get_u8()
	s.ability_wait = b.get_u16()
	s.full_hands = b.get_u8() != 0
	s.lift = b.get_u8()
	return s
