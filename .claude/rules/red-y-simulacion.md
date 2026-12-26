---
paths:
  - "src/Shared/**/*.gd"
  - "src/Server/**/*.gd"
  - "src/Client/LocalPlayer.gd"
  - "src/Client/RemotePlayer.gd"
---

# Red y simulación

- En `PlayerMotor.simulate()` no hay azar, reloj, cámara ni `delta`: el tiempo es `Protocol.DT`. Los otros jugadores solo entran por `PlayerInput.crowd`, que `Crowd` rellena igual en los dos lados. Se llama solo desde `_physics_process`.
- Un dato nuevo que cambie el movimiento y se recuerde entre ticks va en `MotorState` (`write`, `read`, `SIZE`) y en `capture`/`restore`.
- `pack`/`unpack` y `write`/`read` van en el mismo orden y tamaño. Si cambian, ajusta su `SIZE` si lo tiene.
- Mensaje nuevo: señal, `@rpc` y función `send_*` en `NetApi`, enviando con `_send` (nunca `rpc_id` directo: rompería el modo offline).
- Lo que se repite muchas veces por segundo, `unreliable` en el canal 1; lo que ocurre una vez, con garantía.
- En `GameServer`, cada manejador comprueba primero la sesión y, si hace falta, que el jugador esté dentro del mundo.
- `PlayerMotor.Anim`: lo nuevo, al final. `Hud` y `CharacterVisual` usan rangos.
- `CharacterOptions`: lo nuevo, al final de cada lista. Los personajes guardan el índice.
- `CharacterData.to_save`/`from_save`: no renombres claves; hay partidas guardadas. Un campo nuevo necesita valor por defecto.
- `TICK_RATE` es 60 porque es el valor por defecto de Godot. Si lo cambias, cambia también `physics_ticks_per_second` en `project.godot`.
