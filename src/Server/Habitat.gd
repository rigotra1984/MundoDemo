class_name Habitat
## El sitio donde viven unos animales: a que altura esta el suelo, por donde pueden andar y cuales hay. FaunaSim no
## sabe nada del mapa: cada uno trae el suyo.


## Llena la simulacion con FaunaSim.add.
func populate(_sim: FaunaSim, _world: Node3D) -> void: pass


func height_at(_kind: int, _p: Vector3) -> float: return 0.0


## Si un animal puede ir de un punto (x, z) a otro. Los objetos y las vallas ya los mira FaunaSim.
func allows(_kind: int, _body: float, _from: Vector2, _to: Vector2) -> bool: return true
