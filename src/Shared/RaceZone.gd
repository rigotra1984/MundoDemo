class_name RaceZone
extends Marker3D
## Un punto por el que hay que pasar en un circuito: un cilindro de pie, con la base en el nodo.
## Un hijo llamado Reaparecer dice donde se vuelve si caes despues; sin el, se vuelve al propio punto.

## Lo que se lee en pantalla mientras es el siguiente.
@export var hint := ""
@export var radius := 1.5
@export var height := 3.0


## Los pies cuentan un poco por debajo de la base, por si el suelo no esta clavado a su altura.
func contains(feet: Vector3) -> bool:
	var p := feet - global_position
	return p.y > -0.3 and p.y < height and Vector2(p.x, p.z).length() < radius


func respawn() -> Transform3D:
	var spot: Node3D = get_node_or_null("Reaparecer")
	return spot.global_transform if spot else global_transform
