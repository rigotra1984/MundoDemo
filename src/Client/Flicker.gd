class_name Flicker
extends OmniLight3D
## Hace temblar una luz como si fuera fuego.

var _energy := 0.0
var _time := 0.0


func _ready() -> void:
	_energy = light_energy
	_time = randf() * 50


func _process(delta: float) -> void:
	_time += delta
	light_energy = _energy * (1 + 0.1 * sin(_time * 11) + 0.07 * sin(_time * 23.7) + 0.05 * sin(_time * 5.3))
