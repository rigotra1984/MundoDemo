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

- [ ] `FaunaSim` recibe de fuera el suelo (altura y si se puede pisar) y la población. El valle se comporta igual que antes
- [ ] `Fauna.pack` manda posiciones relativas al origen del mapa y el cliente se lo suma. Sube `Protocol.VERSION`
- [ ] Una simulación por partida, que muere con ella. A cada jugador le llega solo la de su mapa
- [ ] Al viajar, el cliente borra los animales del sitio anterior

### 6.2 El mapa

- [ ] `escenas/mapas/Gallinero.tscn` simétrico y en bruto: valla, dos corrales, centro y obstáculos para acorralar
- [ ] Jugado en bruto **antes** de decorarlo *(tú)*
- [ ] Portal, imagen, objetivo y consejos de la pantalla de carga

### 6.3 Arrear

- [ ] Las gallinas huyen en dirección contraria a la media de quienes las asustan, y tienden a ir juntas
- [ ] Contra una valla resbalan hacia un lado; ninguna pasa más de 5 segundos atascada
- [ ] Una persona sola puede meter tres en su corral en menos de 40 segundos

### 6.4 Coger, llevar y soltar

- [ ] Estados en el servidor: suelta, en brazos, en un corral. Si dos la cogen en el mismo tick, gana el más cercano
- [ ] El freno, el soltar y el contador que evita falsas correcciones son los de la bandera, en `MotorState`
- [ ] Se suelta al ser golpeado, desconectarse o querer
- [ ] Se ve en brazos: clip `PickUp` y gallina pegada al personaje, también en los demás

### 6.5 El modo

- [ ] `src/Server/HenMode.gd` sobre `Match`, y su línea en `MatchMaker.MODES`
- [ ] Marcador con las gallinas de cada corral y el tiempo; aviso con sonido cuando te roban
- [ ] Último minuto con música o sonido más tenso, y recuento final corral por corral
- [ ] Resumen: gallinas metidas, robadas y mejor jugador

### 6.6 Bots

- [ ] Papeles: arrear, robar y defender. Con ventaja al final, defienden más
- [ ] No se amontonan todos tras la misma gallina
- [ ] Tres niveles, como en los demás modos

### 6.7 Prueba automática

- [ ] Partida de bots con reloj acortado, con y sin `LAG=150`: termina, con gallinas en algún corral
- [ ] El número total de gallinas nunca cambia
- [ ] Casos: dos cogen la misma, desconexión con una en brazos, y tiempo agotado con una en brazos (no cuenta)

## Lista cuando

- [ ] Robar en el último minuto cambia algunas partidas
- [ ] Los animales del valle siguen como antes
- [ ] Alguien grita por una gallina *(tú)*
- [ ] [Lista de cierre](README.md#lista-de-cierre-igual-para-todas)
