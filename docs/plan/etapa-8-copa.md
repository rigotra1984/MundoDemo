# Etapa 8. Copa del Valle

[7. Dominio](etapa-7-dominio.md) · [Plan](README.md) · Siguiente: [9. Cueva](etapa-9-cueva.md)

**Objetivo:** juntar lo anterior en un torneo corto, con eliminados y un campeón.

**Dónde:** en los mapas que ya existen. Se entra por un [portal](portales.md) violeta junto a la capilla, cerrado hasta completar los modos que la forman.

## Cómo se juega

Son 8 participantes, con bots en los huecos. Unos 12 minutos.

| Ronda | Mapa | Juegan | Pasan |
|---|---|---|---|
| 1. Carrera | Circuito grande | 8 | Los 6 primeros |
| 2. Gallinero, 3 contra 3 | Gallinero | 6 | Los 3 del equipo ganador y el mejor del otro |
| 3. Final, todos contra todos | Arena del Lago | 4 | El campeón |

- Los equipos de la ronda 2 se reparten por el puesto en la carrera: 1, 4 y 6 contra 2, 3 y 5.
- Entre rondas, 10 segundos de clasificación con quién pasa y quién no.
- Al terminar, podio con los tres primeros y sus gestos.
- El portal se abre al haber **terminado** una carrera en el circuito grande, un gallinero y una arena. No hace falta ganar.

## Decisiones

| Decisión | Por qué |
|---|---|
| El eliminado puede mirar y apostar, o irse sin castigo | Obligar a esperar echa a la gente |
| Apostar no da ninguna ventaja; solo se ve quién acertó | Nadie debe poder influir desde fuera |
| Sin revancha entre rondas | La revancha es de la Copa entera |
| Dominio y Banderas se quedan fuera | Son más largos. Se puede variar más adelante |

## Pasos

### 8.1 Una partida de partidas

Hoy cada `Match` tiene un mapa, y al cerrarse devuelve a todos al valle.

- [x] Cada modo sabe dar su clasificación: una lista ordenada de jugadores, sin más detalles
- [x] `src/Server/Cup.gd`: participantes, ronda actual y quién sigue. No sabe de gallinas ni de circuitos
- [x] `MatchMaker` lleva a la gente de un mapa al siguiente sin pasar por el valle, y mantiene a qué portal volver
- [x] El mapa anterior se cierra cuando todos han salido de él
- [x] Al acabar o abandonar, apareces delante del portal violeta

### 8.2 Entre rondas

- [x] Pantalla con la clasificación, los que pasan y lo que viene. Hace de pantalla de carga del siguiente mapa
- [x] Si alguien no carga a tiempo, un bot ocupa su sitio
- [x] Quien se desconecta es sustituido por un bot, y recupera el sitio si vuelve y el bot sigue dentro

### 8.3 Mirar

En la arena los eliminados miran desde una grada. Aquí hay que poder mirar una partida en la que no has jugado y en un mapa grande.

- [x] `Match` admite espectadores: no cuentan como jugadores ni frenan el inicio
- [x] Eliges a quién seguir. El servidor manda lo que rodea **al seguido**, no a ti: el alcance es de 90 m
- [x] Un espectador no puede hacer nada en la partida, aunque su cliente lo pida
- [x] Apuesta con un botón antes de cada ronda, y al final quién acertó más
- [x] Salir al valle en cualquier momento

### 8.4 El portal cerrado

- [x] El personaje guarda qué modos ha terminado
- [x] Los personajes antiguos no pierden nada: un tiempo en el circuito grande o un récord de supervivencia cuentan
- [x] Portal apagado, con la lista de lo que falta al acercarse. Lo comprueba el servidor
- [x] En grupo, entra quien lo tenga abierto

### 8.5 El final

- [x] Podio en la aldea o en la arena, con música, confeti y tiempo para los gestos
- [x] Copas ganadas, guardadas en `records`

### 8.6 Prueba automática

- [x] Una Copa de 7 bots y una persona simulada llega al campeón, con rondas acortadas y con `LAG=150`
- [x] Casos: la persona cae en cada una de las rondas, se desconecta entre dos mapas, y todas las personas se van (la Copa se cierra)
- [x] Al terminar no queda ningún mapa cargado

## Cómo quedó

- Las piezas nuevas están en la guía: [quién hace qué](../guia/2-arquitectura.md#partidas), [mirar y viajar](../guia/3-red-y-movimiento.md#mirar-a-otro-y-viajar-entre-rondas), [lo que se ve](../guia/5-cliente.md#la-copa) y [cómo cambiarla](../guia/6-recetas.md#cambiar-la-copa).
- **Dura menos de lo previsto:** con bots, unos 9 minutos, y no 12. La carrera se lleva algo más de 2, el gallinero 4 y la final entre 1 y 2. Los bots se tiran al agua enseguida; entre personas la final debería alargarse. Si se queda corta, lo más fácil es alargar los descansos de `Cup.gd` o pedir más rondas en la arena.
- **El podio está en la arena**, donde se juega la final: así no hace falta otro viaje.
- **Quien se desconecta y vuelve** entra como quien mira, y al cargar el mapa ocupa el sitio de su bot. Si el bot ya ha caído, sigue mirando.
- **Los bots celebran** en el podio cada 4 segundos; las personas, con su rueda de gestos.
- **Un fallo que ya había:** al volver a una partida por equipos tras desconectarte no veías a los bots que ya estaban en ella. Corregido.
- **Un fallo nuevo que cazó la prueba:** el segundo viaje seguido decía "No se pudo cargar el mapa", porque `Journey` miraba la carga antes de pedirla. Corregido.
- **Prueba:** `probar.sh` juega dos Copas sin conexión con el gallinero de un minuto, en una corriendo y en la otra cayendo en la primera ronda. Online se probó aparte, con dos personas simuladas a 0 y a 150 ms: dura casi 8 minutos y no cabe en la prueba automática.

**Falta por mirar o decidir** *(tú)*: si es divertido, si 9 minutos son pocos, la fanfarria (hecha por código), el mando y todo lo de la PS4.

## Lista cuando

- [ ] Una Copa entera dura entre 10 y 15 minutos
- [ ] Quien cae en la primera ronda se queda a mirar *(tú)*
- [ ] En la PS4, tres cambios de mapa seguidos sin cierres *(tú)*
- [ ] [Lista de cierre](README.md#lista-de-cierre-igual-para-todas)
