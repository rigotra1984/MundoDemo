class_name RouteStep
extends Marker3D
## Un paso del camino que siguen los bots en un circuito. Van en orden dentro del nodo Ruta. Un nodo Atajo1,
## Atajo2... con sus propios pasos sustituye a los que hay entre dos de la ruta (ver RouteShortcut).

## Correr hasta aqui; llegar de un salto; cruzar en la viajera que haya en medio y bajar aqui; esperar a que
## los mazos dejen paso y cruzar corriendo.
enum Move { RUN, JUMP, RIDE, CROSS }

@export var move := Move.RUN
