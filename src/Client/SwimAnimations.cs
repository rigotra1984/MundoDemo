using System.Collections.Generic;
using Godot;

namespace Mundo.Client;

/// <summary>
/// El paquete gratuito no trae animacion de nado, asi que se construye aqui moviendo los huesos:
/// "nadar" (crol) y "flotar". El dia que tengas una animada a mano, basta con cambiar el nombre
/// del clip en CharacterVisual.
/// </summary>
public static class SwimAnimations
{
    private const int Keys = 16;

    public static void AddTo(AnimationPlayer player, Skeleton3D sk)
    {
        if (player.HasAnimationLibrary("nado")) return;
        string path = player.GetNode(player.RootNode).GetPathTo(sk).ToString();
        var lib = new AnimationLibrary();
        lib.AddAnimation("nadar", Build(sk, path, 1.15f, Crawl));
        lib.AddAnimation("flotar", Build(sk, path, 1.8f, Tread));
        player.AddAnimationLibrary("nado", lib);
    }

    private delegate void Pose(float phase, Dictionary<string, Vector3> dir, Dictionary<string, Quaternion> turn);

    // Espacio del modelo: +Y cabeza, +Z frente (hacia el fondo cuando va tumbado), +X su izquierda.
    private static void Crawl(float t, Dictionary<string, Vector3> dir, Dictionary<string, Quaternion> turn)
    {
        foreach (var (side, sign, offset) in new[] { ("l", 1f, 0f), ("r", -1f, Mathf.Pi) })
        {
            float a = t + offset; // el brazo da la vuelta completa: delante, abajo, atras y por fuera del agua
            float recover = Mathf.Max(0, -Mathf.Sin(a));
            var arm = new Vector3(sign * (0.25f + 0.55f * recover), Mathf.Cos(a), Mathf.Sin(a) * 0.9f);
            dir["upperarm." + side] = arm;
            dir["lowerarm." + side] = arm + new Vector3(-sign * 0.25f, 0.5f * recover, 0.2f);
            float kick = Mathf.Sin(t * 3 + offset);
            dir["upperleg." + side] = new Vector3(sign * 0.12f, -1, 0.35f * kick);
            dir["lowerleg." + side] = new Vector3(sign * 0.08f, -1, 0.35f * kick - 0.3f);
            dir["foot." + side] = new Vector3(0, -1, 0.35f);
        }
        turn["chest"] = new Quaternion(Vector3.Up, 0.28f * Mathf.Cos(t));
        turn["head"] = new Quaternion(Vector3.Right, -1.1f);
    }

    private static void Tread(float t, Dictionary<string, Vector3> dir, Dictionary<string, Quaternion> turn)
    {
        foreach (var (side, sign, offset) in new[] { ("l", 1f, 0f), ("r", -1f, Mathf.Pi) })
        {
            float sweep = Mathf.Sin(t);
            dir["upperarm." + side] = new Vector3(sign, -0.35f + 0.12f * Mathf.Cos(t), 0.45f + 0.35f * sweep);
            dir["lowerarm." + side] = new Vector3(sign * (0.8f - 0.5f * sweep), -0.1f, 0.9f);
            float pedal = t + offset;
            dir["upperleg." + side] = new Vector3(sign * 0.2f, -1, 0.35f + 0.4f * Mathf.Sin(pedal));
            dir["lowerleg." + side] = new Vector3(sign * 0.1f, -1, -0.35f + 0.35f * Mathf.Cos(pedal));
        }
        turn["head"] = new Quaternion(Vector3.Right, -0.15f);
    }

    private static Animation Build(Skeleton3D sk, string path, float length, Pose pose)
    {
        var anim = new Animation { Length = length, LoopMode = Animation.LoopModeEnum.Linear };
        int bones = sk.GetBoneCount();
        var tracks = new int[bones];
        for (int b = 0; b < bones; b++)
        {
            tracks[b] = anim.AddTrack(Animation.TrackType.Rotation3D);
            anim.TrackSetPath(tracks[b], $"{path}:{sk.GetBoneName(b)}");
            int p = anim.AddTrack(Animation.TrackType.Position3D);
            anim.TrackSetPath(p, $"{path}:{sk.GetBoneName(b)}");
            anim.PositionTrackInsertKey(p, 0, sk.GetBoneRest(b).Origin);
        }

        for (int k = 0; k <= Keys; k++)
        {
            var dir = new Dictionary<string, Vector3>();
            var turn = new Dictionary<string, Quaternion>();
            pose(k * Mathf.Tau / Keys, dir, turn);
            var global = new Quaternion[bones];
            for (int b = 0; b < bones; b++) // en Skeleton3D los padres van antes que los hijos
            {
                string name = sk.GetBoneName(b);
                int parent = sk.GetBoneParent(b);
                var parentNow = parent < 0 ? Quaternion.Identity : global[parent];
                var parentRest = parent < 0 ? Quaternion.Identity : sk.GetBoneGlobalRest(parent).Basis.GetRotationQuaternion();
                var rest = sk.GetBoneGlobalRest(b).Basis.GetRotationQuaternion();
                var delta = parentNow * parentRest.Inverse(); // lo que ya se movio el padre
                if (dir.TryGetValue(name, out var d))
                    global[b] = new Quaternion((rest * Vector3.Up).Normalized(), d.Normalized()) * rest; // el hueso apunta a lo largo de su Y
                else if (turn.TryGetValue(name, out var q)) global[b] = delta * q * rest;
                else global[b] = delta * rest;
                anim.RotationTrackInsertKey(tracks[b], k * length / Keys, (parentNow.Inverse() * global[b]).Normalized());
            }
        }
        return anim;
    }
}
