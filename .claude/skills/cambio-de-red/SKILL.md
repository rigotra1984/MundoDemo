---
name: cambio-de-red
description: Guía para cambios de MundoDemo que cruzan cliente y servidor, como mensajes nuevos, chat, combate, objetos, NPC o mecánicas de movimiento. Úsala antes de tocar NetApi, Protocol, PlayerInput, MotorState, Snapshot, PlayerMotor o GameServer.
---

# Cambios de red y movimiento

Lee antes `docs/guia/3-red-y-movimiento.md`.

## Elige el camino

- **Cambia cómo te mueves** (doble salto, correr con energía): va en `PlayerMotor.simulate`. La orden viaja en `PlayerInput.buttons` y lo que se recuerda, en `MotorState`. Cliente y servidor lo calculan igual.
- **Es una acción con resultado** (atacar, abrir un cofre): mensaje con garantía. El cliente pide y el servidor comprueba distancia, estado y ritmo, decide y avisa. No se predice salvo que se note lento.
- **Es estado continuo de otros** (vida de un vecino): va en `Snapshot`.
- **Es solo decorado:** no toques la red.

## Pasos

1. Di qué viaja, en qué sentido, cada cuánto y qué pasa si se pierde o si alguien miente.
2. Escribe el mensaje en `NetApi` como los demás y conéctalo en `GameServer._begin` y `GameClient.start`.
3. Valida en el servidor: sesión, dentro del mundo, rangos, longitudes y frecuencia.
4. Si alguien puede entrar tarde, asegúrate de que también recibe el estado (mira `_on_enter`).
5. Limpia al salir: `_leave_world` en el servidor y `_clear_world` en el cliente.
6. Sube `Protocol.VERSION`.
7. Usa la skill `probar-juego`, también con `LAG=150`. Las correcciones deben seguir en 0.
8. Actualiza el capítulo 3 de la guía.
