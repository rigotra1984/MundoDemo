# 6. Recetas

[5. Cliente](5-cliente.md) · [Índice](README.md)

Las recetas de gesto, animal y mensaje de red se probaron aplicándolas a una copia del juego, con bots y 150 ms de latencia simulada.

## Antes de cambiar nada

```mermaid
flowchart LR
    A["Rama nueva en git"] --> B["Un cambio pequeño"] --> C["./scripts/probar.sh"] --> D["Míralo jugando"] --> E["Commit"]
    C -- "falla" --> B
```

- Reinicia **servidor y cliente** si tocas `src/Shared` o el mapa.
- Prueba offline y online; con mando, si añades controles.
- Mira que *Correcciones* siga casi en cero.

## ¿Dónde toco?

| Quiero cambiar | Archivo | ¿Subir `Protocol.VERSION`? |
|---|---|---|
| Velocidad, salto, gravedad | `Shared/PlayerMotor.gd` | Sí, si hay jugadores con otra versión |
| Teclas y botones | `Client/Controls.gd` | No |
| Colores y clases | `Shared/CharacterOptions.gd` | Sí |
| Habilidades de clase | `Shared/Abilities.gd` | Sí |
| Gestos | `Shared/Emotes.gd` y otros tres | Sí |
| Premios | `Shared/Awards.gd` | Sí |
| Animales | `Server/FaunaSim.gd` y `ValleyHabitat.gd` | Solo si cambias `Fauna.Kind` |
| Objetos del mapa | `escenas/Mundo.tscn` | Sí, si tienen colisión |
| Forma del terreno | `Shared/Terrain.gd` | Sí |
| Textos y botones | `Client/UI/` | No |
| Colores de la interfaz | `Client/UI/Ui.gd` | No |
| Cámara | `Client/FollowCamera.gd` | No |
| Alcance y ritmo de la red | `Shared/Protocol.gd` | Sí |

Si aún juegas solo con tu copia, `VERSION` da igual. Importa cuando otra persona, o tu PS4, tiene un juego anterior.

## Cambiar la sensación del juego

En `src/Shared/PlayerMotor.gd`, arriba:

```gdscript
const RUN_SPEED := 7.0    # prueba 12
const JUMP_SPEED := 8.4   # prueba 14
```

La altura del salto es `JUMP_SPEED² / (2 × GRAVITY)`: con 8,4 son 1,6 m; con 14, unos 4,5 m. Si corres mucho más rápido, ajusta también la velocidad del clip `Anim.RUN` en `CharacterVisual.CLIPS` o los pies patinarán.

## Cambiar los empujones

En `src/Shared/PlayerMotor.gd`, bajo *Empujar y esquivar*:

```gdscript
const SHOVE_FAR := Vector2(6.0, 13.0)  # velocidad del empujado: de un toque y a tope
const PUSH_EVERY := 60                 # ticks entre empujones
const DODGE_EVERY := 180
```

El alcance y el ángulo están en `src/Server/Combat.gd` (`REACH`, `CONE`) y los niveles de los bots, en `FightBrain.LEVELS`. Los tiempos en ticks viajan en un byte: 255 como mucho. Sube `Protocol.VERSION`.

## Cambiar una habilidad

Todos los números están en `src/Shared/Abilities.gd`: la recarga (`wait`) y la duración (`ticks`) de cada una en la tabla, y debajo lo propio de cada habilidad. `ticks` viaja en un byte: 255 como mucho. Sube `Protocol.VERSION` y comprueba el equilibrio:

```
./scripts/torneo.sh          # 200 rondas por pareja, bots normales
./scripts/torneo.sh 200 2    # con bots difíciles
```

Ninguna clase debe ganar más del 60 % ni menos del 40 %. Con 200 rondas por pareja, el total de una clase baila unos 2 puntos entre una ejecución y otra. Son bots, y de uno contra uno: el torneo ve los desequilibrios grandes, no de qué abusará la gente.

**Una habilidad nueva** se añade en este orden:

1. `Abilities`: su `Type`, su fila en la tabla y sus números.
2. `PlayerMotor`: qué te hace a ti (`_start_ability`, `_ability_step`) y su animación, al final de `Anim`.
3. `Combat`: a quién alcanza (`add`, `_reaches`, `_apply`).
4. `FightBrain`: cuándo la usa un bot (`_attacks` o `_counter`).
5. `CharacterVisual` (`MOVES` y `_ability_effect`) y el dibujo de `AbilityIcon`.

## Cambiar una tecla

En `src/Client/Controls.gd`, dentro de `register`:

```gdscript
_keys("dive", [KEY_X, KEY_C])   # cambia o añade teclas
_pad("dive", JOY_BUTTON_B)      # botón del mando
```

Actualiza también la ayuda en pantalla (`HELP_KEYS` y `HELP_PAD`, en `UI/Hud.gd`) y las tablas del README.

## Añadir un color

En `src/Shared/CharacterOptions.gd`, añade `Color("rrggbb")` **al final** de `SKINS`, `HAIRS` o `CLOTHS`. El creador y el vestuario lo muestran solos.

**Los colores de ropa nuevos** son premios: del noveno en adelante (`FREE_CLOTHS`), el creador no los ofrece. Dale a cada uno su [premio](#añadir-un-premio): sin él, no sale en ningún sitio.

Los personajes guardan el número de la lista, no el color. Si insertas uno en medio o cambias el orden, cambiarán de aspecto los ya creados. Con las clases (`CLASSES`) pasa lo mismo.

Una **clase** nueva necesita un modelo con el mismo esqueleto, los mismos clips y la misma paleta que los de KayKit Adventurers. Con otro modelo no basta una línea.

## Poner un objeto en el mapa

1. Abre `escenas/Mundo.tscn`.
2. Arrastra una escena de `escenas/props` al nodo de su zona (Aldea, Bosque...).
3. Muévela hasta el suelo, guarda y reinicia el servidor.

**Objeto nuevo:** copia el modelo a `assets/escenario`, duplica en el editor una escena parecida (por ejemplo `Barril.tscn`), y cambia `model`, `model_scale` y `collision` en el inspector. Las opciones de colisión están en el [capítulo 4](4-mundo-y-animales.md#agua-cueva-y-objetos). Anota la licencia del modelo junto a las demás.

## Poner hierba o peces en un mapa

Añade el nombre de su escena a `Greenery.MAPS`, con el rectángulo de tierra (`land`), el de agua (`sea`) o los dos, y a `Shoals.MAPS` si quieres peces. Para rocas en el fondo, pon un nodo `SeaRocks` en la escena: chocan, así que sube `Protocol.VERSION`.

## Cambiar el circuito

En `escenas/Mundo.tscn`, dentro de `Carrera`:

- **Dificultad:** `period` de `Balsa`, `Tronco` y `Mazo` son los segundos de cada vuelta. La fuerza de los golpes está arriba en `Obstacle.gd` (`BAR_PUSH`, `HEAD_PUSH`).
- **Otra trampa:** duplica un `Fuego`, `Chorro`, `Laser`, `Canon` o `Pez`, o añade un nodo `Hazard`. Gíralo para que el camino vaya por su eje X, y ajusta `area`, `period`, `shift` y `burns`, la parte del tiempo que está encendido. Deja sitio para esperar delante: si no, los bots se amontonan. Después sube `Protocol.VERSION`.
- **Otro punto:** duplica un `Punto`, ponle el número siguiente y escribe su `hint`. Los números deben ser seguidos.
- **Otro obstáculo:** duplica uno. Con `shift` lo desfasas del original.

Sube `Protocol.VERSION`. Si cambia el recorrido, mueve también los pasos del nodo `Ruta`: por ahí van los bots, y el que lo prueba. Los récords antiguos se conservan; si ya no son justos, cambia el `id` del circuito.

## Añadir un circuito

No hace falta código. Lo más corto es partir de `escenas/mapas/CircuitoGrande.tscn`:

1. Duplica la escena, ábrela y cambia en su `RaceTrack` el `id` (con él se guardan los récords), el `title` y el `goal`.
2. Coloca las tarimas, los obstáculos y las zonas `Salida`, `Punto1`, `Punto2`... y `Meta`.
3. Pon en `Ruta` un `RouteStep` en cada sitio donde haya que pisar, en orden, con su `move`. Un salto con carrerilla llega a unos 5 m en llano; deja margen.
4. Si hay un atajo, un `RouteShortcut` con sus pasos, y en `leaves` y `joins` los nombres de los pasos de `Ruta` donde empieza y termina.
5. Debajo de todo pon agua (`WaterVolume`) y rampas para volver a subir.
6. Enlázalo con un [portal](#añadir-un-portal).

Pruébalo offline contra bots difíciles. Si uno se queda siempre en el mismo sitio, ahí falla un paso o el salto es demasiado largo.

## Añadir un portal

1. Arrastra `escenas/props/Portal.tscn` al nodo `Portales` de `Mundo.tscn`. El frente, -Z, tiene que dar a un sitio llano: por ahí se vuelve.
2. Rellena en el inspector `id` (no lo cambies después: con él se guarda como descubierto), `title`, `color`, `map` y el grupo *Pantalla de carga*.
3. `mode` es el tipo de partida. `carrera`, `arena`, `banderas`, `gallinero`, `dominio`, `cueva` y `copa` ya existen; uno nuevo es una clase que extiende `Match` (o `TeamMatch`, si es por equipos), apuntada en `MatchMaker.MODES`.
4. Si no debe abrirse desde el principio, pon en `needs` los `id` de los portales que hay que terminar antes. Para probarlo sin jugarlos, `--abierto`.
5. Pon algún `Poste.tscn` en los cruces, del mismo color. Fuera de la salida de la carrera: tiene colisión, y los bots que salgan detrás se quedan ahí.
6. Sube `Protocol.VERSION` y reinicia el servidor.

## Cambiar la guerra de banderas

- **Capturas y minutos:** `TO_WIN` y `MINUTES`, en `FlagField.gd`. Para probar sin tocar nada, `--capturas=1 --minutos=2`.
- **Distancias y esperas** (coger, volver sola, cuánta fuerza hace soltarla): arriba en `FlagMode.gd`. Reaparecer y la protección al volver son iguales en todos los modos por equipos: arriba en `TeamMatch.gd`.
- **Cuánto frena llevarla:** `LOADED_SPEED`, en `PlayerMotor.gd`. Sube `Protocol.VERSION`.
- **Los bots:** quién ataca, defiende o escolta lo reparte `FlagMode._assign`; qué hace cada papel está en `FlagBrain._goal`.
- **Otro aviso de equipo:** una entrada en `Call` y otra en `CALL_NAMES`, al final de las dos. Sube `Protocol.VERSION`.
- **El terreno:** mira [el campo de banderas](4-mundo-y-animales.md#el-campo-de-banderas).

Después ejecuta `godot --headless --path . -- --pruebas-banderas --data=<carpeta temporal>`: ninguna línea debe decir `MAL`.

## Cambiar el gallinero

- **Minutos, número de gallinas, lo que vale el gallo y la distancia para cogerlas:** arriba en `HenYard.gd`. Para probar sin tocar nada, `--minutos=1`.
- **Sustos:** arriba en `HenFlock.gd`: a cuántos metros huyen, cuánto tardan en calmarse y cuánto tiran unas de otras.
- **Lo que aguanta el gallo en brazos y el minuto extra:** arriba en `HenMode.gd`.
- **Los bots:** quién arrea, roba o defiende lo reparte `HenMode`; qué hace cada papel está en `HenBrain`.
- **El terreno:** mira [la granja](4-mundo-y-animales.md#la-granja-del-gallinero).

Después ejecuta `godot --headless --path . -- --pruebas-gallinero --data=<carpeta temporal>`: ninguna línea debe decir `MAL`.

## Cambiar Dominio

- **Puntos y minutos:** `TO_WIN` y `MINUTES`, en `DominionField.gd`. Para probar sin tocar nada, `--puntos=50 --minutos=2`.
- **Lo que cuesta capturar:** `HOLD`, en `ControlZone.gd`. Sube `Protocol.VERSION`: el cliente hace la misma cuenta.
- **Los bots:** a qué zona va cada uno lo reparte `DominionMode._assign_team`, y lo que vale cada zona, `_value`; cómo se mueven y pelean está en `DominionBrain`.
- **El terreno:** mira [las ruinas](4-mundo-y-animales.md#las-ruinas-de-dominio).

Después ejecuta `godot --headless --path . -- --pruebas-dominio --data=<carpeta temporal>`: ninguna línea debe decir `MAL`. Y `./scripts/dominio.sh`, que juega 100 partidas y avisa si un lado gana de más.

## Cambiar el Asalto a la Cueva

- **Recuperaciones en solitario, segundos en el cristal y minutos:** arriba en `CaveField.gd`.
- **Las arañas:** velocidad, avisos, fuerza y descansos, arriba en `EnemySim.gd`, en ticks (60 por segundo). Ningún aviso debe bajar de 30: con latencia no daría tiempo a esquivar.
- **La araña grande:** los números que cambian con la fase son listas de tres (`QUEEN_SPEED`, `QUEEN_WARN`, `QUEEN_DAZED`...). `STOMP_ODDS` es lo a menudo que da un pisotón y `RAIN_EVERY`, cada cuánto llueven telas. Cuánto cuesta moverla según los que sigan en pie está en `_standing`. Hazla más fácil subiendo `QUEEN_DAZED`.
- **Los compañeros:** `CaveBrain.gd`.
- **El terreno:** mira [la cueva profunda](4-mundo-y-animales.md#la-cueva-profunda).

Después ejecuta `godot --headless --path . -- --pruebas-cueva --data=<carpeta temporal>`: ninguna línea debe decir `MAL`. Con `--parte=partidas --gente=1 --partidas=10` juega diez en solitario y dice cuántas ganan los bots.

## Cambiar la Copa

- **Rondas:** la tabla `ROUNDS` de `CupPlan.gd`: la puerta en la que se juega cada una, cuántos pasan y, si es por equipos, qué puestos van de azul. Sube `Protocol.VERSION`.
- **Otro modo en una ronda:** tiene que saber dar su clasificación. Rellena `ranking()`, `swap` (con `_on_swapped`) y los avisos para quien mira (`show_to`), como hacen `RaceMode`, `ArenaMode` y `TeamMatch`.
- **Descansos, podio y plazo de la revancha:** arriba en `Cup.gd`.
- **Qué hay que terminar para que se abra:** `needs`, en el nodo `PortalCopa` de `Mundo.tscn`.

Después ejecuta `godot --headless --path . -- --pruebas-copa --data=<carpeta temporal>`: ninguna línea debe decir `MAL`. Para jugarla sin haber abierto el portal, arranca el juego con `-- --abierto --minutos=1` y entra offline.

## Hacer una pantalla de carga

1. Duplica `escenas/cargas/Circuito.tscn`: es una escena normal con personajes, decorado, luz y un nodo `Camara`.
2. Colócalo todo a tu gusto y deja libre el tercio de abajo, donde va el texto. `instant` elige el segundo en que se congelan balsas y mazos; en una arena, con `bout` a 1, también qué suelo se ha hundido.
3. Escribe en `output` el archivo, dentro de `assets/cargas`, y ejecuta la escena con **F6**. Guarda la imagen a 1920 × 1080.
4. Elige esa imagen en el campo `image` del portal.

## Añadir un sonido

- **Más variedad:** añade `assets/sonidos/paso_hierba_7.wav`. Los números deben ser seguidos.
- **Uno nuevo:** añade `campana_1.wav` y llama a `Sfx.play("campana", global_position)`. Tiene que ser `.wav`.

Anota la licencia en `LICENCIAS_sonidos.txt`.

## Añadir un premio

Si usa algo que ya se cuenta, es **una línea** al final de `ALL`, en `src/Shared/Awards.gd`:

```gdscript
{id = "veterano", type = Type.TITLE, name = "Veterano", fact = "carrera_ganada", amount = 10, goal = "Gana 10 carreras"},
```

- **`id`** se guarda en disco: no lo cambies nunca.
- **`fact`** es uno de `FACTS`. Con `at_once = true`, `amount` tiene que hacerse en una sola partida.
- **`look`** es la posición del color, la capa o el gesto en su lista (`CharacterOptions.CLOTHS`, `CAPES` o `Emotes.ALL`). Un título no lo lleva.
- **Un hecho nuevo:** añádelo a `FACTS` y cuéntalo en `_deeds` del modo. El modo dice lo que ha pasado, no qué premio toca.
- **Una capa nueva:** una entrada al final de `CAPES`. Con otro dibujo, además, su caso en `shaders/capa.gdshader`.

No quites algo que ya era de todos para convertirlo en premio. Sube `Protocol.VERSION` y ejecuta `godot --headless --path . -- --pruebas-premios --data=<carpeta temporal>`.

## Añadir un gesto

Ejemplo: asentir con la cabeza. Son cuatro archivos y su premio.

**1.** `src/Shared/PlayerMotor.gd`: añádelo **al final** del enum.

```gdscript
FLEX, CHICKEN, NOD }
```

**2.** `src/Shared/Emotes.gd`, al final de `ALL`: nombre, animación y segundos (0 = hasta que te muevas).

```gdscript
["Asentir", PlayerMotor.Anim.NOD, 1.8],
```

**3.** `src/Client/CharacterVisual.gd`, en `CLIPS`:

```gdscript
Anim.NOD: ["gestos/asentir", 1.0],
```

**4.** `src/Client/GestureAnimations.gd`: el `match` de `prepare` y la función del movimiento.

```gdscript
"asentir": a = _build(sk, path, idle, 1.8, _yes)
```

```gdscript
static func _yes(t: float, f: Frame) -> void:
	f.turn["head"] = _nod(0.18 + 0.22 * sin(t * 10))
```

Sube `Protocol.VERSION`. Los ocho primeros gestos son de todos y los demás se ganan: dale su [premio](#añadir-un-premio), o no se podrá elegir. En la rueda y en las teclas 1 a 8 van los ocho que cada uno elija en el vestuario.

Si el modelo ya trae el clip, como `Cheer`, sáltate el paso 4 y pon su nombre en el 3.

## Añadir un animal

**Más de los que ya hay:** una línea en `ValleyHabitat.populate`. Los números son el lugar (X, Z) y cuántos metros se aleja.

```gdscript
sim.add(Kind.FOX, Vector2(20, -60), 14)
```

**Una especie nueva.** Ejemplo: un lobo que reutiliza el modelo del husky.

**1.** `src/Shared/Fauna.gd`: añádelo **antes de `FROG`** ([por qué](4-mundo-y-animales.md#animales)).

```gdscript
enum Kind { ..., DOE, FOX, WOLF, FROG, ... }
```

**2.** `src/Server/FaunaSim.gd`: en `_table`, sus números (andar, correr, vista, cuerpo, giro). En `ValleyHabitat.populate`, su sitio.

```gdscript
Kind.WOLF: Species.new(1.4, 8, 12, 0.5, 5),
```

```gdscript
sim.add(Kind.WOLF, Vector2(20, -60), 14)
```

**3.** `src/Client/AnimalVisual.gd`, en `LOOKS`. `model` es el nombre del `.glb` de `assets/animales`.

```gdscript
Kind.WOLF: {model = "Husky", scale = 0.3, walk = 1.2, run = 6.0},
```

**4.** Sube `Protocol.VERSION`.

Sin nada más, pasea y huye. Para otro comportamiento, escribe un `_step_wolf` y añádelo al `match` de `FaunaSim.step`. Si traes un modelo nuevo y no se anima, añade los nombres de sus clips a `AnimalVisual.CLIPS`.

## Añadir un mensaje de red

Ejemplo: pulsar **T** y que todos lean "¡Hola!". Es la base de un chat.

```mermaid
sequenceDiagram
    participant A as Cliente que pulsa T
    participant S as Servidor
    participant B as Todos
    A->>S: ToServerChat("¡Hola!")
    Note over S: ¿está en el mundo?<br/>recorta a 80 letras
    S-->>B: ToClientChat("Ana", "¡Hola!")
```

**1.** `src/Shared/NetApi.gd`: por cada sentido, una señal, un `@rpc` y una función para enviar.

```gdscript
# Cliente -> Servidor
signal chat_received(peer: int, text: String)
@rpc("any_peer") func ToServerChat(text: String) -> void:
	if _serves(): chat_received.emit(_sender(), text)
func send_chat(text: String) -> void: _send(1, ToServerChat, [text])

# Servidor -> Cliente
signal chat_shown(who: String, text: String)
@rpc func ToClientChat(who: String, text: String) -> void: chat_shown.emit(who, text)
func send_chat_to(peer: int, who: String, text: String) -> void: _send(peer, ToClientChat, [who, text])
```

**2.** `src/Server/GameServer.gd`: conéctalo en `_begin` y **valida**. El nombre lo pone el servidor, para que nadie se haga pasar por otro.

```gdscript
net.chat_received.connect(_on_chat)
```

```gdscript
func _on_chat(peer: int, text: String) -> void:
	if not _sessions.has(peer) or not _sessions[peer].player:
		return
	text = text.strip_edges().left(80)
	if text == "":
		return
	var who := _sessions[peer].player.character.name
	for p in people():
		_net.send_chat_to(p.id, who, text)
```

**3.** `src/Client/Controls.gd`: la tecla.

```gdscript
_keys("greet", [KEY_T])
```

**4.** `src/Client/GameClient.gd`: conéctalo en `start`, envíalo en `_unhandled_input` (dentro de `if _camera.enabled:`) y muéstralo.

```gdscript
net.chat_shown.connect(_on_chat)
```

```gdscript
if e.is_action_pressed("greet"):
	_net.send_chat("¡Hola!")
```

```gdscript
func _on_chat(who: String, text: String) -> void:
	if _screen is Hud:
		_screen.show_chat("%s: %s" % [who, text])
```

**5.** `src/Client/UI/Hud.gd`: una línea de texto. El `add_child` va en `_ready`, después de `me.add_child(_state)`.

```gdscript
var _chat := Ui.label("", 15, Ui.TEXT)
```

```gdscript
me.add_child(_chat)
```

```gdscript
func show_chat(line: String) -> void:
	_chat.text = line
```

**6.** Sube `Protocol.VERSION`.

Para un chat completo faltan un campo donde escribir (el juego no debe moverse mientras escribes), varias líneas, un límite de mensajes por segundo y un botón del mando.

## Exportar para Windows

`./scripts/windows.sh` deja `build/windows/ValleDelLago.exe`. Si falla, mira `build/windows/exportar.log`. Lo que se exporta está en `export_presets.cfg`.

## Empaquetar para PS4

Con Docker en marcha, `./scripts/ps4-godot.sh`. Detalles en [ps4-viabilidad.md](../ps4-viabilidad.md).

## Cuando algo falla

| Síntoma | Causa probable |
|---|---|
| *Correcciones* sube sin parar | Servidor sin reiniciar, mapas distintos o algo prohibido en `simulate` ([regla de oro](3-red-y-movimiento.md#la-regla-de-oro)) |
| "Tu versión del juego no coincide" | `Protocol.VERSION` distinto: actualiza los dos lados |
| "El servidor no responde" | Servidor apagado, otra IP o el puerto UDP 7777 cerrado |
| "No se pudo abrir el puerto" | Ya hay otro servidor en marcha |
| Choco con algo invisible | Cliente y servidor tienen mapas distintos |
| Funciona offline y online no | Datos pasados sin `NetApi`, o el servidor corre código viejo |
| Un objeto flota o está enterrado | Cambió la fórmula del terreno después de colocarlo |
| Un animal nuevo no aparece o está en la cueva | Su posición en `Fauna.Kind`, o el sitio elegido es agua o ladera |
| Un sonido no se oye | Falta el `_1`, no es `.wav` o estás a más de 28 m |
| Un bot no avanza en un circuito | Un paso de `Ruta` fuera de sitio, o un salto demasiado largo |
| Un portal no hace nada | `id` repetido, `map` vacío o un `mode` que no está en `MatchMaker.MODES` (sale en la consola del servidor) |
| Un script nuevo "no existe" | Abre el proyecto en el editor, o ejecuta `godot --headless --path . --import` |

**Herramientas:** `print` sale en el panel *Salida* o en la terminal. `--lag=150` simula internet. *Depurar > Personalizar instancias de ejecución* abre varias ventanas. Y en el editor, F9 pone un punto de interrupción.
