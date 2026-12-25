using System.Collections.Generic;
using System.IO;
using Godot;

namespace Mundo.Shared;

/// <summary>Como se ve OTRO jugador: menos datos que los tuyos, solo lo necesario para dibujarlo.</summary>
public struct RemoteState
{
    public int Id;
    public Vector3 Position;
    public float Yaw, Pitch;
    public MoveAnim Anim;
}

/// <summary>La "foto" que el servidor manda a cada jugador 20 veces por segundo.</summary>
public class Snapshot
{
    public uint Tick;
    public uint AckSeq;       // ultimo input tuyo que el servidor ya aplico
    public MotorState Self;   // tu estado real segun el servidor
    public List<RemoteState> Others = new();

    public byte[] Pack()
    {
        using var ms = new MemoryStream();
        using var w = new BinaryWriter(ms);
        w.Write(Tick); w.Write(AckSeq);
        Self.Write(w);
        w.Write((ushort)Others.Count);
        foreach (var o in Others)
        {
            w.Write(o.Id);
            w.Write(o.Position.X); w.Write(o.Position.Y); w.Write(o.Position.Z);
            w.Write((System.Half)o.Yaw); w.Write((System.Half)o.Pitch);
            w.Write((byte)o.Anim);
        }
        return ms.ToArray();
    }

    public static Snapshot Unpack(byte[] data)
    {
        using var r = new BinaryReader(new MemoryStream(data));
        var s = new Snapshot { Tick = r.ReadUInt32(), AckSeq = r.ReadUInt32(), Self = MotorState.Read(r) };
        int n = r.ReadUInt16();
        for (int i = 0; i < n; i++)
            s.Others.Add(new RemoteState
            {
                Id = r.ReadInt32(),
                Position = new Vector3(r.ReadSingle(), r.ReadSingle(), r.ReadSingle()),
                Yaw = (float)r.ReadHalf(), Pitch = (float)r.ReadHalf(),
                Anim = (MoveAnim)r.ReadByte(),
            });
        return s;
    }
}
