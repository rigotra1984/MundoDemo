---
name: paquete-ps4
description: Crea el .pkg de MundoDemo para una PS4 con homebrew y ayuda con sus fallos. Úsala cuando pidan compilar, empaquetar o probar el juego en la consola.
---

# Paquete de PS4

1. Usa antes la skill `probar-juego`: un fallo se arregla mucho antes en el PC.
2. Comprueba que Docker está en marcha (`docker info`). Si no, pide al usuario que lo abra.
3. Ejecuta `./scripts/ps4-godot.sh` en segundo plano. La primera vez compila el motor (unos 20 minutos); después tarda segundos.
4. El resultado es `build/ps4/MDMO00001.pkg`. Da la ruta y el SHA-256 que imprime el script.

Si falla:
- Al exportar: `build/ps4/exportar.log`.
- En la consola: pide `/data/godot/logs/godot.log` (o `godot-prev.log` si ya lo abrió otra vez) y lo que haya en `/data/ps4-kit`.
- Para saber si es el juego o el port: `./scripts/ps4-godot.sh ps4/prueba MDPR00001 "Prueba Godot PS4"`.

No actualices Godot ni cambies los commits o SHA-256 fijados sin que lo pidan. Anota lo que se compruebe en la consola en las tablas de `docs/ps4-viabilidad.md`; solo lo que el usuario confirme.
