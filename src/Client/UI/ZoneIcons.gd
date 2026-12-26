class_name ZoneIcons
extends Control
## Las tres zonas de Dominio, arriba: la tuya, el centro y la del rival, siempre en ese orden. La forma dice de quien es
## (redonda, en rombo o cuadrada si es neutral), igual que en los nombres; dentro va su letra y, alrededor, lo que lleva
## quien la esta tomando. Tambien pone una marca sobre cada zona en el mundo, o en el borde de la pantalla.

const RADIUS := 21.0
const APART := 92.0
const TITLES := ["Nuestra", "Centro", "Suya"]
const MARGIN := Vector2(46, 46)
const SMALL := 13.0
const NEAR := 12.0 # dentro de la zona, su marca solo estorba

var _view: DominionView
var _team := 0


func _init() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	visible = false


func refresh(view: DominionView, me: int) -> void:
	_view = view
	_team = view.team_of(me)
	visible = view.on() and view.state != DominionField.State.RESULT and view.state != DominionField.State.WAITING and _team != 0
	if visible:
		queue_redraw()


func _draw() -> void:
	var font := get_theme_default_font()
	for i in 3:
		var zone := DominionField.seen_by(_team, i)
		var at := Vector2(size.x / 2 + (i - 1) * APART, RADIUS + 16)
		_icon(font, at, RADIUS, _view.zones[zone])
		_text(font, at + Vector2(0, RADIUS + 19), TITLES[i], 14, Ui.TEXT)
	var camera := get_viewport().get_camera_3d()
	if not camera or not _view.field:
		return
	for i in 3:
		_mark(font, camera, i)


func _icon(font: Font, at: Vector2, r: float, z: ControlZone.Status) -> void:
	var color: Color = Arena.TEAM_COLORS[z.owner] if z.owner != 0 else DominionView.NEUTRAL
	var disputed := z.inside == ControlZone.BOTH
	if disputed and Time.get_ticks_msec() % 500 < 250:
		color = Color.WHITE
	var shape := _shape(at, r, z.owner)
	draw_colored_polygon(shape, Color(0, 0, 0, 0.65))
	shape.append(shape[0])
	draw_polyline(shape, color, 3, true)
	# Alrededor, solo si esta a medias: cuanto lleva quien la toma, o cuanto le queda a quien la pierde.
	var full := absf(z.tilt) / ControlZone.HOLD
	if full > 0 and full < 1:
		draw_arc(at, r * 1.32, -PI / 2, -PI / 2 + TAU * full, 40, Arena.TEAM_COLORS[1 if z.tilt > 0 else 2], 4, true)
	_text(font, at + Vector2(0, r * 0.36), "!" if disputed else ["–", "A", "R"][z.owner], int(r), color)


static func _shape(at: Vector2, r: float, team: int) -> PackedVector2Array:
	var points := PackedVector2Array()
	match team:
		1:
			for i in 28:
				points.append(at + Vector2.from_angle(i * TAU / 28) * r)
		2:
			for i in 4:
				points.append(at + Vector2.from_angle(i * PI / 2) * r * 1.2)
		_:
			for i in 4:
				points.append(at + Vector2.from_angle(i * PI / 2 + PI / 4) * r * 1.2)
	return points


## Encima de la zona si se ve, o en el borde de la pantalla apuntando hacia ella.
func _mark(font: Font, camera: Camera3D, i: int) -> void:
	var at := _view.field.zones[i].global_position + Vector3.UP * 6.5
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
	elif middle.y + off.y < 175 and absf(off.x) < 230:
		return # taparia el marcador
	if outside and middle.y + off.y < 175 and absf(off.x) < 230:
		off.y = 175 - middle.y
	_icon(font, middle + off, SMALL, _view.zones[i])
	_text(font, middle + off + Vector2(0, SMALL + 19), "%s · %d m" % [TITLES[DominionField.seen_by(_team, i)], roundi(far)], 12, Ui.TEXT)


func _text(font: Font, at: Vector2, text: String, font_size: int, color: Color) -> void:
	var start := at - Vector2(font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x / 2, 0)
	draw_string_outline(font, start, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 5, Color(0, 0, 0, 0.8))
	draw_string(font, start, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)
