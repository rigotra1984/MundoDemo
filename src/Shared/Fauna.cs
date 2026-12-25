using System;
using System.Collections.Generic;
using System.IO;
using Godot;

namespace Mundo.Shared;

public enum AnimalKind : byte { Hen, Chick, Husky, Shiba, Cat, Stag, Doe, Fox, Frog, Trout, BlueFish, OrangeFish, BigSpider, SmallSpider, Bat, Rat }

/// <summary>Lo que esta haciendo un animal. El servidor lo decide; el cliente elige la animacion y el sonido.</summary>
public enum AnimalAct : byte { Idle, Look, Eat, Walk, Run, Jump, Alert }

/// <summary>Un animal visto desde fuera: 11 bytes.</summary>
public struct AnimalState
{
	public byte Id;
	public AnimalKind Kind;
	public AnimalAct Act;
	public Vector3 Position;
	public float Yaw;
}

/// <summary>La "foto" de los animales cercanos, 10 veces por segundo. Los simula el servidor, asi que todos ven los mismos.</summary>
public static class FaunaPacket
{
	private const float Cm = 100f; // las posiciones viajan en centimetros enteros

	public static byte[] Pack(uint tick, IReadOnlyCollection<AnimalState> list)
	{
		using var ms = new MemoryStream();
		using var w = new BinaryWriter(ms);
		w.Write(tick);
		w.Write((byte)list.Count);
		foreach (var a in list)
		{
			w.Write(a.Id); w.Write((byte)a.Kind); w.Write((byte)a.Act);
			w.Write((short)(a.Position.X * Cm)); w.Write((short)(a.Position.Y * Cm)); w.Write((short)(a.Position.Z * Cm));
			w.Write((ushort)(Mathf.PosMod(a.Yaw, Mathf.Tau) / Mathf.Tau * 65535));
		}
		return ms.ToArray();
	}

	public static (uint Tick, List<AnimalState> Animals) Unpack(byte[] data)
	{
		using var r = new BinaryReader(new MemoryStream(data));
		uint tick = r.ReadUInt32();
		int n = r.ReadByte();
		var list = new List<AnimalState>(n);
		for (int i = 0; i < n; i++)
			list.Add(new AnimalState
			{
				Id = r.ReadByte(), Kind = (AnimalKind)r.ReadByte(), Act = (AnimalAct)r.ReadByte(),
				Position = new Vector3(r.ReadInt16(), r.ReadInt16(), r.ReadInt16()) / Cm,
				Yaw = r.ReadUInt16() / 65535f * Mathf.Tau,
			});
		return (tick, list);
	}
}
