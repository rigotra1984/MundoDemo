namespace Mundo.Shared;

/// <summary>Constantes que cliente y servidor deben compartir. Si cambias el formato de un mensaje, sube Version.</summary>
public static class Protocol
{
    public const int Version = 2;
    public const int DefaultPort = 7777;
    public const int MaxPeers = 64;

    /// <summary>Pasos de simulacion por segundo (igual que physics_ticks_per_second en project.godot).</summary>
    public const int TickRate = 60;
    public const float Dt = 1f / TickRate;

    /// <summary>El servidor manda una "foto" del mundo cada N ticks: 60 / 3 = 20 por segundo.</summary>
    public const int TicksPerSnapshot = 3;

    /// <summary>Solo recibes datos de jugadores a esta distancia (interest management).</summary>
    public const float InterestRadius = 90f;

    /// <summary>Los animales van aparte y mas despacio: 60 / 6 = 10 veces por segundo, y solo los cercanos.</summary>
    public const int TicksPerFauna = 6;
    public const float FaunaRadius = 80f;

    public const int MaxCharactersPerAccount = 6;
}
