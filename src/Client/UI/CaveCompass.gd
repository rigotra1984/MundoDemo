class_name CaveCompass
extends Control
## Donde esta el cristal de cada compañero caido: encima de el si se ve, o en el borde de la pantalla apuntando hacia
## alli, con su nombre, la distancia y lo que lleva recuperado.

const MARGIN := Vector2(56, 56)
const RADIUS := 15.0
const NEAR := 3.5 # al lado ya se ve el propio cristal

var _marks: Array = [] # [punto en pantalla, direccion o cero, texto, recuperado de 0 a 1]


func _init() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE


func refresh(view: CaveView, me: int) -> void:
	_marks.clear()
	visible = view.playing()
	var camera := get_viewport().get_camera_3d()
	if visible and camera:
		for r: Array in view.rows:
			if r[2] and r[0] != me:
				_add(camera, r)
	queue_redraw()


func _add(camera: Camera3D, r: Array) -> void:
	var at: Vector3 = r[3] + Vector3.UP * 2.6
	var far := camera.global_position.distance_to(at)
	if far < NEAR:
		return
	var middle := size / 2
	var room := middle - MARGIN
	var behind := camera.is_position_behind(at)
	var off := camera.unproject_position(at) - middle
	if behind: # detras, la proyeccion sale del reves
		off = -off
		if off.length() < 1:
			off = Vector2.DOWN
	var outside := behind or absf(off.x) > room.x or absf(off.y) > room.y
	if outside:
		off *= minf(room.x / maxf(1, absf(off.x)), room.y / maxf(1, absf(off.y)))
	_marks.append([middle + off, off.normalized() if outside else Vector2.ZERO, "%s · %d m" % [r[1], roundi(far)], r[4] / 100.0])


func _draw() -> void:
	var font := get_theme_default_font()
	var color := CaveView.CRYSTAL
	for m: Array in _marks:
		var at: Vector2 = m[0]
		var way: Vector2 = m[1]
		if way != Vector2.ZERO:
			var across := way.orthogonal() * 8
			draw_colored_polygon(PackedVector2Array([at + way * (RADIUS + 15), at + way * (RADIUS + 4) + across, at + way * (RADIUS + 4) - across]), color)
		draw_circle(at, RADIUS + 3, Color(0, 0, 0, 0.65))
		draw_colored_polygon(PackedVector2Array([at + Vector2(0, -12), at + Vector2(7, -2), at + Vector2(0, 12), at + Vector2(-7, -2)]), color)
		if m[3] > 0:
			draw_arc(at, RADIUS + 3, -PI / 2, -PI / 2 + TAU * m[3], 32, Color.WHITE, 4, true)
		var wide := font.get_string_size(m[2], HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
		var start := Vector2(clampf(at.x - wide / 2, 6, size.x - wide - 6), at.y + RADIUS + 20)
		draw_string_outline(font, start, m[2], HORIZONTAL_ALIGNMENT_LEFT, -1, 13, 5, Color(0, 0, 0, 0.8))
		draw_string(font, start, m[2], HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Ui.TEXT)
