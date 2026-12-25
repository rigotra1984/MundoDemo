class_name CharacterStore
## Donde viven los personajes. Hoy es un archivo JSON; para pasar a una base de datos basta con
## escribir otra clase con las mismas funciones y cambiar una linea en GameServer.

var _path: String
var _accounts := {} # cuenta -> Array[CharacterData]


func _init(path: String) -> void:
	_path = path
	if not FileAccess.file_exists(path):
		return
	var saved: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if saved is not Dictionary:
		# Se aparta en vez de sobrescribirlo: puede que se pueda arreglar a mano.
		push_error("%s esta dañado; se guarda aparte como .roto y se empieza de cero." % path)
		DirAccess.rename_absolute(path, path + ".roto")
		return
	for account: String in saved:
		var list: Array[CharacterData] = []
		for c: Dictionary in saved[account]:
			list.append(CharacterData.from_save(c))
		_accounts[account] = list


## La clave secreta del cliente nunca se guarda tal cual, solo su huella.
static func account_from_token(token: String) -> String:
	return token.sha256_text().to_upper().left(32)


func list(account: String) -> Array[CharacterData]:
	var none: Array[CharacterData] = []
	return _accounts.get(account, none)


func name_taken(name: String) -> bool:
	for characters: Array in _accounts.values():
		for c: CharacterData in characters:
			if c.name.to_lower() == name.to_lower():
				return true
	return false


func add(account: String, c: CharacterData) -> void:
	var characters := list(account)
	characters.append(c)
	_accounts[account] = characters
	save()


func delete(account: String, id: String) -> void:
	var characters := list(account)
	for c in characters:
		if c.id == id:
			characters.erase(c)
			save()
			return


## Los mejores tiempos de un circuito entre todas las cuentas: lista de [nombre, ticks], de mejor a peor.
func best_times(track: String, most: int) -> Array:
	var times := []
	for characters: Array in _accounts.values():
		for c: CharacterData in characters:
			if c.best_times.has(track):
				times.append([c.name, c.best_times[track]])
	times.sort_custom(func(a: Array, b: Array) -> bool: return a[1] < b[1])
	return times.slice(0, most)


func save() -> void:
	var data := {}
	for account: String in _accounts:
		data[account] = _accounts[account].map(func(c: CharacterData) -> Dictionary: return c.to_save())
	DirAccess.make_dir_recursive_absolute(_path.get_base_dir())
	# Escribe a un temporal y renombra: si se va la luz a medias, el archivo bueno sigue entero.
	var file := FileAccess.open(_path + ".tmp", FileAccess.WRITE)
	var error := FileAccess.get_open_error()
	if file:
		file.store_string(JSON.stringify(data, "  "))
		file.close()
		error = file.get_error()
		if error == OK:
			error = DirAccess.rename_absolute(_path + ".tmp", _path)
	if error != OK:
		push_error("No se pudieron guardar los personajes en %s: %s" % [_path, error_string(error)])
