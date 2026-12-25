# MundoDemo en PS4: viabilidad (fase 0 del issue #1)

Investigado el 25 de diciembre de 2026. En la consola se ha probado `input.pkg`; el port de Godot, todavía no.

## Conclusión

El motor ya no es el bloqueo: **existe un port público de Godot 4.7.2 para PS4 homebrew**. El bloqueo es **C#**, que ese port no admite.

| Pieza | Situación |
|---|---|
| Empaquetado `.pkg` | Funciona desde macOS con Docker: `scripts/ps4-muestras.sh` |
| Motor | [iHaiDeeZ/godot](https://github.com/iHaiDeeZ/godot/tree/ps4/platform/ps4), rama `ps4`, MIT. Incluye DualShock 4, audio y `user://`. Publica código, no binarios. **Compila** con `scripts/ps4-godot.sh` |
| Gráficos | Vulkan (Forward+ y Mobile) con Mesa RADV, de [ps4-kit](https://github.com/iHaiDeeZ/ps4-kit). **Sin OpenGL**: el renderer Compatibility no sirve en ese port |
| C# / .NET 10 | El port compila sin el módulo de C# y sin GDExtension. No se encontró .NET 10 para PS4 |
| Versión | El port es 4.7.2 y MundoDemo usa 4.8: hay que bajar el proyecto o llevar el port a 4.8 |

Otros resultados: [godot-ps4-homebrew](https://github.com/albertolicea00/godot-ps4-homebrew) es solo un plan, sin código del motor. [godot-ps4-build](https://github.com/Moha-saned/godot-ps4-build) intenta compilar el port en GitHub Actions; las 15 ejecuciones consultadas fallaron, la última al compilar Mesa. [PS4-OpenOrbis-Mono](https://github.com/marcussacana/PS4-OpenOrbis-Mono) usa el Mono de la consola, no .NET 10, y no está integrado con Godot.

## Rutas

| Ruta | Qué exige | Riesgo |
|---|---|---|
| **W. Versión de Windows sobre [WinePS4](https://github.com/iHaiDeeZ/WinePS4)** | Exportar para Windows y copiarla. No toca el código | Alto: proyecto temprano, cerca de 1 GiB de memoria para programas, sin Direct3D 12, .NET sin probar en consola según su README. No produce un `.pkg` propio |
| **B. Port de Godot con el cliente en GDScript** | Reescribir unas 3900 líneas de C# (`src/Client` y `src/Shared`). El servidor sigue en C# en el PC | Medio: hay que comprobar que las RPC casan entre C# 4.8 y GDScript 4.7.2, y que la física predice igual ("Correcciones" casi en cero) |
| **A. Añadir .NET al port de Godot** | Portar el runtime de .NET 10 a la PS4 e integrarlo | Muy alto: no se encontró nada en lo que apoyarse |
| **C. Cliente nativo** | Rehacer render, interfaz, física y red | Ya no compensa: B parte de un motor que existe |

**Recomendación:** B, después de comprobar en la consola que arranca un proyecto mínimo de Godot. W se puede probar antes, porque cuesta poco.

## Pruebas en la consola

`./scripts/ps4-muestras.sh` deja en `build/ps4/muestras`:

1. `input.pkg`: dibuja un mando y marca lo que pulsas. **Empieza por este.**
2. `hello_world.pkg`: solo escribe en el registro. **La pantalla en negro es lo normal**; ciérralo con el botón PS.

### Godot en la consola

`./scripts/ps4-godot.sh` compila el port y deja `build/ps4/MDPR00001.pkg` con el proyecto de `ps4/prueba`. La pantalla dice lo que funciona: GPU, FPS, mando, sonido (Cruz) y guardado (el número de arranques sube al volver a abrir).

Si no arranca, el registro está en `/data/godot/logs/godot.log` de la consola.

| Prueba | Resultado |
|---|---|
| Se instala y abre | |
| Cubo con sombra, a cuántos FPS | |
| Nombre de la GPU | |
| Mando y sonido | |
| El contador de arranques sube | |

La compilación usa paquetes de PacBrew, un servidor de terceros que no los firma. Sus SHA-256 están fijados en `ps4/pacbrew.sha256`. Las descargas quedan en `~/.cache/mundodemo-ps4` y lo compilado en el volumen de Docker `mundodemo-psb`.

### Red entre versiones

Un cliente mínimo en GDScript con Godot 4.7.2 usó el servidor C# de Godot 4.8 sin cambios: login, crear personaje, entrar, moverse, recibir fotos y fauna, ver a otro jugador y salir. Basta con respetar la ruta `/root/Main/Net` y los nombres, modos y canales de las RPC de `NetApi.cs`.

### Datos de la consola

| Dato | Valor |
|---|---|
| Modelo (Fat, Slim, Pro) | PS4 Pro |
| Firmware | 13.52 |
| Homebrew (GoldHEN u otro, versión) | |
| `input.pkg` se instala, abre y responde al mando | Sí |
| `hello_world.pkg` se instala y abre | |

## Pendiente de la fase 0

- [x] Buscar un port de Godot y su licencia
- [x] Compilar y empaquetar los ejemplos de OpenOrbis
- [x] Abrir `input.pkg` en la consola y anotar el firmware
- [x] Compilar el port de Godot y empaquetar un proyecto mínimo
- [ ] Abrirlo en la consola (también cubre los gráficos acelerados)
- [x] Comprobar que un cliente GDScript 4.7.2 habla con el servidor C# 4.8
- [ ] Comprobar que la física predicha en GDScript 4.7.2 coincide con la del servidor
- [ ] Elegir ruta
