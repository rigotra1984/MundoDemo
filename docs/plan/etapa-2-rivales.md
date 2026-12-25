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

- [x] `src/Server/Match.gd`: participantes, estados (esperando → cuenta atrás → jugando → resultado) y tiempo límite. No sabe nada de carreras
- [x] `RaceMode` pasa a usarla, y contrarreloj es una partida de uno
- [x] En el circuito del valle, una carrera a la vez; quien llega tarde espera a la siguiente y puede mirar
- [x] Quien se desconecta sale sin bloquear a los demás; si no queda ninguna persona, la partida se cierra

### 2.2 Bots en el servidor

- [x] Separar en `GameServer` al jugador de la conexión: hoy `Session` y `_playing()` dan por hecho que hay un `peer`
- [x] Bot del servidor: un `PlayerMotor` con `BotBrain`, sin mensajes ni guardado, con identificador negativo para no chocar con un `peer`
- [x] `BotBrain` se mueve a donde el servidor pueda usarlo sin depender de `src/Client`
- [x] Los demás los ven como a cualquier jugador
- [x] Tres niveles: cambian reacción, errores y atajos, nunca velocidad
- [x] Un bot atascado 5 segundos (14 si espera una balsa o un mazo) vuelve a su punto de control
- [x] Coste medido: 8 bots en el servidor y offline, sin pasar de 16,6 ms por tick

### 2.3 Inscripción y clasificación

- [x] Panel en la salida: modo, bots y nivel, con mando
- [x] Parrilla de salida: cada uno en su sitio, quieto hasta el "¡ya!". El bloqueo va en `MotorState` para que se prediga
- [x] Puesto en directo ("3.º de 8"), por puntos de control y distancia al siguiente
- [x] Tabla final con puestos y tiempos
- [x] Revancha con los mismos

### 2.4 Fantasma

- [x] Grabar posición, giro y animación a 10 por segundo
- [x] Guardarlo en el equipo del jugador, un archivo por circuito y con tamaño máximo
- [x] Dibujarlo translúcido, sin nombre ni ruido
- [x] Un fantasma dañado o de otra versión del circuito se ignora sin error

### 2.5 Portales y mapas aparte

Lo usarán todas las etapas siguientes. El diseño, los sitios y los colores están en [Portales](portales.md).

**El portal**

- [x] `escenas/props/Portal.tscn` y `src/Shared/Portal.gd`, con modo, nombre y color. El arco tiene colisión; la membrana no
- [x] `shaders/portal.gdshader`: remolino, borde brillante y ondas, animado y de cualquier color
- [ ] Luz, motas y zumbido; se apagan lejos para no gastar en PS4
- [x] El servidor decide si has cruzado, por tu posición; el cliente solo abre el panel
- [x] Cancelar el panel no lo reabre hasta que te apartas
- [x] Portal del circuito grande en la cima del mirador
- [x] Apuntado puedes seguir paseando; aviso para entrar, con mando, que caduca a los 20 segundos
- [x] "Portal descubierto" guardado en el personaje, y lista en el menú
- [x] Postes en los cruces del camino
- [x] Animales y bots rodean el arco
- [x] Un segundo portal de prueba se añade sin tocar código; luego se quita
- [ ] Efecto y FPS mirados en PC y PS4 *(tú)*

**La pantalla de carga** ([diseño](portales.md#pantalla-de-carga))

- [x] `src/Client/UI/LoadingScreen.gd`: imagen, título, objetivo, consejo y barra
- [ ] El mapa se carga en segundo plano (`ResourceLoader.load_threaded_request`), para que la barra y la música no se paren. Comprobarlo también en PS4
- [x] Imagen de 1920 × 1080 que llena la pantalla en otros formatos sin deformarse; el texto se lee encima
- [x] Mínimo de 3 segundos, y se puede saltar si el modo ya se conoce
- [x] Mientras se ve, los controles no mueven al personaje y la partida no empieza
- [x] Con más gente: quién falta; quien no carga a tiempo es sustituido por un bot
- [x] Si falla la carga, vuelve al valle con un mensaje; nunca se queda en la imagen
- [x] Escena de Godot para componer y guardar las imágenes, con receta en la guía
- [ ] Imágenes del circuito grande y del valle hechas *(tú: ¿se entiende el modo con solo verla?)*

**El viaje**

- [x] El mapa se carga al entrar y se quita al salir, en cliente y servidor
- [x] Se coloca a más de 1500 m del valle; cada partida, en su hueco, separado de los demás más de `INTEREST_RADIUS`
- [x] El cliente avisa de que ha cargado el mapa; el servidor espera, con límite de tiempo
- [x] `_store_position` **no** guarda la posición de la partida: si se corta, vuelves al valle
- [x] Al terminar, apareces delante del portal, mirando hacia fuera
- [ ] Cielo, sombras, pasos y ambiente correctos fuera del valle: hoy `Ambience` y los pasos usan `Terrain` y `Cave`
- [x] Sin saltos visibles al viajar: fundido del color del portal antes y después de la pantalla de carga, y `RemotePlayer` no arrastra a nadie de un mapa a otro
- [x] Ida y vuelta 20 veces seguidas: sin correcciones y sin que crezca la memoria

### 2.6 Circuito grande, en su propio mapa

- [x] Recorrido de 2 a 3 minutos, con obstáculos de la etapa 1 y al menos dos atajos arriesgados
- [ ] Jugado en bruto, con cajas grises, antes de decorarlo *(tú)*
- [x] Añadir otro circuito no exige tocar `RaceMode`: solo nodos. Si lo exige, se arregla aquí
- [x] Receta "Añadir un circuito" en la guía

### 2.7 Prueba automática

- [x] `probar.sh`: dos clientes y bots terminan una carrera; todos reciben la misma clasificación
- [x] Un cliente se desconecta a mitad y la partida termina igual

## Cómo quedó

- Las piezas nuevas están explicadas en la guía: [partidas](../guia/2-arquitectura.md#partidas), [portales](../guia/4-mundo-y-animales.md#los-portales) y [recetas](../guia/6-recetas.md#añadir-un-circuito).
- **La salida del valle ya no empieza sola.** Pisarla abre un panel; antes la cuenta atrás era inmediata.
- **Salir antes de tiempo ya no anula nada:** en la cuenta atrás no te puedes mover.
- El gran circuito mide unos 670 m, con 8 puntos y 2 atajos. Un bot sin fallos tarda 2:00. Está en bruto, con cajas y tarimas, a la espera de que lo juegues.
- Tiempos de los bots (valle / gran circuito): fácil 0:19 a 0:40 / 3:10 a 5:10; medio 0:16 a 0:31 / 2:20 a 3:30; difícil 0:14 a 0:27 / 1:55 a 2:50.
- En el valle, la balsa y el mazo juntan a los corredores: muchas carreras se deciden por décimas. Se añadió una pequeña duda por bot para que no llegasen exactamente a la vez.
- Coste en el servidor, 1 persona y 7 bots en el gran circuito, en Mac: 0,13 ms de media por tick y 1,2 ms el peor. Falta medirlo en PS4.
- Ida y vuelta 23 veces por el portal: 0 correcciones y la memoria sin crecer.
- El fantasma y los récords son por circuito. Si cambias el recorrido, el fantasma viejo se ignora solo; el récord no.

**Falta por mirar o decidir** *(tú)*: que el zumbido y el cruce suenen bien, el ambiente y los pasos en el gran circuito, si las dos imágenes de carga se entienden, y todo ello en la PS4. En Mac, el peor fotograma mientras carga el mapa es de unos 40 ms.

## Lista cuando

- [x] Dos personas y seis bots corren tres carreras seguidas sin reiniciar nada
- [ ] Offline, los bots de nivel medio ganan a veces *(tú)*
- [ ] [Lista de cierre](README.md#lista-de-cierre-igual-para-todas)
