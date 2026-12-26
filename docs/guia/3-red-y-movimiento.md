# 3. Red y movimiento

[2. Arquitectura](2-arquitectura.md) · [Índice](README.md) · Siguiente: [4. Mundo y animales](4-mundo-y-animales.md)

Es el capítulo más difícil y el que más errores evita.

## El problema

Un mensaje tarda en ir y volver, por ejemplo, 100 ms. Si el cliente esperase permiso para moverse, todo iría con retraso. Si se moviera por su cuenta, cualquiera podría hacer trampas. La solución es hacer las dos cosas: **moverse ya y dejar que el servidor corrija**.

## El viaje de una tecla

```mermaid
sequenceDiagram
    participant T as Teclado
    participant L as LocalPlayer (cliente)
    participant S as GameServer
    participant O as Los demás
    T->>L: W pulsada
    Note over L: input 512 = adelante + rumbo
    L->>L: simulate(512): te mueves YA
    L->>S: inputs 509 a 512
    Note over S: ya tenía hasta el 511, usa solo el 512
    S->>S: simulate(512): resultado oficial
    S-->>L: foto: "tras el 512 estás aquí"
    S-->>O: foto: "ese jugador está aquí"
    L->>L: ¿coincide con lo que predije?
    Note over O: lo dibujan 100 ms en el pasado
```

1. **Leer.** `LocalPlayer._read_controls` crea un `PlayerInput`: teclas, rumbo y número de orden. **Nunca lleva la posición.**
2. **Predecir.** `motor.simulate(input)` te mueve al instante. Se guardan el input y el estado resultante.
3. **Enviar.** Van los 4 últimos inputs, no solo el nuevo: si se pierde un paquete, el siguiente lo repite.
4. **Decidir.** El servidor descarta repetidos y ejecuta la misma `simulate`.
5. **Repartir.** Cada 3 ticks manda a cada jugador su estado y los vecinos a menos de 90 m.
6. **Comparar.** `LocalPlayer._reconcile` mira si acertó.

## Cuando no coincide

```mermaid
flowchart TD
    F["Llega una foto: hasta el input 512"] --> T["Olvida los inputs hasta el 512"]
    T --> Q{"¿Mi estado tras el 512<br/>era casi igual? (menos de 2 cm)"}
    Q -- "sí" --> N["Nada que hacer"]
    Q -- "no" --> R["Vuelve al estado del servidor"]
    R --> A["Repite 513, 514, 515..."]
    A --> S["Reparte la diferencia en unas décimas<br/>para que no se note"]
    S --> C["Correcciones + 1"]
```

El contador **Correcciones**, arriba a la derecha, es tu termómetro. Casi en cero: cliente y servidor calculan lo mismo. Si sube sin parar, has roto la regla de oro.

## La regla de oro

> `PlayerMotor.simulate()` solo puede depender del **estado**, del **input** y del **mapa**.

Dentro de `simulate` no uses azar, la hora, la cámara, otros jugadores ni datos que solo tenga un lado. Lee el tiempo de `Protocol.DT`, no de `delta`. Tampoco la llames fuera de `_physics_process`.

Si una mecánica nueva necesita **recordar algo entre ticks** y eso cambia el movimiento (un doble salto, una barra de energía), ese dato debe entrar en `MotorState`: en `capture` y `restore`, y en `write` y `read`. Si no, al repetir inputs se parte de un estado incompleto y aparecen correcciones.

### El reloj de los obstáculos

Una plataforma móvil tiene que estar en el mismo sitio para el input 512 en el cliente y en el servidor, aunque lo procesen en momentos distintos. Por eso el reloj **viaja con el jugador**: `MotorState.clock` suma uno por input, y `simulate` coloca los obstáculos cercanos según ese número antes de moverte.

- El servidor manda el primer valor en `Entered`. Si el reloj de alguien se separa más de medio segundo del suyo, lo pone en hora. Eso no cuenta como corrección.
- **Quieto hasta el "¡ya!":** `MotorState.hold` es el tick de tu reloj hasta el que las teclas no te mueven. El servidor lo pone en la parrilla y tu cliente lo predice, así que sales en el tick exacto sin esperar ningún mensaje.
- **Cambiar de sitio:** `MotorState.trips` suma uno cada vez que el servidor te mueve (punto de control, parrilla, viaje). Tu cliente lo ve cambiar, salta allí y no lo cuenta como corrección.
- `Obstacle` es un `StaticBody3D` que se mueve por fórmula y llama a `force_update_transform()`. Con `AnimatableBody3D`, repetir inputs da otro resultado.
- La balsa no arrastra sola: `carry` dice cuánto te lleva en ese tick. El tronco y el mazo no tienen colisión: `push` calcula el golpe, así que no pueden aplastarte.
- Las trampas (`Hazard`: fuego, chorro, rayo, cañón y pez) son iguales: `touches` dice, con el reloj, si te dan en ese tick. Tropiezas, y después tienes casi dos segundos sin que otra trampa te vuelva a tirar.

### Empujar: lo que se predice y lo que no

| Qué | Quién lo calcula |
|---|---|
| Cargar, soltar, esquivar, las recargas y el aturdimiento | Los dos: van en `MotorState` y `simulate` los avanza |
| A quién le das | Solo el servidor (`Combat`) |

- **El golpe que recibes no se puede predecir.** El servidor llama a `PlayerMotor.shove`, que cambia tu velocidad y suma uno a `MotorState.pushes`. Tu cliente ve cambiar ese número, rehace el movimiento y lo cuenta como *empujón*, no como corrección. Así "Correcciones" sigue sirviendo de alarma.
- **Justo con latencia:** cada paquete de inputs dice en qué tick estabas viendo a los demás. `Combat` guarda 300 ms de posiciones y mira dónde estaba el rival entonces. El servidor recorta ese dato, porque un tramposo puede mentir. Si el otro ya ha esquivado, el golpe no le da: la duda es para quien recibe.
- **`MotorState.bout`** es el número de ronda. Con 0 solo se puede pelear dentro de una `PracticeZone`, que es parte del mapa: los dos lados responden lo mismo (`PlayerMotor.can_fight`).
- **El suelo de la arena** se hunde según `bout` y los ticks desde `hold`, que es cuando arranca la ronda en tu reloj. No viaja ningún mensaje.
- Quien deja de mandar inputs 2 segundos queda fuera de la ronda: sin inputs no se le mueve, y sería invulnerable.

### Habilidades

Siguen la misma división que el empujón. La clase llega al motor al crearlo (`PlayerMotor.kind`) y los números están en `Abilities`.

| Habilidad | Lo predice tu cliente | Lo decide el servidor (`Combat`) |
|---|---|---|
| Escudo | Alzarlo y andar despacio | Si el golpe venía de frente, y el rebote de quien pega |
| Torbellino | El impulso y el giro | A quién alcanza al soltarlo |
| Parpadeo | Todo: dónde acabas depende solo del mapa | Nada |
| Zancadilla | La carrera | A quién derriba |
| Trampa | El gesto de ponerla | Dónde queda y quién la pisa |

- **Lo que te hacen a ti** (`shove`, `trip`, `trap`, `parried`) suma siempre uno a `MotorState.pushes`, así que nunca cuenta como corrección. Si añades otro efecto, haz lo mismo.
- **`PlayerMotor.cast`** dice qué habilidad alcanza a otros en este tick. No va en `MotorState`: es un resultado, no un estado.
- **El Parpadeo** avanza de metro en metro con `move_and_collide`, después de colocar los obstáculos. Si se hiciera antes, chocaría con el suelo de la arena según el reloj de otro jugador.
- **Las trampas van en la foto**, no en un mensaje aparte: quien llega tarde las tiene sin más, y solo viajan las de tu lado y las que tienes a menos de 6 m. Un cliente tramposo no puede enseñar las demás.

### La bandera

- **Llevarla te frena**, así que va en `MotorState.carrying` y los dos lados lo calculan. Dónde está cada bandera y quién la tiene es de `FlagMode`.
- **Dártela o quitártela no se puede predecir**, como un golpe: `MotorState.loads` suma uno (`PlayerMotor.load_up`) y tu cliente lo acepta sin contarlo como corrección. Usa el mismo contador para cualquier otra cosa que se lleve encima.
- **Soltarla queriendo sí se predice:** es el botón de bucear, en tierra. `simulate` apaga `carrying` y deja `let_go` a verdadero en ese tick para que el servidor la ponga en el suelo.
- **Quien la lleva viaja en todas las fotos**, aunque esté a más de 90 m (`Match.always_seen`): si no, no se le podría perseguir.

### La gallina

- Usa lo mismo que la bandera (`carrying`, `loads`, `let_go`) y añade `MotorState.full_hands`: con las manos ocupadas, `simulate` no deja empujar ni usar la habilidad.
- **Coger no se predice:** tu cliente predice el toque de empujón y el servidor decide si había un rival o una gallina. Al cogerla, `lift` cuenta los ticks que dura agacharse (`Anim.PICK_UP`), en los que vas más despacio.
- **Se ven con retraso:** el servidor compara tu toque con dónde estaba cada gallina cuando la viste (`HenFlock.was_at`), no con dónde está ahora.

### La zona

- **Solo se avisa cuando algo cambia:** quién hay dentro o de quién es. Como mucho, un aviso cada 6 ticks: en una pelea se entra y se sale sin parar.
- **Lo de en medio lo cuenta el cliente:** `ControlZone.Status.step()` es la misma cuenta en los dos lados. Si se separan un poco, el siguiente aviso lo pone en su sitio.
- **No afecta al movimiento**, así que no va en `MotorState` ni puede dar correcciones.
- **Los puntos viajan en ticks de zona**, no en puntos enteros: quien llega tarde o se reconecta sigue la cuenta donde iba.

### Volver por el portal

Al acabar, el servidor te pone **dentro** del portal, quieto, y espera tu `Loaded`. Entonces `MatchMaker._leap_out` te lanza hacia fuera con velocidad normal de `MotorState`: el salto lo predice tu cliente como cualquier otro. Si te vas a mitad, se guarda el sitio de delante del portal, no el de dentro.

### Mirar a otro y viajar entre rondas

- **Quien mira recibe lo que rodea al seguido**, no a sí mismo: el alcance es de 90 m y el gran circuito mide más. `GameServer._eyes` dice desde dónde.
- **Su cuerpo no está en el mapa.** Se queda en el valle, delante del portal violeta, quieto (`MotorState.hold`) y sin que nadie lo vea. Por eso su cliente no tiene nada que predecir ni que corregir, y al salir ya está donde debe.
- **Lo mismo pasa con quien está cargando** el mapa siguiente: su cuerpo espera ahí hasta que llega su `Loaded`.

### El rumbo, redondeado

El rumbo viaja con 32 bits y GDScript calcula con 64. `LocalPlayer` llama a `PlayerInput.round_as_sent()` antes de simular, para usar el mismo número que recibirá el servidor. Sin eso salía una corrección suelta de vez en cuando, al rozar una pared o al empezar a nadar.

### Los números de los inputs

Empiezan en el tick de `Entered`, en los dos lados, y no en cero. Si sales del mundo y vuelves enseguida, un input de la visita anterior puede llegar tarde: así siempre es más viejo que los nuevos y se descarta solo.

**Compruébalo tú:** arranca un servidor, cambia después `RUN_SPEED` y conecta el juego sin reiniciar el servidor. Cada uno calcula una velocidad y las correcciones se disparan. Al reiniciar el servidor, vuelven a cero.

## La física por dentro

`simulate` hace siempre lo mismo, en este orden:

```mermaid
flowchart LR
    A["Lee el input"] --> B{"¿Profundidad?"}
    B -- "poca" --> C["_ground_step<br/>andar, saltar, caer"]
    B -- "mucha" --> D["_swim_step<br/>nadar, flotar, bucear"]
    C --> E["move_and_slide<br/>choca con el mundo"]
    D --> E
    E --> F["Pega los pies al suelo<br/>en las cuestas"]
    F --> G["Gesto y animación"]
```

Empiezas a nadar a 1,25 m de profundidad y dejas de hacerlo a 1,05 m. Son dos números distintos a propósito: con uno solo, en la orilla cambiarías de estado sin parar.

Los jugadores están en la capa de colisión 2 y la física solo los hace chocar con la 1, el mundo. Entre ellos chocan por una cuenta aparte, que sí se puede predecir.

### Chocar con los demás

A los otros los ves con retraso, así que chocar con "donde están ahora" daría un resultado en tu equipo y otro en el servidor. Se choca con **donde los estabas viendo**:

1. Cada input lleva `sight`: el tick de los demás que tenías en pantalla.
2. `Crowd` guarda en los dos lados las mismas fotos: el cliente, las que recibe; el servidor, las que te ha mandado.
3. Los dos ponen en `PlayerInput.crowd` las posiciones de ese tick, y `PlayerMotor._bump_step` te aparta de ellas.

- **Nadie empuja a nadie andando:** te apartas tú. Para mover a otro hace falta un empujón, que decide el servidor.
- **Quien acaba de aparecer no choca** durante segundo y medio (`ServerPlayer.soft_until`), ni quien ya ha llegado a la meta. Si no, varios que aparecen juntos se echarían unos a otros. Viaja en la foto, como `Remote.soft`.

## Cómo se ve a los demás

A los otros no se les predice, porque no sabes qué van a pulsar. `RemotePlayer` guarda las fotos y dibuja **100 ms en el pasado**, siempre entre dos que ya tiene:

```mermaid
flowchart LR
    A["foto 1<br/>0 ms"] --> B["foto 2<br/>50 ms"] --> C["foto 3<br/>100 ms"] --> D["foto 4<br/>150 ms: la última"]
    X(["se dibuja aquí:<br/>50 ms"]) -.-> B
```

Los animales usan la misma técnica (`AnimalVisual`) con 200 ms, porque sus fotos llegan cada 100 ms. Las arañas de la cueva profunda atacan, así que las suyas van más seguidas: con cada foto de los jugadores.

## Los mensajes

Todos están en `src/Shared/NetApi.gd`. Hay dos clases:

| Clase | Para qué | Mensajes |
|---|---|---|
| **Con garantía** | Lo que ocurre una vez y no se puede perder | Login, crear, borrar, entrar, salir, errores, lista de personajes, llegadas y salidas de jugadores, carrera (estado, punto, puesto, resultado, tabla, cartel; volver), partidas (puerta, espera, aviso, viaje, quién falta, portales, arena, empujón acertado; apuntarse, aceptar, mapa cargado, revancha, salir), banderas (estado, noticias y avisos al equipo), gallinero (estado y noticias), dominio (estado y noticias), cueva (estado, noticias y marcas en el suelo), premios (los tuyos y lo que llevas hecho; cambiar de aspecto), copa (tabla, a quién miras, qué modos has terminado; apostar y mirar a otro) |
| **Sin garantía** (`unreliable`) | Lo que se repite: si uno se pierde, ya viene otro | Inputs (60/s), fotos (20/s), animales (10/s), ping (1/s) |

La entrada al mundo:

```mermaid
sequenceDiagram
    participant C as GameClient
    participant S as GameServer
    C->>S: Login (versión, clave)
    alt versión distinta
        S-->>C: Error
    else
        S-->>C: Characters (lista)
    end
    C->>S: Create (personaje)
    S-->>C: Characters o Error
    C->>S: Enter (id)
    S-->>C: Entered (posición y reloj)
    S-->>C: PlayerJoined, uno por cada jugador
    loop jugando
        C->>S: Input
        S-->>C: Snapshot y Fauna
    end
    C->>S: Leave
    S-->>C: Left y Characters
```

Y una partida en un mapa aparte, con más gente:

```mermaid
sequenceDiagram
    participant C as GameClient
    participant S as MatchMaker
    S-->>C: Door (has cruzado el portal)
    C->>S: Join (buscar gente)
    S-->>C: Queue (cuántos sois y cuánto falta)
    Note over C: sigues paseando
    S-->>C: Invite (20 s para entrar)
    C->>S: Accept
    S-->>C: Travel (qué mapa y dónde ponerlo)
    Note over C: pantalla de carga
    C->>S: Loaded
    S-->>C: MatchWaiting (quién falta)
    S-->>C: RaceState: cuenta atrás
    Note over C,S: carrera
    S-->>C: RaceTable (final)
    C->>S: Rematch, o Quit
    S-->>C: Travel vacío: al valle
```

En la Copa se repite lo de en medio: tras cada ronda llega otro `Travel` sin pasar por el valle, y con él `Cup`, la tabla que se enseña mientras carga. Quien no ha cargado en 40 s cede su sitio a un bot. A quien ha caído le llega `Watch`, con el nombre de a quién sigue.

Los datos frecuentes viajan como bytes para ocupar poco. Los animales, además, viajan en centímetros con 16 bits, que solo llegan a ±327 m. Por eso `Fauna.pack` los manda respecto al origen de su sitio (`Protocol.origin_of`: 0 es el valle, y del 1 en adelante, los mapas aparte) y dice de qué sitio son. El cliente tira los que no son del suyo: pueden llegar tarde, justo después de un viaje.

Por viajar como bytes, `pack`/`unpack` y `write`/`read` deben coincidir campo a campo y en el mismo orden.

**`Protocol.VERSION`:** súbelo cuando cambies un mensaje, el formato de unos bytes o el significado de un número que viaja (por ejemplo, insertar un animal en `Fauna.Kind`). Así un juego viejo recibe un aviso en vez de fallar de forma rara.

## Contra las trampas

- El cliente no manda posiciones: no puede teletransportarse.
- Cada tick da permiso para **un** movimiento, acumulable hasta 20 (`credits`). Mandar inputs más rápido no te hace correr más, y un tirón de red se puede recuperar.
- En una partida, el cliente solo puede pedir: apuntarse (y solo si está en la puerta), aceptar, revancha, volver al punto y salir. Los puntos y el tiempo los decide `RaceMode` con los ticks del servidor; los golpes y las caídas, `ArenaMode`; las banderas, `FlagMode`; las gallinas, `HenMode`; las zonas, `DominionMode`; las arañas y los caídos, `CaveMode`. Los avisos al equipo van con un tope de uno por segundo y solo llegan a los tuyos.
- Quien mira una partida no puede hacer nada en ella: el servidor no lo tiene como jugador. Solo se le hace caso a cambiar de persona, a apostar entre rondas (y solo si ya ha caído) y a salir.
- Un portal cerrado lo comprueba el servidor al apuntarse. En un grupo entra quien lo tenga abierto.
- Cada personaje lleva solo lo que su cuenta ha ganado: al crearlo o cambiarlo, el servidor quita lo que no sea suyo (`Awards.strip`). Un gesto que no tiene, pedido a mano, no se hace.
- Las recargas del empujón y de la habilidad van dentro de `simulate`: pedirlo 60 veces por segundo da uno por segundo.
- Todo lo que llega se valida: `PlayerInput.unpack`, `CharacterData.from_dict` y `validate_name`.

Regla para lo que añadas: **trata cada dato del cliente como si lo hubiera escrito un tramposo.**
