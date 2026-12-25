using Godot;

namespace Mundo.Client;

/// <summary>
/// Lo que cambia segun donde corre el cliente. El modo consola se activa solo en una exportacion con la
/// etiqueta "ps4", o a mano con --console para probarlo en PC.
/// </summary>
public static class Platform
{
    public static bool Console { get; } = OS.HasFeature("ps4") || Main.HasFlag("console");

    /// <summary>En consola no se puede lanzar otro proceso como servidor: solo conectarse a uno.</summary>
    public static bool CanHost => !Console;

    /// <summary>El renderer sencillo (OpenGL), en vez de Forward+.</summary>
    public static bool Compatibility => RenderingServer.GetCurrentRenderingMethod() == "gl_compatibility";

    public static void Apply(Viewport viewport)
    {
        if (!Console) return;
        Engine.MaxFps = 60;
        viewport.Msaa3D = Viewport.Msaa.Disabled;
        RenderingServer.DirectionalShadowAtlasSetSize(1024, true);
    }
}
