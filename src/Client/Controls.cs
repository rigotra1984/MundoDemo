using Godot;

namespace Mundo.Client;

/// <summary>Teclas del juego. Se usan codigos fisicos para que WASD funcione en cualquier teclado.</summary>
public static class Controls
{
    public static void Register()
    {
        Add("forward", Key.W, Key.Up);
        Add("back", Key.S, Key.Down);
        Add("turn_left", Key.A, Key.Left);
        Add("turn_right", Key.D, Key.Right);
        Add("strafe_left", Key.Q);
        Add("strafe_right", Key.E);
        Add("jump", Key.Space);
        Add("dive", Key.X, Key.C);
        Add("walk", Key.Shift);
        Add("menu", Key.Escape);
    }

    private static void Add(string action, params Key[] keys)
    {
        if (InputMap.HasAction(action)) return;
        InputMap.AddAction(action);
        foreach (var k in keys) InputMap.ActionAddEvent(action, new InputEventKey { PhysicalKeycode = k });
    }
}
