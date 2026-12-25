class_name Abilities
## La habilidad de cada clase, con todos sus numeros: el equilibrio se ajusta solo aqui. PlayerMotor la predice
## en quien la usa; lo que les pasa a los demas lo decide Combat, en el servidor.

enum Type { GUARD, SPIN, BLINK, TRIP, TRAP }

const NONE := -1

## En el mismo orden que CharacterOptions.CLASSES. Tiempos en ticks y distancias en metros.
## wait: recarga. ticks: lo que dura. speed: a que parte de tu velocidad te mueves mientras tanto.
## busy: mientras dura no puedes empujar ni esquivar. air: se puede usar en el aire.
const ALL := [
	{type = Type.GUARD, name = "Escudo", wait = 900, ticks = 90, speed = 0.25, busy = true, air = false,
		text = "Segundo y medio sin que te empujen de frente: quien lo intenta, rebota. Por la espalda no protege."},
	{type = Type.SPIN, name = "Torbellino", wait = 540, ticks = 50, speed = 0.7, busy = true, air = false,
		text = "Coge impulso medio segundo y empuja a todos los que tenga a 3 metros."},
	{type = Type.BLINK, name = "Parpadeo", wait = 480, ticks = 14, speed = 1.0, busy = false, air = true,
		text = "Aparece 6 metros más allá, hacia donde se mueve. No cruza paredes."},
	{type = Type.TRIP, name = "Zancadilla", wait = 600, ticks = 20, speed = 1.0, busy = true, air = false,
		text = "Carrera corta que derriba a quien pille por delante. Se evita saltando."},
	{type = Type.TRAP, name = "Trampa", wait = 360, ticks = 20, speed = 1.0, busy = true, air = false,
		text = "Deja en el suelo un cepo: quien lo pisa cojea dos segundos, sin esquivas ni habilidad. Solo se ve de cerca."},
]

# Escudo
const BOUNCE_POWER := 0.15  # con que fuerza rebota quien le da, de 0 a 1 como un empujon
const PARRY_TICKS := 14     # lo que se le ve encajar el golpe
# Torbellino
const SPIN_WINDUP := 30     # ticks cogiendo impulso: es lo que se ve venir
const SPIN_REACH := 3.0
const SPIN_POWER := 0.7
# Parpadeo
const BLINK_FAR := 6.0
# Zancadilla
const TRIP_SPEED := 12.0
const TRIP_REACH := 1.1
const TRIP_HEIGHT := 0.35   # con los pies mas arriba que esto, la has saltado
const DOWN_TICKS := 54      # en el suelo; no protege de los empujones
# Trampa
const TRAP_REACH := 1.2
const TRAP_ARMS := 15       # ticks hasta que funciona: no vale ponerla en los pies de otro
const TRAP_LIVES := 1800
const TRAP_SEEN := 6.0      # desde donde la ve quien no es de los tuyos
const SLOW_TICKS := 120
const SLOW_SPEED := 0.35
const SNAP_TICKS := 24      # lo que tropieza al pisarla, sin control


static func of(kind: int) -> Dictionary:
	return ALL[kind]
