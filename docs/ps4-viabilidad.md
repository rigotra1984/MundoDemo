# MundoDemo en PS4: viabilidad y estado (issue #1)

Investigado el 25 de diciembre de 2026. **El port de Godot funciona en una PS4 Pro con firmware 13.52.** El juego entero está pasado a GDScript y empaquetado: abre en la consola, y el cierre al conectarse está corregido a falta de confirmarlo allí.

## Conclusión

El motor no es el bloqueo: **existe un port público de Godot 4.7.2 para PS4 homebrew**. El bloqueo era **C#**, que ese port no admite, y se resolvió pasando el juego a GDScript (ruta B, con el servidor incluido).

| Pieza | Situación |
|---|---|
| Empaquetado `.pkg` | Funciona desde macOS con Docker: `scripts/ps4-muestras.sh` |
| Motor | [iHaiDeeZ/godot](https://github.com/iHaiDeeZ/godot/tree/ps4/platform/ps4), rama `ps4`, MIT. Incluye DualShock 4, audio y `user://`. Publica código, no binarios. **Compila** con `scripts/ps4-godot.sh` |
| Gráficos | Vulkan (Forward+ y Mobile) con Mesa RADV, de [ps4-kit](https://github.com/iHaiDeeZ/ps4-kit). **Sin OpenGL**: el renderer Compatibility no sirve en ese port |
| C# / .NET 10 | El port compila sin el módulo de C# y sin GDExtension. No se encontró .NET 10 para PS4 |
| Versión | El port es 4.7.2; el proyecto se bajó de 4.8 a 4.7.2 |

Otros resultados: [godot-ps4-homebrew](https://github.com/albertolicea00/godot-ps4-homebrew) es solo un plan, sin código del motor. [godot-ps4-build](https://github.com/Moha-saned/godot-ps4-build) intenta compilar el port en GitHub Actions; las 15 ejecuciones consultadas fallaron, la última al compilar Mesa. [PS4-OpenOrbis-Mono](https://github.com/marcussacana/PS4-OpenOrbis-Mono) usa el Mono de la consola, no .NET 10, y no está integrado con Godot.

## Rutas

| Ruta | Qué exige | Riesgo |
|---|---|---|
| **W. Versión de Windows sobre [WinePS4](https://github.com/iHaiDeeZ/WinePS4)** | Exportar para Windows y copiarla. No toca el código | Alto: proyecto temprano, cerca de 1 GiB de memoria para programas, sin Direct3D 12, .NET sin probar en consola según su README. No produce un `.pkg` propio |
| **B. Port de Godot con el cliente en GDScript** | Reescribir unas 3900 líneas de C# (`src/Client` y `src/Shared`). El servidor sigue en C# en el PC | Medio: hay que comprobar que las RPC casan entre C# 4.8 y GDScript 4.7.2, y que la física predice igual ("Correcciones" casi en cero) |
| **A. Añadir .NET al port de Godot** | Portar el runtime de .NET 10 a la PS4 e integrarlo | Muy alto: no se encontró nada en lo que apoyarse |
| **C. Cliente nativo** | Rehacer render, interfaz, física y red | Ya no compensa: B parte de un motor que existe |

**Elegida: B**, y además con el servidor en GDScript: así hay un solo juego para PC y consola, y la PS4 puede jugar sin PC.

## Cómo se comprobó el paso a GDScript

La última versión en C# (commit `a9af066`) sirvió de patrón:

| Comprobación | Resultado |
|---|---|
| Colisiones de todo el mapa: posición, forma y triángulos | Iguales |
| Alturas de la cueva, versión optimizada contra C# | Diferencia máxima de 0,01 mm |
| Bots 50 s: servidor C# con cliente nuevo, servidor nuevo con cliente C#, y nuevo con nuevo | 0 correcciones en los seis |
| Bot con 150 ms de latencia simulada, 30 s | 0 correcciones |
| Personajes guardados por la versión C# | Se conservan |
| Recorrido offline y online, y offline con la red prohibida | Pasa |

El protocolo de red no cambió: las dos versiones pueden jugar juntas.

## Pruebas en la consola

`./scripts/ps4-muestras.sh` deja en `build/ps4/muestras`:

1. `input.pkg`: dibuja un mando y marca lo que pulsas. **Empieza por este.**
2. `hello_world.pkg`: solo escribe en el registro. **La pantalla en negro es lo normal**; ciérralo con el botón PS.

### Godot en la consola

`./scripts/ps4-godot.sh ps4/prueba MDPR00001 "Prueba Godot PS4"` deja `build/ps4/MDPR00001.pkg` con el proyecto de `ps4/prueba`. La pantalla dice lo que funciona: GPU, FPS, mando, sonido (Cruz) y guardado (el número de arranques sube al volver a abrir).

Si no arranca, el registro está en `/data/godot/logs/godot.log` de la consola.

| Prueba | Resultado |
|---|---|
| Se instala y abre | Sí |
| Cubo con sombra, a cuántos FPS | Sí; FPS sin anotar |
| Nombre de la GPU | |
| Mando y sonido | Mando sí; sonido sin anotar |
| El contador de arranques sube | |

### El juego en la consola

`./scripts/ps4-godot.sh` deja `build/ps4/MDMO00001.pkg`.

| Prueba | Resultado |
|---|---|
| Se instala y abre; segundos hasta el menú | Sí; tarda, sin anotar cuánto |
| "Jugar offline" entra al mundo | |
| FPS en la aldea, el lago y la cueva (arriba a la derecha) | |
| "Correcciones" se queda casi en cero | |
| Sonido | |
| El personaje sigue ahí al volver a abrir | |
| "Jugar online" con un servidor en el PC | |
| 30 minutos seguidos | |

**Cierre al conectarse.** El primer paquete se cerraba tanto al alojar como al conectar. El port compila Godot con `UNIX_SOCKET_UNAVAILABLE`, es decir, sin red, y ENet usa un puntero nulo en cuanto abre una conexión. `ps4/godot-red.patch` activa los sockets, solo IPv4. Además el juego ya no aloja partidas: es offline, o se conecta a un servidor.

Si se vuelve a cerrar, hacen falta `/data/godot/logs/godot.log` (o `godot-prev.log` si ya lo has abierto otra vez) y lo que haya en `/data/ps4-kit`.

La compilación usa paquetes de PacBrew, un servidor de terceros que no los firma. Sus SHA-256 están fijados en `ps4/pacbrew.sha256`. Las descargas quedan en `~/.cache/mundodemo-ps4` y lo compilado en el volumen de Docker `mundodemo-psb`.

### Datos de la consola

| Dato | Valor |
|---|---|
| Modelo (Fat, Slim, Pro) | PS4 Pro |
| Firmware | 13.52 |
| Homebrew (GoldHEN u otro, versión) | |
| `input.pkg` se instala, abre y responde al mando | Sí |
| `hello_world.pkg` se instala y abre | |

## Lista

- [x] Buscar un port de Godot y su licencia
- [x] Compilar y empaquetar los ejemplos de OpenOrbis
- [x] Abrir `input.pkg` en la consola y anotar el firmware
- [x] Compilar el port de Godot y empaquetar un proyecto mínimo
- [x] Abrirlo en la consola (también cubre los gráficos acelerados)
- [x] Comprobar que un cliente GDScript 4.7.2 habla con el servidor C# 4.8
- [x] Comprobar que la física predicha en GDScript 4.7.2 coincide con la del servidor
- [x] Elegir ruta: B
- [x] Pasar el juego a GDScript y empaquetarlo
- [ ] Abrir el juego en la consola y rellenar la tabla
