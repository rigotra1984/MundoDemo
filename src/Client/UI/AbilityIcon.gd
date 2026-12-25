class_name AbilityIcon
extends Control
## El dibujo de una habilidad, con la recarga como una sombra que se retira en el sentido del reloj. Va hecho con
## trazos: se ve bien a cualquier tamaño y no hace falta ninguna imagen.

const SIZE := 52.0

var _type := Abilities.Type.GUARD
var _left := 0.0  # recarga que falta, de 0 a 1
var _active := false


func _init(kind: int) -> void:
	_type = Abilities.of(kind).type
	custom_minimum_size = Vector2(SIZE, SIZE)
	size_flags_horizontal = SIZE_SHRINK_CENTER
	mouse_filter = MOUSE_FILTER_IGNORE


func show_state(left: float, active: bool) -> void:
	if left != _left or active != _active:
		_left = left
		_active = active
		queue_redraw()


func _draw() -> void:
	var c := Vector2.ONE * SIZE / 2
	var ink := Ui.GOLD if _active or _left == 0 else Ui.MUTED
	draw_circle(c, SIZE / 2, Color(0.055, 0.07, 0.095, 0.86))
	match _type:
		Abilities.Type.GUARD:
			_line(c, [Vector2(-10, -12), Vector2(10, -12), Vector2(10, 2), Vector2(0, 14), Vector2(-10, 2), Vector2(-10, -12)], ink)
			_line(c, [Vector2(0, -12), Vector2(0, 14)], ink)
		Abilities.Type.SPIN:
			for turn: float in [0.0, PI]:
				draw_arc(c, 13, turn + 0.3, turn + PI - 0.5, 16, ink, 3, true)
				var tip := c + Vector2.from_angle(turn + PI - 0.4) * 13
				_line(tip, [Vector2.from_angle(turn - 0.2) * 8, Vector2.ZERO, Vector2.from_angle(turn + 1.1) * 8], ink)
		Abilities.Type.BLINK:
			draw_circle(c + Vector2(-12, 0), 3, ink)
			for x: float in [-5.0, 0.0]:
				draw_circle(c + Vector2(x, 0), 1.5, ink)
			for i in 4:
				var way := Vector2.from_angle(i * PI / 4) * (9.0 if i % 2 == 0 else 5.0)
				draw_line(c + Vector2(10, 0) - way, c + Vector2(10, 0) + way, ink, 2, true)
		Abilities.Type.TRIP:
			_line(c, [Vector2(-3, -14), Vector2(-2, 2), Vector2(13, 9), Vector2(15, 4)], ink)
			for y: float in [-6.0, 0.0, 6.0]:
				draw_line(c + Vector2(-15, y), c + Vector2(-7, y), ink, 2, true)
		Abilities.Type.TRAP:
			var jaw := PackedVector2Array()
			for i in 9:
				jaw.append(Vector2(-14 + i * 3.5, -7 if i % 2 else 1))
			_line(c, jaw, ink)
			for i in jaw.size():
				jaw[i].y = 8 - jaw[i].y
			_line(c, jaw, ink)
	if _left > 0.01:
		var shade := PackedVector2Array([c])
		var part := minf(_left, 0.99) # la vuelta entera repetiria un punto y no se puede rellenar
		for i in 33:
			shade.append(c + Vector2.from_angle(-PI / 2 - TAU * part * (1 - i / 32.0)) * SIZE / 2)
		draw_colored_polygon(shade, Color(0, 0, 0, 0.55))
	draw_arc(c, SIZE / 2 - 1, 0, TAU, 40, ink, 2, true)


func _line(at: Vector2, points: PackedVector2Array, ink: Color) -> void:
	draw_polyline(Transform2D(0, at) * points, ink, 2.5, true)
