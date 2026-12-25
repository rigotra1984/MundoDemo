# Etapa 2. Carrera con rivales

[1. Contrarreloj](etapa-1-contrarreloj.md) · [Plan](README.md) · Siguiente: [3. Arena](etapa-3-arena.md)

**Objetivo:** salir todos a la vez y llegar antes que los demás, sean personas o bots. De aquí sale la base que usarán todos los modos: inscribirse, viajar al mapa, partida, resultado.

**Fuera de esta etapa:** eliminatorias de varias rondas (son la Copa) y empujones.

## Cómo se juega

- En la salida del valle, o en el portal del mirador, eliges **Contrarreloj** o **Carrera**.
- Carrera: de 2 a 8 corredores. El primero abre una espera de 20 segundos; los huecos se rellenan con bots.
- Hay dos circuitos: el corto del valle y uno grande en su propio mapa, por portal.
- Offline eliges cuántos bots y su nivel.
- Cuando llega el primero, los demás tienen 45 segundos. Después, clasificación y opción de revancha.
- En contrarreloj corres contra tu **fantasma**: la grabación de tu mejor vuelta.

## Pasos

### 2.1 Base de partida

- [ ] `src/Server/Match.gd`: participantes, estados (esperando → cuenta atrás → jugando → resultado) y tiempo límite. No sabe nada de carreras
- [ ] `RaceMode` pasa a usarla, y contrarreloj es una partida de uno
- [ ] En el circuito del valle, una carrera a la vez; quien llega tarde espera a la siguiente y puede mirar
- [ ] Quien se desconecta sale sin bloquear a los demás; si no queda ninguna persona, la partida se cierra

### 2.2 Bots en el servidor

- [ ] Separar en `GameServer` al jugador de la conexión: hoy `Session` y `_playing()` dan por hecho que hay un `peer`
- [ ] Bot del servidor: un `PlayerMotor` con `BotBrain`, sin mensajes ni guardado, con identificador negativo para no chocar con un `peer`
- [ ] `BotBrain` se mueve a donde el servidor pueda usarlo sin depender de `src/Client`
- [ ] Los demás los ven como a cualquier jugador
- [ ] Tres niveles: cambian reacción, errores y atajos, nunca velocidad
- [ ] Un bot atascado 5 segundos vuelve a su punto de control
- [ ] Coste medido: 8 bots en el servidor y offline, sin pasar de 16,6 ms por tick

### 2.3 Inscripción y clasificación

- [ ] Panel en la salida: modo, bots y nivel, con mando
- [ ] Parrilla de salida: cada uno en su sitio, quieto hasta el "¡ya!". El bloqueo va en `MotorState` para que se prediga
- [ ] Puesto en directo ("3.º de 8"), por puntos de control y distancia al siguiente
- [ ] Tabla final con puestos y tiempos
- [ ] Revancha con los mismos

### 2.4 Fantasma

- [ ] Grabar posición, giro y animación a 10 por segundo
- [ ] Guardarlo en el equipo del jugador, un archivo por circuito y con tamaño máximo
- [ ] Dibujarlo translúcido, sin nombre ni ruido
- [ ] Un fantasma dañado o de otra versión del circuito se ignora sin error

### 2.5 Portales y mapas aparte

Lo usarán todas las etapas siguientes. El diseño, los sitios y los colores están en [Portales](portales.md).

**El portal**

- [ ] `escenas/props/Portal.tscn` y `src/Shared/Portal.gd`, con modo, nombre y color. El arco tiene colisión; la membrana no
- [ ] `shaders/portal.gdshader`: remolino, borde brillante y ondas, animado y de cualquier color
- [ ] Luz, motas y zumbido; se apagan lejos para no gastar en PS4
- [ ] El servidor decide si has cruzado, por tu posición; el cliente solo abre el panel
- [ ] Cancelar el panel no lo reabre hasta que te apartas
- [ ] Portal del circuito grande en la cima del mirador
- [ ] Apuntado puedes seguir paseando; aviso para entrar, con mando, que caduca a los 20 segundos
- [ ] "Portal descubierto" guardado en el personaje, y lista en el menú
- [ ] Postes en los cruces del camino
- [ ] Animales y bots rodean el arco
- [ ] Un segundo portal de prueba se añade sin tocar código; luego se quita
- [ ] Efecto y FPS mirados en PC y PS4 *(tú)*

**La pantalla de carga** ([diseño](portales.md#pantalla-de-carga))

- [ ] `src/Client/UI/LoadingScreen.gd`: imagen, título, objetivo, consejo y barra
- [ ] El mapa se carga en segundo plano (`ResourceLoader.load_threaded_request`), para que la barra y la música no se paren. Comprobarlo también en PS4
- [ ] Imagen de 1920 × 1080 que llena la pantalla en otros formatos sin deformarse; el texto se lee encima
- [ ] Mínimo de 3 segundos, y se puede saltar si el modo ya se conoce
- [ ] Mientras se ve, los controles no mueven al personaje y la partida no empieza
- [ ] Con más gente: quién falta; quien no carga a tiempo es sustituido por un bot
- [ ] Si falla la carga, vuelve al valle con un mensaje; nunca se queda en la imagen
- [ ] Escena de Godot para componer y guardar las imágenes, con receta en la guía
- [ ] Imágenes del circuito grande y del valle hechas *(tú: ¿se entiende el modo con solo verla?)*

**El viaje**

- [ ] El mapa se carga al entrar y se quita al salir, en cliente y servidor
- [ ] Se coloca a más de 1500 m del valle; cada partida, en su hueco, separado de los demás más de `INTEREST_RADIUS`
- [ ] El cliente avisa de que ha cargado el mapa; el servidor espera, con límite de tiempo
- [ ] `_store_position` **no** guarda la posición de la partida: si se corta, vuelves al valle
- [ ] Al terminar, apareces delante del portal, mirando hacia fuera
- [ ] Cielo, sombras, pasos y ambiente correctos fuera del valle: hoy `Ambience` y los pasos usan `Terrain` y `Cave`
- [ ] Sin saltos visibles al viajar: fundido del color del portal antes y después de la pantalla de carga, y `RemotePlayer` no arrastra a nadie de un mapa a otro
- [ ] Ida y vuelta 20 veces seguidas: sin correcciones y sin que crezca la memoria

### 2.6 Circuito grande, en su propio mapa

- [ ] Recorrido de 2 a 3 minutos, con obstáculos de la etapa 1 y al menos dos atajos arriesgados
- [ ] Jugado en bruto, con cajas grises, antes de decorarlo *(tú)*
- [ ] Añadir otro circuito no exige tocar `RaceMode`: solo nodos. Si lo exige, se arregla aquí
- [ ] Receta "Añadir un circuito" en la guía

### 2.7 Prueba automática

- [ ] `probar.sh`: dos clientes y bots terminan una carrera; todos reciben la misma clasificación
- [ ] Un cliente se desconecta a mitad y la partida termina igual

## Lista cuando

- [ ] Dos personas y seis bots corren tres carreras seguidas sin reiniciar nada
- [ ] Offline, los bots de nivel medio ganan a veces *(tú)*
- [ ] [Lista de cierre](README.md#lista-de-cierre-igual-para-todas)
