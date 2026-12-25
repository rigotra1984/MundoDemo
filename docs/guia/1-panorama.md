# 1. Panorama

[Índice](README.md) · Siguiente: [2. Arquitectura](2-arquitectura.md)

## Qué es

Una demo de MMO: creas un personaje, entras a un valle compartido y caminas, saltas, nadas y haces gestos. Está hecha en **Godot 4.7.2** con **GDScript**, y el mismo proyecto funciona en PC y en una PS4 con homebrew.

Un solo proyecto hace tres papeles, según cómo lo arranques:

```mermaid
flowchart TD
    P["El mismo proyecto"] --> O["Jugar offline<br/>cliente y servidor en un solo programa"]
    P --> J["Jugar online<br/>solo cliente"]
    P --> S["Con --server<br/>solo servidor, sin ventana"]
    J <-- "UDP 7777" --> S
```

## Arrancarlo

- **Jugar solo:** abre `project.godot` en Godot, pulsa **F5** y después *Jugar offline*.
- **Con otros:** arranca antes el servidor en una terminal, desde la carpeta del proyecto:

  ```
  godot --headless --path . -- --server
  ```

  Luego, en el juego, escribe la IP y pulsa *Jugar online*.
- **Con gente de mentira:** `godot --headless --path . -- --bot` conecta un jugador automático. Si abres varios, deja un segundo entre uno y otro: arrancados a la vez pueden elegir el mismo nombre, y el segundo se queda fuera.
- **Comprobar que nada se ha roto:** `./scripts/probar.sh`. Tarda minuto y medio como mucho.

`godot` es la ruta de tu ejecutable. Las demás opciones están en el [README](../../README.md#servidor-aparte).

## Las carpetas

| Carpeta | Qué hay | ¿La tocarás? |
|---|---|---|
| `src/Shared` | Lo que cliente y servidor comparten: física, terreno, mensajes | Sí, con cuidado |
| `src/Server` | Lo que solo decide el servidor: sesiones, animales, guardado | Sí |
| `src/Client` | Lo que se ve, se oye y se pulsa | Sí, es lo más libre |
| `escenas` | El valle (`Mundo.tscn`), los mapas aparte (`mapas`), los objetos para colocar (`props`) y las escenas de las pantallas de carga (`cargas`) | Sí, desde el editor |
| `shaders` | Agua, colores del personaje, telarañas, portales, tejados rojos y desenfoque de la rueda | A veces |
| `assets` | Modelos, sonidos y tipografía, con sus licencias | Para añadir contenido |
| `scripts`, `ps4` | Pruebas y empaquetado para PS4 | Rara vez |

## Godot en un minuto

| Palabra | Qué significa | Ejemplo aquí |
|---|---|---|
| **Nodo** | La pieza básica. Todo es un nodo dentro de un árbol | `LocalPlayer`, una luz, un botón |
| **Escena** (`.tscn`) | Un árbol de nodos guardado, que se puede repetir | `escenas/props/Barril.tscn` |
| **Script** (`.gd`) | El comportamiento de un nodo | `src/Client/FollowCamera.gd` |
| **`class_name`** | Da nombre global a un script: se usa sin importarlo | `Protocol.DT`, `Terrain.surface_at(...)` |
| **`_ready`** | Se llama una vez, cuando el nodo entra al árbol | Crear la colisión del terreno |
| **`_process`** | Se llama en cada fotograma, a la velocidad de tu pantalla | Dibujar, mover la cámara |
| **`_physics_process`** | Se llama 60 veces por segundo, siempre igual | Simular el movimiento |
| **Señal** | Un aviso al que otros se apuntan con `connect` | `hud.leave`, `net.snapshot_received` |
| **RPC** | Una función que se llama aquí y se ejecuta en el otro equipo | Todo `NetApi.gd` |
| **`@tool`** | El script también corre en el editor | Por eso ves el terreno al editar |

Este proyecto construye casi todo **desde código**. `Main.tscn` solo tiene dos nodos; el resto aparece al arrancar. Por eso el árbol del editor se ve casi vacío: para ver el real, mira la pestaña *Remoto* del panel Escena mientras juegas.

## Palabras del proyecto

| Palabra | Significado |
|---|---|
| **Tick** | Un paso de simulación: 1/60 de segundo |
| **Input** | Lo que tenías pulsado en un tick y hacia dónde mirabas, con un número de orden |
| **Foto** (*snapshot*) | El estado del mundo que el servidor te manda 20 veces por segundo |
| **Predicción** | Tu cliente te mueve ya, sin esperar al servidor |
| **Corrección** | El servidor no estaba de acuerdo y tu cliente rehace el movimiento |
| **Interpolación** | Dibujar a los demás entre dos fotos, para que se vean fluidos |
| **Prop** | Un objeto del mapa: modelo y colisión |
| **Puerta** | Un sitio por el que se entra a jugar: un portal o la salida de un circuito |
| **Partida** | Unos jugadores, personas o bots, en un modo de juego y con un principio y un final |

## Dónde se guardan las cosas

Todo va a `user://`, la carpeta de datos que Godot da a cada juego. En macOS es `~/Library/Application Support/Godot/app_userdata/MundoDemo`; en el editor se abre con *Proyecto > Abrir carpeta de datos de usuario*.

| Archivo | Contenido |
|---|---|
| `cliente.cfg` | Tu clave de cuenta, el volumen y la última IP. **Si lo borras, pierdes el acceso a tus personajes** |
| `offline/personajes.json` | Personajes de *Jugar offline* |
| `servidor/personajes.json` | Personajes de los servidores que arranques en este equipo |
