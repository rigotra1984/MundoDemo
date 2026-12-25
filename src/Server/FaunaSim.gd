class_name FaunaSim
## La vida de los animales. No usan fisica: el suelo se lo dice un Habitat con formulas, y rodean los
## objetos por su radio, asi que cuestan muy poco. Cada especie tiene su rutina y su manera de
## reaccionar. Si caminas despacio (Shift) o te quedas quieto, tardan mas en asustarse.
## Las ranas, los peces, los murcielagos y la arana grande solo saben vivir en el valle.

const Kind := Fauna.Kind
const Act := Fauna.Act

## Un jugador visto por los animales.
class Person:
	var id := 0
	var position: Vector3
	var speed := 0.0

class Species:
	var walk: float
	var run: float
	var sight: float # a que distancia reacciona
	var body: float  # radio del cuerpo
	var turn: float

	func _init(w: float, r: float, s: float, b: float, t: float) -> void:
		walk = w
		run = r
		sight = s
		body = b
		turn = t

class Animal:
	var id := 0
	var kind := 0
	var species: Species
	var position: Vector3
	var home: Vector3
	var target: Vector3
	var velocity: Vector3
	var yaw := 0.0
	var roam := 0.0         # cuanto se aleja de casa
	var act := Act.IDLE
	var until := 0.0        # cuando toca decidir otra cosa
	var rested := 0.0       # no antes de esta hora vuelve a seguir a alguien, saltar, etc.
	var scared := false
	var friend := -1        # jugador al que sigue un perro
	var friend_until := 0.0
	var leader: Animal      # pollito con su gallina, cierva con su ciervo, pez con su banco
	var from: Vector3       # salto de la rana
	var to: Vector3
	var jump_start := 0.0
	var jump_end := 0.0

const TURNS := 3 # cada animal piensa uno de cada 3 ticks, por turnos: asi el trabajo no llega a golpes
const DT := float(TURNS) / Protocol.TICK_RATE
const DODGE := [0.0, 0.5, -0.5, 1.1, -1.1, 1.8, -1.8, 2.6, -2.6]    # desvios que prueba para rodear algo
const CELL := 8.0 # lado de las casillas en que se reparten los obstaculos

static var _table := {
	Kind.HEN: Species.new(0.7, 3.6, 3.2, 0.25, 6), Kind.CHICK: Species.new(0.9, 3.2, 2.6, 0.15, 8),
	Kind.HUSKY: Species.new(1.5, 6.2, 10, 0.45, 5), Kind.SHIBA: Species.new(1.4, 5.8, 8, 0.4, 5),
	Kind.CAT: Species.new(1.0, 5.5, 4.5, 0.3, 7), Kind.STAG: Species.new(1.3, 9, 15, 0.8, 3.5),
	Kind.DOE: Species.new(1.3, 9, 16, 0.7, 3.5), Kind.FOX: Species.new(1.3, 7.5, 11, 0.45, 5),
	Kind.ROOSTER: Species.new(0.9, 4.4, 3.6, 0.3, 7),
	Kind.FROG: Species.new(0.5, 3.4, 4.5, 0.2, 9),
	Kind.TROUT: Species.new(0.9, 5, 4.5, 0.3, 5), Kind.BLUE_FISH: Species.new(0.7, 4.5, 4.5, 0.3, 5),
	Kind.ORANGE_FISH: Species.new(0.8, 4.5, 4.5, 0.3, 5),
	Kind.BIG_SPIDER: Species.new(1.3, 4.2, 9, 0.9, 4), Kind.SMALL_SPIDER: Species.new(0.8, 3.4, 4, 0.3, 8),
	Kind.BAT: Species.new(2.6, 7, 7, 0.3, 4), Kind.RAT: Species.new(0.8, 4.4, 5, 0.25, 8),
}

var _animals: Array[Animal] = []
var _habitat: Habitat
var _obstacles := {} # casilla -> Array de Vector3(x, z, radio)
var _fences: Array[PackedVector2Array] = [] # pocas: se miran todas
var _people: Array[Person] = []
var _now := 0.0
var _turn := 0

# Lo ultimo que midio _nearest: distancia que el animal nota y distancia de verdad.
var _felt := INF
var _real := INF


func _init(world: Node3D, habitat: Habitat) -> void:
	_habitat = habitat
	for prop in world.find_children("*", "StaticBody3D", true, false):
		if prop is Prop and prop.footprint > 0:
			_add_obstacle(prop.global_position, prop.footprint * prop.global_basis.get_scale().x)
		elif prop is Portal:
			_add_obstacle(prop.global_position, Portal.INNER.x / 2 + Portal.PILLAR)
		elif prop is Fence:
			_fences.append(prop.ends())
	habitat.populate(self, world)


# Cada obstaculo se apunta en todas las casillas a las que llega, contando el cuerpo del animal mas gordo.
func _add_obstacle(at: Vector3, radius: float) -> void:
	var reach := radius + 1
	for x in range(floori((at.x - reach) / CELL), floori((at.x + reach) / CELL) + 1):
		for z in range(floori((at.z - reach) / CELL), floori((at.z + reach) / CELL) + 1):
			_obstacles.get_or_add(Vector2i(x, z), []).append(Vector3(at.x, at.z, radius))


## Un animal nuevo, cerca de home (x, z) y sin alejarse mas de roam. Lo llama Habitat.populate.
func add(kind: int, home: Vector2, roam: float, leader: Animal = null, height := NAN) -> Animal:
	var a := _new_animal()
	a.id = _animals.size()
	a.kind = kind
	a.species = _table[kind]
	a.roam = roam
	a.leader = leader
	a.yaw = randf_range(-3, 3)
	a.until = randf_range(0, 4)
	a.home = Vector3(home.x, 0, home.y)
	a.position = a.home
	if roam > 0:
		for i in 30:
			var p := a.home + _offset(roam)
			if _can_stand(a, p):
				a.position = p
				break
	if not is_nan(height):
		a.position.y = height
	else:
		a.position.y = -1.2 if _is_fish(kind) else _habitat.height_at(kind, a.position)
	a.home.y = a.position.y
	a.target = a.position
	_animals.append(a)
	return a


func _new_animal() -> Animal:
	return Animal.new()


# ---------- Simulacion ----------

## Llamar una vez por tick.
func step(people: Array[Person]) -> void:
	_now += Protocol.DT
	_people = people
	_turn = (_turn + 1) % TURNS
	for i in range(_turn, _animals.size(), TURNS):
		var a := _animals[i]
		match a.kind:
			Kind.TROUT, Kind.BLUE_FISH, Kind.ORANGE_FISH: _step_fish(a)
			Kind.BAT: _step_bat(a)
			Kind.FROG: _step_frog(a)
			Kind.HUSKY, Kind.SHIBA: _step_dog(a)
			Kind.CAT: _step_cat(a)
			Kind.BIG_SPIDER: _step_big_spider(a)
			_: # gallinas, pollitos, ciervos, zorros, ratas y aranas pequenas: hacen su vida y huyen si te acercas
				if not _flee(a):
					_routine(a)


func near(p: Vector3, radius: float) -> Array[Animal]:
	var list: Array[Animal] = []
	for a in _animals:
		if a.position.distance_squared_to(p) < radius * radius:
			list.append(a)
	return list


func _flee(a: Animal) -> bool:
	var s := a.species
	var threat := _nearest(a)
	# Se asusta segun lo que nota (te mueves mucho o poco), pero no se calma hasta estar lejos de verdad.
	if not a.scared and _felt < s.sight:
		a.scared = true
	elif a.leader and a.leader.scared and _real < s.sight * 1.6:
		a.scared = true # si uno corre, corre la manada
	elif a.scared and _real > s.sight * 1.7:
		a.scared = false
		a.until = 0
	if not a.scared or not threat:
		return false

	var away := _flat(a.position - threat.position).normalized()
	var home := _flat(a.home - a.position)
	if home.length() > a.roam * 2:
		away = (away + home.normalized() * 0.9).normalized() # no se va del valle: da un rodeo
	_go(a, away.rotated(Vector3.UP, 0.5 * sin(_now * 2 + a.id)), s.run, Act.RUN)
	return true


## La vida tranquila: pasear a un sitio, comer, mirar alrededor y descansar.
func _routine(a: Animal) -> void:
	var s := a.species
	if a.leader: # los que siguen a otro mueven su casa con el
		a.home = a.leader.position
		if _flat(a.position - a.home).length() > a.roam * 2.2 and a.act != Act.WALK:
			a.target = a.home + _offset(a.roam)
			_begin(a, Act.WALK, 8)
	if _now > a.until:
		var roll := randf()
		if roll < 0.42:
			a.target = a.home + _offset(a.roam)
			_begin(a, Act.WALK, 12)
		elif roll < 0.75:
			_begin(a, Act.EAT, randf_range(4, 9))
		elif roll < 0.9:
			_begin(a, Act.LOOK, randf_range(3, 6))
		else:
			_begin(a, Act.IDLE, randf_range(3, 7))
	if a.act == Act.RUN:
		_begin(a, Act.LOOK, randf_range(2, 4)) # recien calmado: mira atras
	if a.act != Act.WALK:
		return
	var to := _flat(a.target - a.position)
	var late := a.leader != null and to.length() > a.roam * 3
	if to.length() < 0.4 or not _go(a, to.normalized(), s.run * 0.6 if late else s.walk, Act.WALK):
		a.until = 0


## El perro se acerca a saludar, ladra, te acompana un rato y vuelve a la aldea.
func _step_dog(a: Animal) -> void:
	var s := a.species
	if a.friend < 0:
		var seen := _nearest(a)
		if seen and _real < s.sight and _now > a.rested:
			a.friend = seen.id
			a.friend_until = _now + randf_range(25, 45)
			_begin(a, Act.ALERT, 1.3)
			_face(a, seen.position - a.position, 1)
		else:
			_routine(a)
		return

	var friend: Person
	for p in _people:
		if p.id == a.friend:
			friend = p
	if not friend or _now > a.friend_until or _flat(friend.position - a.home).length() > 45 or a.position.distance_to(friend.position) > 25:
		a.friend = -1
		a.rested = _now + randf_range(20, 40)
		a.target = a.home
		_begin(a, Act.WALK, 30)
		return
	var to := _flat(friend.position - a.position)
	if a.act == Act.ALERT and _now < a.until:
		_face(a, to, 4)
		return
	var d := to.length()
	var moving := a.act == Act.WALK or a.act == Act.RUN
	if d > (2.1 if moving else 3.0):
		var hurry := d > 4.5 or friend.speed > 4
		if _go(a, to.normalized(), s.run * 1.15 if hurry else s.walk * 1.4, Act.RUN if hurry else Act.WALK):
			return
	_face(a, to, 3)
	if moving or _now > a.until:
		_begin(a, Act.ALERT if randf() < 0.2 else Act.LOOK if randf() < 0.6 else Act.IDLE, randf_range(1.5, 4))


## El gato te observa si vas despacio y sale disparado si corres hacia el.
func _step_cat(a: Animal) -> void:
	var s := a.species
	var p := _nearest(a)
	var d := _real
	if p and p.speed > 4 and d < s.sight:
		a.scared = true
	if a.scared and _flee(a):
		return
	if not p or d >= s.sight or d <= 0.1:
		_routine(a)
		return
	_face(a, p.position - a.position, 3)
	if p.speed < 0.3 and d > 1.3 and _now > a.rested: # te quedaste quieto: se acerca con curiosidad
		if _go(a, _flat(p.position - a.position).normalized(), s.walk, Act.WALK):
			return
	if a.act in [Act.WALK, Act.RUN, Act.EAT] or _now > a.until:
		_begin(a, Act.LOOK, randf_range(2, 5))


## La arana grande sale a tu encuentro y amenaza, pero no pasa de ahi: si la encaras, retrocede.
func _step_big_spider(a: Animal) -> void:
	var s := a.species
	var p := _nearest(a)
	var d := _real
	if not p or d > s.sight or Cave.depth_at(p.position) <= 0:
		_routine(a)
		return
	var to := _flat(p.position - a.position)
	if a.act == Act.ALERT and _now < a.until:
		_face(a, to, 4)
		return
	if d < 2.2 and _go(a, -to.normalized(), s.run, Act.RUN, false):
		_face(a, to, 6)
		return
	if d > 3.4 and _go(a, to.normalized(), s.run * 0.6, Act.WALK):
		return
	_face(a, to, 4)
	if a.act == Act.ALERT and _now > a.until:
		_begin(a, Act.IDLE, randf_range(1.2, 2.5))
	elif a.act == Act.WALK or a.act == Act.RUN or _now > a.until:
		_begin(a, Act.ALERT, 0.75)


## La rana toma el sol y da saltitos. Si te acercas, salta al agua, se esconde y vuelve al rato.
func _step_frog(a: Animal) -> void:
	var s := a.species
	if a.act == Act.JUMP:
		var f := clampf((_now - a.jump_start) / (a.jump_end - a.jump_start), 0, 1)
		a.position = a.from.lerp(a.to, f) + Vector3.UP * (1.6 * f * (1 - f))
		if f < 1:
			return
		_begin(a, Act.IDLE, 0.15 if a.scared else randf_range(4, 12))
		if a.scared and Terrain.surface_at(a.position.x, a.position.z) < -0.8: # ya esta en lo hondo
			a.rested = _now + randf_range(9, 16)
			a.scared = false
			_begin(a, Act.WALK, 999)
		return
	if _now < a.rested: # buceando
		a.position.y = move_toward(a.position.y, maxf(-1.6, Terrain.surface_at(a.position.x, a.position.z) + 0.2), 1.2 * DT)
		return
	if a.act == Act.WALK: # fin del buceo: reaparece en su sitio si no hay nadie
		for q in _people:
			if q.position.distance_to(a.home) < s.sight * 2:
				a.rested = _now + 4
				return
		var back := _flat(a.home - a.position)
		if back.length() > 1.4:
			a.position += back.normalized() * 2.2 * DT
			a.position.y = move_toward(a.position.y, -0.25, DT)
			_face(a, back, s.turn)
			return
		_leap(a, a.home, 0.6)
		return
	_nearest(a)
	if _felt < s.sight:
		a.scared = true
	if _now < a.until and not (a.scared and a.act != Act.IDLE) and _felt >= s.sight:
		return
	if a.scared:
		var lake := Vector3(Terrain.LAKE.x, 0, Terrain.LAKE.y)
		var to := a.position + _flat(lake - a.position).normalized().rotated(Vector3.UP, randf_range(-0.4, 0.4)) * 2.4
		to.y = maxf(Terrain.surface_at(to.x, to.z), -0.3)
		_leap(a, to, 0.55)
	elif a.roam > 0 and randf() < 0.45:
		var hop := a.position + (a.home + _offset(a.roam) - a.position).limit_length(1)
		hop.y = Terrain.surface_at(hop.x, hop.z)
		if hop.y > 0.05 and hop.y < 1.4:
			_leap(a, hop, 0.5)
		else:
			a.until = _now + 1
	else:
		_begin(a, Act.ALERT if randf() < 0.5 else Act.IDLE, randf_range(2, 6)) # ALERT = croar


func _leap(a: Animal, to: Vector3, seconds: float) -> void:
	a.from = a.position
	a.to = to
	a.jump_start = _now
	a.jump_end = _now + seconds
	_face(a, to - a.position, 99)
	a.act = Act.JUMP


## Los peces nadan en banco, se dispersan cuando te acercas y a veces saltan fuera del agua.
func _step_fish(a: Animal) -> void:
	var s := a.species
	if a.act == Act.JUMP:
		a.velocity.y -= 9 * DT
		a.position += a.velocity * DT
		if a.position.y < -0.7:
			a.act = Act.WALK
			a.rested = _now + randf_range(25, 80)
		return
	if a.rested == 0:
		a.rested = _now + randf_range(5, 60)

	var wish: Vector3
	var speed := s.walk
	var threat := _nearest(a)
	a.act = Act.WALK
	if threat and _felt < s.sight:
		wish = a.position - threat.position
		wish.y *= 0.3
		speed = s.run
		a.act = Act.RUN
	else:
		if _now > a.until or not a.leader and a.position.distance_to(a.target) < 1:
			a.until = _now + randf_range(3, 9)
			if a.leader:
				a.target = _offset(a.roam) + Vector3.UP * randf_range(-0.5, 0.5)
			else:
				a.target = a.home + _offset(a.roam)
				a.target.y = randf_range(-2.2, -0.7)
		wish = (a.leader.position + a.target if a.leader else a.target) - a.position
		if a.leader and wish.length() > 2.5:
			speed *= 2
		if _now > a.rested and a.position.y < -0.6:
			wish.y += 3 # sube a la superficie para coger impulso
		elif _now > a.rested and a.velocity.length() > 0.3:
			a.act = Act.JUMP
			a.velocity = _flat(a.velocity).normalized() * 1.8 + Vector3.UP * 4.6
			return
	var ahead := a.position + wish.normalized() * 1.5
	if Terrain.surface_at(ahead.x, ahead.z) > -1.4: # orilla: media vuelta hacia lo hondo
		wish = wish.normalized() + _flat(Vector3(27 - a.position.x, 0, 6 - a.position.z)).normalized() * 2.5
	a.velocity = a.velocity.move_toward(wish.normalized() * speed, s.run * 1.6 * DT)
	a.position += a.velocity * DT
	a.position.y = clampf(a.position.y, minf(Terrain.surface_at(a.position.x, a.position.z) + 0.35, -0.45), -0.45)
	_face(a, a.velocity, s.turn)


## Los murcielagos dan vueltas junto al techo; si entras en su sala, la bandada se revuelve.
func _step_bat(a: Animal) -> void:
	var s := a.species
	_nearest(a)
	if _real < s.sight and _now > a.rested:
		a.until = _now + randf_range(4, 7)
		a.rested = _now + 14
	var wild := _now < a.until and a.rested > 0
	var phase := _now * (2.4 if wild else 0.9) * (1 if a.id % 2 == 0 else -1) + a.id * 1.7
	var r := a.roam * (0.55 + 0.4 * sin(_now * 0.7 + a.id * 2.1))
	var goal := a.home + Vector3(cos(phase) * r, 0, sin(phase) * r)
	var u := Cave.locate(goal.x, goal.z).u
	goal.y = a.home.y + sin(_now * 1.9 + a.id) * 0.6 - (1.5 if wild else 0.0)
	if absf(u) > 0.7:
		goal = goal.lerp(Vector3(a.home.x, goal.y, a.home.z), 0.4)
	a.velocity = a.velocity.lerp((goal - a.position).limit_length(1) * (s.run if wild else s.walk), 6 * DT)
	a.position += a.velocity * DT
	a.act = Act.RUN if wild else Act.WALK
	_face(a, a.velocity, s.turn * 2)


# ---------- Moverse ----------

## Avanza hacia una direccion rodeando obstaculos. Devuelve false si no hay por donde pasar.
func _go(a: Animal, dir: Vector3, speed: float, act: int, turn := true) -> bool:
	var s := a.species
	for angle: float in DODGE:
		var d := dir.rotated(Vector3.UP, angle if a.id % 2 == 0 else -angle)
		if not _can_stand(a, a.position + d * (s.body + 0.35 + speed * 0.12)):
			continue
		_advance(a, d, speed, act, turn)
		return true
	return false


func _advance(a: Animal, d: Vector3, speed: float, act: int, turn := true) -> void:
	if turn:
		_face(a, d, a.species.turn)
		# Avanza hacia donde mira, y frena si aun esta girando: asi describe curvas y no patina.
		var facing := Vector3(-sin(a.yaw), 0, -cos(a.yaw))
		var next := a.position + facing * (speed * clampf(facing.dot(d), 0.15, 1) * DT)
		a.position = next if _can_stand(a, next) else a.position + d * (speed * 0.5 * DT)
	else:
		a.position += d * (speed * DT)
	a.position.y = _habitat.height_at(a.kind, a.position)
	a.act = act as Act


func _can_stand(a: Animal, p: Vector3) -> bool:
	var body := a.species.body
	var flat := Vector2(p.x, p.z)
	var now := Vector2(a.position.x, a.position.z)
	for o: Vector3 in _obstacles.get(Vector2i(floori(p.x / CELL), floori(p.z / CELL)), []):
		var center := Vector2(o.x, o.y)
		var d := flat.distance_squared_to(center)
		# Si ya estaba dentro (aparecio pegado a una pared), se le deja salir.
		if d < (o.z + body) * (o.z + body) and d <= now.distance_squared_to(center):
			return false
	return not fenced(now, flat, body) and _habitat.allows(a.kind, body, now, flat)


## Si hay una valla entre dos puntos, o si el segundo se acerca demasiado a una.
func fenced(from: Vector2, to: Vector2, body := 0.0) -> bool:
	for f in _fences:
		if Geometry2D.segment_intersects_segment(from, to, f[0], f[1]) != null:
			return true
		var d := to.distance_to(Geometry2D.get_closest_point_to_segment(to, f[0], f[1]))
		if body > 0 and d < body + Fence.THICK and d <= from.distance_to(Geometry2D.get_closest_point_to_segment(from, f[0], f[1])):
			return true
	return false


func _is_fish(kind: int) -> bool:
	return kind >= Kind.TROUT and kind <= Kind.ORANGE_FISH


func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0, v.z)


func _face(a: Animal, dir: Vector3, turn: float) -> void:
	if _flat(dir).length_squared() > 0.0001:
		a.yaw = rotate_toward(a.yaw, atan2(-dir.x, -dir.z), turn * DT)


func _begin(a: Animal, act: int, seconds: float) -> void:
	a.act = act as Act
	a.until = _now + seconds


## El jugador mas cercano. Deja en _felt la distancia que el animal nota: quieto o despacio pareces mas lejos.
func _nearest(a: Animal) -> Person:
	var best: Person = null
	_felt = INF
	_real = INF
	for p in _people:
		var d := p.position.distance_to(a.position)
		var f := d * (2.2 if p.speed < 0.3 else 1.7 if p.speed < 3.2 else 1.0)
		if f < _felt:
			_felt = f
			best = p
		_real = minf(_real, d)
	return best


func _offset(r: float) -> Vector3:
	return Vector3(sqrt(randf()) * r, 0, 0).rotated(Vector3.UP, randf_range(0, TAU))
