class_name CharacterOptions
## Opciones del creador de personajes. Agregar un color o una clase es agregar una linea.

# Las celdas son posiciones en la paleta 8x4 de la textura (indice = fila * 8 + columna).
# weapons: lo que lleva en las manos al pelear, por el nombre de la malla. La habilidad de cada una, en Abilities.
const CLASSES := [
	{name = "Caballero", scene = "res://assets/personajes/Knight.glb", gear = "Yelmo", weapons = ["1H_Sword", "Round_Shield"],
		description = "Acero, honor y una armadura que pesa más que él.",
		hair = [1], cloth = [8], skin = [0], default_cloth = 0, default_hair = 1},
	{name = "Bárbaro", scene = "res://assets/personajes/Barbarian.glb", gear = "Gorro de oso", weapons = ["2H_Axe"],
		description = "Viene del norte. El frío no le molesta; las puertas cerradas, sí.",
		hair = [1], cloth = [8, 9], skin = [0], default_cloth = 1, default_hair = 4},
	{name = "Mago", scene = "res://assets/personajes/Mage.glb", gear = "Sombrero", weapons = ["2H_Staff"],
		description = "Años de estudio para dominar el fuego y perder el sombrero.",
		hair = [1], cloth = [8, 9, 10], skin = [0, 23], default_cloth = 3, default_hair = 0},
	{name = "Pícara", scene = "res://assets/personajes/Rogue.glb", gear = "", weapons = ["Knife", "Knife_Offhand"],
		description = "Rápida, silenciosa y siempre cerca de la salida.",
		hair = [1], cloth = [8, 9], skin = [0], default_cloth = 2, default_hair = 2},
	{name = "Explorador", scene = "res://assets/personajes/Rogue_Hooded.glb", gear = "", weapons = ["1H_Crossbow"],
		description = "Conoce cada sendero del valle y casi todos los atajos.",
		hair = [1], cloth = [8, 9], skin = [0], default_cloth = 5, default_hair = 2},
]

const SKINS: Array[Color] = [Color("f8c5a0"), Color("f0b088"), Color("d99466"), Color("b06f45"), Color("7d4a2d"), Color("553122"), Color("86ab6a"), Color("8aa3c8")]
const HAIRS: Array[Color] = [Color("2b2523"), Color("dcb06a"), Color("8a4a2c"), Color("c9552a"), Color("9b9590"), Color("f1ede4"), Color("3f6fb5"), Color("a03f7d")]
const CLOTHS: Array[Color] = [Color("cf2a30"), Color("40729c"), Color("1f9a5b"), Color("6a5aa8"), Color("d9921f"), Color("7a5a3c"), Color("30363f"), Color("d3d8dc")]
