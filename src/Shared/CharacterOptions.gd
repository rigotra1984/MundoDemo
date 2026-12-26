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
const CLOTHS: Array[Color] = [Color("cf2a30"), Color("40729c"), Color("1f9a5b"), Color("6a5aa8"), Color("d9921f"), Color("7a5a3c"), Color("30363f"), Color("d3d8dc"),
	Color("2bb0a8"), Color("a4cf3b"), Color("ec6a2d"), Color("e77fb0"), Color("7fc4ee")] # estos, con un premio: ver Awards
const FREE_CLOTHS := 8 # los primeros son de todos

## Las capas. La 0 es de todos y va del color de la ropa; las demas, con un premio. pattern: el dibujo, en capa.gdshader.
const CAPES := [
	{},
	{base = Color("3f8f4f"), trim = Color("f2d36b"), pattern = 1},
	{base = Color("e2ab2c"), trim = Color("fff0b0"), pattern = 2},
	{base = Color("2f6fd0"), trim = Color("d23b3b"), pattern = 3},
	{base = Color("f3f1ea"), trim = Color("8fa3b8"), pattern = 4},
	{base = Color("6a35b5"), trim = Color("f0c850"), pattern = 5},
	{base = Color("2a2536"), trim = Color("e9e6f5"), pattern = 6},
]
