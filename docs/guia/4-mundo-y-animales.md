# 4. Mundo y animales

[3. Red y movimiento](3-red-y-movimiento.md) · [Índice](README.md) · Siguiente: [5. Cliente](5-cliente.md)

## De qué está hecho el mapa

`escenas/Mundo.tscn` mezcla dos cosas: superficies calculadas con **fórmulas** y objetos **colocados a mano**.

```mermaid
flowchart TD
    M["Mundo.tscn"] --> F["Calculado por código"]
    M --> H["Colocado a mano"]
    M --> R["Marcas y luz"]
    F --> T["Terreno (Terrain.gd)"]
    F --> K["Cueva (Cave.gd)"]
    F --> W["Lago y Laguna (WaterVolume.gd)"]
    H --> P["Aldea, Bosque, Orilla, Isla, Mirador,<br/>Muelle, Práctica, Saltos, Carrera, Portales, Horizonte"]
    R --> S["PuntoDeAparicion: donde naces"]
    R --> E["EscenarioDePersonaje: fondo del creador"]
    R --> L["Sol y Ambiente"]
```

El servidor carga el mismo mapa, pero solo crea colisiones (`Platform.draws` es falso). **Cliente y servidor deben tener el mismo mapa**; si no, chocarás con cosas invisibles y habrá correcciones.

No cambies el nombre de los nodos `PuntoDeAparicion`, `EscenarioDePersonaje`, `Ambiente`, `Sol` y `Horizonte`: el código los busca así. También busca los que empiezan por `Nube` (se mueven), `NenufarA` (llevan ranas) y `Roca` (suenan a piedra al pisarlos).

## Orientarse

El mapa mide 200 × 200 m con el centro en (0, 0). **X** crece hacia el este, **Z** hacia el sur e **Y** hacia arriba. El agua del lago está a altura 0.

| Lugar | X, Z |
|---|---|
| Aldea | -36, 14 |
| Zona de práctica | -41, 17,5 |
| Lago (centro) | 36, 4 |
| Isla | 46, 0 |
| Salida de la carrera | -24, 9 |
| Portal del gran circuito | -21, -56 |
| Portal de la Arena del Lago | 46, -4 |
| Portal de la Guerra de Banderas | 5, 60 |
| Portal del Gran Gallinero | -58, 20 |
| Portal de Dominio | 55, -58 |
| Portal de la Copa del Valle | -42, -11 |
| Portal del Asalto a la Cueva | -46, -64 (al fondo de la cueva, tras el cofre) |
| Colina del mirador | -22, -52 |
| Boca de la cueva | -17, -38 |
| Sala grande de la cueva | -23, -55 |

Están como constantes al principio de `Terrain.gd` y `Cave.gd`.

## Terreno

`Terrain.height_at(x, z)` devuelve la altura del suelo. Es una suma: ondulación suave, más aldea llana, más colina, menos lago, más isla, más montañas en el borde.

| Función | Úsala para |
|---|---|
| `height_at` | La fórmula. Es cara; solo se usa para construir la malla |
| `surface_at` | La altura exacta que se pisa. Es barata: **usa esta** |
| `ground_at` | Saber si es hierba, tierra, arena o piedra |

Si cambias la fórmula, los objetos ya colocados **no** suben ni bajan solos.

## Agua, cueva y objetos

- **Agua** (`WaterVolume.gd`): el nodo está en la superficie y `size` dice cuánto ocupa. `WaterVolume.depth_at(punto)` da los metros de agua por encima; un valor negativo significa fuera.
- **Cueva** (`Cave.gd`): un tubo que pasa por una lista de estaciones (`STATIONS`), cada una con posición, suelo, anchura y altura. El hueco de la entrada lo deja `Terrain`.
- **Objetos** (`Prop.gd`): un modelo más una colisión que se crea sola.

| `collision` | Forma | Para |
|---|---|---|
| `NONE` | Ninguna | Antorchas, plantas |
| `TRUNK` | Cilindro de radio `trunk_radius` | Árboles: chocas con el tronco, no con las hojas |
| `BOX` | Caja | Barriles, cajas |
| `MESH` | La forma exacta | Casas y rocas. Es la más cara |

Con `red`, los tejados y telas azules de un `Prop` se ven rojos: es el shader `tenir.gdshader`, así que no hace falta otro modelo.

## Los circuitos

Hay dos: el nodo `Carrera` del valle y `escenas/mapas/CircuitoGrande.tscn`, en su propio mapa. Los dos son un `RaceTrack` y todo se lee de sus hijos:

| Nodo | Qué es |
|---|---|
| `Salida`, `Punto1`, `Punto2`..., `Meta` | `RaceZone`: cilindros por los que hay que pasar en orden. `hint` es lo que se lee en pantalla |
| `Reaparecer`, dentro de un punto | Dónde se vuelve si no puede ser en el propio punto, como en la balsa |
| `Cartel` | Dónde va el cartel de récords |
| `Balsa`, `Tronco`, `Mazo` | `Obstacle`, con recorrido, periodo y desfase |
| `Fuego`, `Chorro`, `Laser`, `Canon`, `Pez` | `Hazard`: trampas que hacen tropezar. El camino va por su eje X y `kind` dice cuál es |
| `Plataforma`, `Pasarela`, `Rampa...` | `Deck`: tarimas de tablas. Sus patas son solo un dibujo |

| `Ruta` | Por dónde van los bots: una lista de `RouteStep` en orden |
| `RouteShortcut` | Pasos de un atajo. `leaves` y `joins` son los pasos de `Ruta` donde se separa y se une |

Cada `RouteStep` dice cómo se llega a él: `RUN` corriendo, `JUMP` de un salto, `RIDE` en una balsa o `CROSS` esperando a que el mazo deje pasar.

Entre el recorrido de la balsa y cualquier borde debe quedar **1 m**: el personaje mide 76 cm de ancho y así nadie queda atrapado.

## La arena

`escenas/mapas/ArenaDelLago.tscn` tiene un nodo `Arena`, que construye la plataforma por código: un hexágono central y dos anillos, de 6 y 12 trozos. Dentro lleva `Grada`, donde esperan los que caen.

Cada trozo es un `Slab`, un `Obstacle` que tiembla segundo y medio y se hunde. El anillo de fuera cae entre los segundos 20 y 35, el de dentro entre el 38 y el 51, y el centro en el 57. El orden cambia en cada ronda. Los radios se cambian en el inspector; los tiempos, en `Arena._ready`.

Detrás de la arena está `Tribuna`, una tarima con el `Podio` de la Copa. `Podium` construye los tres escalones y el trofeo, y dice dónde va cada uno (`spot`). Solo se usa al acabar una Copa.

## El campo de banderas

`escenas/mapas/Banderas.tscn` es un `FlagField`. Las bases están en X = ±58, el río en medio y todo es simétrico: **si mueves algo de un lado, mueve su pareja**.

| Nodo | Qué es |
|---|---|
| `Azul`, `Rojo` | Dónde está cada bandera y dónde se puntúa |
| `SalidaAzul`, `SalidaRoja` | Dónde aparece cada equipo, y hacia dónde mira |
| `Rutas/Puente`, `Cueva`, `AguaSur`, `AguaNorte` | Por dónde cruzan los bots: `Paso1`, `Paso2`... de azul a rojo |
| `Rio` | El agua. Una bandera caída flota en ella |
| `Terreno` | `Block`: bloques y rampas de hierba, tierra, piedra o arena |

En un `Block`, el origen es el centro de la cara de arriba; `drop` baja el lado +X y lo convierte en rampa, y sin `solid` es solo pintura, como los caminos. `tunnel_z` dice desde qué Z se considera cueva.

Con lo que hay, cruzar de base a base cuesta 17 segundos por el puente y entre un 20 y un 25 % más por las otras rutas. `--pruebas-banderas` lo mide: ejecútalo si tocas el terreno.

## La granja del gallinero

`escenas/mapas/Gallinero.tscn` es un `HenYard`: un prado vallado de 56 × 34 m, simétrico, con el corral azul al oeste y el rojo al este. **Si mueves algo de un lado, mueve su pareja.** Las medidas de los corrales y de su boca están en el inspector del nodo raíz: si mueves sus vallas, cámbialas también.

- **`Fence`** es una valla recta de `length` metros. Una persona la salta; un animal no la cruza, y como no usa la física, de eso se ocupa `FaunaSim.fenced`.
- **Los animales** no salen de `limit`. Los obstáculos sirven para acorralar: `--pruebas-gallinero` mide que ninguna gallina se atasque más de 5 segundos y que una persona sola meta tres en menos de 40. Ejecútalo si tocas el mapa.

## Las ruinas de Dominio

`escenas/mapas/Ruinas.tscn` es un `DominionField`: islas de piedra sobre el mar, con las bases en X = ±68. Es simétrico **por giro**: lo que está en (x, z) tiene su pareja en (-x, -z), girada media vuelta. Si mueves algo de un lado, mueve su pareja.

| Nodo | Qué es |
|---|---|
| `ZonaAzul`, `ZonaCentro`, `ZonaRoja` | `ControlZone`: el radio se cambia en el inspector |
| `SalidaAzul`, `SalidaRoja` | Dónde aparece cada equipo, y hacia dónde mira |
| `Suelo` | Los `Block` por los que se anda. **De aquí sale el camino de los bots:** dos que se tocan quedan unidos, sin rutas que colocar. Solo sirven rectos o girados 90° |

Con lo que hay se tarda unos 7 segundos en llegar a tu zona, 9 al centro y 16 a la rival, y cada zona tiene al menos tres entradas. `--pruebas-dominio --parte=rutas` lo mide; si tocas el mapa, ejecuta también `./scripts/dominio.sh`.

## La cueva profunda

`escenas/mapas/CuevaProfunda.tscn` es un `CaveField`. Se avanza hacia -Z y **todo el suelo está a la misma altura**: las arañas no usan la física y no saben subir. No es `Cave.gd`, que solo sirve para la cueva del valle.

| Nodo | Qué es |
|---|---|
| `Salida`, `Control1`, `Control2` | Donde se aparece en cada tramo |
| `Trampas` | Un `RaceTrack` con su tronco, su columpio, sus mazos, un fuego y un rayo. El columpio es una balsa con `hang`: los metros de cuerda hasta el techo. Los bots lo cruzan por su `Ruta` |
| `Nido1`, `Nido2` | Salas con arañas. Hasta que no se vacían, no se puede seguir |
| `Centro`, `Sala1` a `Sala4` | La sala de la araña grande: el pozo, el anillo y las columnas, hechos por código |
| `Peligro...` | Suelo normal en el que no se deja ningún cristal: habría que quedarse ahí tres segundos |
| `Cofre`, `Grada` | El final, y donde esperan los que han caído |

En la última fase, los trozos del suelo son los `Slab` de la arena. `--pruebas-cueva` comprueba las reglas y juega partidas de bots: ejecútalo si tocas el mapa.

## El fondo del agua

`SeaRocks` pone rocas con colisión en el fondo de una zona. Salen de una semilla, así que son las mismas en el cliente y en el servidor. Las algas, los guijarros y los peces de adorno son solo del cliente: [capítulo 5](5-cliente.md#hierba-algas-y-peces).

## La zona de práctica

El nodo `Practica` de `Mundo.tscn` es una `PracticeZone`: un círculo de radio `radius` donde se puede pelear sin apuntarse. Su hijo `Muneco` dice dónde va el bot quieto y hacia dónde mira. Si lo sacan de su sitio, vuelve en segundo y medio. De los golpes se ocupa `Practice`, en el servidor. Como el movimiento la consulta, moverla obliga a subir `Protocol.VERSION`.

## Los portales

`escenas/props/Portal.tscn` es un arco con una membrana. El arco choca; la membrana no. En el inspector se rellenan el modo, el título, el color, el mapa y lo que sale en la pantalla de carga. Su frente es **-Z**: por ahí se sale de un salto al volver, así que deja libres unos 5 m delante.

- El servidor decide si lo has cruzado, por tu posición. Para que vuelva a abrirse hay que apartarse 3,5 m.
- A menos de 9 m queda descubierto y se apunta en tu personaje.
- En `needs` se escriben los `id` de los portales que hay que haber **terminado** antes. Mientras falte alguno, está apagado, y de cerca dice cuáles. Solo lo usa el de la Copa.
- `PortalView` añade en el cliente la luz, las motas, el zumbido y el nombre. A más de 28 m se apagan.
- `Poste.tscn` es la señal de los cruces: lleva el dibujo del modo, sin nombre ni distancia.

## Animales

El servidor decide dónde está y **qué hace** cada animal; el cliente lo dibuja.

```mermaid
flowchart LR
    FS["FaunaSim (servidor)<br/>rutinas y reacciones"] -- "id, especie, acción, posición, giro<br/>10 veces por segundo, a menos de 80 m" --> AV["AnimalVisual (cliente)<br/>modelo, clip y voz"]
```

Casi todos siguen este ciclo:

```mermaid
stateDiagram-v2
    state "Rutina: pasear, comer, mirar" as Rutina
    state "Huye corriendo" as Huye
    state "Se para y mira atrás" as Calma
    [*] --> Rutina
    Rutina --> Huye: te acercas demasiado
    Rutina --> Huye: huye su líder
    Huye --> Calma: ya estás lejos
    Calma --> Rutina
```

Algunas especies tienen su propia función: perros (`_step_dog`), gatos, ranas, peces, murciélagos y la araña grande. El reparto está en `FaunaSim.step`.

**Sigilo:** el animal no usa la distancia real sino la que *nota*. Quieto pareces 2,2 veces más lejos; despacio, 1,7 (`_nearest`).

**Fuera del valle:** `FaunaSim` no sabe dónde vive. Un `Habitat` le dice la altura del suelo, qué se puede pisar y qué animales hay: `ValleyHabitat` es el del valle. `EnemySim`, el de las arañas de la cueva profunda, es otra cosa: elige a quién perseguir, **avisa al menos medio segundo antes** de atacar y se le puede empujar. Comparte con la fauna el modelo y la forma de viajar. `HenFlock` extiende `FaunaSim` para el gallinero: las gallinas huyen de la media de quienes las asustan, tiran unas de otras y resbalan por las vallas.

**Por qué son baratos:** no usan la física de Godot. Andan sobre las fórmulas y esquivan los objetos como si fueran círculos. Además cada uno piensa solo 1 de cada 3 ticks, y si no hay jugadores se detienen todos.

| Quiero cambiar | Dónde |
|---|---|
| Cuántos hay y dónde | `ValleyHabitat.populate` |
| Velocidad, vista, tamaño del cuerpo | `FaunaSim._table` |
| Cómo se comporta | Los `_step_...` de `FaunaSim` |
| Las arañas que atacan | Las constantes de `EnemySim` |
| Modelo, tamaño, voz | `AnimalVisual.LOOKS` |
| Qué animación usa | `AnimalVisual.CLIPS` |

> **Cuidado con el orden de `Fauna.Kind`.** El código usa rangos: de `TROUT` a `ORANGE_FISH` son peces, de `FROG` a `ORANGE_FISH` salpican, y **de `BIG_SPIDER` en adelante viven en una cueva**. Desde `CAVE_SPIDER` son enemigos. Un animal terrestre nuevo va antes de `FROG`, nunca al final.

El identificador y la cantidad viajan en un byte, así que el máximo es **255 animales**. Hoy hay 83.
