# Etapa 9. Asalto a la Cueva

[8. Copa](etapa-8-copa.md) · [Plan](README.md) · Siguiente: [10. Premios](etapa-10-premios.md)

**Objetivo:** el primer modo en que todos van en el mismo bando, contra el mapa.

**Dónde:** en una cueva propia, a la que se entra por un [portal](portales.md) morado oscuro al fondo de la cueva del valle.

Es la etapa más grande, así que son **dos entregas**. La A ya se juega sola: trampas, arañas y un final. La B añade el jefe. Entre una y otra se juega y se decide.

## Cómo se juega

- De 1 a 4 jugadores, con bots de compañeros si se quiere. Unos 8 minutos.
- Tres tramos con un punto de control entre ellos: **trampas**, **nidos de arañas** y **la araña grande**.
- **Sin barras de vida.** Los enemigos empujan, aturden y tiran al vacío.
- Quien cae queda fuera. Un compañero lo recupera quedándose 3 segundos en el cristal que deja, o vuelve en el siguiente punto de control. **Si caen todos, se repite el tramo.** Solo, tienes tres recuperaciones por partida.
- Se guarda el mejor tiempo, aparte para 1, 2, 3 y 4 jugadores. Con bots de compañeros no cuenta.

### Los enemigos

| Enemigo | Qué hace | Cómo se le vence |
|---|---|---|
| Araña pequeña | En grupo, salta y empuja un poco | Un empujón la tira o la deja patas arriba |
| Tejedora | Lanza tela que frena, como el cepo del Explorador | Llegar hasta ella; huye |
| Araña grande | El jefe, en tres fases | Haciéndola chocar con las columnas |

### El jefe

1. **Embestida:** se encara a alguien, avisa un segundo y corre en línea recta. Si choca con una columna, la rompe y queda aturdida; entre todos la empujáis hacia el pozo.
2. **Crías:** igual, y además llama arañas pequeñas.
3. **El suelo se hunde** por trozos, como en la arena, y quedan pocas columnas.

Después se le añadieron un **pisotón** con una onda que se salta, **telas que caen del techo** desde la segunda fase y **dos embestidas seguidas** en la tercera.

Cada empujón al pozo termina una fase. Las columnas vuelven a salir si se acaban, para que siempre se pueda ganar.

## Decisiones

| Decisión | Por qué |
|---|---|
| La cueva se monta con piezas, no con `Cave.gd` | `Cave.gd` es una sola cueva, con su recorrido en constantes y sitio fijo en el valle |
| Los enemigos no usan `PlayerMotor` | Solo los mueve el servidor; no hay que predecirlos |
| Al enemigo no se le quita vida | Es la misma regla que entre jugadores |

## Entrega A: la cueva y las arañas

### 9.1 La cueva en bruto

- [x] `escenas/mapas/CuevaProfunda.tscn` con salas de suelo llano, pasillos y vacío. Las piezas, del mismo paquete que ya se usa (KayKit Dungeon Remastered) o hechas por código
- [x] Tramo de trampas con los obstáculos que ya hay: troncos, mazos y balsas
- [x] Se recorre entera sin enemigos y con bots
- [ ] Jugada en bruto *(tú)*
- [x] Portal, imagen, objetivo y consejos de la pantalla de carga

### 9.2 Enemigos

Los animales de hoy no tocan a nadie, y `Combat` solo conoce a `ServerPlayer`.

- [x] `src/Server/EnemySim.gd`: aparecer, elegir a quién, perseguir, **avisar**, atacar, quedar aturdido y volver
- [x] `Combat` admite objetivos que no son jugadores. La arena da los mismos resultados que antes (`torneo.sh`)
- [x] Todo ataque se anuncia al menos medio segundo antes, y con `LAG=150` sigue dando tiempo a esquivar
- [x] Viajan como la fauna, con posición relativa al mapa (etapa 6), más a menudo y con sus ataques
- [x] Al jugador golpeado le sube `pushes`, para que no cuente como corrección
- [x] Araña pequeña y después tejedora. El modelo ya trae ataque, salto y muerte
- [x] No se quedan atascadas en puertas ni caen solas al vacío

### 9.3 El modo

- [x] `src/Server/CaveMode.gd` sobre `Match`: tramos, puntos de control, caídos y repetición
- [x] Recuperar a un compañero, con aviso de dónde está
- [x] Cuántas arañas salen depende de cuántos sois
- [x] Final provisional: una última oleada en la sala del jefe
- [x] Bots que siguen al grupo, pelean y recuperan, pero no van por delante de las personas

### 9.4 Prueba de la entrega A

- [x] Cuatro bots la terminan, con y sin `LAG=150`; correcciones en 0
- [x] Casos: caen todos en el mismo tick, se desconecta quien estaba recuperando a otro, y se va todo el mundo

## Entrega B: la araña grande

### 9.5 El jefe en bruto

- [ ] La fase 1 en una sala vacía, con una caja en lugar de la araña: esquivar, columna, empujar
- [ ] Es divertida **antes** de hacer las otras dos *(tú)*

### 9.6 El jefe entero

- [x] Fases en el servidor, con el reloj de la partida. Quien vuelve a mitad ve la fase correcta
- [x] Trozos del suelo con el `Slab` de la arena
- [x] Avisos claros: postura, sonido y marca en el suelo. Que no dependa solo del color
- [x] Entrada del jefe, cambio de fase y final con cofre
- [x] Bots que esquivan, se colocan delante de una columna y empujan

### 9.7 Prueba de la entrega B

- [x] Bots con 1, 2, 3 y 4 jugadores: el jefe siempre acaba vencido o venciendo, nunca parado
- [x] Porcentaje de victorias de los bots en cada caso, para ajustar la dificultad

## Cómo quedó

- Las piezas nuevas están en la guía: [quién hace qué](../guia/2-arquitectura.md#partidas), [el mapa](../guia/4-mundo-y-animales.md#la-cueva-profunda), [lo que se ve](../guia/5-cliente.md#el-asalto-a-la-cueva) y [cómo cambiarla](../guia/6-recetas.md#cambiar-el-asalto-a-la-cueva).
- **Las dos entregas se hicieron seguidas**, sin parar a jugar entre una y otra. Por eso el jefe no se probó antes con una caja: se hizo ya con la araña, y falta tu opinión de si la primera fase divierte.
- **Dura menos de lo previsto:** entre 2 y 5 minutos con bots, y no 8. Los bots no exploran ni se equivocan como una persona, pero si se queda corta lo más fácil es subir el número de arañas en los nidos.
- **Los bots ganan casi siempre.** En solitario, 40 de 40, y 36 sin repetir ningún tramo; con 2, 3 y 4, todas las jugadas (6 de cada). Puede ser fácil: se ajusta arriba en `EnemySim.gd`.
- **El portal** está en un rincón nuevo de la cueva del valle, detrás del cofre.
- **La araña grande** es más roja que las demás y le brillan los ojos: con su color de siempre no se la veía en la oscuridad.
- **Dos fallos que cazó la prueba**, corregidos y con su comprobación: al volver a mitad, el servidor contaba la partida a quien aún cargaba el mapa; y la araña grande no veía a quien se apoyaba en el mismo filo de la sala, así que la partida se paraba.
- **La arena sigue igual:** `torneo.sh` da lo mismo antes y después, con diferencias propias del azar. El Caballero ya estaba cerca del límite del 60 % (58,6 % antes, 59,9 % ahora).
- **Cambios posteriores:** la araña es más grande y tiene tres ataques nuevos; la balsa del aire es ahora un columpio colgado del techo; y hay un fuego y un rayo. En 20 partidas de bots, 5 con cada número de jugadores, ganan todas, pero solo 12 sin repetir ningún tramo. Si caéis todos con la araña a medias, se conserva la fase.
- **Prueba:** `probar.sh` juega una cueva entera con tres bots, sus casos raros y partidas con 1, 2, 3 y 4. Online, dos personas simuladas, y una se va y recupera su sitio.

**Falta por mirar o decidir** *(tú)*: si divierte, la dificultad y la duración, si se entiende por qué caes, los sonidos (hechos por código), el mando y los FPS en la PS4.

## Lista cuando

- [x] Se puede terminar solo y con 4
- [ ] Cuando pierdes, sabes por qué *(tú)*
- [ ] El jefe no baja de los FPS acordados en la etapa 0 *(tú)*
- [ ] [Lista de cierre](README.md#lista-de-cierre-igual-para-todas), en cada entrega
