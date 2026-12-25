# Valle del Lago: demo de MMO en Godot 4.8 y C#

Creas un personaje, entras a un mundo compartido y puedes caminar, saltar y nadar. Hay un cliente y un servidor de verdad: el servidor decide dónde está cada quien.

## Instalar

1. **Godot 4.8, edición .NET** (la que dice ".NET" o "C#", no la normal): https://godotengine.org/download
2. **SDK de .NET 10**: https://dotnet.microsoft.com/download

## Jugar

1. Descomprime la carpeta. En Godot, **Importar** y elige `project.godot`.
2. Espera a que termine de importar los modelos y pulsa **F5**. La primera vez compila solo.
3. Pulsa **Jugar en este equipo**, crea tu personaje y entra.

**Para verte con otro jugador:** en Godot, *Depurar > Personalizar instancias de ejecución*, activa varias instancias y pon 2. En la primera ventana pulsa *Jugar en este equipo*. En la segunda, *Conectar*. Cada ventana debe usar un personaje distinto.

**Desde otra computadora de tu red:** escribe la IP de la que tiene el servidor. Permite el puerto **UDP 7777** en el firewall.

| Tecla | Acción |
|---|---|
| W / S | Avanzar / retroceder |
| A / D | Girar (con botón derecho pulsado, paso lateral) |
| Q / E | Paso lateral |
| Espacio | Saltar; en el agua, subir; en la superficie, salir de un salto |
| X o C | Bucear |
| Shift | Caminar despacio |
| Botón derecho + ratón | Girar al personaje (y apuntar hacia dónde nadas) |
| Botón izquierdo + ratón | Mirar alrededor |
| Los dos botones | Avanzar |
| Rueda | Zoom |
| Esc | Menú |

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
| `--connect=IP` | Servidor para el bot |
| `--lag=150` | Latencia artificial en el cliente, para probar como en internet |

Ejemplo de bot sin ventana: `godot --headless --path . -- --bot`

Ctrl+C guarda y cierra el servidor. Los personajes están en `personajes.json`; el servidor imprime la ruta al arrancar.

## Cómo funciona

```
 CLIENTE                                         SERVIDOR
 lee teclas ── "adelante + saltar, nº 512" ───►  aplica el input 512 con la física
 predice ya, sin esperar                         guarda el resultado oficial
 compara y corrige ◄── "tras el 512 estás en…" ─ 20 veces por segundo
 dibuja a los demás ◄── posiciones cercanas ───
```

1. **El cliente nunca manda su posición**, solo sus teclas. Por eso no puede teletransportarse ni correr de más.
2. **Predicción:** tu personaje se mueve al instante porque el cliente ejecuta la misma física que el servidor (`PlayerMotor.cs`).
3. **Corrección:** si el servidor no coincide, el cliente vuelve al estado oficial y repite los inputs pendientes. El contador "Correcciones" del juego debe quedarse casi en cero.
4. **Interpolación:** a los demás los ves 100 ms en el pasado, suavizados.

## Dónde está cada cosa

| Archivo | Qué contiene |
|---|---|
| `src/Main.cs` | Decide si arranca como cliente o servidor |
| `src/Shared/NetApi.cs` | Todos los mensajes de red |
| `src/Shared/PlayerMotor.cs` | Caminar, saltar y nadar. **Aquí se ajustan velocidades y salto** |
| `src/Shared/CharacterData.cs` | Clases, colores y validación del personaje |
| `src/Shared/Terrain.cs` | Forma del terreno |
| `src/Server/GameServer.cs` | Sesiones, simulación y envío del mundo |
| `src/Server/CharacterStore.cs` | Guardado de personajes |
| `src/Client/LocalPlayer.cs` | Predicción y corrección |
| `src/Client/RemotePlayer.cs` | Cómo se dibuja a los demás |
| `escenas/Mundo.tscn` | El mapa. Se edita con el editor |

**Editar el mapa:** abre `escenas/Mundo.tscn` y arrastra objetos desde `escenas/props`. Si no ves el terreno, compila (icono de martillo) y vuelve a abrir la escena. Si cambias la fórmula de `Terrain.cs`, los objetos ya colocados no se mueven solos. Cliente y servidor deben tener siempre el mismo mapa.

## Para crecer, en este orden

1. **Chat**: un mensaje nuevo en `NetApi`. Es el mejor primer ejercicio.
2. **Cuentas reales y base de datos**: hoy la "cuenta" es una clave aleatoria guardada en cada equipo. Implementa `ICharacterStore` con PostgreSQL y añade un login cifrado.
3. **NPC y combate**: el cliente pide "atacar", el servidor decide si acierta.
4. **Varias zonas**: un proceso de servidor por mapa.
5. **Cientos de jugadores**: hoy se comparan todos con todos; cambia a celdas del mapa (`SendSnapshots`).

**Antes de abrirlo a internet** faltan el login real, el cifrado de la conexión (ENet admite DTLS) y límites de mensajes por jugador. Para jugar en casa o en red local está bien así.

## Créditos

- Personajes: *KayKit Adventurers*, de Kay Lousberg (CC0).
- Escenario: *KayKit Medieval Hexagon Pack*, de Kay Lousberg (CC0).
- Tipografía: *Cinzel* (SIL Open Font License).

CC0 permite usar los modelos en proyectos comerciales sin pagar ni dar crédito. La animación de nado está hecha por código en `src/Client/SwimAnimations.cs`, porque el paquete no trae una.
