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

- [ ] `escenas/mapas/Ruinas.tscn` simétrico, con cajas grises: dos bases, tres zonas y caídas junto a ellas
- [ ] De tu base a tu zona, unos 6 segundos; al centro, unos 10; a la del rival, unos 16
- [ ] Cada zona tiene al menos dos entradas
- [ ] Jugado en bruto **antes** de decorarlo *(tú)*
- [ ] Portal, imagen, objetivo y consejos de la pantalla de carga

### 7.2 La zona

- [ ] `src/Shared/ControlZone.gd`: lugar y radio, para arrastrarla al mapa y rellenarla en el inspector
- [ ] El servidor guarda dueño y progreso. No cuentan los derribados ni los que esperan reaparecer
- [ ] Se avisa solo cuando algo cambia; el cliente anima lo de en medio
- [ ] Quien llega tarde o se reconecta recibe el estado actual

### 7.3 El modo

- [ ] `src/Server/DominionMode.gd` sobre `Match`, con los equipos, la sustitución y la reaparición de Banderas
- [ ] Lo que sea igual en Banderas, Gallinero y Dominio se saca a una clase común. Con tres casos ya se ve qué es de verdad igual
- [ ] Puntos contados en ticks en el servidor

### 7.4 Información

- [ ] Tres iconos arriba con dueño y progreso. Se distinguen también por la forma, no solo por el color
- [ ] En el mundo: aro en el suelo y bandera que sube (`BanderaAzul` y `BanderaRoja` ya existen)
- [ ] Avisos con sonido: capturada, perdida, en disputa, y a 20 puntos del final
- [ ] Avisos de equipo de Banderas, ahora con la zona: "Voy al centro"
- [ ] Resumen: capturas, segundos en zona y derribos

### 7.5 Bots que se reparten

- [ ] Un reparto por equipo, no cada bot por su cuenta: valora cada zona según distancia, dueño y cuántos hay
- [ ] Una asignación dura al menos 4 segundos, salvo que la zona se resuelva antes
- [ ] Tienen en cuenta a las personas: si vas al centro, no te siguen todos
- [ ] En una zona pelean con lo aprendido en la arena, sin salirse de ella

### 7.6 Prueba automática

- [ ] Partida de bots con reloj acortado, con y sin `LAG=150`: termina y las zonas cambian de dueño
- [ ] Casos: dos equipos a la vez, dueño que se desconecta dentro, los dos llegan a 200 en el mismo tick
- [ ] 50 partidas entre bots iguales: ningún lado del mapa gana más del 60 %

## Lista cuando

- [ ] Una partida normal tiene al menos 6 cambios de dueño
- [ ] Quien va perdiendo a la mitad gana algunas veces
- [ ] Se entiende quién gana sin leer nada *(tú)*
- [ ] [Lista de cierre](README.md#lista-de-cierre-igual-para-todas)
