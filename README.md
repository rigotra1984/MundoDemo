# Valle del Lago: demo de MMO en Godot 4.7 (GDScript), para PC y PS4 homebrew

Creas un personaje, entras a un mundo compartido y puedes caminar, saltar y nadar. Hay un cliente y un servidor de verdad: el servidor decide dónde está cada quien.

**¿Quieres entender el código o cambiar algo?** Empieza por la [guía del proyecto](docs/guia/README.md): va de lo general al detalle, con diagramas y recetas.

## Instalar

**Godot 4.7.2**, la edición normal (sin .NET): https://godotengine.org/download/archive/4.7.2-stable

Es la versión del port de PS4. Con otra, el paquete de la consola no serviría.

## Jugar

1. Descomprime la carpeta. En Godot, **Importar** y elige `project.godot`.
2. Espera a que termine de importar los modelos y pulsa **F5**.
3. Pulsa **Jugar offline**, crea tu personaje y entra.

**Para verte con otro jugador:** en Godot, *Depurar > Personalizar instancias de ejecución*, activa varias instancias y pon 2. Arranca el servidor y pulsa *Jugar online* en las dos. Cada ventana debe usar un personaje distinto.

**Jugar online:** el juego nunca hace de servidor. Arráncalo en una terminal, en la carpeta del proyecto, y déjalo abierto (`godot` es el ejecutable de Godot 4.7.2):

```
godot --headless --path . -- --server
```

En el juego, escribe la IP de ese equipo (`127.0.0.1` si es el mismo) y pulsa **Jugar online**. Permite el puerto **UDP 7777** en su firewall. Los personajes online se guardan en el servidor; los offline, en tu equipo.

| Tecla | Acción |
|---|---|
| W / S | Avanzar / retroceder |
| A / D | Girar (con botón derecho pulsado, paso lateral) |
| Q / E | Paso lateral |
| Espacio | Saltar; en el agua, subir; en la superficie, salir de un salto. Si miras una partida, pasar a otro jugador |
| X o C | Bucear. En tierra, soltar la bandera o la gallina que lleves |
| G | En la arena, en la cueva profunda, en los modos por equipos y en la zona de práctica, tu habilidad. En el valle, entrar a tu partida cuando está lista |
| F | En la arena, en la cueva profunda y en los modos por equipos, empujar. Mantener carga el golpe: lanza más lejos, pero te frena y se ve venir. En el gallinero, un toque sin rivales a tiro coge la gallina que tengas delante. Entre rondas de la Copa, si has caído, apostar |
| R | En la arena, en la cueva profunda y en los modos por equipos, esquivar hacia donde te mueves |
| Shift | Caminar despacio (y no asustar a los animales) |
| Tab (mantener) + ratón | Rueda de acciones: señala una y suelta Tab para hacerla; Esc cancela |
| 1 a 8 | Atajos de las acciones: saludar, bailar, rascarse, celebrar, sentarse, estirarse, reverencia, aplaudir. Si ganas gestos nuevos, en el vestuario eliges cuáles llevas. En las banderas, las tres primeras son avisos a tu equipo: Ataco, Defiendo y ¡Ayuda! En Dominio, a qué zona vas: Nuestra zona, Al centro y Su zona |
| Botón derecho + ratón | Girar al personaje (y apuntar hacia dónde nadas) |
| Botón izquierdo + ratón | Mirar alrededor |
| Los dos botones | Avanzar |
| Rueda | Zoom |
| Esc | Menú y volumen; corriendo, volver al punto de control o abandonar. Entre rondas de la Copa, si has caído, salir al valle |

**Con mando** (DualShock 4, Xbox o compatible; conéctalo por USB o Bluetooth y toca cualquier botón). Los textos del juego usan los nombres de tu mando. Sirve también para los menús, con teclado en pantalla para el nombre y la IP:

| PlayStation | Xbox | Acción |
|---|---|---|
| Stick izquierdo | Stick izquierdo | Moverse hacia donde apuntas, según la cámara; a medio recorrido, caminar despacio |
| Stick derecho | Stick derecho | Cámara (y apuntar hacia dónde nadas); en los menús, girar al personaje |
| Cruz | A | Saltar; en el agua, subir; en la superficie, salir de un salto. Si miras una partida, pasar a otro jugador. En los menús, aceptar |
| Círculo | B | Bucear. En tierra, soltar la bandera o la gallina que lleves. En los menús, volver. Entre rondas de la Copa, si has caído, salir al valle |
| Cuadrado | X | En la arena, en la cueva profunda y en los modos por equipos, empujar; mantener carga el golpe. En el gallinero, un toque coge la gallina que tengas delante. Entre rondas de la Copa, si has caído, apostar |
| R1 + Cuadrado | RB + X | En la arena, en la cueva profunda, en los modos por equipos y en la zona de práctica, tu habilidad |
| Triángulo | Y | En la arena, en la cueva profunda y en los modos por equipos, esquivar; en el valle, entrar a tu partida cuando está lista |
| L1 (mantener) + stick derecho | LB (mantener) + stick derecho | Rueda de acciones: señala una y suelta el botón para hacerla; Círculo o B cancela |
| L2 / R2 | LT / RT | Alejar / acercar la cámara |
| R3 | RS (pulsar el stick derecho) | Poner la cámara a la espalda |
| Cruceta | Cruceta | Atajos de las acciones 1 a 4 (en las banderas y en Dominio, las tres primeras avisan a tu equipo); con R1 o RB pulsado, 5 a 8 |
| Options | Start (☰) | Menú y volumen; corriendo, volver al punto de control o abandonar |

Con varias ventanas abiertas, el mando solo controla la que tiene el foco.

## Jugar en Windows

Desde macOS o Linux, sin Docker:

```
./scripts/windows.sh
```

Deja `build/windows/ValleDelLago.exe`, con el juego entero: cópialo a un PC con Windows de 64 bits y ábrelo. No hay que instalar Godot. La primera vez descarga las plantillas de exportación (1,2 GB); después tarda segundos.

- Se juega con teclado y ratón o con mando, y cambia solo según lo último que toques.
- El `.exe` no está firmado: si Windows avisa, pulsa *Más información > Ejecutar de todas formas*.
- Para jugar online, cliente y servidor deben salir de la misma versión del proyecto.
- **De servidor:** copia también `ValleDelLago.console.exe` a la misma carpeta y, en una terminal, `ValleDelLago.console.exe --headless -- --server`.

## Jugar en PS4

Hace falta una consola con homebrew. El paquete se crea con Docker en marcha:

```
./scripts/ps4-godot.sh
```

Deja `build/ps4/MDMO00001.pkg`. La primera vez compila el motor (unos 20 minutos); después tarda segundos. En la consola:

- **Jugar offline** no usa la red ni necesita un PC.
- **Jugar online** entra en el servidor de un PC de tu red.

Detalles y resultados: `docs/ps4-viabilidad.md`.

## Qué hay en el valle

- **Aldea:** gallinas con pollitos, gatos y dos perros que ladran, te siguen un rato y se vuelven a casa.
- **Bosque:** manadas de ciervos y zorros. Si uno sale corriendo, corre toda la manada.
- **Lago:** ranas que saltan al agua cuando llegas y bancos de peces que se dispersan. En el fondo hay rocas y algas.
- **Cielo:** gaviotas, cuervos y pajaritos que echan a volar si te acercas.
- **Cueva:** la entrada está en la ladera de la colina del mirador, entre dos antorchas. Dentro hay arañas, murciélagos, ratas, una laguna y un cofre.

**La carrera:** pisa el círculo azul que hay junto a la torre de la aldea y elige:

- **Contrarreloj:** solo, contra tu fantasma, que es la grabación de tu mejor vuelta.
- **Carrera con bots:** de 1 a 7, en tres niveles.
- **Carrera con más gente** (online): se espera 20 segundos y los bots ocupan los sitios libres. Mientras, puedes seguir paseando; un aviso te dice cuándo entrar.

Sigue el haz de luz por las cajas, el muelle, la balsa del barquero y las plataformas del lago hasta la bandera de la isla. Cuidado con el pez que salta junto al muelle. Si caes al agua, sube por una rampa. El cartel de la salida enseña tu récord y los cinco mejores tiempos.

**Los personajes chocan** entre ellos, en todos los mapas: ya no se atraviesan.

**Las trampas:** llamaradas, chorros de agua, rayos láser, cañones y peces que saltan. No hacen daño, pero te tiran al suelo. Todas avisan antes: espera, salta por encima o esquiva. Están en todos los mapas menos en la arena.

**Los portales:** cada competición con mapa propio tiene uno escondido en el valle. Hay siete:

- **Gran circuito** (dorado): ocho tramos sobre el agua, dos atajos y unos dos o tres minutos.
- **Arena del Lago** (azul): tira a los demás al agua a empujones, de 2 a 6 jugadores, todos contra todos o por equipos, al mejor de 5 rondas. Desde el segundo 20 el suelo se hunde de fuera a dentro. Si caes, miras el resto desde la cámara de otro; saltar cambia de persona. Tú solo juegas a **supervivencia**: oleadas de bots, con récord.
- **Guerra de Banderas** (rojo y azul, en el claro del bosque sur): de 3 contra 3 a 5 contra 5, con bots en los huecos. Coge la bandera rival tocándola y llévala a tu base; solo puntúa si la tuya está en casa. Gana quien capture 3, o quien lleve más a los 8 minutos; con empate hay 2 minutos de muerte súbita.
- **Gran Gallinero** (verde claro, a las afueras de la aldea): de 2 contra 2 a 4 contra 4, con bots en los huecos. En 4 minutos, mete en tu corral las 12 gallinas y el gallo, que vale 3. **Solo cuenta lo que haya al final**, así que robar en el último minuto decide. Con empate gana quien tenga el gallo; si no lo tiene nadie, un minuto más.
- **Dominio** (blanco, en unas ruinas del bosque del noreste): de 3 contra 3 a 5 contra 5, con bots en los huecos. Hay tres zonas y cada una de las tuyas da un punto por segundo. Gana quien llegue a 200, o quien lleve más a los 6 minutos; con empate, quien capture la siguiente zona.
- **Copa del Valle** (violeta, junto a la capilla de la aldea): un torneo de 8 en tres rondas seguidas. **Está cerrada** hasta que termines, aunque pierdas, una carrera en el gran circuito, un gallinero y una arena; al acercarte dice qué te falta.
- **Asalto a la Cueva** (morado oscuro, al fondo de la cueva, tras el cofre): de 1 a 4 personas, todas en el mismo bando y con bots de compañeros si quieres. Trampas, nidos de arañas y la araña grande.

En las banderas hay tres formas de cruzar: el **puente**, la más corta y la más vista; la **cueva**, cubierta y estrecha; y **bajo el agua**, donde no te pueden empujar. Con la bandera corres un 10 % menos y no usas tu habilidad. Un empujón con algo de carga, la Zancadilla o el Torbellino te la quitan: si la recoge un compañero, sigue; si la toca un rival, vuelve a su casa, igual que si pasa 10 segundos sola. Si te tiran al río, reapareces en tu base a los 5 segundos; si saltas tú, sigues nadando.

En el gallinero, las gallinas huyen de quien se acerca: arréalas hacia tu corral, o coge una y llévala. Con una en brazos corres un 10 % menos, no empujas ni usas tu habilidad, y se te escapa si te empujan; el gallo, además, se escapa solo a los 6 segundos. Las de tu corral no se asustan de tu equipo, solo del rival. Si se acaba el tiempo, la que lleves en brazos no cuenta.

En Dominio, una zona se hace tuya si tu equipo pasa 5 segundos dentro; si era del rival, primero queda neutral y son 10. Con gente de los dos equipos se para, y si os vais todos se deshace lo que estuviera a medias. Varios no capturan más deprisa que uno: conviene repartirse. Las zonas dan al vacío, así que un empujón echa a cualquiera, y quien cae vuelve a su base a los 5 segundos.

En la Copa, de la **carrera** pasan los 6 primeros. En el **gallinero**, 3 contra 3, pasan los tres del equipo que gane y el mejor del otro. La **final** es una arena de 4, y quien gana se lleva la Copa. Si caes puedes irte sin castigo o quedarte a mirar: eliges a quién sigues y, antes de cada ronda, apuestas por quién quedará primero, sin más premio que acertar. Si se te corta la conexión, un bot sigue por ti; al volver recuperas tu sitio si aún no ha caído.

En la cueva nadie tiene barra de vida: las arañas empujan, enredan y tiran al vacío. A la **pequeña**, un empujón la deja patas arriba y otro la remata; la **tejedora** lanza telas que frenan y huye, pero corre menos que tú. Quien cae deja un cristal: si alguien se queda 3 segundos en él, vuelve; si no, vuelve en el siguiente punto de control. Si caéis todos, se repite el tramo. En solitario tienes tres recuperaciones. La **araña grande** embiste en línea recta: ponte detrás de una columna para que choque y, aturdida, empujadla al pozo. Hay que hacerlo tres veces, y a la tercera se hunde el suelo. También da **pisotones**: salta la onda que corre por el suelo. Desde la segunda vez caen telas del techo, y en la tercera embiste dos veces seguidas. Se guarda tu mejor tiempo sin bots, aparte para 1, 2, 3 y 4 personas.

**Los premios:** con retos concretos ganas colores, capas, gestos y títulos, 19 en total. Ninguno da ventaja. Son de tu cuenta, así que valen para todos tus personajes; los de offline y los de online van aparte. En **Vestuario**, en la pantalla de personajes, cambias de aspecto, te pruebas lo que te falta y ves cómo se gana.

**Cada clase tiene una habilidad**, para la arena, la cueva y los modos por equipos (banderas, gallinero y Dominio):

| Clase | Habilidad | Cómo se contrarresta |
|---|---|---|
| Caballero | **Escudo:** segundo y medio sin que te empujen de frente; quien lo intenta, rebota | Esperar, o ir por la espalda |
| Bárbaro | **Torbellino:** medio segundo de impulso y empuja a todos los que tenga a 3 m | Esquivar |
| Mago | **Parpadeo:** aparece 6 m más allá, hacia donde se mueve, sin cruzar paredes | Adivinar dónde sale |
| Pícara | **Zancadilla:** carrera corta que derriba | Saltarla |
| Explorador | **Trampa:** quien la pisa cojea dos segundos, sin esquivas ni habilidad | Solo se ve de cerca: rodearla |

Para probarlas sin apuntarte a nada, entra en el **círculo de piedras** que hay junto a la diana de la aldea: ahí se puede empujar, y hay alguien muy paciente que se deja. En las carreras no funcionan, para que los récords sean comparables.

Los postes de los caminos llevan hasta cada portal, y los que descubres quedan apuntados en el menú.

Los animales notan cómo te mueves: corriendo los asustas de lejos; con Shift, o quieto, te dejan acercarte más.

## Servidor aparte

Desde la carpeta del proyecto (cambia `godot` por la ruta de tu ejecutable):

```
godot --headless --path . -- --server
```

Opciones, siempre después de `--`:

| Opción | Para qué |
|---|---|
| `--port=7777` | Cambiar el puerto (también en el cliente) |
| `--data=RUTA` | Carpeta donde se guardan los personajes |
| `--bot` | Cliente que juega solo. Abre varios para llenar el mundo |
| `--race` | Con `--bot`: corre la carrera una y otra vez. `--race=viajera` se queda en la balsa, `--race=tronco` se deja golpear y `--race=trampa` se queda bajo el pez del muelle; `bots` y `gente` compiten en el valle, `grande` y `grande-gente` en el gran circuito, y `viajes` entra y sale de él sin parar. Para la arena: `arena`, `arena-gente`, `arena-equipos`, `arena-oleadas`, `arena-tramposo` (intenta empujar y usar su habilidad en todos los ticks) y `arena-vuelve` (se va en plena pelea y entra otra vez). Para las banderas: `banderas`, `banderas-gente` y `banderas-vuelve` (se va a mitad y recupera su sitio). Para el gallinero, lo mismo: `gallinero`, `gallinero-gente` y `gallinero-vuelve`. Y para Dominio: `dominio`, `dominio-gente` y `dominio-vuelve`. Para la Copa: `copa`, `copa-gente` y `copa-mala` (cae en la primera ronda y se queda a mirar y apostar). Para la cueva: `cueva`, `cueva-solo`, `cueva-gente` y `cueva-vuelve`. `practica` se entrena en la aldea |
| `--bots=4`, `--nivel=2` | Con `--race`: cuántos rivales pide el bot y de qué nivel, de 0 a 2 |
| `--clase=2` | Con `--bot`: su clase, de 0 (Caballero) a 4 (Explorador). Sin esto, al azar |
| `--espera=20` | Con `--server`: segundos que se espera a más gente antes de una partida |
| `--capturas=3`, `--minutos=8` | Con `--server` u `--offline`: cuándo acaba una guerra de banderas. Los minutos valen también para el gallinero y Dominio |
| `--abierto` | Con `--server` u `--offline`: ningún portal cerrado, aunque falten modos por terminar |
| `--puntos=200` | Con `--server` u `--offline`: los que hacen falta para ganar en Dominio |
| `--pruebas-banderas` | Pone a prueba las reglas de las banderas, sin conexión, y sale |
| `--pruebas-gallinero` | Lo mismo con el Gran Gallinero. Con `--parte=casos`, `arrear` o `partidas`, solo esa parte |
| `--pruebas-dominio` | Lo mismo con Dominio. Con `--parte=casos`, `rutas` o `partidas`, solo esa parte; `--partidas=20`, cuántas |
| `--pruebas-copa` | Lo mismo con la Copa del Valle |
| `--pruebas-cueva` | Lo mismo con el Asalto a la Cueva. Con `--parte=casos` o `partidas`, solo esa parte; `--gente=1`, solo con esos jugadores; `--partidas=5`, cuántas, y `--nivel=1`, de qué nivel son los bots |
| `--pruebas-premios` | Lo mismo con los premios y con el guardado, también con archivos antiguos y dañados |
| `--connect=IP` | Servidor para el bot |
| `--console` | Prueba en PC el modo consola: 60 FPS, sin MSAA, sombras más ligeras y servidor dentro del propio juego |
| `--lag=150` | Latencia artificial en el cliente, para probar como en internet |

Ejemplo de bot sin ventana: `godot --headless --path . -- --bot`

Para probar el renderer Compatibility (OpenGL): `godot --path . --rendering-method gl_compatibility -- --console`

El servidor guarda cada 10 segundos y cuando alguien sale. Ctrl+C lo cierra en el acto, así que puede perder hasta 10 segundos de recorrido, nunca personajes. Los personajes están en `personajes.json`; el servidor imprime la ruta al arrancar.

**Comprobar que todo sigue bien** después de un cambio, con un servidor y bots, en unos tres minutos: `./scripts/probar.sh`

**Comprobar el equilibrio entre clases**, con 2000 rondas entre bots, en menos de un minuto: `./scripts/torneo.sh`

**Comprobar que en Dominio no gana siempre el mismo lado**, con 100 partidas entre bots, en algo más de un minuto: `./scripts/dominio.sh`

## Cómo funciona

```
 CLIENTE                                         SERVIDOR
 lee teclas ── "adelante + saltar, nº 512" ───►  aplica el input 512 con la física
 predice ya, sin esperar                         guarda el resultado oficial
 compara y corrige ◄── "tras el 512 estás en…" ─ 20 veces por segundo
 dibuja a los demás ◄── posiciones cercanas ───
```

1. **El cliente nunca manda su posición**, solo sus teclas. Por eso no puede teletransportarse ni correr de más.
2. **Predicción:** tu personaje se mueve al instante porque el cliente ejecuta la misma física que el servidor (`PlayerMotor.gd`).
3. **Corrección:** si el servidor no coincide, el cliente vuelve al estado oficial y repite los inputs pendientes. El contador "Correcciones" del juego debe quedarse casi en cero.
4. **Interpolación:** a los demás los ves 100 ms en el pasado, suavizados.

## Dónde está cada cosa

| Archivo | Qué contiene |
|---|---|
| `src/Main.gd` | Decide si arranca como cliente o servidor |
| `src/Shared/NetApi.gd` | Todos los mensajes de red |
| `src/Shared/PlayerMotor.gd` | Caminar, saltar, nadar, empujar y esquivar. **Aquí se ajustan velocidades, salto y fuerza de los empujones** |
| `src/Shared/Abilities.gd` | La habilidad de cada clase. **Aquí se ajustan sus números** |
| `src/Shared/PracticeZone.gd` | El círculo de la aldea donde se puede pelear |
| `src/Shared/CharacterData.gd` | Clases, colores y validación del personaje |
| `src/Shared/Terrain.gd` | Forma del terreno |
| `src/Shared/Cave.gd` | Forma de la cueva |
| `src/Shared/Obstacle.gd` | Obstáculos móviles: balsa, columpio, tronco y mazo |
| `src/Shared/Hazard.gd` | Las trampas: fuego, chorro, rayo, cañón y pez |
| `src/Shared/Crowd.gd` | Contra quién se choca, igual en cliente y servidor |
| `src/Shared/SeaRocks.gd` | Las rocas del fondo del agua |
| `src/Shared/RaceTrack.gd`, `RaceZone.gd`, `Deck.gd` | El circuito, sus puntos y sus tarimas |
| `src/Shared/Portal.gd`, `Door.gd`, `Signpost.gd` | Los portales, las puertas a una partida y los postes |
| `src/Shared/RaceBrain.gd` | Los bots que corren. **Aquí se ajustan sus niveles** |
| `src/Shared/Arena.gd`, `Slab.gd` | La plataforma de la arena y sus trozos que se hunden |
| `src/Shared/FightBrain.gd` | Los bots que pelean. **Aquí se ajustan sus niveles** |
| `src/Shared/FlagField.gd`, `Block.gd` | El campo de las banderas, sus rutas y zonas, y los bloques con los que está hecho |
| `src/Shared/FlagBrain.gd` | Los bots de las banderas: atacan, defienden o escoltan |
| `src/Shared/HenYard.gd`, `Fence.gd` | La granja, sus corrales y sus vallas |
| `src/Shared/HenBrain.gd` | Los bots del gallinero: arrean, roban o defienden |
| `src/Shared/DominionField.gd`, `ControlZone.gd` | Las ruinas de Dominio y sus caminos, y una zona que se captura. **Aquí se ajustan puntos, minutos y lo que cuesta capturar** |
| `src/Shared/DominionBrain.gd` | Los bots de Dominio: van a su zona y echan a quien entre |
| `src/Shared/CaveField.gd`, `CaveBrain.gd` | La cueva profunda, leída del mapa, y los bots que la cruzan contigo |
| `src/Shared/Awards.gd` | La tabla de premios. **Aquí se añaden y se cambian los retos** |
| `src/Shared/CupPlan.gd`, `Podium.gd` | Las rondas de la Copa y su podio. **Aquí se cambian los mapas y cuántos pasan** |
| `src/Shared/RouteStep.gd`, `RouteShortcut.gd` | El camino de los bots, colocado en cada circuito |
| `src/Shared/Emotes.gd` | Lista de gestos |
| `src/Server/FaunaSim.gd` | Rutinas y reacciones de los animales |
| `src/Server/Habitat.gd`, `ValleyHabitat.gd` | Qué suelo pisan los animales. **En el segundo se decide cuántos hay en el valle y dónde** |
| `src/Server/GameServer.gd` | Sesiones, simulación y envío del mundo |
| `src/Server/MatchMaker.gd` | Puertas, esperas, avisos, bots y mapas aparte |
| `src/Server/Match.gd`, `RaceMode.gd` | Una partida cualquiera, y la carrera: salida, puntos, puestos y récords |
| `src/Server/ArenaMode.gd`, `Combat.gd` | La arena: rondas, caídas y puntos; y a quién alcanza cada empujón y cada habilidad |
| `src/Server/TeamMatch.gd` | Lo común de los modos por equipos: equipos, sitios guardados, caídas, prórroga y avisos |
| `src/Server/FlagMode.gd`, `FlagTrial.gd` | La guerra de banderas, y la prueba de sus reglas. **Aquí se ajustan distancias y esperas** |
| `src/Server/HenMode.gd`, `HenFlock.gd`, `HenTrial.gd` | El Gran Gallinero, cómo huyen sus gallinas y la prueba de sus reglas. **Aquí se ajustan distancias y sustos** |
| `src/Server/DominionMode.gd`, `DominionTrial.gd` | Dominio: puntos y cómo se reparten los bots, y la prueba de sus reglas |
| `src/Server/Cup.gd`, `CupTrial.gd` | La Copa: quién sigue, quién mira y quién gana; y la prueba de sus reglas |
| `src/Server/CaveMode.gd`, `EnemySim.gd`, `CaveTrial.gd` | El Asalto a la Cueva, sus arañas y la prueba de sus reglas. **En el segundo se ajusta la dificultad** |
| `src/Server/AwardDesk.gd`, `AwardTrial.gd` | Quién concede los premios, y su prueba |
| `src/Server/Practice.gd`, `Tournament.gd` | La zona de práctica con su bot quieto, y el torneo que mide el equilibrio |
| `src/Server/ServerPlayer.gd` | Alguien en el mundo, persona o bot |
| `src/Server/CharacterStore.gd` | Guardado de personajes y premios |
| `src/Client/Controls.gd`, `Gamepad.gd` | Teclas y botones. **Aquí se cambian los controles** |
| `src/Shared/Platform.gd` | Argumentos de arranque y qué cambia en el modo consola |
| `src/Client/UI/` | Las pantallas y el teclado para el mando |
| `src/Client/UI/ActionWheel.gd` | La rueda de acciones |
| `src/Client/LocalPlayer.gd` | Predicción y corrección |
| `src/Client/Ferryman.gd` | El barquero que rema en la balsa |
| `src/Client/Greenery.gd`, `Shoals.gd` | Hierba, flores, arbustos y algas, y los bancos de peces |
| `src/Client/Journey.gd` | El viaje a otro mapa y su pantalla de carga |
| `src/Client/PortalView.gd` | Luz, motas, sonido y nombre de los portales |
| `src/Client/Ghost.gd` | El fantasma de tu mejor vuelta |
| `src/Client/RaceView.gd` | Haz de luz, cartel y cronómetro de la carrera |
| `src/Client/ArenaView.gd` | La ronda, a quién miras si has caído y el crujido del suelo |
| `src/Client/FlagView.gd`, `UI/FlagCompass.gd` | Dónde está cada bandera, en el mundo y en el borde de la pantalla |
| `src/Client/HenView.gd`, `ArmsAround.gd` | El marcador y el recuento del gallinero, y los brazos que rodean a la gallina |
| `src/Client/DominionView.gd`, `UI/ZoneIcons.gd` | El aro y la bandera de cada zona, y sus iconos en pantalla |
| `src/Client/CupView.gd`, `UI/CupBoard.gd` | La Copa vista por ti: ronda, a quién miras y confeti; y la clasificación entre rondas |
| `src/Client/CaveView.gd`, `UI/CaveCompass.gd` | Los cristales, las marcas de los ataques y las columnas, y dónde ha caído cada compañero |
| `src/Client/UI/WardrobeScreen.gd` | El vestuario |
| `src/Client/AbilityFx.gd` | Los destellos de las habilidades y el cepo |
| `src/Client/RemotePlayer.gd` | Cómo se dibuja a los demás |
| `src/Client/CharacterVisual.gd` | Animaciones del personaje, gestos espontáneos y pasos |
| `src/Client/GestureAnimations.gd` | Los gestos hechos por código |
| `src/Client/AnimalVisual.gd` | Modelo, tamaño y voz de cada animal |
| `src/Client/Birds.gd` | Aves (solo decorado, no pasan por el servidor) |
| `src/Client/Ambience.gd`, `Sfx.gd` | Sonido de fondo, luz de la cueva y efectos |
| `escenas/Mundo.tscn` | El valle. Se edita con el editor |
| `escenas/mapas/` | Los mapas a los que se llega por un portal |
| `escenas/cargas/` | Las escenas con las que se hacen las imágenes de carga |

**Editar el mapa:** abre `escenas/Mundo.tscn` y arrastra objetos desde `escenas/props`. Si cambias la fórmula de `Terrain.gd`, los objetos ya colocados no se mueven solos. Lo mismo pasa con `Cave.gd` y lo que hay dentro de la cueva. Cliente y servidor deben tener siempre el mismo mapa.

## Para crecer

**El plan de juego, por etapas y con listas de comprobación, está en [docs/plan](docs/plan/README.md).** Lo de abajo son mejoras técnicas sueltas.

1. **Chat**: un mensaje nuevo en `NetApi`. Es el mejor primer ejercicio.
2. **Cuentas reales y base de datos**: hoy la "cuenta" es una clave aleatoria guardada en cada equipo. Escribe otra clase con las funciones de `CharacterStore.gd` que use una base de datos y añade un login cifrado.
3. **NPC y combate**: el cliente pide "atacar", el servidor decide si acierta.
4. **Varias zonas**: un proceso de servidor por mapa.
5. **Cientos de jugadores**: hoy se comparan todos con todos; cambia a celdas del mapa (`_send_snapshots`).

**Antes de abrirlo a internet** faltan el login real, el cifrado de la conexión (ENet admite DTLS) y límites de mensajes por jugador. Para jugar en casa o en red local está bien así.

## Créditos y agradecimientos

Gracias a quienes comparten su trabajo gratis:

- Personajes: *KayKit Adventurers*, de Kay Lousberg (CC0).
- Escenario: *KayKit Medieval Hexagon Pack*, de Kay Lousberg (CC0).
- Antorchas, cofre, monedas y escombros de la cueva: *KayKit Dungeon Remastered*, de Kay Lousberg (CC0).
- Animales: *Quaternius*, a través de Poly Pizza (CC0).
- Sonidos: *TinyWorlds, JaggedStone, Fantozzi, rubberduck, pauliuw, IgnasD, Kerzoven, EZduzziteh, polymorpheva, AntumDeluge, zeroisnotnull* y *qubodup*, en OpenGameArt (CC0), y *alys*, en Wikimedia Commons (dominio público).
- Tipografía: *Cinzel* (SIL Open Font License).

El detalle, archivo por archivo, está en `assets/animales/LICENCIA_Quaternius.txt` y `assets/sonidos/LICENCIAS_sonidos.txt`.

CC0 permite usar los modelos en proyectos comerciales sin pagar ni dar crédito. La animación de nado y los gestos (salvo celebrar y sentarse) están hechos por código, porque el paquete no los trae. Las aves, los cristales, las telarañas, la cueva, la hierba, los arbustos, las algas, las rocas del fondo, los peces de los bancos y las trampas también son código.
