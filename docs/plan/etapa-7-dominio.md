# Etapa 7. Dominio

[6. Gallinero](etapa-6-gallinero.md) · [Plan](README.md) · Siguiente: [8. Copa](etapa-8-copa.md)

**Objetivo:** un modo por equipos en el que importa repartirse, no solo pelear bien.

**Dónde:** en un mapa propio, unas ruinas, al que se entra por un [portal](portales.md) blanco en el bosque del noreste.

## Cómo se juega

- De 3 contra 3 a 5 contra 5, con bots en los huecos.
- Tres zonas: una cerca de cada base y otra en el centro. **Cada zona tuya da 1 punto por segundo.** Gana quien llegue a 200, o quien lleve más a los 6 minutos. Con empate, gana la siguiente zona capturada.
- Si te derriban al vacío, reapareces en tu base a los 5 segundos, protegido durante 2.

| Quién hay en la zona | Qué pasa |
|---|---|
| Solo tu equipo | En 5 segundos es vuestra. Si era del rival, primero queda neutral: 10 en total |
| Los dos equipos | Se para donde estaba |
| Nadie | Sigue siendo de su dueño; lo que estaba a medias se deshace |

## Decisiones

| Decisión | Por qué |
|---|---|
| Varios no capturan más deprisa que uno | Si no, lo mejor sería ir siempre todos juntos |
| Las zonas tienen el borde peligroso | Los empujones deben servir para echar a la gente |
| Sin nada que llevar encima | Es lo que lo distingue de Banderas y del Gallinero |

## Pasos

### 7.1 El mapa, primero en bruto

- [x] `escenas/mapas/Ruinas.tscn` simétrico, con cajas grises: dos bases, tres zonas y caídas junto a ellas
- [x] De tu base a tu zona, unos 6 segundos; al centro, unos 10; a la del rival, unos 16
- [x] Cada zona tiene al menos dos entradas
- [ ] Jugado en bruto **antes** de decorarlo *(tú)*
- [x] Portal, imagen, objetivo y consejos de la pantalla de carga

### 7.2 La zona

- [x] `src/Shared/ControlZone.gd`: lugar y radio, para arrastrarla al mapa y rellenarla en el inspector
- [x] El servidor guarda dueño y progreso. No cuentan los derribados ni los que esperan reaparecer
- [x] Se avisa solo cuando algo cambia; el cliente anima lo de en medio
- [x] Quien llega tarde o se reconecta recibe el estado actual

### 7.3 El modo

- [x] `src/Server/DominionMode.gd` sobre `Match` (ahora, sobre `TeamMatch`), con los equipos, la sustitución y la reaparición de Banderas
- [x] Lo que sea igual en Banderas, Gallinero y Dominio se saca a una clase común. Con tres casos ya se ve qué es de verdad igual
- [x] Puntos contados en ticks en el servidor

### 7.4 Información

- [x] Tres iconos arriba con dueño y progreso. Se distinguen también por la forma, no solo por el color
- [x] En el mundo: aro en el suelo y bandera que sube (`BanderaAzul` y `BanderaRoja` ya existen)
- [x] Avisos con sonido: capturada, perdida, en disputa, y a 20 puntos del final
- [x] Avisos de equipo de Banderas, ahora con la zona: "Voy al centro"
- [x] Resumen: capturas, segundos en zona y derribos

### 7.5 Bots que se reparten

- [x] Un reparto por equipo, no cada bot por su cuenta: valora cada zona según distancia, dueño y cuántos hay
- [x] Una asignación dura al menos 4 segundos, salvo que la zona se resuelva antes
- [x] Tienen en cuenta a las personas: si vas al centro, no te siguen todos
- [x] En una zona pelean con lo aprendido en la arena, sin salirse de ella

### 7.6 Prueba automática

- [x] Partida de bots con reloj acortado, con y sin `LAG=150`: termina y las zonas cambian de dueño
- [x] Casos: dos equipos a la vez, dueño que se desconecta dentro, los dos llegan a 200 en el mismo tick
- [x] 50 partidas entre bots iguales: ningún lado del mapa gana más del 60 %

## Cómo quedó

- Las piezas nuevas están en la guía: [la zona en la red](../guia/3-red-y-movimiento.md#la-zona), [las ruinas](../guia/4-mundo-y-animales.md#las-ruinas-de-dominio), [lo que se ve](../guia/5-cliente.md#dominio) y [cómo ajustarlo](../guia/6-recetas.md#cambiar-dominio).
- **El mapa se decoró sin que lo jugaras en bruto.** Son bloques sueltos: se puede cambiar sin rehacerlo, y los bots encuentran el camino solos.
- **Tiempos medidos:** 7 segundos a tu zona, 9 al centro y 16 a la del rival. Cada zona tiene tres o cuatro entradas.
- **Equilibrio:** en 210 partidas de bots, el lado azul ganó 105. Por separado, 67 de 120 con 3 por equipo y 38 de 90 con 5: es lo que baila el azar con tan pocas.
- **Ritmo:** con bots, unos 3 minutos por partida, y las zonas cambian de manos entre 16 y 21 veces. Quien va perdiendo a la mitad gana entre un 15 y un 17 %.
- **Empate:** los puntos se paran y decide la siguiente captura. Si en 2 minutos nadie captura, queda en empate.
- **`TeamMatch`** reúne lo que era igual en Banderas, Gallinero y Dominio. Las pruebas de los dos primeros dan lo mismo que antes de sacarlo.
- **Los bots** salen como mucho metro y medio de su zona al perseguir a alguien.
- **Un fallo mío que cazó `probar.sh`:** el poste nuevo estaba en la salida de la carrera del valle y un bot se quedaba clavado contra él. Movido.

**Falta por mirar o decidir** *(tú)*: si es divertido, si un 15-17 % de remontadas es poco, los cuatro sonidos (hechos por código), el mando y todo lo de la PS4.

## Lista cuando

- [x] Una partida normal tiene al menos 6 cambios de dueño
- [x] Quien va perdiendo a la mitad gana algunas veces
- [ ] Se entiende quién gana sin leer nada *(tú)*
- [ ] [Lista de cierre](README.md#lista-de-cierre-igual-para-todas)
