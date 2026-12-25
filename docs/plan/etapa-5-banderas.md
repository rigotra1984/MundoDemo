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

- [x] `escenas/mapas/Banderas.tscn` simétrico: dos bases, puente, túnel y río
- [x] Cruzar por el puente cuesta entre 15 y 20 segundos; las otras rutas, entre un 20 y un 40 % más
- [ ] Jugado en bruto **antes** de decorarlo *(tú)*
- [x] Portal rojo y azul en el claro del bosque sur
- [x] Imagen, objetivo y consejos de su pantalla de carga
- [x] Decorado con lo que ya hay: banderas, torres, casas azules. Las rojas hay que conseguirlas o teñirlas

### 5.2 La bandera

- [x] Estados en el servidor: en casa, llevada, en el suelo. Nunca dos a la vez, ni perdida
- [x] Quien llega tarde o se reconecta recibe el estado actual
- [x] Se suelta al ser golpeado, desconectarse, caer o querer (Círculo en tierra, X en teclado; en el agua siguen siendo bucear)
- [x] Si cae donde no se llega, vuelve a casa
- [x] El freno de quien la lleva va en `MotorState`, para que se prediga

### 5.3 El modo

- [x] `src/Server/FlagMode.gd` sobre `Match`
- [x] Cuántos caben y si hay equipos lo dice cada modo: hoy `Door` solo distingue la arena, y fuera de ella caben 8
- [x] Reparto de equipos: igual número de personas en cada uno, y bots en los huecos
- [x] Quien se va es sustituido por un bot; quien vuelve recupera su sitio
- [x] Reaparición protegida 2 segundos

### 5.4 Información

- [x] Marcador, tiempo y dónde está cada bandera
- [x] Indicador en el borde de la pantalla hacia las banderas
- [x] Avisos con sonido: cogida, soltada, devuelta, capturada
- [x] El alcance de 90 m no oculta al portador: su posición se manda siempre
- [x] Avisos rápidos de equipo en la rueda de acciones: "Defiendo", "Ataco", "Ayuda". No hace falta teclado
- [x] Resumen final: capturas, devoluciones, derribos y mejor jugador

### 5.5 Bots con objetivos

- [x] Rutas por puntos para puente, cueva y agua
- [x] Papeles: atacante, defensor y escolta. Cambian según el marcador
- [x] Un equipo de bots captura a uno de bots; ninguna partida se queda parada
- [ ] Offline 5 contra 5 dentro de los FPS de la etapa 0 *(tú)*

### 5.6 Prueba automática

- [x] Partida de bots a 1 captura, con reloj acortado
- [x] Casos: coger las dos banderas a la vez, soltarla en el agua, desconexión del portador, captura en el último tick

## Cómo quedó

- Las piezas nuevas están en la guía: [la bandera en la red](../guia/3-red-y-movimiento.md#la-bandera), [el campo](../guia/4-mundo-y-animales.md#el-campo-de-banderas), [lo que se ve](../guia/5-cliente.md#las-banderas) y [cómo ajustarlo](../guia/6-recetas.md#cambiar-la-guerra-de-banderas).
- **El mapa se decoró sin que lo jugaras en bruto.** El terreno son bloques sueltos: se puede cambiar sin rehacer el decorado.
- **Cruzar** cuesta 17,5 s por el puente, 21,9 por la cueva (+25 %) y 21,2 por el agua (+22 %).
- **Caer al río:** si te tira un rival, cuenta como derribo y vuelves a tu base. Si saltas tú, es la ruta submarina.
- **Un toque no basta:** la bandera se suelta con un empujón de algo más de un tercio de carga, la Zancadilla o el Torbellino.
- **Una bandera en el agua flota**, para que se vea y se pueda coger nadando.
- **El sitio se guarda mientras dure la partida** si se corta la conexión o sales al menú. Si abandonas la partida, no.
- **Los avisos de equipo** ocupan las tres primeras acciones de la rueda durante la partida, y los bots los obedecen.
- **Las casas rojas** son las azules teñidas con un shader.
- **Un fallo antiguo que salió aquí:** salir del mundo y volver enseguida, con latencia, podía dejar al servidor sin hacer caso a tus teclas medio minuto. Arreglado.

**Falta por mirar o decidir** *(tú)*: si es divertido, si los bots parecen un equipo, los seis sonidos (hechos por código), el mando y todo lo de la PS4. Con 10 jugadores y dos orillas, es el modo más pesado hasta ahora.

## Lista cuando

- [x] Las tres rutas se usan en una partida normal
- [ ] Una partida offline con bots es entretenida por sí sola *(tú)*
- [ ] [Lista de cierre](README.md#lista-de-cierre-igual-para-todas)
