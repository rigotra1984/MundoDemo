class_name Emotes
## Los gestos del jugador, en el orden de las teclas 1 a 8. Los clips estan en CharacterVisual.

## Cada gesto: nombre, animacion y segundos. Segundos = 0 significa que dura hasta que te muevas.
const ALL := [
	["Saludar", PlayerMotor.Anim.WAVE, 2.6], ["Bailar", PlayerMotor.Anim.DANCE, 0.0],
	["Rascarse", PlayerMotor.Anim.SCRATCH, 2.8], ["Celebrar", PlayerMotor.Anim.CHEER, 1.6],
	["Sentarse", PlayerMotor.Anim.SIT, 0.0], ["Estirarse", PlayerMotor.Anim.STRETCH, 3.4],
	["Reverencia", PlayerMotor.Anim.BOW, 2.4], ["Aplaudir", PlayerMotor.Anim.CLAP, 2.4],
]


## Posicion de un gesto en ALL.
static func index_of(anim: PlayerMotor.Anim) -> int:
	return ALL.find_custom(func(e: Array) -> bool: return e[1] == anim)


static func name_of(anim: int) -> String:
	for e in ALL:
		if e[1] == anim:
			return e[0]
	return ""
