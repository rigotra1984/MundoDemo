# Etapa 6. Gran Gallinero

[5. Banderas](etapa-5-banderas.md) · [Plan](README.md) · Siguiente: [7. Dominio](etapa-7-dominio.md)

**Objetivo:** el modo gamberro: perseguir gallinas mientras el otro equipo te roba las tuyas.

**Dónde:** en un mapa propio, una granja vallada, al que se entra por un [portal](portales.md) verde claro en las afueras de la aldea.

**Se apoya en la 5:** equipos, reaparición y llevar algo encima. Si se adelanta, esas piezas se construyen aquí y Banderas las aprovecha.

## Cómo se juega

- De 2 contra 2 a 4 contra 4, con bots en los huecos. Una partida dura 4 minutos.
- 12 gallinas y un gallo empiezan sueltos en el centro. Cada equipo tiene un corral abierto por un lado.
- Al acabar el tiempo, cada gallina en tu corral vale 1 y el gallo 3. **Solo cuenta el final**, así que robar en el último minuto decide. Con empate, gana quien tenga el gallo; si no lo tiene nadie, un minuto más.

| Acción | Mando | Teclado | Valores iniciales |
|---|---|---|---|
| Arrear | Acercarse | Acercarse | Huyen de ti a 3 m; andando despacio, a menos |
| Coger | Cuadrado, de un toque | F | A 1,5 m y de frente. Una cada vez |
| Soltar | Círculo | X | Sale corriendo hacia delante |
| Empujar | Cuadrado | F | Como en la arena; al que lleva una, se le escapa |

- Con una gallina en brazos corres un 10 % menos, como con la bandera, y no empujas ni usas tu habilidad. El gallo, además, se te escapa solo a los 6 segundos.
- Las de tu corral no se asustan de tu equipo, solo del rival.

## Decisiones

| Decisión | Por qué |
|---|---|
| Coger usa el botón de empujar; si hay un rival a tiro, se empuja | No gasta otro botón. Lo decide el servidor |
| Las habilidades están activas | Ya están equilibradas en la arena y dan variedad |
| El gallo es el modelo de la gallina, más grande y de otro color | No hay modelo de gallo. Si aparece uno con licencia compatible, se cambia |

## Pasos

### 6.1 Animales fuera del valle

Hoy no pueden salir: `FaunaSim` pisa las fórmulas de `Terrain` y `Cave`, y `Fauna.pack` manda centímetros en 16 bits, que llegan a ±327 m. Los mapas aparte empiezan a 2000 m.

- [x] `FaunaSim` recibe de fuera el suelo (altura y si se puede pisar) y la población. El valle se comporta igual que antes
- [x] `Fauna.pack` manda posiciones relativas al origen del mapa y el cliente se lo suma. Sube `Protocol.VERSION`
- [x] Una simulación por partida, que muere con ella. A cada jugador le llega solo la de su mapa
- [x] Al viajar, el cliente borra los animales del sitio anterior

### 6.2 El mapa

- [x] `escenas/mapas/Gallinero.tscn` simétrico y en bruto: valla, dos corrales, centro y obstáculos para acorralar
- [ ] Jugado en bruto **antes** de decorarlo *(tú)*
- [x] Portal, imagen, objetivo y consejos de la pantalla de carga

### 6.3 Arrear

- [x] Las gallinas huyen en dirección contraria a la media de quienes las asustan, y tienden a ir juntas
- [x] Contra una valla resbalan hacia un lado; ninguna pasa más de 5 segundos atascada
- [x] Una persona sola puede meter tres en su corral en menos de 40 segundos

### 6.4 Coger, llevar y soltar

- [x] Estados en el servidor: suelta, en brazos, en un corral. Si dos la cogen en el mismo tick, gana el más cercano
- [x] El freno, el soltar y el contador que evita falsas correcciones son los de la bandera, en `MotorState`
- [x] Se suelta al ser golpeado, desconectarse o querer
- [x] Se ve en brazos: clip `PickUp` y gallina pegada al personaje, también en los demás

### 6.5 El modo

- [x] `src/Server/HenMode.gd` sobre `Match`, y su línea en `MatchMaker.MODES`
- [x] Marcador con las gallinas de cada corral y el tiempo; aviso con sonido cuando te roban
- [x] Último minuto con música o sonido más tenso, y recuento final corral por corral
- [x] Resumen: gallinas metidas, robadas y mejor jugador

### 6.6 Bots

- [x] Papeles: arrear, robar y defender. Con ventaja al final, defienden más
- [x] No se amontonan todos tras la misma gallina
- [x] Tres niveles, como en los demás modos

### 6.7 Prueba automática

- [x] Partida de bots con reloj acortado, con y sin `LAG=150`: termina, con gallinas en algún corral
- [x] El número total de gallinas nunca cambia
- [x] Casos: dos cogen la misma, desconexión con una en brazos, y tiempo agotado con una en brazos (no cuenta)

## Cómo quedó

- Las piezas nuevas están en la guía: [la gallina en la red](../guia/3-red-y-movimiento.md#la-gallina), [la granja](../guia/4-mundo-y-animales.md#la-granja-del-gallinero), [lo que se ve](../guia/5-cliente.md#el-gallinero) y [cómo ajustarlo](../guia/6-recetas.md#cambiar-el-gallinero).
- **El mapa se decoró sin que lo jugaras en bruto.** Son vallas y objetos sueltos: se puede cambiar sin rehacerlo.
- **Arrear:** una persona sola mete tres en 26 segundos en el peor caso medido, y lo más que se atasca una gallina es 1,6.
- **Robar al final decide:** en 8 partidas de bots, el último minuto cambió el resultado de 4.
- **Un toque, no un golpe cargado:** si cargas el empujón, no coges nada.
- **Lo que está en brazos no cuenta** al acabar el tiempo.
- **Las vallas se saltan**, también con una gallina en brazos. Los animales no las cruzan.
- **El valle no cambia:** con la misma semilla, los animales hacen lo mismo que antes de separar `FaunaSim`.
- **`HenMode` repite parte de `FlagMode`** (equipos y sitios guardados). Es a propósito: se saca a una clase común en la [etapa 7](etapa-7-dominio.md), con tres casos delante.
- **Un fallo antiguo que salió aquí:** en los modos por equipos, los avisos tapaban la línea de instrucciones. Arreglado, también en las banderas.

**Falta por mirar o decidir** *(tú)*: si es divertido, si los bots parecen un equipo, los cuatro sonidos (hechos por código), el mando y todo lo de la PS4.

## Lista cuando

- [x] Robar en el último minuto cambia algunas partidas
- [x] Los animales del valle siguen como antes
- [ ] Alguien grita por una gallina *(tú)*
- [ ] [Lista de cierre](README.md#lista-de-cierre-igual-para-todas)
