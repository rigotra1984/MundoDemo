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

- [ ] Cada modo sabe dar su clasificación: una lista ordenada de jugadores, sin más detalles
- [ ] `src/Server/Cup.gd`: participantes, ronda actual y quién sigue. No sabe de gallinas ni de circuitos
- [ ] `MatchMaker` lleva a la gente de un mapa al siguiente sin pasar por el valle, y mantiene a qué portal volver
- [ ] El mapa anterior se cierra cuando todos han salido de él
- [ ] Al acabar o abandonar, apareces delante del portal violeta

### 8.2 Entre rondas

- [ ] Pantalla con la clasificación, los que pasan y lo que viene. Hace de pantalla de carga del siguiente mapa
- [ ] Si alguien no carga a tiempo, un bot ocupa su sitio
- [ ] Quien se desconecta es sustituido por un bot, y recupera el sitio si vuelve y el bot sigue dentro

### 8.3 Mirar

En la arena los eliminados miran desde una grada. Aquí hay que poder mirar una partida en la que no has jugado y en un mapa grande.

- [ ] `Match` admite espectadores: no cuentan como jugadores ni frenan el inicio
- [ ] Eliges a quién seguir. El servidor manda lo que rodea **al seguido**, no a ti: el alcance es de 90 m
- [ ] Un espectador no puede hacer nada en la partida, aunque su cliente lo pida
- [ ] Apuesta con un botón antes de cada ronda, y al final quién acertó más
- [ ] Salir al valle en cualquier momento

### 8.4 El portal cerrado

- [ ] El personaje guarda qué modos ha terminado
- [ ] Los personajes antiguos no pierden nada: un tiempo en el circuito grande o un récord de supervivencia cuentan
- [ ] Portal apagado, con la lista de lo que falta al acercarse. Lo comprueba el servidor
- [ ] En grupo, entra quien lo tenga abierto

### 8.5 El final

- [ ] Podio en la aldea o en la arena, con música, confeti y tiempo para los gestos
- [ ] Copas ganadas, guardadas en `records`

### 8.6 Prueba automática

- [ ] Una Copa de 7 bots y una persona simulada llega al campeón, con rondas acortadas y con `LAG=150`
- [ ] Casos: la persona cae en cada una de las rondas, se desconecta entre dos mapas, y todas las personas se van (la Copa se cierra)
- [ ] Al terminar no queda ningún mapa cargado

## Lista cuando

- [ ] Una Copa entera dura entre 10 y 15 minutos
- [ ] Quien cae en la primera ronda se queda a mirar *(tú)*
- [ ] En la PS4, tres cambios de mapa seguidos sin cierres *(tú)*
- [ ] [Lista de cierre](README.md#lista-de-cierre-igual-para-todas)
