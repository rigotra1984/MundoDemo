# Etapa 0. Medir en PS4

[Plan](README.md)

**Objetivo:** saber cuánto margen queda antes de llenar la pantalla. La hace una persona con la consola; los resultados van a las tablas de [ps4-viabilidad.md](../ps4-viabilidad.md).

## Medir

- [ ] Segundos desde que abres el juego hasta el menú
- [ ] FPS en la aldea, el lago y la cueva (arriba a la derecha)
- [ ] FPS con 10 bots cerca. En el PC: servidor y varios `godot --headless --path . -- --bot`; entra desde la consola
- [ ] "Correcciones" tras 5 minutos online
- [ ] Sonido: pasos, ambiente y animales
- [ ] El personaje sigue ahí al cerrar y volver a abrir
- [ ] 30 minutos seguidos sin cierres

## Qué hacer con el resultado

| Resultado con 10 bots | Consecuencia |
|---|---|
| 60 FPS estables | Seguimos como está previsto |
| Entre 30 y 60 | Aligerar sombras y personajes lejanos antes de la etapa 3 |
| Menos de 30 | Equipos de 3 contra 3 como máximo, y optimizar antes de seguir |

**Lista cuando:** las tablas estén rellenas y sepamos en qué fila estamos.
