---
paths:
  - "escenas/**"
  - "src/Shared/Terrain.gd"
  - "src/Shared/Cave.gd"
  - "src/Shared/Prop.gd"
  - "src/Shared/WaterVolume.gd"
  - "src/Shared/Fauna.gd"
  - "src/Server/FaunaSim.gd"
  - "src/Client/AnimalVisual.gd"
---

# Mundo y fauna

- El mapa se carga en cliente y servidor. Lo visual va detrás de `Platform.draws`; las colisiones, no.
- Para la altura del suelo usa `Terrain.surface_at`, no `height_at` (es cara).
- Cambiar `Terrain.height_at` o `Cave.STATIONS` no mueve los objetos ya colocados: avisa y revisa los afectados.
- El código busca nodos por nombre: `PuntoDeAparicion`, `EscenarioDePersonaje`, `Ambiente`, `Sol`, `Horizonte` y los que empiezan por `Nube`, `NenufarA` o `Roca`.
- `Laguna` en `Mundo.tscn` debe estar a la altura de `Cave.POOL_SURFACE`.
- `Fauna.Kind` se usa por rangos: `TROUT`..`ORANGE_FISH` son peces, `FROG`..`ORANGE_FISH` salpican, y desde `BIG_SPIDER` viven en la cueva. Un animal terrestre nuevo va antes de `FROG`.
- Máximo 255 animales: el id y la cantidad viajan en un byte.
- `FaunaSim` no conoce el valle: el suelo y la población los da un `Habitat` (`ValleyHabitat`). Las vallas (`Fence`) las respeta `fenced`.
- Los animales no usan física. Muévelos con `_go` y comprueba el sitio con `_can_stand`; el paso de tiempo es `FaunaSim.DT`, no `Protocol.DT`.
- `Mundo.tscn` es grande: edítalo con cambios pequeños y sin reordenar nodos ni ids.
