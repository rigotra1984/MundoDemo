@tool
class_name ControlZone
extends Node3D
## Una zona que se controla quedandose dentro. Se arrastra al mapa y se ajusta su radio en el inspector; el origen del
## nodo esta en el suelo, en el centro. Status es de quien es y cuanto le falta para cambiar de manos: el servidor lo
## avanza en cada tick, y el cliente usa la misma cuenta para animar lo que pasa entre dos avisos.

const HOLD := 5 * Protocol.TICK_RATE # lo que cuesta hacerla tuya, y lo que cuesta quitarsela antes al rival
const HEIGHT := 2.6                  # saltar dentro cuenta; caerse por el borde, no

## Quien hay dentro, en Status.inside: se pueden sumar.
const NOBODY := 0
const BLUE := 1
const RED := 2
const BOTH := 3

@export var radius := 6.0


class Status:
	var owner := 0
	## De -HOLD (del todo roja) a HOLD (del todo azul). La de un equipo pasa a neutral al llegar a 0.
	var tilt := 0
	var inside := NOBODY

	## Un tick. Devuelve si ha cambiado de dueño.
	func step() -> bool:
		if inside == BOTH:
			return false # en disputa, se para donde estaba
		var goal := HOLD if inside == BLUE else -HOLD if inside == RED else HOLD * sign_of(owner)
		tilt = move_toward(tilt, goal, 1)
		var now := owner
		if tilt == HOLD:
			now = BLUE
		elif tilt == -HOLD:
			now = RED
		elif owner == BLUE and tilt <= 0 or owner == RED and tilt >= 0:
			now = 0
		if now == owner:
			return false
		owner = now
		return true

	## El equipo que la esta ganando o vaciando ahora mismo, o 0.
	func taker() -> int:
		return inside if inside != BOTH and inside != owner else 0

	static func sign_of(team: int) -> int:
		return 1 if team == BLUE else -1 if team == RED else 0


func contains(feet: Vector3) -> bool:
	var p := feet - global_position
	return p.y > -0.6 and p.y < HEIGHT and Vector2(p.x, p.z).length() < radius
