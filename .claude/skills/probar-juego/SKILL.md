---
name: probar-juego
description: Comprueba que MundoDemo sigue funcionando, con un servidor y bots reales, y ayuda a interpretar los fallos. Úsala después de cambiar código o el mapa, antes de un commit, o cuando suban las correcciones.
---

# Probar el juego

1. Ejecuta `./scripts/probar.sh` (unos tres minutos). Primero, sin conexión y a toda velocidad, un combate en la arena con cada clase, un tramposo, uno que se va a mitad un bot en la zona de práctica, una guerra de banderas a una captura y las reglas de las banderas una a una (`FlagTrial`). Con el Gran Gallinero, lo mismo: una partida de un minuto y sus reglas (`HenTrial`). Y con Dominio (`DominionTrial`) y la cueva (`CaveTrial`, con partidas de 1, 2, 3 y 4 bots), igual. `AwardTrial` comprueba los premios y el guardado, con archivos antiguos y dañados. Después prueba online con dos bots y offline con uno, en paralelo. Además, un corredor en cada modo tiene que terminar la carrera, tres clientes compiten con bots (uno se desconecta a mitad y los otros dos deben recibir la misma clasificación) un viajero corre en el mapa aparte y dos clientes juegan a las banderas, uno de los cuales se va y recupera su sitio. Otros dos hacen igual en el gallinero otros dos en Dominio y otros dos en la cueva. Uno más se queda bajo una trampa del valle (`trampa`) y otro entra y sale del portal del circuito (`viajes`). Los corredores tienen que recibir el premio del circuito y quedar guardado. De la Copa del Valle se juegan dos enteras sin conexión: una corriendo y otra cayendo en la primera ronda, para mirar y apostar (`CupTrial` prueba los casos raros).
2. Si tocaste red o física, repite con latencia: `LAG=150 ./scripts/probar.sh`. Una después de otra: a la vez son unos 30 procesos y salen correcciones y esperas que no son del juego.
   Correcciones sueltas de un solo tick en varios bots suelen ser el equipo saturado (el servidor se congela un momento, se le llenan las colas y descarta inputs; la velocidad coincide y la posición va unos ticks por detrás): repite sin nada más en marcha antes de buscar un fallo.
3. Si tocaste habilidades, empujones o `FightBrain`, ejecuta también `./scripts/torneo.sh` (menos de un minuto): ninguna clase debe salirse del 40-60 %. El azar mueve cada clase unos 3 o 4 puntos el Explorador va cerca del 42 % y el Caballero, del 59 %: si se sale por poco, repite con más rondas (`./scripts/torneo.sh 600`).
4. Si tocaste el mapa, los puntos o los bots de Dominio, ejecuta `./scripts/dominio.sh` (algo más de un minuto): ningún lado debe ganar más del 60 %.
5. Si falla, el script dice en qué carpeta dejó los registros. Léelos antes de suponer nada.

| Resultado | Dónde mirar |
|---|---|
| `SCRIPT ERROR` o `Parse Error` | El archivo y la línea que indica el registro |
| Correcciones por encima de 0 | `PlayerMotor.simulate`, `MotorState` o mapas distintos en cada lado |
| "no llegó a la meta" | `RaceBrain`, `RaceMode` o un cambio en el nodo `Carrera` del mapa |
| "sin clasificación" | `Match`, `MatchMaker`, o un bot atascado en la `Ruta` del circuito, o contra algo nuevo puesto junto a la salida |
| "no llegó a correr en el mapa aparte" | `Journey`, `Portal` o la escena de `escenas/mapas` |
| Correcciones solo con gente alrededor | `Crowd`: las fotos de los dos lados, `PlayerInput.sight` o `soft` |
| "trampa: no llegó a la trampa" | `RunnerBot` o `PezDelMuelle` en `Mundo.tscn` |
| Menos de 2 viajes | `MatchMaker._leap_out`, `Journey` o `RunnerBot` |
| "no terminó", o un combate con 0 empujones recibidos | `ArenaMode`, `Combat`, `FightBrain`, o `RunnerBot.WAYS` si no llega al portal |
| "empuja demasiado seguido" | `PlayerMotor._fight_step`: la recarga |
| "usa la habilidad sin esperar la recarga" | `PlayerMotor._fight_step` y `ability_wait` |
| Un combate con 0 habilidades, o "practica" con 0 golpes | `FightBrain._attacks` y `_counter`, `Combat`, o `PracticeZone` y `Practice` |
| "no volvió a entrar" | `GameServer._leave_world` y `_store_position` |
| "banderas: no terminó" | `FlagMode`, `FlagBrain` o las `Rutas` de `Banderas.tscn` |
| Una regla `MAL` | `FlagTrial` dice cuál; la regla está en `FlagMode`. Si es un tiempo de ruta, el terreno o `Rutas` |
| "gallinero: no terminó", o no hay 13 animales | `HenMode`, `HenFlock`, `HenBrain` o las vallas de `Gallinero.tscn` |
| Una comprobación `MAL` en `corral-...` | `HenTrial` dice cuál; la regla está en `HenMode` y las huidas en `HenFlock` |
| "dominio: no terminó", o ninguna zona cambia de dueño | `DominionMode`, `DominionBrain` o los `Block` de `Suelo` en `Ruinas.tscn` |
| Una comprobación `MAL` en `dominio-...` | `DominionTrial` dice cuál; la regla está en `DominionMode`, `ControlZone` o, si es común a los equipos, `TeamMatch` |
| "cueva: no terminó", o una partida parada | `CaveMode`, `EnemySim`, `CaveBrain` o el suelo de `CuevaProfunda.tscn` |
| Una comprobación `MAL` en `cueva-...` | `CaveTrial` dice cuál. En los casos, la regla está en `CaveMode` o `EnemySim`; en las partidas, casi siempre es `CaveBrain` atascado |
| "no recibió su premio" o "el premio no está guardado" | `Match.report` y `_deeds` del modo, `AwardDesk`, `CharacterStore` |
| Una comprobación `MAL` en `premios` | `AwardTrial` dice cuál; la regla está en `Awards`, `AwardDesk` o `CharacterStore` |
| "copa: no llegó al final" | `Cup`, `Journey` (son tres mapas seguidos) o la partida de la ronda en la que se quedó |
| "no se quedó a mirar" o "no apostó" | `Cup.follow` y `Cup.bet`, `Match.watch`, `CupView` |
| Una comprobación `MAL` en `copa-casos` | `CupTrial` dice cuál; la regla está en `Cup`, `CupPlan` o `MatchMaker` |
| "no recuperó su sitio" | `Match.keep_seat`, `TeamMatch` y `MatchMaker._seat_of` |
| "no llegó a jugar" | `servidor.log`: puerto ocupado, versión distinta o nombre repetido |

No cubre lo que se ve u oye: con `--headless` no se crean los animales del cliente. Para comprobar una pieza visual sin ventana, escribe un script temporal `extends SceneTree` que la instancie y ejecútalo con `godot --headless --path . -s`. Bórralo después.

Informa de lo comprobado y de lo que el usuario tiene que mirar jugando. No des por visto algo visual que no has visto.
