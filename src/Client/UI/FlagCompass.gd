class_name FlagCompass
extends Control
## Una marca por bandera: encima de ella si se ve, o en el borde de la pantalla apuntando hacia donde esta.
## Cada equipo tiene su forma (redonda o en rombo) y su letra, como en los nombres: no depende solo del color.

const MARGIN := Vector2(46, 46)
const RADIUS := 15.0
const NEAR := 7.0 # al lado, la marca solo estorba

var _marks: Array = [] # [equipo, punto en pantalla, direccion o cero, metros]


func _init() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE


func refresh(view: FlagView, me: int) -> void:
	_marks.clear()
	visible = view.on() and view.state != FlagField.State.RESULT
	var camera := get_viewport().get_camera_3d()
	if not visible or not camera:
		queue_redraw()
		return
	for team: int in [1, 2]:
		var f := view.flags[team]
		if f.state == FlagField.FlagState.CARRIED and f.carrier == me:
			continue
		var at := f.at + Vector3.UP * 3.4
		var far := camera.global_position.distance_to(at)
		if far < NEAR:
			continue
		var middle := size / 2
		var behind := camera.is_position_behind(at)
		var spot := camera.unproject_position(at)
		var room := middle - MARGIN
		var off := spot - middle
		if behind: # detras, la proyeccion sale del reves
			off = -off
			if off.length() < 1:
				off = Vector2.DOWN
		var outside := behind or absf(off.x) > room.x or absf(off.y) > room.y
		if outside:
			off *= minf(room.x / maxf(1, absf(off.x)), room.y / maxf(1, absf(off.y)))
		_marks.append([team, middle + off, off.normalized() if outside else Vector2.ZERO, roundi(far)])
	queue_redraw()


func _draw() -> void:
	var font := get_theme_default_font()
	for m: Array in _marks:
		var color: Color = Arena.TEAM_COLORS[m[0]]
		var at: Vector2 = m[1]
		var way: Vector2 = m[2]
		if way != Vector2.ZERO:
			var across := way.orthogonal() * 8
			draw_colored_polygon(PackedVector2Array([at + way * (RADIUS + 13), at + way * (RADIUS + 2) + across, at + way * (RADIUS + 2) - across]), color)
		if m[0] == 1:
			draw_circle(at, RADIUS, Color(0, 0, 0, 0.65))
			draw_arc(at, RADIUS, 0, TAU, 28, color, 3, true)
		else:
			var r := RADIUS + 3
			var diamond := PackedVector2Array([at + Vector2(0, -r), at + Vector2(r, 0), at + Vector2(0, r), at + Vector2(-r, 0)])
			draw_colored_polygon(diamond, Color(0, 0, 0, 0.65))
			diamond.append(diamond[0])
			draw_polyline(diamond, color, 3, true)
		_text(font, at + Vector2(0, 5), "A" if m[0] == 1 else "R", 15, color)
		_text(font, at + Vector2(0, RADIUS + 17), "%d m" % m[3], 13, Ui.TEXT)


func _text(font: Font, at: Vector2, text: String, font_size: int, color: Color) -> void:
	var start := at - Vector2(font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x / 2, 0)
	draw_string_outline(font, start, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 5, Color(0, 0, 0, 0.8))
	draw_string(font, start, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)
