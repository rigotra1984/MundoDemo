class_name MatchPanel
extends PanelContainer
## Lo que sale al cruzar un portal o pisar una salida: contra el reloj, con bots o con mas gente.

signal chosen(kind: NetApi.Join, bots: int, level: int)
signal cancelled

# Lo ultimo que se eligio, para no repetirlo en cada carrera.
static var _bots := 5
static var _level := RaceBrain.Level.MEDIUM

var door: Door

var _online: bool
var _first: Button
var _bots_text := Ui.label("", 15, Ui.MUTED)
var _level_button: Button


func _init(at: Door, online: bool) -> void:
	door = at
	_online = online


func first_focus() -> Control:
	return _first


func _ready() -> void:
	custom_minimum_size.x = 380
	set_anchors_and_offsets_preset(PRESET_CENTER)
	grow_horizontal = GROW_DIRECTION_BOTH
	grow_vertical = GROW_DIRECTION_BOTH
	var box := VBoxContainer.new()
	add_child(box)
	box.add_child(Ui.label(door.title, 26, Ui.GOLD, true))
	box.add_child(Ui.paragraph(door.goal, 15, Ui.TEXT))
	box.add_child(HSeparator.new())
	_first = Ui.button("Contrarreloj", _choose.bind(NetApi.Join.SOLO), true)
	box.add_child(_first)
	box.add_child(Ui.button("Carrera con bots", _choose.bind(NetApi.Join.BOTS), true))
	if _online:
		box.add_child(Ui.button("Carrera con más gente", _choose.bind(NetApi.Join.SEEK), true))
	box.add_child(_bots_text)
	box.add_child(Ui.slider(1, RaceTrack.MAX_RACERS - 1, 1, _bots, func(v: float) -> void:
		_bots = int(v)
		_refresh()))
	_level_button = Ui.button("", func() -> void:
		_level = (_level + 1) % RaceBrain.LEVELS.size() as RaceBrain.Level
		_refresh())
	box.add_child(_level_button)
	if _online:
		box.add_child(Ui.paragraph("Con más gente, los bots ocupan los sitios libres. Mientras esperas puedes seguir paseando.", 14, Ui.MUTED))
	box.add_child(Ui.button("Cancelar", cancelled.emit))
	_refresh()


func _choose(kind: NetApi.Join) -> void:
	chosen.emit(kind, _bots, _level)


func _refresh() -> void:
	_bots_text.text = "Bots: %d" % _bots
	_level_button.text = "Nivel de los bots: %s" % RaceBrain.LEVELS[_level].name
