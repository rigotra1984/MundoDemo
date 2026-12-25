class_name ValleyHabitat
extends Habitat
## El valle: que animales hay y donde, y por que suelo andan. Los de la cueva no salen de ella.

const Kind := Fauna.Kind


func populate(sim: FaunaSim, world: Node3D) -> void:
	# Aldea
	for yard: Vector2 in [Vector2(-39, 20), Vector2(-31, 8)]:
		for i in 3:
			var hen := sim.add(Kind.HEN, yard, 6)
			if i == 0:
				for c in 3:
					sim.add(Kind.CHICK, yard, 1.6, hen)
	sim.add(Kind.HUSKY, Vector2(-33, 17), 12)
	sim.add(Kind.SHIBA, Vector2(-44, 12), 10)
	sim.add(Kind.CAT, Vector2(-40, 9), 8)
	sim.add(Kind.CAT, Vector2(-30, 25), 8)

	# Bosque
	for glade: Vector2 in [Vector2(2, -48), Vector2(-62, -32), Vector2(-8, 52)]:
		var stag := sim.add(Kind.STAG, glade, 14)
		for i in 3:
			sim.add(Kind.DOE, glade, 6, stag)
	for den: Vector2 in [Vector2(-46, -30), Vector2(10, -64), Vector2(-30, 58), Vector2(-68, 36)]:
		sim.add(Kind.FOX, den, 16)

	# Lago: ranas en la orilla y sobre algunos nenufares, y bancos de peces
	for i in 9:
		var dir := Vector2.from_angle(2.2 + i * 0.42)
		var p := Terrain.LAKE + dir * 15
		while Terrain.surface_at(p.x, p.y) < 0.2 and p.distance_to(Terrain.LAKE) < 60:
			p += dir * 0.4
		sim.add(Kind.FROG, p, 2.5)
	var pads := world.find_children("NenufarA*", "StaticBody3D", true, false)
	for i in range(0, mini(pads.size(), 12), 3):
		var at: Vector3 = pads[i].global_position
		sim.add(Kind.FROG, Vector2(at.x, at.z), 0, null, at.y + 0.05)
	for school: Array in [[Vector2(16, 10), Kind.TROUT], [Vector2(26, -8), Kind.ORANGE_FISH], [Vector2(30, 22), Kind.TROUT], [Vector2(38, 12), Kind.BLUE_FISH]]:
		var leader := sim.add(school[1], school[0], 12)
		for i in 4:
			sim.add(school[1], school[0], 1.4, leader)

	# Cueva
	var room := Vector2(Cave.BIG_ROOM.x, Cave.BIG_ROOM.z)
	var pool := Vector2(Cave.POOL_ROOM.x, Cave.POOL_ROOM.z)
	sim.add(Kind.BIG_SPIDER, room + Vector2(-1, -1), 4.5)
	for i in 4:
		sim.add(Kind.SMALL_SPIDER, room, 5.5)
	for i in 2:
		sim.add(Kind.SMALL_SPIDER, pool + Vector2(-4, 0), 3)
	for i in 2:
		sim.add(Kind.RAT, Vector2(-18.2, -45), 4)
	for i in 6:
		sim.add(Kind.BAT, room, 4.2, null, Cave.BIG_ROOM.y + 4.6)
	for i in 3:
		sim.add(Kind.BAT, pool, 3, null, Cave.POOL_ROOM.y + 3.4)


func height_at(kind: int, p: Vector3) -> float:
	return Cave.floor_at(p.x, p.z) if _in_cave(kind) else Terrain.surface_at(p.x, p.z)


func allows(kind: int, body: float, from: Vector2, to: Vector2) -> bool:
	if kind >= Kind.TROUT and kind <= Kind.ORANGE_FISH:
		return Terrain.surface_at(to.x, to.y) < -1.6
	if _in_cave(kind):
		var spot := Cave.locate(to.x, to.y)
		return spot.t > 0.8 and absf(spot.u) * spot.half < spot.half - body - 0.7 and Cave.floor_in(spot) > Cave.POOL_SURFACE + 0.05
	if absf(to.x) > 84 or absf(to.y) > 84:
		return false
	if absf(to.x - Cave.MOUTH_X) < 6 and to.y < -27 and to.y > -40:
		return false # la trinchera de la cueva
	var h := Terrain.surface_at(to.x, to.y)
	if h < 0.6:
		return false
	var run := maxf(0.2, to.distance_to(from))
	return run > 3 or absf(h - Terrain.surface_at(from.x, from.y)) < run * 0.8


static func _in_cave(kind: int) -> bool:
	return kind >= Kind.BIG_SPIDER # aranas, murcielagos y ratas son los ultimos de la lista
