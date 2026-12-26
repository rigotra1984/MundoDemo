# MundoDemo (Valle del Lago)

Demo de MMO en Godot 4.7.2 con GDScript, para PC y PS4 homebrew. Cliente y servidor autoritativo en el mismo proyecto. Habla con el usuario en español.

## Comandos

- Probar (errores de script y predicción, la carrera, la arena, los modos por equipos, la cueva, los premios y la Copa, online y offline, unos tres minutos): `./scripts/probar.sh`; con latencia, `LAG=150 ./scripts/probar.sh`
- Equilibrio entre clases, si tocas habilidades, empujones o los bots que pelean (menos de un minuto): `./scripts/torneo.sh`
- Equilibrio de Dominio, si tocas su mapa, sus puntos o el reparto de sus bots (algo más de un minuto): `./scripts/dominio.sh`
- Servidor: `godot --headless --path . -- --server` · Bot: `godot --headless --path . -- --bot`
- Ejecutable de Windows (sin Docker; la primera vez descarga 1,2 GB): `./scripts/windows.sh`
- Paquete de PS4 (Docker; la primera vez, unos 20 min): `./scripts/ps4-godot.sh`
- `godot` puede no estar en el PATH. En este Mac está en `~/.cache/mundodemo-ps4/godot472/Godot.app/Contents/MacOS/Godot`.
- Al ejecutar el juego a mano, pasa `--data=<carpeta temporal>`: si no, escribes en los personajes reales del usuario.

## Mapa

- `src/Main.gd`: decide cliente o servidor. `src/Shared`: física, mapa, mensajes. `src/Server`: sesiones, fauna, guardado. `src/Client`: lo que se ve, se oye y se pulsa.
- Explicación por capítulos: `docs/guia/README.md`. Antes de añadir un gesto, animal, objeto, sonido, color o mensaje, sigue `docs/guia/6-recetas.md`.

## Reglas que no se rompen

1. El cliente nunca envía posiciones ni resultados, solo inputs y peticiones. El servidor valida todo lo que recibe.
2. `PlayerMotor.simulate()` depende solo del estado, del input y del mapa. Lo que se mueve en el mapa se calcula con `MotorState.clock` y es `StaticBody3D`, nunca `AnimatableBody3D`. La prueba es que "correcciones" siga en 0.
3. Cliente y servidor hablan solo por `NetApi`. Así funciona también offline, que usa el mismo `GameServer`.
4. `src/Shared` no usa clases de `src/Client` ni de `src/Server`.
5. Si cambia un mensaje, un formato binario o un enum que viaja, sube `Protocol.VERSION`.
6. Godot se queda en 4.7.2 y sin C# ni GDExtension: es lo que admite el port de PS4.
7. Todo lo jugable debe poder hacerse con mando. En consola no hay teclado.

## Estilo

- GDScript con tipos estáticos y tabuladores. Identificadores en inglés; comentarios y textos en español; nodos y archivos de `escenas/` y `assets/`, en español.
- Un comentario `##` al principio de cada clase dice para qué sirve. Los demás explican el porqué, no el qué.
- La interfaz y los nodos se crean por código, con los atajos de `Ui.gd`.
- Commits en español, en presente: "Añade…", "Cambia…".
- Los assets nuevos necesitan licencia compatible, anotada en su archivo `LICENCIA*` y en los créditos del README.

## Al terminar un cambio

1. Ejecuta `./scripts/probar.sh`. No ve modelos de animales, pantallas ni sonido: di qué queda por mirar jugando.
2. Actualiza la parte de `docs/guia` y del README que haya dejado de ser cierta (controles, tablas, diagramas).
