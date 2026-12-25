class_name RouteShortcut
extends Node3D
## Otro camino para los bots: sus hijos (RouteStep) sustituyen a los pasos de la Ruta que van despues de
## leaves y antes de joins. Cuanto mejor es el bot, mas veces lo toma.

## Nombre del paso de la Ruta tras el que se desvia.
@export var leaves := ""
## Nombre del paso de la Ruta en el que vuelve.
@export var joins := ""
