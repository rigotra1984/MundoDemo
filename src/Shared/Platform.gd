@tool
class_name Platform
## Argumentos de arranque y lo que cambia segun donde corre el juego. El modo consola se activa solo en una
## exportacion con la etiqueta "ps4", o a mano con --console para probarlo en PC.

static var console := OS.has_feature("ps4") or has_flag("console")

## Falso en un servidor: no hacen falta modelos, mallas ni sonidos, solo colisiones.
static var draws := DisplayServer.get_name() != "headless"


static func has_flag(flag: String) -> bool:
	return OS.get_cmdline_user_args().has("--" + flag)


## Valor de un argumento --nombre=valor, o el que se da por defecto.
static func arg(key: String, default := "") -> String:
	var prefix := "--" + key + "="
	for a in OS.get_cmdline_user_args():
		if a.begins_with(prefix):
			return a.substr(prefix.length())
	return default


## El renderer sencillo (OpenGL), en vez de Forward+.
static func is_compatibility() -> bool:
	return RenderingServer.get_current_rendering_method() == "gl_compatibility"


static func apply(viewport: Viewport) -> void:
	if not console:
		return
	Engine.max_fps = 60
	viewport.msaa_3d = Viewport.MSAA_DISABLED
	RenderingServer.directional_shadow_atlas_set_size(1024, true)


## Numero aleatorio seguro, en hexadecimal.
static func random_hex(bytes: int) -> String:
	var random := Crypto.new().generate_random_bytes(bytes)
	if random.size() == bytes:
		return random.hex_encode()
	# Sin fuente segura en el sistema: peor, pero mejor que una clave vacia. Basta para jugar en casa.
	push_warning("El sistema no da números aleatorios seguros; la clave de este equipo es más fácil de adivinar.")
	var seed_text := "%d %d %d" % [Time.get_ticks_usec(), int(Time.get_unix_time_from_system() * 1e6), randi()]
	return seed_text.sha256_text().left(bytes * 2)
