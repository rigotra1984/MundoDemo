---
paths:
  - "src/Client/**/*.gd"
  - "shaders/**"
---

# Cliente

- Las pantallas emiten señales y `GameClient` decide. No llaman a `NetApi`.
- Pantalla nueva: extiende `PadScreen`, implementa `first_focus()` y usa `Ui.gd` para el estilo.
- Los controles se declaran en `Controls.register` como acciones. Un control nuevo lleva tecla y botón de mando, y se actualizan `HELP_KEYS` y `HELP_PAD` de `Hud.gd` y las tablas del README. Los botones se escriben con `Gamepad.text("{a}")`, que pone su nombre en PlayStation o en Xbox.
- `motor.global_position` es la posición real; `LocalPlayer.global_position`, la dibujada. Los efectos usan la segunda.
- Suavizados independientes de los FPS: `1 - exp(-k * delta)`, no un factor fijo.
- Sonidos con `Sfx.play("nombre", posición)` y archivos `nombre_1.wav`, `nombre_2.wav`... seguidos.
- Los modelos miran a +Z y Godot avanza hacia -Z: por eso se giran `PI` al cargarlos.
- El port de PS4 usa Vulkan. No añadas nada que dependa del renderer Compatibility.
