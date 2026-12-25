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

Cada empujón al pozo termina una fase. Las columnas vuelven a salir si se acaban, para que siempre se pueda ganar.

## Decisiones

| Decisión | Por qué |
|---|---|
| La cueva se monta con piezas, no con `Cave.gd` | `Cave.gd` es una sola cueva, con su recorrido en constantes y sitio fijo en el valle |
| Los enemigos no usan `PlayerMotor` | Solo los mueve el servidor; no hay que predecirlos |
| Al enemigo no se le quita vida | Es la misma regla que entre jugadores |

## Entrega A: la cueva y las arañas

### 9.1 La cueva en bruto

- [ ] `escenas/mapas/CuevaProfunda.tscn` con salas de suelo llano, pasillos y vacío. Las piezas, del mismo paquete que ya se usa (KayKit Dungeon Remastered) o hechas por código
- [ ] Tramo de trampas con los obstáculos que ya hay: troncos, mazos y balsas
- [ ] Se recorre entera sin enemigos y con bots *(y jugada en bruto, tú)*
- [ ] Portal, imagen, objetivo y consejos de la pantalla de carga

### 9.2 Enemigos

Los animales de hoy no tocan a nadie, y `Combat` solo conoce a `ServerPlayer`.

- [ ] `src/Server/EnemySim.gd`: aparecer, elegir a quién, perseguir, **avisar**, atacar, quedar aturdido y volver
- [ ] `Combat` admite objetivos que no son jugadores. La arena da los mismos resultados que antes (`torneo.sh`)
- [ ] Todo ataque se anuncia al menos medio segundo antes, y con `LAG=150` sigue dando tiempo a esquivar
- [ ] Viajan como la fauna, con posición relativa al mapa (etapa 6), más a menudo y con sus ataques
- [ ] Al jugador golpeado le sube `pushes`, para que no cuente como corrección
- [ ] Araña pequeña y después tejedora. El modelo ya trae ataque, salto y muerte
- [ ] No se quedan atascadas en puertas ni caen solas al vacío

### 9.3 El modo

- [ ] `src/Server/CaveMode.gd` sobre `Match`: tramos, puntos de control, caídos y repetición
- [ ] Recuperar a un compañero, con aviso de dónde está
- [ ] Cuántas arañas salen depende de cuántos sois
- [ ] Final provisional: una última oleada en la sala del jefe
- [ ] Bots que siguen al grupo, pelean y recuperan, pero no van por delante de las personas

### 9.4 Prueba de la entrega A

- [ ] Cuatro bots la terminan, con y sin `LAG=150`; correcciones en 0
- [ ] Casos: caen todos en el mismo tick, se desconecta quien estaba recuperando a otro, y se va todo el mundo

## Entrega B: la araña grande

### 9.5 El jefe en bruto

- [ ] La fase 1 en una sala vacía, con una caja en lugar de la araña: esquivar, columna, empujar
- [ ] Es divertida **antes** de hacer las otras dos *(tú)*

### 9.6 El jefe entero

- [ ] Fases en el servidor, con el reloj de la partida. Quien vuelve a mitad ve la fase correcta
- [ ] Trozos del suelo con el `Slab` de la arena
- [ ] Avisos claros: postura, sonido y marca en el suelo. Que no dependa solo del color
- [ ] Entrada del jefe, cambio de fase y final con cofre
- [ ] Bots que esquivan, se colocan delante de una columna y empujan

### 9.7 Prueba de la entrega B

- [ ] Bots con 1, 2, 3 y 4 jugadores: el jefe siempre acaba vencido o venciendo, nunca parado
- [ ] Porcentaje de victorias de los bots en cada caso, para ajustar la dificultad

## Lista cuando

- [ ] Se puede terminar solo y con 4
- [ ] Cuando pierdes, sabes por qué *(tú)*
- [ ] El jefe no baja de los FPS acordados en la etapa 0 *(tú)*
- [ ] [Lista de cierre](README.md#lista-de-cierre-igual-para-todas), en cada entrega
