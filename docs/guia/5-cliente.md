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
| `Hud` | Lo que ves jugando, y el menú de Esc |
| `ActionWheel` | La rueda de acciones |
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
- **Animación:** el motor decide *qué haces* (`PlayerMotor.Anim`) y `CLIPS` lo traduce a un clip.
- **Gestos por código:** cada función dice, para un instante `t`, hacia dónde apuntan los brazos (`f.point`) y cuánto giran cabeza o tronco (`f.turn`). Con eso se construye un clip normal.
- **Gestos espontáneos:** si estás quieto, elige uno de `FIDGETS`. Cada cliente los elige por su cuenta.

## Física a 60, pantalla a lo que dé

La física avanza 60 veces por segundo y tu monitor puede ir a 144. `LocalPlayer._process` dibuja en un punto intermedio entre los dos últimos ticks. Por eso hay dos posiciones: `motor.global_position` es la **real** y `LocalPlayer.global_position` la **dibujada**. Para reglas usa la primera; para efectos, la segunda.

## Sonido y ambiente

- **`Sfx.play("paso_hierba", posición)`** elige al azar entre `paso_hierba_1.wav`, `_2`, `_3`... Para más variedad basta con añadir archivos.
- **`Ambience`** mezcla bosque, orilla, cueva y burbujas según dónde esté la cámara, y oscurece la cueva.
- Hay dos canales, `Mundo` y `Ambiente`: bajo el agua se apagan los dos y en la cueva el primero gana eco.

## PC y consola

`Platform.gd` reúne las diferencias. `Platform.console` es verdadero en PS4 o con `--console`: limita a 60 FPS, quita el MSAA y reduce sombras. En la consola no hay teclado: **todo lo nuevo debe poder hacerse con el mando.**
