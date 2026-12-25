class_name ServerPlayer
## Alguien dentro del mundo, visto por el servidor: una persona o un bot. No sabe de conexiones:
## una persona tiene ademas su Session en GameServer; un bot, un cerebro que decide sus inputs.

## El peer de su dueño o, si es un bot, un numero negativo.
var id := 0
var character: CharacterData
var motor: PlayerMotor
var brain: RaceBrain # solo los bots

# Inputs recibidos que aun no se han simulado
var pending: Array[PlayerInput] = []
var last_received := 0
var last_processed := 0
var credits := 0

# Partidas
var game: Match
var door := ""   # puerta en la que esta; hay que apartarse para que vuelva a abrirse
var away := false # esta (o va) a un mapa aparte: lo que se guarda y a donde vuelve es home
var home: Transform3D


func is_bot() -> bool:
	return brain != null


## Lo cambia de sitio, parado. El cliente lo nota por MotorState.trips y no lo cuenta como correccion.
func place(spot: Transform3D, hold := 0) -> void:
	var s := MotorState.at(spot.origin + Vector3.UP * 0.05, motor.clock)
	s.trips = (motor.trips + 1) & 0xFF
	s.hold = hold
	motor.restore(s)
	motor.yaw = spot.basis.get_euler().y
