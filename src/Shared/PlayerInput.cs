using System;
using System.Collections.Generic;
using System.IO;
using Godot;

namespace Mundo.Shared;

[Flags]
public enum InputButtons : byte { None = 0, Jump = 1, Down = 2, Walk = 4 }

/// <summary>
/// Lo UNICO que el cliente le dice al servidor sobre su movimiento: que teclas tiene pulsadas
/// y hacia donde mira. Nunca manda su posicion: esa la decide el servidor.
/// </summary>
public struct PlayerInput
{
	public uint Seq;          // numero de orden, para saber cuales ya proceso el servidor
	public sbyte MoveX;       // -1 izquierda, +1 derecha
	public sbyte MoveZ;       // +1 adelante, -1 atras
	public InputButtons Buttons;
	public float Yaw;         // giro horizontal, en radianes
	public float Pitch;       // inclinacion (solo importa al nadar)
	public byte Emote;        // gesto que se acaba de pedir: posicion en Emotes.All + 1, o 0

	public readonly bool Has(InputButtons b) => (Buttons & b) != 0;

	/// <summary>Empaqueta los ultimos inputs. Se repiten varios por si se pierde un paquete UDP.</summary>
	public static byte[] Pack(IReadOnlyList<PlayerInput> list, int max)
	{
		int start = Math.Max(0, list.Count - max);
		using var ms = new MemoryStream();
		using var w = new BinaryWriter(ms);
		w.Write((byte)(list.Count - start));
		for (int i = start; i < list.Count; i++)
		{
			var p = list[i];
			w.Write(p.Seq); w.Write(p.MoveX); w.Write(p.MoveZ); w.Write((byte)p.Buttons);
			w.Write(p.Yaw); w.Write(p.Pitch); w.Write(p.Emote);
		}
		return ms.ToArray();
	}

	/// <summary>Lee inputs de la red. Todo lo que llega de un cliente se valida: puede estar manipulado.</summary>
	public static List<PlayerInput> Unpack(byte[] data)
	{
		const int size = 16;
		var list = new List<PlayerInput>();
		if (data.Length < 1 || data[0] > 16 || data.Length != 1 + data[0] * size) return list;
		using var r = new BinaryReader(new MemoryStream(data));
		int n = r.ReadByte();
		for (int i = 0; i < n; i++)
		{
			var p = new PlayerInput
			{
				Seq = r.ReadUInt32(),
				MoveX = (sbyte)Math.Clamp((int)r.ReadSByte(), -1, 1),
				MoveZ = (sbyte)Math.Clamp((int)r.ReadSByte(), -1, 1),
				Buttons = (InputButtons)r.ReadByte(),
				Yaw = r.ReadSingle(),
				Pitch = r.ReadSingle(),
				Emote = r.ReadByte(),
			};
			if (!float.IsFinite(p.Yaw) || !float.IsFinite(p.Pitch)) continue;
			if (p.Emote > Emotes.All.Length) p.Emote = 0;
			p.Yaw = Mathf.Wrap(p.Yaw, -Mathf.Pi, Mathf.Pi);
			p.Pitch = Mathf.Clamp(p.Pitch, -1.4f, 1.4f);
			list.Add(p);
		}
		return list;
	}
}
