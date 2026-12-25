using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Security.Cryptography;
using System.Text;
using System.Text.Json;
using Mundo.Shared;

namespace Mundo.Server;

/// <summary>
/// Donde viven los personajes. Hoy es un archivo JSON; para pasar a PostgreSQL basta con escribir
/// otra clase con esta interfaz y cambiar una linea en GameServer.
/// </summary>
public interface ICharacterStore
{
	List<CharacterData> List(string account);
	bool NameTaken(string name);
	void Add(string account, CharacterData c);
	bool Delete(string account, string id);
	void Save();
}

public class JsonCharacterStore : ICharacterStore
{
	private readonly string _path;
	private readonly Dictionary<string, List<CharacterData>> _accounts = new();

	public JsonCharacterStore(string path)
	{
		_path = path;
		if (File.Exists(path))
			_accounts = JsonSerializer.Deserialize<Dictionary<string, List<CharacterData>>>(File.ReadAllText(path)) ?? new();
	}

	/// <summary>La clave secreta del cliente nunca se guarda tal cual, solo su huella.</summary>
	public static string AccountFromToken(string token) =>
		Convert.ToHexString(SHA256.HashData(Encoding.UTF8.GetBytes(token)))[..32];

	public List<CharacterData> List(string account) =>
		_accounts.TryGetValue(account, out var l) ? l : new List<CharacterData>();

	public bool NameTaken(string name) =>
		_accounts.Values.Any(l => l.Any(c => string.Equals(c.Name, name, StringComparison.OrdinalIgnoreCase)));

	public void Add(string account, CharacterData c)
	{
		if (!_accounts.TryGetValue(account, out var l)) _accounts[account] = l = new();
		l.Add(c);
		Save();
	}

	public bool Delete(string account, string id)
	{
		bool ok = List(account).RemoveAll(c => c.Id == id) > 0;
		if (ok) Save();
		return ok;
	}

	public void Save()
	{
		Directory.CreateDirectory(Path.GetDirectoryName(_path)!);
		// Escribe a un temporal y renombra: si se va la luz a medias, el archivo bueno sigue entero.
		File.WriteAllText(_path + ".tmp", JsonSerializer.Serialize(_accounts, new JsonSerializerOptions { WriteIndented = true }));
		File.Move(_path + ".tmp", _path, true);
	}
}
