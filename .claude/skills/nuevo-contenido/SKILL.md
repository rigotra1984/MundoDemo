---
name: nuevo-contenido
description: Añade contenido a MundoDemo (gestos, animales, objetos del mapa, sonidos, colores o clases de personaje) siguiendo las recetas del proyecto. Úsala cuando pidan añadir o cambiar cualquiera de esas cosas.
---

# Contenido nuevo

1. Lee en `docs/guia/6-recetas.md` la receta de lo que se pide y síguela.
2. Repasa los errores fáciles:
   - Gesto: al final de `PlayerMotor.Anim` y de `Emotes.ALL`. Desde el décimo no hay tecla.
   - Animal: posición en `Fauna.Kind` según dónde vive. El sitio, en `ValleyHabitat.populate`, tiene que ser pisable.
   - Color o clase: al final de su lista.
   - Objeto: elige la colisión más barata que sirva; `MESH` solo si la forma importa.
   - Sonido: `.wav`, con números seguidos desde `_1`.
3. Assets externos: confirma la licencia antes de copiarlos y anótala. Si no está clara, pregunta.
4. Sube `Protocol.VERSION` si la tabla "¿Dónde toco?" lo indica.
5. Usa la skill `probar-juego`.
6. Actualiza README y guía (tablas de teclas, lista de animales, créditos).
