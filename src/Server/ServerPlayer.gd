class_name ServerPlayer
## Alguien dentro del mundo, visto por el servidor: una persona o un bot. No sabe de conexiones:
## una persona tiene ademas su Session en GameServer; un bot, un cerebro que decide sus inputs.

const SOFT_TICKS := 90

## El peer de su dueño o, si es un bot, un numero negativo.
var id := 0
var character: CharacterData
var account := "" # de quien es; los bots no tienen
var motor: PlayerMotor
var brain: BotBrain # solo los bots

# Inputs recibidos que aun no se han simulado
var pending: Array[PlayerInput] = []
var last_received := 0
var last_processed := 0
var credits := 0
var sent := Crowd.new() # las posiciones de los demas que se le han mandado: contra ellas choca
var entered := 0 # tick en el que entro
var seen := 0 # el tick en el que dice que ve a los demas; sin comprobar

# Partidas
var game: Match
var door := ""   # puerta en la que esta; hay que apartarse para que vuelva a abrirse
var away := false # esta (o va) a un mapa aparte: lo que se guarda y a donde vuelve es home
var home: Transform3D
var soft_until := 0 # tick de su reloj hasta el que se le puede atravesar
var leaps_at := 0 # tick en el que saldra del portal de un salto; 0, no esta volviendo

# La Copa
var cup: Cup
var traveling := false     # de un mapa a otro: su cuerpo espera en el valle, y nadie lo ve
var watched: Match         # la partida que mira, sin jugarla: entonces game es null
var follows: ServerPlayer  # a quien mira: recibe lo que rodea a ese, no a el


## La partida en la que esta, juegue o mire.
func at_match() -> Match:
	return game if game else watched


## Si ocupa sitio y los demas lo ven. Quien viaja, mira o aun no ha salido del portal no esta en ninguna parte.
func is_there() -> bool:
	return not traveling and not watched and leaps_at == 0


## Quien acaba de aparecer en un sitio o ya ha llegado a la meta no estorba a nadie: si no, varios que reaparecen juntos se
## tirarian al agua, y los primeros taparian la meta.
func is_soft() -> bool:
	return motor.clock < soft_until


func is_bot() -> bool:
	return brain != null


## Lo cambia de sitio, parado. El cliente lo nota por MotorState.trips y no lo cuenta como correccion.
## bout: la ronda de arena que va a jugar; fuera de ella no se puede empujar.
func place(spot: Transform3D, hold := 0, bout := 0) -> void:
	var s := MotorState.at(spot.origin + Vector3.UP * 0.05, motor.clock)
	s.trips = (motor.trips + 1) & 0xFF
	s.hold = hold
	s.bout = bout
	s.pushes = motor.pushes
	s.loads = motor.loads
	motor.restore(s)
	soft_until = s.clock + SOFT_TICKS
	motor.yaw = spot.basis.get_euler().y
