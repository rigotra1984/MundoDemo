# Etapa 4. Clases y habilidades

[3. Arena](etapa-3-arena.md) · [Plan](README.md) · Siguiente: [5. Banderas](etapa-5-banderas.md)

**Objetivo:** que elegir personaje importe. Cada clase cambia **una** habilidad; correr, saltar, empujar y esquivar son iguales para todos.

**Dónde:** en la arena de la etapa 3, más una zona de práctica en el valle.

## Habilidades

Se usan con **R1 + Cuadrado** o **G**. Las recargas son las que han salido del torneo; entre paréntesis, la del plan.

| Clase | Habilidad | Recarga | Se contrarresta |
|---|---|---|---|
| Caballero | **Escudo:** 1,5 s sin que te empujen de frente; el que lo intenta rebota. Andas a un cuarto de tu velocidad | 15 s (10) | Esperar, o ir por detrás |
| Bárbaro | **Torbellino:** empuja a todos a 3 m | 9 s (10) | Se ve venir medio segundo; esquivar |
| Mago | **Parpadeo:** aparece 6 m más allá, hacia donde se mueve, sin cruzar paredes | 8 s | Adivinar dónde sale |
| Pícara | **Zancadilla:** carrera corta que derriba y, en la etapa 5, hará soltar lo que lleves | 10 s (9) | Saltarla |
| Explorador | **Trampa:** en el suelo; quien la pisa cojea 2 s, sin esquivas ni habilidad | 6 s (12) | Se ve de cerca; rodearla |

R1 ya se usa con la cruceta para los gestos 5 a 8; con Cuadrado no choca.

La rueda de acciones (L1 o Tab) nació como prueba de concepto con los gestos. **Queda disponible para poderes** u otras acciones; los gestos pueden irse a otro sitio.

## Pasos

### 4.1 Base

- [x] `PlayerInput.ABILITY`; recarga y tiempo activo en `MotorState`
- [x] `src/Shared/Abilities.gd`: una tabla con nombre, recarga, duración, alcance y animación
- [x] La clase llega a `PlayerMotor` al crearlo, igual en cliente y servidor
- [x] Lo que te mueve a ti (parpadeo, carrera) se predice; lo que afecta a otros lo decide el servidor
- [x] En carrera las habilidades están apagadas, para que los récords sean comparables

### 4.2 Una a una

Cada una se termina antes de empezar la siguiente: lógica, animación, sonido, efecto y bot que la usa.

- [x] Escudo (`Blocking`, `Block_Hit`)
- [x] Torbellino (`2H_Melee_Attack_Spin`)
- [x] Parpadeo (`Spellcast_Shoot`), sin atravesar paredes ni quedar dentro de un objeto
- [x] Zancadilla (`Dodge_Forward`, y `Lie_StandUp` en la víctima)
- [x] Trampa: objeto del servidor, una por jugador, desaparece a los 30 s y al acabar la ronda

### 4.3 Que se entienda

- [x] Icono con recarga en pantalla
- [x] Descripción en `CreateScreen` y `SelectScreen`
- [x] Armas visibles solo en partida: hoy `CharacterVisual.apply` las oculta siempre
- [x] Zona de práctica junto a las dianas, con un bot quieto

### 4.4 Equilibrio

- [x] Torneo automático de bots, 200 combates por emparejamiento, repartidos en procesos paralelos
- [x] Ninguna clase gana más del 60 % ni menos del 40 % en total
- [x] Los números se cambian solo en `Abilities.gd`

El torneo detecta desequilibrios grandes entre bots; quién abusa de qué lo dirán las personas.

## Cómo quedó

- Las piezas nuevas están en la guía: [qué se predice de cada habilidad](../guia/3-red-y-movimiento.md#habilidades), [la zona de práctica](../guia/4-mundo-y-animales.md#la-zona-de-práctica) y [cómo cambiar una habilidad](../guia/6-recetas.md#cambiar-una-habilidad).
- **La zona de práctica es parte del mapa**, no un modo: un círculo de piedras junto a la diana. Dentro se puede pelear también con otras personas; quien no quiera, no entra.
- **La Zancadilla no protege a la víctima**, al revés que un empujón: tirada en el suelo es cuando hay que empujarla.
- **Las trampas viajan en la foto** y solo si las puedes ver, así que un cliente tramposo no las descubre.
- **El Parpadeo** se probó 3000 veces por la aldea: ninguna cruzó una pared ni dejó a nadie atascado.
- **El torneo** (`scripts/torneo.sh`) juega 200 rondas, no partidas al mejor de 5, por pareja. Último resultado, en porcentaje de rondas ganadas:

| Bots | Caballero | Bárbaro | Mago | Pícara | Explorador |
|---|---|---|---|---|---|
| Normales | 58 | 49 | 49 | 51 | 42 |
| Difíciles | 57 | 47 | 48 | 58 | 41 |

- **El Explorador es el más flojo**, sobre todo contra el Caballero (gana entre el 28 y el 38 %). Un bot no sabe dónde poner la trampa para molestar; una persona quizá sí. Es lo primero que hay que mirar jugando.
- El torneo es de uno contra uno. Con seis en la arena, el Torbellino debería valer más: no está medido.

**Falta por mirar o decidir** *(tú)*: los sonidos (hechos por código), si el impulso del Torbellino se ve venir, si las trampas se ven a tiempo y todo lo de la PS4.

## Lista cuando

- [ ] Las cinco clases tienen a alguien que las prefiera *(tú)*
- [x] Correcciones en 0 usando cada habilidad con `LAG=150`
- [ ] [Lista de cierre](README.md#lista-de-cierre-igual-para-todas)
