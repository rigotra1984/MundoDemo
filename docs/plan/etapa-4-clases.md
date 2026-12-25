# Etapa 4. Clases y habilidades

[3. Arena](etapa-3-arena.md) · [Plan](README.md) · Siguiente: [5. Banderas](etapa-5-banderas.md)

**Objetivo:** que elegir personaje importe. Cada clase cambia **una** habilidad; correr, saltar, empujar y esquivar son iguales para todos.

**Dónde:** en la arena de la etapa 3, más una zona de práctica en el valle.

## Habilidades

Valores de partida, para ajustar jugando. Se usan con **R1 + Cuadrado** o **G**.

| Clase | Habilidad | Recarga | Se contrarresta |
|---|---|---|---|
| Caballero | **Escudo:** 1,5 s sin que te empujen; el que lo intenta rebota | 10 s | Esperar, o ir por detrás |
| Bárbaro | **Torbellino:** empuja a todos a 3 m | 10 s | Se ve venir medio segundo; esquivar |
| Mago | **Parpadeo:** aparece 6 m más adelante, sin cruzar paredes | 8 s | Adivinar dónde sale |
| Pícara | **Zancadilla:** carrera corta que derriba y hace soltar lo que lleves | 9 s | Saltarla |
| Explorador | **Trampa:** en el suelo, frena a quien la pisa 2 s | 12 s | Se ve de cerca; rodearla |

R1 ya se usa con la cruceta para los gestos 5 a 8; con Cuadrado no choca.

La rueda de acciones (L1 o Tab) nació como prueba de concepto con los gestos. **Queda disponible para poderes** u otras acciones; los gestos pueden irse a otro sitio.

## Pasos

### 4.1 Base

- [ ] `PlayerInput.ABILITY`; recarga y tiempo activo en `MotorState`
- [ ] `src/Shared/Abilities.gd`: una tabla con nombre, recarga, duración, alcance y animación
- [ ] La clase llega a `PlayerMotor` al crearlo, igual en cliente y servidor
- [ ] Lo que te mueve a ti (parpadeo, carrera) se predice; lo que afecta a otros lo decide el servidor
- [ ] En carrera las habilidades están apagadas, para que los récords sean comparables

### 4.2 Una a una

Cada una se termina antes de empezar la siguiente: lógica, animación, sonido, efecto y bot que la usa.

- [ ] Escudo (`Blocking`, `Block_Hit`)
- [ ] Torbellino (`2H_Melee_Attack_Spin`)
- [ ] Parpadeo (`Spellcast_Shoot`), sin atravesar paredes ni quedar dentro de un objeto
- [ ] Zancadilla (`Dodge_Forward`, y `Lie_StandUp` en la víctima)
- [ ] Trampa: objeto del servidor, una por jugador, desaparece a los 30 s y al acabar la ronda

### 4.3 Que se entienda

- [ ] Icono con recarga en pantalla
- [ ] Descripción en `CreateScreen` y `SelectScreen`
- [ ] Armas visibles solo en partida: hoy `CharacterVisual.apply` las oculta siempre
- [ ] Zona de práctica junto a las dianas, con un bot quieto

### 4.4 Equilibrio

- [ ] Torneo automático de bots, 200 combates por emparejamiento, repartidos en procesos paralelos
- [ ] Ninguna clase gana más del 60 % ni menos del 40 % en total
- [ ] Los números se cambian solo en `Abilities.gd`

El torneo detecta desequilibrios grandes entre bots; quién abusa de qué lo dirán las personas.

## Lista cuando

- [ ] Las cinco clases tienen a alguien que las prefiera *(tú)*
- [ ] Correcciones en 0 usando cada habilidad con `LAG=150`
- [ ] [Lista de cierre](README.md#lista-de-cierre-igual-para-todas)
