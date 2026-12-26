# 5. Cliente

[4. Mundo y animales](4-mundo-y-animales.md) · [Índice](README.md) · Siguiente: [6. Recetas](6-recetas.md)

Aquí puedes experimentar con libertad: nada de `src/Client` cambia las reglas del juego.

## GameClient, el director

`GameClient.gd` conecta las piezas. Está dividido con comentarios:

| Sección | Qué hace |
|---|---|
| Conexión | Unirse, jugar offline, desconectar (`_drop`) y guardar ajustes |
| Pantallas | Qué pantalla toca y qué pasa con cada botón |
| Mundo | Entrar, crear y borrar jugadores, recibir fotos |
| `_process` | Lo de cada fotograma: dibujar a los demás, cámara del menú, HUD |

## Pantallas

Hay una sola pantalla a la vez. `_set_screen` borra la anterior y pone la nueva. Las pantallas **no saben nada de la red**: emiten señales y `GameClient` decide.

```mermaid
flowchart LR
    B["Botón «Entrar al mundo»"] -- "señal enter" --> G["GameClient._enter"] -- "send_enter" --> N["NetApi"]
    N -- "señal entered_world" --> H["GameClient._on_entered"] --> P["pone el Hud"]
```

| Archivo en `src/Client/UI` | Qué es |
|---|---|
| `ConnectScreen` | Primera pantalla: offline u online |
| `SelectScreen` | Tus personajes |
| `CreateScreen` | El creador |
| `WardrobeScreen` | El vestuario: cambiar de aspecto y ver los premios |
| `Hud` | Lo que ves jugando, el cronómetro y el resultado de la carrera, y el menú de Esc |
| `ActionWheel` | La rueda de acciones |
| `MatchPanel` | Lo que sale al cruzar una puerta: solo, con bots o con más gente |
| `LoadingScreen` | La imagen entre mapas. La maneja `Journey` |
| `CupBoard` | La clasificación de la Copa, encima de esa imagen |
| `OnScreenKeyboard` | Teclado para el mando |
| `PadScreen` | Base de las pantallas: dice qué se enfoca primero con el mando |
| `Ui` | Colores, estilo y atajos: `Ui.button`, `Ui.label`, `Ui.panel` |

Para que una pantalla nueva funcione con mando, extiende `PadScreen` y devuelve en `first_focus()` el control inicial.

## Controles

```mermaid
flowchart LR
    C["Controls.register<br/>tecla o botón → acción"] --> LP["LocalPlayer<br/>mover, saltar, bucear"]
    C --> FC["FollowCamera<br/>mirar, zoom"]
    C --> GC["GameClient<br/>gestos, rueda, menú"]
```

`Controls.gd` une cada tecla con una **acción** con nombre (`"jump"`). El resto del código pregunta por la acción, nunca por la tecla. No están en *Ajustes del proyecto > Mapa de entradas*: se registran por código.

Con ratón o mando, al servidor le llega lo mismo: un rumbo y unas teclas.

## El personaje en pantalla

```mermaid
flowchart TD
    LP["LocalPlayer (tú)"] --> CV["CharacterVisual"]
    RP["RemotePlayer (otros)"] --> CV
    ME["Vista previa del menú"] --> CV
    CV --> M["Modelo .glb de la clase"]
    CV --> S["personaje.gdshader<br/>piel, pelo y ropa"]
    CV --> A["Clips del modelo"]
    CV --> G["GestureAnimations y SwimAnimations<br/>clips hechos por código"]
    CV --> F["Pasos y chapuzones (Sfx)"]
```

- **Colores:** los modelos pintan con una paleta de 8 × 4 celdas. El shader cambia las celdas de piel, pelo y ropa que indica `CharacterOptions`.
- **Capa:** tiene material propio, `capa.gdshader`, con los dibujos de `CharacterOptions.CAPES`. Por equipos se pinta del color del equipo, lleves la que lleves.
- **Título:** va debajo del nombre.
- **Animación:** el motor decide *qué haces* (`PlayerMotor.Anim`) y `CLIPS` lo traduce a un clip.
- **Gestos por código:** cada función dice, para un instante `t`, hacia dónde apuntan los brazos (`f.point`) y cuánto giran cabeza o tronco (`f.turn`). Con eso se construye un clip normal.
- **Gestos espontáneos:** si estás quieto, elige uno de `FIDGETS`. Cada cliente los elige por su cuenta.

## Física a 60, pantalla a lo que dé

La física avanza 60 veces por segundo y tu monitor puede ir a 144. `LocalPlayer._process` dibuja en un punto intermedio entre los dos últimos ticks. Por eso hay dos posiciones: `motor.global_position` es la **real** y `LocalPlayer.global_position` la **dibujada**. Para reglas usa la primera; para efectos, la segunda.

Los obstáculos hacen lo mismo: el modelo va aparte de la colisión y `Obstacle.draw_all` lo coloca entre dos ticks de **tu** reloj, justo donde lo pisas.

## El barquero

`Ferryman` va montado en el dibujo de la balsa, pero no en el del columpio de la cueva. Es solo decorado: no choca ni pasa por el servidor, y todos lo ven casi igual porque se guía por el mismo reloj. Rema con dos clips hechos por código (`gestos/remar_der` y `remar_izq`) y el remo se coloca cada fotograma entre sus dos manos. Es un buen modelo para otros personajes de adorno: `CharacterVisual.play_clip` reproduce cualquier clip sin tocar las animaciones de los jugadores.

## Viajar a otro mapa

`Journey` hace el viaje completo: funde al color del portal, enseña la pantalla de carga, carga la escena en segundo plano, la pone donde dice el servidor y avisa con `loaded`. Dura 3 segundos como mínimo la primera vez; después se puede saltar. Si la carga falla, vuelves al valle con un mensaje.

En la Copa se va de un mapa a otro sin pasar por el valle: `Journey.go` cambia uno por otro cuando la pantalla ya lo tapa todo (`covered`), y no la quita hasta que se acaba el tiempo de ver la clasificación.

Al volver, la cámara empieza de frente al portal y te ve salir de un salto, con un estallido de su color (`PortalView.burst` y `FollowCamera.swing`). Los que estén cerca también lo ven. Si mueves la cámara, deja de girar sola.

El valle no se descarga nunca. `Ambience` y los pasos preguntan `Terrain.contains()` para no buscar hierba o cueva donde no las hay.

## Hierba, algas y peces

- **`Greenery`** siembra hierba, flores, arbustos, algas y guijarros en cada mapa de su tabla `MAPS`. Lanza rayos al suelo para saber dónde: nada sale en caminos, tarimas ni piedra. Se dibuja por trozos con `MultiMesh`, y los lejanos no se pintan. En consola siembra menos.
- **`shaders/hierba.gdshader`** la mueve con el viento y la hace desaparecer poco a poco con la distancia.
- **`Shoals`** son bancos de peces que huyen de ti. Los que saltan y hacen tropezar son otra cosa: `Hazard`.

Nada de esto choca ni pasa por el servidor.

## El fantasma

En contrarreloj, `Ghost` graba tu vuelta 10 veces por segundo y la guarda si es la mejor, en `fantasmas/<circuito>.bin`, dentro de la carpeta de datos (87 KB como máximo). La siguiente vez corre contigo, translúcido y en silencio. Solo existe en tu equipo. Si el archivo está dañado o el circuito ha cambiado (`RaceTrack.fingerprint`), se ignora.

## La carrera

`RaceView` enseña lo que dice el servidor: el haz de luz del siguiente punto, el cartel y el cronómetro. Entre punto y punto cuenta por su cuenta y, al llegar cada aviso, se ajusta al tiempo oficial. Los textos están en `Hud.refresh_race`, `Hud.show_result` y `Hud.show_table`.

## La arena

`ArenaView` guarda lo que dice el servidor (ronda, marcador, quién queda) y elige a quién mira la cámara si has caído (`LocalPlayer.watching`). Los rótulos están en `Hud.refresh_arena` y el resultado en `Hud.show_arena_result`.

- **Animaciones de pelea:** `CharacterVisual.MOVES` dice qué trozo del clip se usa y en cuánto tiempo.
- **Habilidades:** el motor solo dice la animación (`GUARD`, `SPIN`...) y `CharacterVisual._ability_effect` pone el sonido y el destello, que están en `AbilityFx`. Así se ven igual las tuyas y las de los demás.
- **Armas:** `CharacterVisual.arm` las saca donde se puede pelear. Cuáles son lo dice `weapons`, en `CharacterOptions.CLASSES`.
- **Recargas:** `Hud.refresh_moves`, con el icono de `AbilityIcon`, que se dibuja por código.
- **R1 + Cuadrado:** `LocalPlayer` lo decide al pulsar Cuadrado. Si R1 estaba pulsado es la habilidad hasta que lo sueltes, y nunca un empujón.
- **Equipos:** `CharacterVisual.mark` pone color, una letra en el nombre y un aro de forma distinta, para que no dependa solo del color.
- **Vibración:** `Gamepad.rumble`, al dar y al recibir.
- **Nombres de los botones:** `Gamepad.text("{rb} + {x}")` escribe "R1 + Cuadrado" con un mando de Sony y "RB + X" con cualquier otro. No los pongas a mano.

## Las banderas

`FlagView` guarda lo que dice el servidor y dibuja las banderas que están en casa o en el suelo, con un haz de luz. La que lleva alguien la dibuja su `CharacterVisual.carry`, a la espalda.

- **`FlagCompass`** marca las dos banderas en pantalla, con la distancia. Si no caben a la vista, se pegan al borde. Círculo con A la azul, rombo con R la roja: no depende solo del color.
- **Marcador y resumen:** `Hud.refresh_flags` y `Hud.show_flags_result`. Los avisos (`notify_player`) salen siempre debajo del marcador, tenga las líneas que tenga.
- **Rueda de acciones:** durante la partida, las tres primeras son `FlagField.CALL_NAMES`. `GameClient._emote` las manda como aviso al equipo, y los bots también hacen caso.

## El gallinero

`HenView` guarda lo que dice el servidor: el marcador, quién lleva cada gallina, el latido del último minuto y el recuento final, que sale gallina a gallina. Las sueltas las dibuja `AnimalVisual`; la que lleva alguien, su `CharacterVisual.hold`.

- **`ArmsAround`** coloca los brazos encima de cualquier animación, así se puede correr o saltar con la gallina sin hacer clips nuevos.
- **Al viajar** se borran los animales del sitio anterior (`GameClient._forget_animals`): los números se repiten de un mapa a otro.
- **Marcador y resumen:** `Hud.refresh_hens` y `Hud.show_hens_result`.

## Dominio

`DominionView` guarda lo que dice el servidor y dibuja cada zona: el aro del suelo, el disco que crece mientras se captura y la bandera que sube. Entre aviso y aviso avanza la cuenta por su lado.

- **`ZoneIcons`** pinta las tres zonas arriba y también donde están, con la distancia. Azul es un círculo con A; rojo, un rombo con R; neutral, un cuadrado con una raya; en disputa, un signo de admiración. El arco de fuera es lo que lleva quien la está ganando.
- **Cada equipo la ve desde su lado:** "Nuestra", "Centro" y "Suya" (`DominionField.seen_by`).
- **Marcador y resumen:** `Hud.refresh_dominion` y `Hud.show_dominion_result`.
- **Rueda de acciones:** como en las banderas, las tres primeras son avisos al equipo: `DominionField.CALL_NAMES`.

## El Asalto a la Cueva

`CaveView` guarda lo que dice el servidor y dibuja los cristales de los caídos, las columnas rotas y las marcas en el suelo de cada ataque. Las arañas son de `AnimalVisual`.

- **Cada ataque se anuncia de tres formas:** la postura de la araña, un sonido y una marca que se llena hasta el golpe. No depende solo del color: la tela es un círculo, la embestida una franja y el pisotón un anillo que se abre por el suelo.
- **`CaveCompass`** señala el cristal de cada compañero caído, con la distancia, aunque no se vea.
- **Marcador y resumen:** en `Hud`, como los demás modos.
- **`Ambience.deep`** oscurece esta cueva, que está fuera del valle.

## El vestuario y los premios

`WardrobeScreen` se abre desde la pantalla de personajes. Deja **probarse** lo bloqueado y dice cómo se gana, pero no guardarlo; el servidor lo comprueba otra vez.

- **`GameClient._on_awards`** recibe tus premios. Lo nuevo se enseña con `Hud.show_award`, al acabar la partida.
- **La rueda** lleva los 8 gestos que elijas en el vestuario (`CharacterData.emotes`).

## La Copa

`CupView` guarda lo que dice el servidor: en qué ronda va, la tabla, por quién apuestas y a quién miras. Al llegar al podio lanza el confeti y la fanfarria.

- **Entre rondas**, `CupBoard` va dentro de la pantalla de carga. Quien ha caído apuesta ahí con el botón de empujar o sale al valle con Esc o Círculo.
- **Mirando**, la cámara sigue a otro como en la arena (`LocalPlayer.watching`) y saltar pide el siguiente. Quién es lo decide el servidor, porque también cambia qué te manda.
- **Los rótulos** de cada modo son los de siempre. `Hud.refresh_cup` va el último y cambia lo justo: sin "Repetir" entre rondas, y a quién miras.
- **En el podio** la cámara se queda quieta (`LocalPlayer.still_camera`) y funciona la rueda de gestos. La tabla final es `Hud.show_cup_result`.

## Sonido y ambiente

- **`Sfx.play("paso_hierba", posición)`** elige al azar entre `paso_hierba_1.wav`, `_2`, `_3`... Para más variedad basta con añadir archivos.
- **`Ambience`** mezcla bosque, orilla, cueva y burbujas según dónde esté la cámara, y oscurece la cueva.
- Hay dos canales, `Mundo` y `Ambiente`: bajo el agua se apagan los dos y en la cueva el primero gana eco.

## PC y consola

`Platform.gd` reúne las diferencias. `Platform.console` es verdadero en PS4 o con `--console`: limita a 60 FPS, quita el MSAA y reduce sombras. En la consola no hay teclado: **todo lo nuevo debe poder hacerse con el mando.**
