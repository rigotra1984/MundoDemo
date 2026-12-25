# 2. Arquitectura

[1. Panorama](1-panorama.md) · [Índice](README.md) · Siguiente: [3. Red y movimiento](3-red-y-movimiento.md)

## Tres capas

```mermaid
flowchart TB
    Main["Main.gd<br/>¿cliente o servidor?"]
    subgraph Client["src/Client: lo que se ve"]
        GC["GameClient<br/>coordina"] --> LP["LocalPlayer"]
        GC --> RP["RemotePlayer"]
        GC --> AV["AnimalVisual"]
        GC --> RV["RaceView"]
        GC --> UI["UI: pantallas"]
        LP --> CV["CharacterVisual"]
        RP --> CV
    end
    subgraph Server["src/Server: lo que se decide"]
        GS["GameServer<br/>coordina"] --> FS["FaunaSim"]
        GS --> CS["CharacterStore"]
        GS --> RM["RaceMode<br/>carrera"]
    end
    subgraph Shared["src/Shared: las reglas comunes"]
        NA["NetApi<br/>mensajes"]
        PM["PlayerMotor<br/>física"]
        TE["Terrain, Cave, WaterVolume, Prop,<br/>Obstacle, RaceTrack: mapa"]
        DA["PlayerInput, Snapshot, Fauna, CharacterData<br/>datos que viajan"]
    end
    Main --> GC
    Main --> GS
    Client --> Shared
    Server --> Shared
```

**Quién puede usar a quién:** el cliente y el servidor usan `Shared`, y `Shared` no debe usar ninguno de los dos. Entre ellos hablan solo con mensajes de `NetApi`. La única excepción es `GameClient`, que crea un `GameServer` para jugar offline.

Para saber dónde va algo nuevo:

```mermaid
flowchart TD
    A{"¿Afecta a las reglas del juego?"} -- "No: solo se ve u oye" --> C["src/Client"]
    A -- "Sí" --> B{"¿El cliente también necesita calcularlo<br/>o leerlo?"}
    B -- "Sí" --> D["src/Shared"]
    B -- "No" --> E["src/Server"]
```

Ejemplos: las aves son decorado y viven en el cliente; el salto lo calculan los dos y es común; que un zorro huya lo decide el servidor.

## El arranque

`escenas/Main.tscn` tiene dos nodos: `Main` y `Net`. `Main.gd` lee los argumentos y crea lo demás.

```mermaid
flowchart TD
    M["Main._ready"] --> Q{"¿--server?"}
    Q -- "sí" --> S["GameServer.start_alone<br/>abre el puerto"]
    Q -- "no" --> G["GameClient.start<br/>carga ajustes y mapa"]
    G --> CO["ConnectScreen"]
    CO -- "Jugar online" --> J["_join: conecta por red"]
    CO -- "Jugar offline" --> O["GameServer.start_offline<br/>servidor dentro del juego"]
    J --> L["send_login"]
    O --> L
    L --> P{"¿Tienes personajes?"}
    P -- "sí" --> SE["SelectScreen"]
    P -- "no" --> CR["CreateScreen"]
    CR --> SE
    SE -- "Entrar al mundo" --> H["LocalPlayer y Hud"]
    H -- "Cambiar de personaje" --> SE
```

## Offline: el truco

No hay un "modo un jugador" escrito aparte. Offline arranca **el mismo `GameServer`** dentro del juego, con su propia copia invisible del mapa, y une los dos `NetApi` en mano, sin red.

```mermaid
flowchart LR
    subgraph Programa["Un solo programa"]
        GC["GameClient<br/>mapa visible"] <--> N1["NetApi"]
        N1 <-- "link: llamada directa" --> N2["NetApi"]
        subgraph SV["SubViewport «SinConexion»: mundo físico aparte"]
            N2 <--> GS["GameServer<br/>mapa solo con colisiones"]
        end
    end
```

Consecuencia práctica: **lo que programes para online funciona offline**, siempre que pase por `NetApi`. Y al revés: si te saltas `NetApi`, solo funcionará en uno de los dos.

## El árbol real, jugando online

```mermaid
flowchart TD
    Main --> Net["Net (NetApi)"]
    Main --> Cl["Client (GameClient)"]
    Cl --> Mu["Mundo.tscn"]
    Cl --> Ca["Camara (FollowCamera)"]
    Cl --> Ui["CanvasLayer con la pantalla actual"]
    Cl --> Pa["Gamepad"]
    Cl --> Am["Ambience"]
    Mu --> Te["Terreno, Lago, Aldea, Bosque, Cueva..."]
    Mu --> Lo["LocalPlayer: PlayerMotor + CharacterVisual"]
    Mu --> Re["Un RemotePlayer por jugador"]
    Mu --> An["Un AnimalVisual por animal cercano"]
    Mu --> Av["Aves (Birds)"]
```

`Net` tiene que estar en la misma ruta (`Main/Net`) en cliente y servidor: Godot lo exige para los RPC.

## Quién escribe cada dato

| Dato | Lo decide | Los demás |
|---|---|---|
| Teclas y rumbo | El cliente | El servidor los valida (`PlayerInput.unpack`) |
| Posición de un jugador | El servidor | Su cliente la predice; los otros la interpolan |
| Qué hace un animal | El servidor (`FaunaSim`) | El cliente elige clip y sonido |
| Puntos, tiempo y récord de una carrera | El servidor (`RaceMode`) | El cliente enseña el cronómetro y lo ajusta en cada punto |
| Personajes guardados | El servidor (`CharacterStore`) | El cliente recibe la lista |
| Cámara, aves, sonido, gestos espontáneos | Cada cliente | Nadie más se entera |

## Guardado

`CharacterStore` guarda un JSON: cuenta → lista de personajes. Se escribe al crear o borrar un personaje, cuando alguien sale, al batir un récord y cada 10 segundos si hay gente jugando. Escribe en un archivo temporal y lo renombra, para no dejarlo a medias.

La cuenta es una clave aleatoria de `cliente.cfg`; el servidor solo guarda su huella. No hay contraseña ni cifrado: vale para casa, **no para internet**.
