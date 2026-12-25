# Después de la etapa 5

[5. Banderas](etapa-5-banderas.md) · [Plan](README.md)

Las etapas 6 a 11 ya tienen su archivo con pasos, en el orden en que conviene hacerlas: cada una reutiliza algo de las anteriores. Están escritas **antes** de jugar las primeras, así que lo primero al empezar una es repasarla y corregir lo que haya cambiado. Los jugadores, puntos y segundos son valores para empezar a probar.

| Etapa | Por qué en este orden |
|---|---|
| [6. Gran Gallinero](etapa-6-gallinero.md) | Aprovecha los equipos y el llevar cosas de Banderas, y saca los animales del valle |
| [7. Dominio](etapa-7-dominio.md) | Casi todo está hecho. Con tres modos por equipos ya se ve qué código es común |
| [8. Copa del Valle](etapa-8-copa.md) | Necesita la carrera, el gallinero y la arena terminados |
| [9. Asalto a la Cueva](etapa-9-cueva.md) | Es la más grande, en dos entregas. Usa los animales fuera del valle de la 6 |
| [10. Premios](etapa-10-premios.md) | Hacen falta modos de los que ganar cosas |
| [11. Internet](etapa-11-internet.md) | Al final, para asegurar una sola vez todos los mensajes |

**Qué se puede mover:** el Gallinero puede ir antes que Banderas si apetece algo más ligero. Los Premios pueden adelantarse a la Cueva. El paso [11.1](etapa-11-internet.md#111-primero-comprobar-lo-que-puede-fallar) es corto y conviene hacerlo pronto, porque dice si la PS4 podrá jugar por internet.

## Lo que necesita cada modo nuevo

- Una clase que extienda `Match`, y su línea en `MatchMaker.MODES`.
- Su mapa en `escenas/mapas`, su portal y su pantalla de carga.
- Un cerebro para los bots, y su marcador.
- Su caso en `probar.sh`.

**Por arreglar en la etapa 5:** `Door.most()` y `Door.has_teams()` solo distinguen la arena de lo demás, y fuera de ella caben 8. Banderas necesita 10 y equipos. Cuántos caben y si hay equipos debería decirlo cada modo.
