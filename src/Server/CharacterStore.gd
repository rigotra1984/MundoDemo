class_name CharacterStore
## Donde viven los personajes y los premios de cada cuenta. Hoy es un archivo JSON; para pasar a una base de datos
## basta con escribir otra clase con las mismas funciones y cambiar una linea en GameServer.
## El archivo es {cuenta: {"Characters": [...], "Awards": [ids], "Counts": {hecho: [suma, lo mas de una vez]}}}. Antes de
## los premios era {cuenta: [personajes]}: se sigue leyendo, y se guarda una copia antes de convertirlo.

class Account:
	var characters: Array[CharacterData] = []
	var awards: Array = []
	var counts := {}

var _path: String
var _accounts: Dictionary[String, Account] = {}


func _init(path: String) -> void:
	_path = path
	if not FileAccess.file_exists(path):
		return
	var saved: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if saved is not Dictionary:
		# Se aparta en vez de sobrescribirlo: puede que se pueda arreglar a mano.
		push_error("%s esta dañado; se guarda aparte como .roto y se empieza de cero." % path)
		DirAccess.rename_absolute(path, _free_name(path + ".roto"))
		return
	var old := false
	var broken := false
	for account: String in saved:
		var entry: Variant = saved[account]
		old = old or entry is Array
		var a := Account.new()
		var list: Variant = entry if entry is Array else entry.get("Characters") if entry is Dictionary else null
		if list is Array:
			for c: Variant in list:
				if c is Dictionary:
					a.characters.append(CharacterData.from_save(c))
				else:
					broken = true
		else:
			broken = true
		if entry is Dictionary:
			_read_awards(a, entry)
		_accounts[account] = a
	if broken: # lo que se entiende se usa; lo demas, en la copia
		push_error("%s tiene partes dañadas; se guarda una copia como .roto." % path)
		DirAccess.copy_absolute(path, _free_name(path + ".roto"))
	elif old:
		DirAccess.copy_absolute(path, _free_name(path + ".antes-de-premios"))


## Ese nombre o, si ya hay una copia, otro: nunca se pisa.
static func _free_name(path: String) -> String:
	var name := path
	var n := 2
	while FileAccess.file_exists(name):
		name = "%s-%d" % [path, n]
		n += 1
	return name


static func _read_awards(a: Account, d: Dictionary) -> void:
	var ids: Variant = d.get("Awards")
	if ids is Array:
		for id: Variant in ids: # tambien los que esta version no conozca: no se pierden
			if id is String and not a.awards.has(id):
				a.awards.append(id)
	var counts: Variant = d.get("Counts")
	if counts is Dictionary:
		for fact: String in counts:
			var c: Variant = counts[fact]
			if c is Array and c.size() == 2 and c[0] is float and c[1] is float: # JSON devuelve decimales
				a.counts[fact] = [maxi(0, int(c[0])), maxi(0, int(c[1]))]


## La clave secreta del cliente nunca se guarda tal cual, solo su huella.
static func account_from_token(token: String) -> String:
	return token.sha256_text().to_upper().left(32)


func _of(account: String) -> Account:
	if not _accounts.has(account):
		_accounts[account] = Account.new()
	return _accounts[account]


func list(account: String) -> Array[CharacterData]:
	var none: Array[CharacterData] = []
	return _accounts[account].characters if _accounts.has(account) else none


## Los ids de lo que ha ganado. Es la lista de verdad: quien la cambie, que guarde.
func awards(account: String) -> Array:
	return _of(account).awards


## Lo que lleva hecho: hecho -> [suma, lo mas de una vez]. Tambien es el de verdad.
func counts(account: String) -> Dictionary:
	return _of(account).counts


func name_taken(name: String) -> bool:
	for a: Account in _accounts.values():
		for c in a.characters:
			if c.name.to_lower() == name.to_lower():
				return true
	return false


func add(account: String, c: CharacterData) -> void:
	_of(account).characters.append(c)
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
	for a: Account in _accounts.values():
		for c in a.characters:
			if c.best_times.has(track):
				times.append([c.name, c.best_times[track]])
	times.sort_custom(func(a: Array, b: Array) -> bool: return a[1] < b[1])
	return times.slice(0, most)


func save() -> void:
	var data := {}
	for account: String in _accounts:
		var a := _accounts[account]
		if a.characters.is_empty() and a.awards.is_empty() and a.counts.is_empty():
			continue # solo se ha asomado
		data[account] = {"Characters": a.characters.map(func(c: CharacterData) -> Dictionary: return c.to_save()),
			"Awards": a.awards, "Counts": a.counts}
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
