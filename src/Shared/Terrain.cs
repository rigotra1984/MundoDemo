using System;
using Godot;

namespace Mundo.Shared;

/// <summary>
/// El suelo del valle, generado por una formula. Cliente y servidor ejecutan la misma formula,
/// asi que siempre pisan exactamente el mismo terreno. Se ve en el editor porque es [Tool].
/// </summary>
[Tool]
public partial class Terrain : StaticBody3D
{
    public const float Size = 200f;
    public const int Cells = 140;
    private const float Cell = Size / Cells;

    public static readonly Vector2 Village = new(-36, 14);
    public static readonly Vector2 Lake = new(36, 4);
    public static readonly Vector2 Island = new(46, 0);
    public static readonly Vector2 Hill = new(-22, -52);
    public static readonly Vector2[] Path = { new(-36, 14), new(-20, 18), new(-6, 13), new(6, 9) };
    public static readonly Vector2[] CavePath = { new(-31, -28), new(-23, -25), new(-17.1f, -28), new(-17.1f, -35.5f) };
    public static readonly Vector2[] HillPath = { new(-36, 14), new(-38, -8), new(-31, -28), new(-22, -46) };

    public override void _Ready()
    {
        CollisionLayer = 1;
        var (points, colors) = Build();
        var shape = new ConcavePolygonShape3D { Data = points };
        AddChild(new CollisionShape3D { Shape = shape });

        // Muros invisibles en el borde del mapa.
        for (int i = 0; i < 4; i++)
        {
            var dir = new Vector3(i == 0 ? 1 : i == 1 ? -1 : 0, 0, i == 2 ? 1 : i == 3 ? -1 : 0);
            AddChild(new CollisionShape3D
            {
                Shape = new BoxShape3D { Size = new Vector3(dir.X != 0 ? 2 : Size, 120, dir.Z != 0 ? 2 : Size) },
                Position = dir * (Size / 2 - 6) + Vector3.Up * 20,
            });
        }

        if (DisplayServer.GetName() == "headless") return;
        AddChild(new MeshInstance3D { Mesh = MakeMesh(points, colors) });
    }

    public static ArrayMesh MakeMesh(Vector3[] points, Color[] colors)
    {
        var st = new SurfaceTool();
        st.Begin(Mesh.PrimitiveType.Triangles);
        st.SetSmoothGroup(uint.MaxValue); // caras planas, estilo low-poly
        for (int i = 0; i < points.Length; i++) { st.SetColor(colors[i]); st.AddVertex(points[i]); }
        st.GenerateNormals();
        st.SetMaterial(new StandardMaterial3D { VertexColorUseAsAlbedo = true, VertexColorIsSrgb = true, Roughness = 1f, MetallicSpecular = 0.1f });
        return st.Commit();
    }

    private static (Vector3[], Color[]) Build()
    {
        var h = new float[Cells + 1, Cells + 1];
        for (int x = 0; x <= Cells; x++)
            for (int z = 0; z <= Cells; z++)
                h[x, z] = HeightAt(x * Cell - Size / 2, z * Cell - Size / 2);

        var points = new Vector3[Cells * Cells * 6];
        var colors = new Color[points.Length];
        int n = 0;
        Vector3 P(int x, int z) => new(x * Cell - Size / 2, h[x, z], z * Cell - Size / 2);
        void Tri(Vector3 a, Vector3 b, Vector3 c)
        {
            var color = ColorOf((a + b + c) / 3, (c - a).Cross(b - a).Normalized().Y);
            foreach (var p in new[] { a, b, c }) { points[n] = p; colors[n++] = color; }
        }
        for (int x = 0; x < Cells; x++)
            for (int z = 0; z < Cells; z++)
            {
                if (IsCaveMouth(x, z)) continue;
                Vector3 a = P(x, z), b = P(x + 1, z), c = P(x + 1, z + 1), d = P(x, z + 1);
                if ((x + z) % 2 == 0) { Tri(a, b, c); Tri(a, c, d); }
                else { Tri(a, b, d); Tri(b, c, d); }
            }
        return (points[..n], colors[..n]);
    }

    /// <summary>Las celdas que faltan en la ladera para poder entrar en la cueva. El borde lo tapa Cave.</summary>
    private static bool IsCaveMouth(int x, int z)
    {
        float cx = (x + 0.5f) * Cell - Size / 2, cz = (z + 0.5f) * Cell - Size / 2;
        return Mathf.Abs(cx - Cave.MouthX) < 2.9f && Mathf.Abs(cz - Cave.MouthZ) < 0.72f;
    }

    /// <summary>Altura exacta de la malla que se pisa. HeightAt es la formula; entre vertice y vertice hay triangulos planos.</summary>
    public static float SurfaceAt(float x, float z)
    {
        float gx = (x + Size / 2) / Cell, gz = (z + Size / 2) / Cell;
        int i = Math.Clamp((int)gx, 0, Cells - 1), j = Math.Clamp((int)gz, 0, Cells - 1);
        float u = gx - i, v = gz - j;
        float H(int di, int dj) => HeightAt((i + di) * Cell - Size / 2, (j + dj) * Cell - Size / 2);
        if ((i + j) % 2 == 0)
            return u >= v ? H(0, 0) * (1 - u) + H(1, 0) * (u - v) + H(1, 1) * v : H(0, 0) * (1 - v) + H(1, 1) * u + H(0, 1) * (v - u);
        return u + v <= 1 ? H(0, 0) * (1 - u - v) + H(1, 0) * u + H(0, 1) * v : H(1, 1) * (u + v - 1) + H(1, 0) * (1 - v) + H(0, 1) * (1 - u);
    }

    /// <summary>Altura del suelo en metros. El agua del lago esta en 0.</summary>
    public static float HeightAt(float x, float z)
    {
        var p = new Vector2(x, z);
        float h = 2.8f + 1.7f * Noise(x * 0.028f, z * 0.028f) + 0.45f * Noise(x * 0.1f + 7, z * 0.1f);

        h = Mathf.Lerp(h, 2.4f, Smooth(30, 14, p.DistanceTo(Village)));          // aldea: suelo llano
        h += 11f * Mathf.Pow(Smooth(34, 3, p.DistanceTo(Hill)), 1.3f);           // colina del mirador
        float shore = p.DistanceTo(Lake) + 3.5f * Noise(x * 0.07f, z * 0.07f + 3);
        h = Mathf.Lerp(h, -7.5f, Smooth(39, 16, shore));                         // lago
        h += 9.4f * Smooth(17, 3, p.DistanceTo(Island));                         // isla

        // Trinchera llana que entra en la ladera hasta la boca de la cueva.
        if (z > Cave.MouthZ)
            h = Mathf.Lerp(h, Mathf.Min(h, Cave.MouthFloor), Smooth(5.6f, 3f, Mathf.Abs(x - Cave.MouthX)) * Smooth(-21, -26, z));

        float edge = Mathf.Max(Mathf.Abs(x), Mathf.Abs(z));
        return h + (20 + 7 * Noise(x * 0.06f, z * 0.06f)) * Mathf.Pow(Smooth(76, 100, edge), 1.4f); // montañas del borde
    }

    private static Color ColorOf(Vector3 p, float up)
    {
        float tint = 0.5f + 0.5f * Noise(p.X * 0.35f, p.Z * 0.35f);
        var grass = new Color("6fa23f").Lerp(new Color("8dba4c"), tint);
        if (p.Y > 13) grass = grass.Lerp(new Color("a8b56a"), 0.5f);
        var sand = new Color("d9c58c").Lerp(new Color("cdb478"), tint);
        var rock = new Color("8b8779").Lerp(new Color("77746b"), tint);
        var dirt = new Color("b08d5b").Lerp(new Color("a07e4f"), tint);

        if (p.Y < -1.2f) return sand.Lerp(new Color("6e7f5c"), Mathf.Clamp(-p.Y / 7f, 0, 1));
        if (p.Y < 0.75f) return sand;
        if (up < 0.76f) return rock;
        var flat = new Vector2(p.X, p.Z);
        if (Distance(flat, Path) < 1.9f || Distance(flat, HillPath) < 1.5f || Distance(flat, CavePath) < 1.4f || flat.DistanceTo(Village) < 7) return dirt;
        return grass;
    }

    public enum Ground { Grass, Dirt, Sand, Stone }

    /// <summary>De que es el suelo en un punto; se usa para el sonido de los pasos.</summary>
    public static Ground GroundAt(float x, float z)
    {
        var p = new Vector2(x, z);
        if (HeightAt(x, z) < 0.75f) return Ground.Sand;
        float slope = new Vector2(HeightAt(x + 0.7f, z) - HeightAt(x - 0.7f, z), HeightAt(x, z + 0.7f) - HeightAt(x, z - 0.7f)).Length() / 1.4f;
        if (slope > 0.85f) return Ground.Stone;
        bool path = Distance(p, Path) < 1.9f || Distance(p, HillPath) < 1.5f || Distance(p, CavePath) < 1.4f || p.DistanceTo(Village) < 7;
        return path ? Ground.Dirt : Ground.Grass;
    }

    /// <summary>Distancia a un camino. Tambien se usa para no plantar arboles encima.</summary>
    public static float Distance(Vector2 p, Vector2[] line)
    {
        float best = float.MaxValue;
        for (int i = 1; i < line.Length; i++)
            best = Mathf.Min(best, p.DistanceTo(Geometry2D.GetClosestPointToSegment(p, line[i - 1], line[i])));
        return best;
    }

    public static float Smooth(float from, float to, float v)
    {
        float t = Math.Clamp((v - from) / (to - from), 0, 1);
        return t * t * (3 - 2 * t);
    }

    // Ruido de valor clasico, de -1 a 1.
    private static float Noise(float x, float z)
    {
        int xi = (int)MathF.Floor(x), zi = (int)MathF.Floor(z);
        float fx = x - xi, fz = z - zi;
        fx = fx * fx * (3 - 2 * fx); fz = fz * fz * (3 - 2 * fz);
        return Mathf.Lerp(Mathf.Lerp(Hash(xi, zi), Hash(xi + 1, zi), fx), Mathf.Lerp(Hash(xi, zi + 1), Hash(xi + 1, zi + 1), fx), fz);
    }

    public static float Hash(int x, int z)
    {
        uint h = unchecked((uint)(x * 374761393 + z * 668265263));
        h = unchecked((h ^ (h >> 13)) * 1274126177);
        return ((h ^ (h >> 16)) & 0xFFFF) / 32767.5f - 1;
    }
}
