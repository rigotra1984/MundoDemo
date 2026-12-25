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
| Empujar | Cuadrado | F | Alcance 2 m, cono de 90°, una vez por segundo |
| Esquivar | Triángulo | R | 4 m; una vez cada 3 s; esquiva empujones durante 0,25 s |

Cargar el empujón (mantener) lanza más lejos, pero te frena y se ve venir.

## Pasos

### 3.1 Empujar

- [ ] `PlayerInput`: botones nuevos `PUSH` y `DODGE`. Quedan 5 bits libres en `buttons`
- [ ] `MotorState`: tiempo de aturdido, de recarga y de esquiva. Así el que actúa se predice a sí mismo
- [ ] El servidor decide a quién alcanza: distancia, ángulo, y que no haya una pared en medio
- [ ] Al empujado le cambia la velocidad y pierde el control unas décimas
- [ ] Contador de empujones en `MotorState`: si cambia, el cliente lo cuenta como **empujón** y no como corrección. Así "Correcciones" sigue sirviendo de alarma
- [ ] Protección breve tras recibir uno, para que no te encadenen
- [ ] En el valle, empujar está apagado
- [ ] Con `LAG=150`, decidir si el servidor debe mirar dónde estaba el rival cuando lo viste (guardar 200 ms de posiciones)

### 3.2 Que se sienta bien

- [ ] Clips que ya traen los modelos: `Unarmed_Melee_Attack_Punch_A` o `Kick`, `Hit_A`, `Hit_B`, `Dodge_*`, `Lie_StandUp`
- [ ] Los valores nuevos de `PlayerMotor.Anim` no rompen el `anim >= Anim.WAVE` de `Hud.refresh`, que los tomaría por gestos
- [ ] El golpe se ve en tu pantalla al pulsar, sin esperar respuesta
- [ ] Sonido, polvo y vibración del mando al golpear y al recibir
- [ ] La recarga se ve en pantalla

### 3.3 El mapa de la arena

Se entra por portal, con lo construido en la [etapa 2](etapa-2-rivales.md#25-portales-y-mapas-aparte).

- [ ] `escenas/arenas/ArenaDelLago.tscn`, colocada a más de 1500 m del valle, con su `WaterVolume`
- [ ] Portal azul en la isla, sin estorbar la meta del circuito de la etapa 1
- [ ] Imagen, objetivo y consejos de su pantalla de carga
- [ ] Dos arenas a la vez no se ven ni se estorban

### 3.4 El modo Arena

- [ ] `src/Server/ArenaMode.gd` sobre `Match`: rondas, eliminados, puntos
- [ ] Trozos que se hunden según `clock`, como los obstáculos de la etapa 1. El momento en que arranca la ronda va en el estado
- [ ] Equipos con color visible: aro bajo los pies y nombre. Que no dependa solo del color
- [ ] Los eliminados miran desde la cámara de otro jugador
- [ ] Empate si caen todos en el mismo tick: se repite la ronda

### 3.5 Bots que pelean

- [ ] Se mantienen lejos del borde, buscan rivales cerca de él y esquivan a veces
- [ ] No caen solos más de una vez de cada diez rondas
- [ ] Modo para un jugador: **supervivencia**, oleadas cada vez más grandes, con récord

### 3.6 Prueba automática

- [ ] Una arena de bots termina al mejor de 5, con y sin `LAG=150`
- [ ] Correcciones en 0; empujones por encima de 0
- [ ] Un cliente que manda "empujar" 60 veces por segundo solo consigue uno por segundo
- [ ] Desconectarse a mitad y volver a entrar te deja en el valle

## Lista cuando

- [ ] 6 jugadores en la arena, en PS4, sin bajar de los FPS acordados en la etapa 0 *(tú)*
- [ ] Con 150 ms de latencia sigue siendo justo *(tú)*
- [ ] Alguien se ríe *(tú)*
- [ ] [Lista de cierre](README.md#lista-de-cierre-igual-para-todas)
