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
        GC --> RV["RaceView, Ghost, ArenaView, FlagView, HenView, DominionView, CaveView y CupView"]
        GC --> JO["Journey<br/>viaje y pantalla de carga"]
        GC --> UI["UI: pantallas"]
        LP --> CV["CharacterVisual"]
        RP --> CV
    end
    subgraph Server["src/Server: lo que se decide"]
        GS["GameServer<br/>coordina"] --> FS["FaunaSim"]
        GS --> CS["CharacterStore"]
        GS --> AD["AwardDesk<br/>concede los premios"] --> CS
        GS --> MM["MatchMaker<br/>puertas, esperas, bots, mapas"]
        MM --> CU["Cup<br/>la Copa: varias partidas seguidas"] --> MA["Match<br/>una partida"]
        MA --> RM["RaceMode<br/>carrera"]
        MA --> AR["ArenaMode y Combat<br/>empujones y habilidades"]
        MA --> TM["TeamMatch<br/>lo común de los equipos"]
        TM --> FM["FlagMode<br/>banderas"]
        TM --> HM["HenMode<br/>gallinero"] --> HF["HenFlock<br/>sus gallinas"]
        TM --> DM["DominionMode<br/>dominio"]
        MA --> CM["CaveMode<br/>la cueva, todos juntos"] --> ES["EnemySim<br/>sus arañas"]
        GS --> PR["Practice<br/>zona de la aldea"]
    end
    subgraph Shared["src/Shared: las reglas comunes"]
        NA["NetApi<br/>mensajes"]
        PM["PlayerMotor<br/>física"]
        TE["Terrain, Cave, WaterVolume, Prop,<br/>Obstacle, Hazard, SeaRocks, RaceTrack, Arena, FlagField, HenYard, DominionField, ControlZone, CaveField, PracticeZone, Podium, Portal, Door: mapa"]
        BO["BotBrain, RaceBrain, FightBrain, FlagBrain, HenBrain, DominionBrain, CaveBrain<br/>lo que pulsa un bot"]
        DA["PlayerInput, Snapshot, Fauna, CharacterData<br/>datos que viajan"]
        CR["Crowd<br/>contra quién se choca"]
        AW["Awards<br/>la tabla de premios"]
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

## Partidas

Todo lo que se juega pasa por el mismo camino, sea una contrarreloj o una carrera de ocho:

```mermaid
stateDiagram-v2
    state "WAITING: cargan el mapa" as W
    state "COUNTDOWN: quietos en la parrilla" as C
    state "PLAYING" as P
    state "RESULT: tabla y revancha" as R
    [*] --> W: cruzas una puerta y eliges
    W --> C: todos listos, o pasan 40 s
    C --> P: 3 s
    P --> R: llegan todos, o 45 s tras el primero
    R --> C: revancha
    R --> [*]: nadie la pide
```

| Pieza | De qué se ocupa |
|---|---|
| `Door` | Lo que se puede abrir en el valle: la salida de un circuito o un `Portal`. Se lee del mapa |
| `MatchMaker` | Quién está en cada puerta, quién espera, los avisos, los bots y las copias de los mapas. **No sabe de qué va cada modo** |
| `Match` | Una partida cualquiera: jugadores, estado y plazos. No sabe nada de carreras |
| `RaceMode` | Extiende `Match`: parrilla, puntos, puestos y tabla |
| `ArenaMode` | Extiende `Match`: rondas, equipos, quién ha caído y oleadas. Cada ronda pasa otra vez por `COUNTDOWN` |
| `TeamMatch` | Extiende `Match`: los dos equipos, los bots de los huecos, el sitio guardado, las caídas y la vuelta a la base, el reloj con su prórroga y los avisos al equipo. Usa el mismo `Combat` que la arena |
| `FlagMode` | Extiende `TeamMatch`: banderas, capturas y el papel de cada bot |
| `HenMode` | Extiende `TeamMatch`: quién coge qué gallina, los corrales y el papel de cada bot. Tiene su propia simulación de animales, `HenFlock`, que nace y muere con la partida |
| `DominionMode` | Extiende `TeamMatch`: de quién es cada zona, los puntos y a qué zona va cada bot. Lo decide el equipo entero, contando con dónde están las personas y lo que han dicho |
| `CaveMode` | Extiende `Match`: tramos, puntos de control, caídos, cristales y repetición. Aquí no hay equipos: todos van juntos. Las arañas son de `EnemySim`, que nace y muere con la partida |
| `Cup` | La Copa del Valle: encadena partidas normales. De cada una solo lee su clasificación (`Match.ranking`), así que **no sabe de gallinas ni de circuitos**. Las rondas son la tabla de `CupPlan` |
| `Combat` | A quién alcanza cada empujón y cada habilidad, también si es una araña, y dónde hay trampas. No sabe de rondas: también lo usa `Practice`, que no es una partida |
| `ServerPlayer` | Alguien en el mundo, persona o bot. La conexión es aparte: `GameServer.Session` |

Un modo nuevo extiende `Match`, rellena las funciones `_on_...` y se apunta en `MatchMaker.MODES`. Si es por equipos, extiende `TeamMatch` y rellena las del final de ese archivo. Si no caben 8 o admite equipos, dilo en `Door.most`, `has_teams`, `always_teams` y `sizes`; los textos de su panel van en `MatchPanel.TEXTS`. Las personas por partida de los modos por equipos están en `Door.TEAM_SIZES`.

- **El circuito del valle** admite una carrera a la vez; las contrarreloj no estorban. Quien llega tarde espera turno.
- **Un mapa aparte** se carga al entrar y se quita al salir, en los dos lados. Cada partida tiene su copia a más de 1500 m del valle y a 600 m de las demás (`Protocol.MAPS_AT`), así que nadie ve ni oye a los de otra.
- **Si se corta la conexión** en un mapa aparte, el personaje vuelve delante del portal: esa posición no se guarda.
- **Guardar el sitio:** un modo puede hacerlo con `Match.keep_seat`, `has_seat` y `awaits`. En los modos por equipos (`TeamMatch`), un bot ocupa el hueco y, si vuelves mientras dura la partida, recibes el aviso (un minuto) para recuperar equipo y marcador. Quien abandona desde el menú no lo conserva.
- **Mirar sin jugar:** `Match.watchers` son los que miran. No cuentan como jugadores ni frenan el inicio, y su `ServerPlayer.game` está vacío: por eso nada de lo que pida su cliente llega a la partida. `follows` dice a quién siguen, y las fotos se mandan desde ahí.
- **Cambiar quién ocupa un sitio:** `Match.swap` pone a uno en el lugar de otro sin que la partida se entere: mismo puesto, mismo equipo y mismos puntos. Con él, en la Copa, un bot sigue por quien se desconecta y se lo devuelve al volver.
- **De un mapa a otro:** `MatchMaker.travel` lleva a todos a la vez, sin pasar por el valle. El mapa que dejan se quita en cuanto se queda vacío.
- **Los bots** son un `PlayerMotor` con un cerebro que decide teclas. No tienen conexión ni se guardan, y su identificador es negativo. El nivel cambia sus reflejos, sus fallos y los atajos, nunca su velocidad.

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
    Cl --> Jo["Journey: pantalla de carga"]
    Mu --> Te["Terreno, Lago, Aldea, Bosque, Cueva..."]
    Mu --> Lo["LocalPlayer: PlayerMotor + CharacterVisual"]
    Mu --> Re["Un RemotePlayer por jugador"]
    Mu --> An["Un AnimalVisual por animal cercano"]
    Mu --> Av["Aves (Birds)"]
    Mu --> Pt["El mapa de la partida, si estás en uno"]
```

`Net` tiene que estar en la misma ruta (`Main/Net`) en cliente y servidor: Godot lo exige para los RPC.

## Quién escribe cada dato

| Dato | Lo decide | Los demás |
|---|---|---|
| Teclas y rumbo | El cliente | El servidor los valida (`PlayerInput.unpack`) |
| Posición de un jugador | El servidor | Su cliente la predice; los otros la interpolan |
| Qué hace un animal | El servidor (`FaunaSim`) | El cliente elige clip y sonido |
| Dónde está cada gallina, quién la lleva y en qué corral cuenta | El servidor (`HenMode`, `HenFlock`) | El cliente la dibuja; soltarla queriendo sí se predice |
| Puntos, tiempo, puesto y récord de una carrera | El servidor (`RaceMode`) | El cliente enseña el cronómetro y lo ajusta en cada punto |
| A quién alcanza un empujón o una habilidad, dónde hay trampas, quién ha caído y quién gana | El servidor (`Combat`, `ArenaMode`) | Tu cliente predice tu golpe, tu esquiva y tu habilidad, no el resultado |
| Dónde está cada bandera, quién la lleva y cuándo puntúa | El servidor (`FlagMode`) | El cliente la dibuja; soltarla queriendo sí se predice |
| De quién es cada zona, cuánto le falta y los puntos | El servidor (`DominionMode`) | El cliente recibe los cambios y anima lo de en medio |
| Qué hace cada araña, quién ha caído en la cueva, en qué tramo se está y si se ha conquistado | El servidor (`CaveMode`, `EnemySim`) | El cliente dibuja las arañas, los cristales y las marcas de los ataques |
| Qué premios tiene una cuenta y si puede llevar algo | El servidor (`AwardDesk`, `Awards.strip`) | El cliente enseña lo bloqueado y deja probárselo, sin guardarlo |
| Quién pasa de ronda en la Copa, quién mira a quién y quién acertó | El servidor (`Cup`) | El cliente recibe la tabla y pide apostar o mirar a otro |
| Si un portal está cerrado para ti | El servidor (`MatchMaker`), según `CharacterData.finished` | El cliente lo apaga y dice qué falta |
| Si has cruzado un portal y cuándo empieza la partida | El servidor (`MatchMaker`) | El cliente abre el panel y pide |
| Lo que hace un bot | El servidor (`RaceBrain`, `FightBrain`, `FlagBrain`, `HenBrain`, `DominionBrain`, `CaveBrain`) | Lo ven como a cualquier jugador |
| Tu fantasma | Cada cliente, en su equipo (`Ghost`) | Nadie más se entera |
| Personajes guardados | El servidor (`CharacterStore`) | El cliente recibe la lista |
| Cámara, aves, sonido, gestos espontáneos | Cada cliente | Nadie más se entera |

## Guardado

`CharacterStore` guarda un JSON con tres cosas por cada cuenta: sus personajes (`Characters`), sus premios (`Awards`) y lo que lleva hecho (`Counts`). Se escribe al crear, cambiar o borrar un personaje, cuando alguien sale, al batir un récord, al ganar un premio y cada 10 segundos si hay gente jugando. Escribe en un archivo temporal y lo renombra, para no dejarlo a medias. Con el personaje van también sus récords, de tiempo y de oleadas, y los portales que ha descubierto.

- **Un archivo anterior a los premios** se convierte al abrirlo, y antes se guarda una copia que acaba en `.antes-de-premios`.
- **Un archivo dañado** no se pisa: se aparta con el nombre acabado en `.roto` y se empieza otro. Si solo está mal una parte, se conserva el resto.

## Premios

Los modos **no saben qué premios hay**. Al acabar, cada uno cuenta lo que ha hecho cada persona, y un solo sitio decide:

```mermaid
flowchart LR
    M["El modo: _deeds<br/>«robó 3 gallinas»"] --> A["AwardDesk.report<br/>suma y mira la tabla Awards"] --> S["CharacterStore<br/>guarda en el momento"]
    A --> T["AwardDesk.tell<br/>aviso, nunca en plena partida"] --> C["Hud y vestuario"]
```

Son de la cuenta, no del personaje. Al entrar se dan también los que ya merezcan los récords guardados. Lo ganado offline y lo ganado online van en archivos distintos, y no se mezclan.

La cuenta es una clave aleatoria de `cliente.cfg`; el servidor solo guarda su huella. No hay contraseña ni cifrado: vale para casa, **no para internet**.
