class_name MatchPanel
extends PanelContainer
## Lo que sale al cruzar un portal o pisar una salida: contra el reloj, con bots o con mas gente.

signal chosen(kind: NetApi.Join, bots: int, level: int, teams: bool)
signal cancelled

# Lo ultimo que se eligio, para no repetirlo en cada carrera.
static var _bots := 5
static var _level := RaceBrain.Level.MEDIUM
static var _teams := false

## Lo que dicen los botones en cada modo: solo, con bots y con mas gente.
const TEXTS := {
	"carrera": ["Contrarreloj", "Carrera con bots", "Carrera con más gente"],
	"arena": ["Supervivencia: oleadas de bots", "Combate con bots", "Combate con más gente"],
}

var door: Door

var _online: bool
var _first: Button
var _bots_text := Ui.label("", 15, Ui.MUTED)
var _level_button: Button
var _teams_button: Button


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
	var texts: Array = TEXTS.get(door.mode, TEXTS.carrera)
	_first = Ui.button(texts[0], _choose.bind(NetApi.Join.SOLO), true)
	box.add_child(_first)
	box.add_child(Ui.button(texts[1], _choose.bind(NetApi.Join.BOTS), true))
	if _online:
		box.add_child(Ui.button(texts[2], _choose.bind(NetApi.Join.SEEK), true))
	box.add_child(_bots_text)
	box.add_child(Ui.slider(1, door.most() - 1, 1, mini(_bots, door.most() - 1), func(v: float) -> void:
		_bots = int(v)
		_refresh()))
	_level_button = Ui.button("", func() -> void:
		_level = (_level + 1) % RaceBrain.LEVELS.size() as RaceBrain.Level
		_refresh())
	box.add_child(_level_button)
	if door.has_teams():
		_teams_button = Ui.button("", func() -> void:
			_teams = not _teams
			_refresh())
		box.add_child(_teams_button)
	if _online:
		box.add_child(Ui.paragraph("Con más gente, los bots ocupan los sitios libres. Mientras esperas puedes seguir paseando.", 14, Ui.MUTED))
	box.add_child(Ui.button("Cancelar", cancelled.emit))
	_refresh()


func _choose(kind: NetApi.Join) -> void:
	chosen.emit(kind, mini(_bots, door.most() - 1), _level, _teams and door.has_teams())


func _refresh() -> void:
	_bots_text.text = "Bots: %d" % mini(_bots, door.most() - 1)
	if _teams_button:
		_teams_button.text = "Equipos: 2 contra 2 o 3 contra 3" if _teams else "Equipos: no, todos contra todos"
	_level_button.text = "Nivel de los bots: %s" % RaceBrain.LEVELS[_level].name
