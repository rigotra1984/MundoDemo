# Etapa 5. Guerra de Banderas

[4. Clases](etapa-4-clases.md) · [Plan](README.md) · Siguiente: [6. Gallinero](etapa-6-gallinero.md)

**Objetivo:** el modo estrella. Dos equipos, dos bases, y tres formas de cruzar.

**Dónde:** en un mapa propio y grande, al que se entra por un [portal](portales.md) en el claro del bosque sur.

## Cómo se juega

- De 3 contra 3 a 5 contra 5, completando con bots. **Gana quien captura 3**, o quien lleve más a los 8 minutos; con empate, muerte súbita de 2 minutos.
- Coges la bandera rival al tocarla y la llevas a tu base. Solo puntúas si la tuya está en casa.
- Un golpe fuerte hace que la sueltes. Un compañero la recoge; un rival la devuelve al tocarla. Sola, vuelve a los 10 segundos.
- Con la bandera corres un 10 % menos y no usas tu habilidad.
- Si te derriban o caes, reapareces en tu base a los 5 segundos.

| Ruta | Ventaja | Riesgo |
|---|---|---|
| **Puente** | La más corta | Todos te ven y te pueden tirar |
| **Cueva** | Cubierta | Estrecha: mala para huir |
| **Bajo el agua** | Casi nadie mira | Lenta y sin empujones |

La ruta submarina es lo que ningún modo parecido tiene: aprovecha el buceo que ya existe.

## Pasos

### 5.1 El mapa, primero en bruto

- [ ] `escenas/arenas/Banderas.tscn` simétrico, con cajas grises: dos bases, puente, túnel y río
- [ ] Cruzar por el puente cuesta entre 15 y 20 segundos; las otras rutas, entre un 20 y un 40 % más
- [ ] Jugado en bruto **antes** de decorarlo *(tú)*
- [ ] Portal rojo y azul en el claro del bosque sur
- [ ] Imagen, objetivo y consejos de su pantalla de carga
- [ ] Decorado con lo que ya hay: banderas, torres, casas azules. Las rojas hay que conseguirlas o teñirlas

### 5.2 La bandera

- [ ] Estados en el servidor: en casa, llevada, en el suelo. Nunca dos a la vez, ni perdida
- [ ] Quien llega tarde o se reconecta recibe el estado actual
- [ ] Se suelta al ser golpeado, desconectarse, caer o querer (Círculo en tierra, X en teclado; en el agua siguen siendo bucear)
- [ ] Si cae donde no se llega, vuelve a casa
- [ ] El freno de quien la lleva va en `MotorState`, para que se prediga

### 5.3 El modo

- [ ] `src/Server/FlagMode.gd` sobre `Match`
- [ ] Cuántos caben y si hay equipos lo dice cada modo: hoy `Door` solo distingue la arena, y fuera de ella caben 8
- [ ] Reparto de equipos: igual número de personas en cada uno, y bots en los huecos
- [ ] Quien se va es sustituido por un bot; quien vuelve recupera su sitio
- [ ] Reaparición protegida 2 segundos

### 5.4 Información

- [ ] Marcador, tiempo y dónde está cada bandera
- [ ] Indicador en el borde de la pantalla hacia las banderas
- [ ] Avisos con sonido: cogida, soltada, devuelta, capturada
- [ ] El alcance de 90 m no oculta al portador: su posición se manda siempre
- [ ] Avisos rápidos de equipo en la rueda de acciones: "Defiendo", "Ataco", "Ayuda". No hace falta teclado
- [ ] Resumen final: capturas, devoluciones, derribos y mejor jugador

### 5.5 Bots con objetivos

- [ ] Rutas por puntos para puente, cueva y agua
- [ ] Papeles: atacante, defensor y escolta. Cambian según el marcador
- [ ] Un equipo de bots captura a uno de bots; ninguna partida se queda parada
- [ ] Offline 5 contra 5 dentro de los FPS de la etapa 0 *(tú)*

### 5.6 Prueba automática

- [ ] Partida de bots a 1 captura, con reloj acortado
- [ ] Casos: coger las dos banderas a la vez, soltarla en el agua, desconexión del portador, captura en el último tick

## Lista cuando

- [ ] Las tres rutas se usan en una partida normal
- [ ] Una partida offline con bots es entretenida por sí sola *(tú)*
- [ ] [Lista de cierre](README.md#lista-de-cierre-igual-para-todas)
