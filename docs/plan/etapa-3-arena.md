# Etapa 3. Empujón y Arena del Lago

[2. Rivales](etapa-2-rivales.md) · [Plan](README.md) · Siguiente: [4. Clases](etapa-4-clases.md)

**Objetivo:** golpear a otro jugador y que se sienta bien, en un espacio pequeño. Si esto no divierte, las etapas 4 y 5 se replantean.

**Fuera de esta etapa:** habilidades de clase. Todos tienen lo mismo.

## Cómo se juega

- Plataforma redonda sobre el agua. Todos contra todos (2 a 6) o por equipos (2 contra 2, 3 contra 3).
- **Quien cae al agua queda fuera.** Se juega al mejor de 5 rondas de un minuto como mucho.
- Desde el segundo 20, los trozos del borde tiemblan y se hunden.

| Acción | Mando | Teclado | Valores iniciales |
|---|---|---|---|
| Empujar | Cuadrado | F | Alcance 2 m, cono de 90°, una vez por segundo. De un toque lanza unos 3 m; a tope, unos 10 |
| Esquivar | Triángulo | R | 4 m; una vez cada 3 s; esquiva empujones durante 0,25 s |

Cargar el empujón (mantener) lanza más lejos, pero te frena y se ve venir.

## Pasos

### 3.1 Empujar

- [x] `PlayerInput`: botones nuevos `PUSH` y `DODGE`. Quedan 5 bits libres en `buttons`
- [x] `MotorState`: tiempo de aturdido, de recarga y de esquiva. Así el que actúa se predice a sí mismo
- [x] El servidor decide a quién alcanza: distancia, ángulo, y que no haya una pared en medio
- [x] Al empujado le cambia la velocidad y pierde el control unas décimas
- [x] Contador de empujones en `MotorState`: si cambia, el cliente lo cuenta como **empujón** y no como corrección. Así "Correcciones" sigue sirviendo de alarma
- [x] Protección breve tras recibir uno, para que no te encadenen
- [x] En el valle, empujar está apagado
- [x] Con `LAG=150`, decidir si el servidor debe mirar dónde estaba el rival cuando lo viste (guardar 200 ms de posiciones)

### 3.2 Que se sienta bien

- [x] Clips que ya traen los modelos: `Unarmed_Melee_Attack_Punch_A` o `Kick`, `Hit_A`, `Hit_B`, `Dodge_*`, `Lie_StandUp`
- [x] Los valores nuevos de `PlayerMotor.Anim` no rompen el `anim >= Anim.WAVE` de `Hud.refresh`, que los tomaría por gestos
- [x] El golpe se ve en tu pantalla al pulsar, sin esperar respuesta
- [ ] Sonido, polvo y vibración del mando al golpear y al recibir: hechos; falta oírlos y notarlos *(tú)*
- [x] La recarga se ve en pantalla

### 3.3 El mapa de la arena

Se entra por portal, con lo construido en la [etapa 2](etapa-2-rivales.md#25-portales-y-mapas-aparte).

- [x] `escenas/mapas/ArenaDelLago.tscn`, colocada a más de 1500 m del valle, con su `WaterVolume`
- [x] Portal azul en la isla, sin estorbar la meta del circuito de la etapa 1
- [x] Imagen, objetivo y consejos de su pantalla de carga
- [x] Dos arenas a la vez no se ven ni se estorban

### 3.4 El modo Arena

- [x] `src/Server/ArenaMode.gd` sobre `Match`: rondas, eliminados, puntos
- [x] Trozos que se hunden según `clock`, como los obstáculos de la etapa 1. El momento en que arranca la ronda va en el estado
- [x] Equipos con color visible: aro bajo los pies y nombre. Que no dependa solo del color
- [x] Los eliminados miran desde la cámara de otro jugador
- [x] Empate si caen todos en el mismo tick: se repite la ronda

### 3.5 Bots que pelean

- [x] Se mantienen lejos del borde, buscan rivales cerca de él y esquivan a veces
- [x] No caen solos más de una vez de cada diez rondas
- [x] Modo para un jugador: **supervivencia**, oleadas cada vez más grandes, con récord

### 3.6 Prueba automática

- [x] Una arena de bots termina al mejor de 5, con y sin `LAG=150`
- [x] Correcciones en 0; empujones por encima de 0
- [x] Un cliente que manda "empujar" 60 veces por segundo solo consigue uno por segundo
- [x] Desconectarse a mitad y volver a entrar te deja en el valle

## Cómo quedó

- Las piezas nuevas están explicadas en la guía: [empujar y lo que se predice](../guia/3-red-y-movimiento.md#empujar-lo-que-se-predice-y-lo-que-no), [la arena](../guia/4-mundo-y-animales.md#la-arena) y [cómo ajustar los empujones](../guia/6-recetas.md#cambiar-los-empujones).
- **Con latencia, el servidor sí mira atrás.** Con 150 ms, quien empuja ve a los demás 17 ticks en el pasado (8 sin latencia): a 7 m/s son 2 m, todo el alcance. Se guardan 300 ms de posiciones, no 200. Quien ya ha esquivado se libra.
- **La plataforma mide 24 m, no 18.** Con la primera, las rondas duraban de 3 a 9 segundos y el suelo no llegaba a hundirse. Ahora, con bots, de 6 a 33.
- **El centro también se hunde**, en el segundo 57: así ninguna ronda pasa de un minuto sin necesidad de decidir por puntos.
- **Al mejor de 5** quiere decir: gana quien llegue a 3 rondas o, tras cinco decididas, quien lleve más; si empatan, quien haya tirado a más rivales. Los empates se repiten, con 8 rondas como tope.
- **Supervivencia:** cada oleada es una ronda con un bot más, hasta 5, y el nivel sube en la 3 y en la 6.
- Los golpes usan `Punch_A` y `Hit_B`, y las esquivas `Dodge_*`. `Lie_StandUp` se queda para la Zancadilla de la etapa 4.
- En 18 rondas sin empujones, los bots de los tres niveles no se cayeron ni una vez.

**Falta por mirar o decidir** *(tú)*: la fuerza de los empujones, si se ve venir el cargado, los sonidos (hechos por código), la vibración, también en la PS4, y si la imagen de carga se entiende.

## Lista cuando

- [ ] 6 jugadores en la arena, en PS4, sin bajar de los FPS acordados en la etapa 0 *(tú)*
- [ ] Con 150 ms de latencia sigue siendo justo *(tú)*
- [ ] Alguien se ríe *(tú)*
- [ ] [Lista de cierre](README.md#lista-de-cierre-igual-para-todas)
