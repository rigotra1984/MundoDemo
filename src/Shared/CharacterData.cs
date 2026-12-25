using System;
using Godot;
using Godot.Collections;

namespace Mundo.Shared;

/// <summary>Opciones del creador de personajes. Agregar un color o una clase es agregar una linea.</summary>
public static class CharacterOptions
{
	public record ClassInfo(string Name, string Scene, string Description, string HeadGear,
		int[] HairCells, int[] ClothCells, int[] SkinCells, int DefaultCloth, int DefaultHair);

	// Las celdas son posiciones en la paleta 8x4 de la textura (indice = fila * 8 + columna).
	public static readonly ClassInfo[] Classes =
	{
		new("Caballero", "res://assets/personajes/Knight.glb", "Acero, honor y una armadura que pesa más que él.", "Yelmo",
			new[] { 1 }, new[] { 8 }, new[] { 0 }, 0, 1),
		new("Bárbaro", "res://assets/personajes/Barbarian.glb", "Viene del norte. El frío no le molesta; las puertas cerradas, sí.", "Gorro de oso",
			new[] { 1 }, new[] { 8, 9 }, new[] { 0 }, 1, 4),
		new("Mago", "res://assets/personajes/Mage.glb", "Años de estudio para dominar el fuego y perder el sombrero.", "Sombrero",
			new[] { 1 }, new[] { 8, 9, 10 }, new[] { 0, 23 }, 3, 0),
		new("Pícara", "res://assets/personajes/Rogue.glb", "Rápida, silenciosa y siempre cerca de la salida.", "",
			new[] { 1 }, new[] { 8, 9 }, new[] { 0 }, 2, 2),
		new("Explorador", "res://assets/personajes/Rogue_Hooded.glb", "Conoce cada sendero del valle y casi todos los atajos.", "",
			new[] { 1 }, new[] { 8, 9 }, new[] { 0 }, 5, 2),
	};

	public static readonly Color[] Skins =
		{ new("f8c5a0"), new("f0b088"), new("d99466"), new("b06f45"), new("7d4a2d"), new("553122"), new("86ab6a"), new("8aa3c8") };

	public static readonly Color[] Hairs =
		{ new("2b2523"), new("dcb06a"), new("8a4a2c"), new("c9552a"), new("9b9590"), new("f1ede4"), new("3f6fb5"), new("a03f7d") };

	public static readonly Color[] Cloths =
		{ new("cf2a30"), new("40729c"), new("1f9a5b"), new("6a5aa8"), new("d9921f"), new("7a5a3c"), new("30363f"), new("d3d8dc") };
}

/// <summary>Un personaje: lo que se elige al crearlo y donde se quedo.</summary>
public class CharacterData
{
	public string Id { get; set; } = "";
	public string Name { get; set; } = "";
	public int Class { get; set; }
	public int Skin { get; set; }
	public int Hair { get; set; }
	public int Cloth { get; set; }
	public bool Cape { get; set; } = true;
	public bool HeadGear { get; set; } = true;
	public float Height { get; set; } = 1f;

	// Estado en el mundo. Solo lo escribe el servidor.
	public bool HasPosition { get; set; }
	public float X { get; set; }
	public float Y { get; set; }
	public float Z { get; set; }
	public float Yaw { get; set; }

	public Dictionary ToDict() => new()
	{
		["id"] = Id, ["name"] = Name, ["class"] = Class, ["skin"] = Skin, ["hair"] = Hair,
		["cloth"] = Cloth, ["cape"] = Cape, ["gear"] = HeadGear, ["height"] = Height,
	};

	/// <summary>Lee un personaje de la red y recorta cualquier valor fuera de rango.</summary>
	public static CharacterData FromDict(Dictionary d)
	{
		int Int(string k, int count) =>
			d.TryGetValue(k, out var v) && v.VariantType == Variant.Type.Int ? Math.Clamp(v.AsInt32(), 0, count - 1) : 0;
		string Str(string k) => d.TryGetValue(k, out var v) && v.VariantType == Variant.Type.String ? v.AsString() : "";
		bool Bool(string k) => d.TryGetValue(k, out var v) && v.VariantType == Variant.Type.Bool && v.AsBool();
		float height = d.TryGetValue("height", out var h) && h.VariantType == Variant.Type.Float ? h.AsSingle() : 1f;

		return new CharacterData
		{
			Id = Str("id"), Name = Str("name"),
			Class = Int("class", CharacterOptions.Classes.Length),
			Skin = Int("skin", CharacterOptions.Skins.Length),
			Hair = Int("hair", CharacterOptions.Hairs.Length),
			Cloth = Int("cloth", CharacterOptions.Cloths.Length),
			Cape = Bool("cape"), HeadGear = Bool("gear"),
			Height = float.IsFinite(height) ? Math.Clamp(height, 0.9f, 1.1f) : 1f,
		};
	}

	/// <summary>Devuelve null si el nombre es valido, o el motivo si no lo es.</summary>
	public static string? ValidateName(string name)
	{
		if (name.Length is < 3 or > 14) return "El nombre debe tener entre 3 y 14 letras.";
		foreach (char c in name)
			if (!char.IsLetter(c)) return "El nombre solo puede llevar letras, sin espacios ni números.";
		return null;
	}
}
