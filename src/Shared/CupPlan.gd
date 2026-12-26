class_name CupPlan
## La Copa del Valle sobre el papel: que rondas tiene, en que puerta se juega cada una y cuantos pasan. Para cambiarla
## basta con esta tabla. Quien la lleva es Cup, en el servidor, y quien la enseña, CupView.

## Lo que vive cada participante. BETWEEN: se ve la clasificacion y se carga el mapa siguiente. PODIUM: los tres
## primeros, para que hagan sus gestos. RESULT: tabla final y revancha.
enum State { FREE, BETWEEN, PLAY, PODIUM, RESULT }

const SIZE := 8
const RECORD := "copa" # con el que se guardan las ganadas

## door: la puerta cuyo mapa y modo se usan. passes: cuantos siguen. blue: que puestos de la ronda anterior forman el
## equipo azul; vacio, cada uno va por libre.
const ROUNDS := [
	{door = "circuito", title = "Ronda 1: carrera", rule = "Pasan los 6 primeros", passes = 6, blue = []},
	{door = "gallinero", title = "Ronda 2: gallinero, 3 contra 3", rule = "Pasan el equipo que gane y el mejor del otro", passes = 4, blue = [1, 4, 6]},
	{door = "arena", title = "Final: todos contra todos", rule = "Quien gane se lleva la Copa", passes = 1, blue = []},
]
