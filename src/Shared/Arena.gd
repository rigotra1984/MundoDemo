@tool
class_name Arena
extends Node3D
## La plataforma de una pelea: un hexagono central y dos anillos de trozos que se van hundiendo de fuera a dentro.
## El origen del nodo es el centro de la superficie. La construye igual en cliente y servidor.

## Lo que vive cada jugador. OVER: la ronda ha acabado y se ve quien gana. RESULT: se acabo la partida.
enum State { FREE, WAITING, COUNTDOWN, FIGHT, OVER, RESULT }

const MAX_FIGHTERS := 6
const WINS := 3       # al mejor de 5
const OUT_DEPTH := 1.6 # metros por debajo de la plataforma: ya no se salva
const SPAWN := 6.0    # radio en el que aparecen

const TEAM_NAMES := ["", "azul", "rojo"]
const TEAM_COLORS := [Color("ffe9a8"), Color("6fb7ff"), Color("ff8a70")]
const TEAM_MARKS := ["", "[A] ", "[R] "] # que no dependa solo del color

## Con el que se guarda el record de supervivencia. No lo cambies.
@export var id := "arena"
@export var inner := 4.0
@export var middle := 8.0
@export var outer := 12.0

var slabs: Array[Slab] = []


func _ready() -> void:
	_add(_ring_piece(0, 6, 0, inner), 0, 1, 57, 0)
	for i in 6:
		_add(_ring_piece(i * 2, 2, inner, middle), i, 6, 38, 2.6)
	for i in 12:
		_add(_ring_piece(i, 1, middle, outer), i, 12, 20, 1.4)


static func of_map(map: Node) -> Arena:
	for n in map.get_children():
		if n is Arena:
			return n
	return null


## Un trozo de from a to metros del centro, sobre un poligono de 12 lados. steps: cuantos lados ocupa.
## La pieza central (from 0) es un hexagono, el mismo que forma el borde interior del primer anillo.
static func _ring_piece(start: int, steps: int, from: float, to: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	if from == 0:
		for i in 6:
			points.append(Vector2.from_angle(i * TAU / 6) * to)
		return points
	for i in steps + 1:
		points.append(Vector2.from_angle((start + i) * TAU / 12) * to)
	points.append(Vector2.from_angle((start + steps) * TAU / 12) * from)
	points.append(Vector2.from_angle(start * TAU / 12) * from)
	return points


func _add(outline: PackedVector2Array, index: int, count: int, first: float, every: float) -> void:
	var s := Slab.new()
	s.outline = outline
	s.index = index
	s.count = count
	s.first = first
	s.every = every
	s.name = "Trozo%d" % slabs.size()
	slabs.append(s)
	add_child(s)


## Si en ese tick de la ronda hay suelo bajo un punto.
func holds(p: Vector3, bout: int, elapsed: int) -> bool:
	for s in slabs:
		if s.contains(p):
			return elapsed < s.drops_at(bout)
	return false


func is_out(feet: Vector3) -> bool:
	return feet.y < global_position.y - OUT_DEPTH


## Sitio de salida, repartidos en circulo y mirando al centro.
func spot(slot: int, of: int) -> Transform3D:
	var angle := (slot + 0.5) * TAU / maxi(1, of)
	return global_transform * Transform3D(Basis(Vector3.UP, angle), Vector3(sin(angle), 0, cos(angle)) * SPAWN)


## Sitio en la grada, donde esperan los que han caido.
func seat(slot: int) -> Transform3D:
	var stand: Node3D = $Grada
	return stand.global_transform.orthonormalized() * Transform3D(Basis.IDENTITY, Vector3((slot - (MAX_FIGHTERS - 1) / 2.0) * 1.1, 0, 0))
