# Plan: Torneo del Valle

De demo a juego: el valle es el punto de encuentro y desde él se entra a partidas cortas (3 a 8 minutos), solo con bots o con más gente. Mezcla los equipos, clases y objetivos de WoW con las caídas y empujones de Stumble Guys.

Se hace **una etapa cada vez**, y cada una deja algo que se puede jugar.

## Etapas

| Etapa | Qué se puede jugar al terminar | Tamaño | Depende de | Estado |
|---|---|---|---|---|
| [0. Medir en PS4](etapa-0-medir-ps4.md) | Lo de hoy, con números | Pequeño | — | Pendiente |
| [1. Carrera contrarreloj](etapa-1-contrarreloj.md) | Un circuito con obstáculos y tu mejor tiempo | Mediano | — | **Hecha; falta que la juegues** |
| [2. Carrera con rivales](etapa-2-rivales.md) | Carreras contra personas y bots, en el valle y en un mapa grande | Grande | 1 | **Hecha; falta que la juegues** |
| [3. Empujón y Arena del Lago](etapa-3-arena.md) | Combates de tirar al agua | Grande | 2 | **Hecha; falta que la juegues** |
| [4. Clases y habilidades](etapa-4-clases.md) | Cinco formas de jugar | Mediano | 3 | **Hecha; falta que la juegues** |
| [5. Guerra de Banderas](etapa-5-banderas.md) | El modo estrella, por equipos | Grande | 4 | **Hecha; falta que la juegues** |
| [6. Gran Gallinero](etapa-6-gallinero.md) | Robar gallinas por equipos | Mediano | 5 | **Hecha; falta que la juegues** |
| [7. Dominio](etapa-7-dominio.md) | Tres zonas que controlar por equipos | Mediano | 5 | **Hecha; falta que la juegues** |
| [8. Copa del Valle](etapa-8-copa.md) | Un torneo de tres rondas | Mediano | 2, 3 y 6 | **Hecha; falta que la juegues** |
| [9. Asalto a la Cueva](etapa-9-cueva.md) | Una cueva cooperativa con jefe | Muy grande | 4 y 6 | **Hecha; falta que la juegues** |
| [10. Premios](etapa-10-premios.md) | Capas, colores, gestos y títulos que ganar | Mediano | 8 y 9 | **Hecha; falta que la juegues** |
| [11. Internet](etapa-11-internet.md) | Lo mismo, fuera de casa | Grande | — | Pendiente |

El porqué de este orden, y qué se puede mover, en [Después de la etapa 5](etapas-siguientes.md).

La etapa 0 la haces tú en la consola y no frena a la 1, pero conviene tenerla antes de la 3, que junta más gente en pantalla.

## Dónde se juega cada cosa

El valle mide 200 × 200 m y no caben todos los modos. Se queda como **punto de encuentro**, y cada competencia tiene su mapa propio, al que se entra por un [portal](portales.md). Los portales están repartidos y hay que encontrarlos. Al terminar, vuelves a aparecer delante del tuyo.

| Etapa | Lugar | Mapa nuevo |
|---|---|---|
| 1. Contrarreloj | En el valle, de la aldea a la isla | No: es la prueba de los obstáculos, con un circuito corto |
| 2. Rivales | El circuito del valle y, **por portal**, un circuito grande | Sí. Aquí se construyen los portales |
| 3. Arena del Lago | **Por portal** | Sí, pequeño: una plataforma sobre agua |
| 4. Clases | La arena, y una zona de práctica en el valle | No |
| 5. Guerra de Banderas | **Por portal** | Sí, el más grande |
| 6. Gallinero y 7. Dominio | **Por portal** | Sí, uno cada uno |
| 8. Copa | Encadena los mapas anteriores | No |
| 9. Asalto a la Cueva | **Por portal**, en el fondo de la cueva | Sí, una cueva más grande |

Cada mapa es una escena aparte que se carga al entrar y se quita al salir, así que añadir mapas no hace más pesado el valle. Puede haber varias partidas a la vez, cada una en su copia del mapa.

## Decisiones tomadas

Si quieres cambiar una, mejor antes de la etapa que la usa.

| Decisión | Por qué |
|---|---|
| Sin barras de vida: los golpes empujan, aturden o hacen soltar cosas | Más fácil de equilibrar, más divertido y mejor con mando |
| Los premios son estéticos, nunca ventajas | Nadie pierde por llevar menos horas |
| Todo modo se juega también offline | Offline usa el mismo `GameServer`; solo hacen falta bots |
| Los bots viven en el servidor | Rellenan partidas igual offline y online |
| El tiempo oficial de una carrera lo mide el servidor | El cliente podría mentir |
| Los mapas nuevos van en el mismo mundo, a más de 1500 m del valle | `WaterVolume._all` es una lista común a todo el programa: dos mundos superpuestos mezclarían su agua. Lejos, además, el alcance de 90 m ya separa a la gente |
| Los personajes no chocan entre sí; solo se empujan con una acción | Chocar de verdad exige predecir a los demás y daría tirones |

## Lo que ya se comprobó

La mayor duda era si un obstáculo móvil se puede predecir sin correcciones. Se probó en un proyecto aparte con Godot 4.7.2 y Jolt en Mac, moviendo dos obstáculos por fórmula y repitiendo 300 ticks de golpe, como hace una corrección:

| Obstáculo | Diferencia al repetir |
|---|---|
| `StaticBody3D` + `force_update_transform()` tras moverlo | **0,00000 m** |
| `StaticBody3D` sin forzar | más de 5 m |
| `AnimatableBody3D`, forzando o no | más de 5 m |

Por eso los obstáculos serán `StaticBody3D` movidos por fórmula. Con red también sale bien (etapa 1): 0 correcciones con 0 y 150 ms. Falta en PS4.

## Cómo trabajamos cada etapa

1. Rama propia. Se repasa la etapa y se ajusta lo que haya cambiado.
2. Se hacen los pasos en orden, con un commit por paso. Cada paso deja el juego funcionando.
3. Se marca la casilla **solo cuando está comprobado**, no cuando está escrito.
4. Al final se pasa la lista de cierre, tú juegas y decides: seguir, ajustar o descartar.
5. Se actualiza la tabla de estado de arriba.

### Lista de cierre, igual para todas

- [ ] `./scripts/probar.sh` dice "Todo bien"
- [ ] `LAG=150 ./scripts/probar.sh` dice "Todo bien"
- [ ] Todo se puede hacer solo con el mando
- [ ] Funciona offline y online
- [ ] Un personaje guardado antes de la etapa se abre sin perder nada
- [ ] Si cambió un mensaje, un formato o el mapa, subió `Protocol.VERSION`
- [ ] Guía, README, controles y ayuda en pantalla al día
- [ ] Licencias de los assets nuevos anotadas
- [ ] El `.pkg` se abre en la PS4 y el modo nuevo se juega *(tú)*
- [ ] Es divertido *(tú)*

Las casillas con *(tú)* necesitan ojos, consola u opinión: `probar.sh` no ve pantallas ni oye sonido.
