# Etapa 1. Carrera contrarreloj

[Plan](README.md) · Siguiente: [2. Rivales](etapa-2-rivales.md)

**Objetivo:** correr un circuito del valle contra el reloj, solo, offline u online. Responde a la pregunta importante: **¿moverse por aquí con prisa es divertido?**

**Dónde:** en el valle actual, sin portal. El circuito es corto a propósito; el grande llega en la etapa 2, en su propio mapa.

**Fuera de esta etapa:** rivales, bots que compiten, empujones, premios.

## Cómo se juega

1. Pisas el círculo de salida, en la aldea. Cuenta atrás de 3 segundos.
2. Sigues los puntos de control en orden: **aldea → zona de saltos → muelle → plataformas sobre el lago → isla (meta)**.
3. Si caes al lago no te eliminan: nadas, que es más lento, y vuelves a subir. El agua es el castigo.
4. Al llegar ves tu tiempo, tu récord y la diferencia. Repetir es inmediato.

El tramo nuevo va del final del muelle a la isla, unos 20 m sobre el agua.

| Obstáculo | Qué hace | Qué enseña |
|---|---|---|
| Balsa del barquero (viajera) | Va y viene sobre el agua, y te lleva | Esperar el momento |
| Tronco giratorio | Barre una plataforma a la altura de los pies | Saltar a tiempo |
| Mazo péndulo | Cruza una pasarela y te tira | Pasar corriendo |

## Pasos

### 1.1 Reloj común

El obstáculo debe estar en el mismo sitio para el input 512 en el cliente y en el servidor, aunque lo procesen en momentos distintos. El reloj viaja con el jugador.

- [x] `MotorState`: campo `clock` (u32); actualizar `SIZE`, `write` y `read`
- [x] `PlayerMotor`: `simulate` suma 1 a `clock`; `capture` y `restore` lo incluyen
- [x] `NetApi.send_entered`: añadir el tick inicial, para que el cliente no empiece con una corrección
- [x] `GameServer`: si el reloj de un jugador se aleja más de 30 ticks del servidor (medio segundo), ponerlo en hora
- [x] `LocalPlayer._reconcile`: comparar también `clock`
- [x] Subir `Protocol.VERSION`
- [x] Comprobado: 0 correcciones, con y sin `LAG=150`

### 1.2 Obstáculos móviles

- [x] `src/Shared/Obstacle.gd`: `StaticBody3D` con `place(clock)`, que calcula su posición por fórmula y llama a `force_update_transform()`. **Nunca `AnimatableBody3D`** ([por qué](README.md#lo-que-ya-se-comprobó))
- [x] Tres tipos: viajera, giratorio y péndulo, con recorrido, periodo y desfase configurables
- [x] `simulate` coloca los obstáculos cercanos en su `clock` antes de moverse. El servidor lo repite para cada jugador
- [x] Ser llevado: un `StaticBody3D` no arrastra. Si estás encima, `simulate` te suma lo que se movió la plataforma en ese tick
- [x] Golpe de tronco y mazo: velocidad de empuje calculada por fórmula dentro de `simulate`, así se predice
- [x] No quedas atrapado ni atraviesas el suelo si te aplastan
- [x] En el cliente, el modelo se dibuja interpolado entre ticks y separado de la colisión
- [x] Un bot parado sobre la plataforma viajera un minuto: 0 correcciones, con y sin `LAG=150`
- [x] Un bot golpeado una y otra vez por el tronco: 0 correcciones

> **Si no sale:** plan B, detectar el contacto por fórmulas, como ya hace el agua en `WaterVolume.depth_at`, sin colisión de Godot. Si tampoco, los obstáculos solo empujan y no se pisan.

### 1.3 El circuito

- [x] Nodo `Carrera` en `Mundo.tscn`: salida, puntos de control numerados, meta y obstáculos
- [x] `src/Shared/RaceTrack.gd`: lee esos nodos y dice si una posición está dentro de cada zona
- [x] Usar los props que ya hay: banderas para los puntos, cajas y troncos para las pasarelas
- [x] Desde el agua se puede volver a subir en cada tramo
- [x] El recorrido no se puede saltar nadando directo: los puntos de control obligan a pasar por arriba
- [x] El recorrido normal de los bots y los animales no se estropea

### 1.4 La carrera en el servidor

- [x] `src/Server/RaceMode.gd`, separado de `GameServer`. Estados por jugador: libre → cuenta atrás → corriendo → terminado
- [x] Puntos en orden; saltarse uno no cuenta
- [x] Tiempo medido con los ticks del servidor
- [x] Salir antes de tiempo anula la cuenta atrás
- [x] Mensajes con garantía: estado de carrera, punto alcanzado y resultado. El cliente solo puede pedir "abandonar" y "volver al punto de control"
- [x] "Volver al punto de control" sin que el reloj se pare, como mucho una vez por segundo
- [x] Desconectarse o salir del mundo limpia la carrera

### 1.5 Lo que se ve y se oye

- [x] Cuenta atrás grande, cronómetro y "punto 2 de 5" en `Hud.gd`
- [x] El siguiente punto de control se distingue de lejos
- [x] Panel de resultado: tiempo, récord, **Repetir** y **Salir**, navegable con mando
- [x] En el menú de Options: volver al punto de control y abandonar, solo si estás corriendo
- [ ] Sonidos: cuenta atrás, punto, meta y récord. Hechos y conectados; falta oírlos *(tú)*
- [x] Al llegar, el personaje celebra (gesto que ya existe)

### 1.6 Récords

- [x] `CharacterData`: mejor tiempo por circuito en `to_save` y `from_save`. Los archivos viejos siguen valiendo
- [x] Se guarda al batirlo, no solo cada 10 segundos
- [x] Cartel en la salida con tu récord y los 5 mejores del servidor

### 1.7 Prueba automática

- [x] Bot corredor: `BotBrain` con la ruta del circuito, activado con un argumento nuevo
- [x] `probar.sh` lo lanza online y offline, y falla si no llega a la meta o hay correcciones
- [x] La prueba sigue durando cerca de un minuto

## Cómo quedó

- El tronco y el mazo golpean solo por fórmula, sin colisión (parte del plan B): así no pueden aplastar a nadie. La viajera sí es sólida.
- **Repetir** usa el mismo mensaje que "volver al punto de control": tras la meta, lleva a la salida.
- La viajera es una balsa a ras del agua con un barquero que rema. Él es decorado; la balsa es la que choca y te lleva.
- Las columnas de cajas y los postes del muelle llegan hasta el suelo.
- Si el servidor se para más de medio segundo, descarta inputs y hay alguna corrección. Ya era así.
- Son 5 puntos y la meta. Un bot tarda entre 20 y 25 segundos si no se cae.
- Al repetir inputs hay diferencias casi siempre de milésimas al rozar rocas, postes y el fondo del lago. Ya pasaba antes y no viene de los obstáculos.

## Lista cuando

- [ ] Una persona que no conoce el juego termina la carrera sin explicaciones
- [ ] Terminas y quieres repetir *(tú)*
- [ ] [Lista de cierre](README.md#lista-de-cierre-igual-para-todas)
