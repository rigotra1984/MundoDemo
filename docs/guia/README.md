# Guía de MundoDemo

Para entender el proyecto y cambiarlo sin miedo. Va de lo general al detalle: puedes parar en cualquier capítulo y lo leído hasta ahí ya te sirve.

| Capítulo | Responde a |
|---|---|
| [1. Panorama](1-panorama.md) | ¿Qué es esto, cómo lo arranco y qué palabras necesito? |
| [2. Arquitectura](2-arquitectura.md) | ¿Qué piezas hay, quién manda y cómo arranca? |
| [3. Red y movimiento](3-red-y-movimiento.md) | ¿Qué pasa desde que pulso W hasta que todos me ven avanzar? |
| [4. Mundo y animales](4-mundo-y-animales.md) | ¿De dónde salen el terreno, el agua, la cueva y la fauna? |
| [5. Cliente](5-cliente.md) | ¿Cómo funcionan pantallas, cámara, animaciones y sonido? |
| [6. Recetas](6-recetas.md) | Quiero cambiar X, ¿qué toco? |

**Con prisa:** lee el 1 y el 2 y salta a las recetas. **Para tocar la red o la física:** el 3 es obligatorio.

## Todo en un dibujo

```mermaid
flowchart LR
    subgraph C["CLIENTE · src/Client"]
        teclas["Teclado o mando"] --> local["LocalPlayer<br/>predice tu movimiento"]
        local --> pantalla["Modelos, cámara, sonido"]
        remotos["RemotePlayer y AnimalVisual<br/>dibujan a los demás"] --> pantalla
    end
    subgraph S["SERVIDOR · src/Server"]
        sim["GameServer<br/>decide la verdad"] --> guarda[("personajes.json")]
        fauna["FaunaSim<br/>animales"] --> sim
    end
    local -- "teclas, 60 por segundo" --> sim
    sim -- "tu posición oficial" --> local
    sim -- "los que tienes cerca" --> remotos
    comun["COMÚN · src/Shared<br/>física, terreno, mensajes"] -.-> C
    comun -.-> S
```

La idea que lo explica casi todo: **el cliente pide, el servidor decide, y los dos ejecutan la misma física**.

## Plan para aprenderlo

1. Arranca el juego y date una vuelta ([capítulo 1](1-panorama.md#arrancarlo)).
2. Haz la receta [Cambiar la sensación del juego](6-recetas.md#cambiar-la-sensación-del-juego): son dos números.
3. Lee los capítulos 2 y 3 con el código abierto al lado.
4. Añade [un gesto](6-recetas.md#añadir-un-gesto): recorre física, animación e interfaz.
5. Añade [un mensaje de red](6-recetas.md#añadir-un-mensaje-de-red): recorre el proyecto entero.

## Otros documentos

- [README del proyecto](../../README.md): instalación, controles y opciones de arranque.
- [PS4](../ps4-viabilidad.md): cómo se llegó al paquete y qué falta por probar.
- [CLAUDE.md](../../CLAUDE.md): lo que Claude Code lee antes de trabajar aquí. También es un buen resumen para personas.
