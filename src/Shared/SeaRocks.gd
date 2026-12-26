@tool
class_name SeaRocks
extends Node3D
## Rocas repartidas por el fondo del agua. Chocan, asi que cliente y servidor tienen que ponerlas en el mismo sitio: el
## azar es Terrain.hash2, que da siempre lo mismo. El origen del nodo esta en la superficie del agua.

const MODELS: Array[PackedScene] = [preload("res://escenas/props/Roca.tscn"), preload("res://escenas/props/RocaGrande.tscn"), preload("res://escenas/props/RocaPlana.tscn")]
const SHALLOW := 3.5 # con menos agua que esto no se pone ninguna: asomarian o estorbarian al nadar

## Lo que cubren, en X y Z.
@export var area := Vector2(60, 60)
@export var count := 24
## Distintos numeros, distinto reparto.
@export var variant := 1
## Metros de agua hasta un fondo llano. Con 0, el fondo es el del valle.
@export var depth := 0.0


func _ready() -> void:
	for i in count:
		var at := Vector3(area.x / 2 * Terrain.hash2(i, variant), -depth, area.y / 2 * Terrain.hash2(i + 500, variant))
		if depth == 0:
			var p := global_position + at
			at.y = Terrain.surface_at(p.x, p.z) - global_position.y
		if at.y > -SHALLOW:
			continue
		var turn := Terrain.hash2(i + 1000, variant)
		var rock: Node3D = MODELS[absi(i) % MODELS.size()].instantiate()
		rock.name = "RocaHundida%d" % i # por Roca, los pasos suenan a piedra
		rock.position = at + Vector3.DOWN * 0.1
		rock.rotation.y = turn * PI
		add_child(rock)
