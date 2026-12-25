using Godot;
using Mundo.Shared;

namespace Mundo.Client;

/// <summary>
/// Teclas y botones del juego. Las teclas usan codigos fisicos para que WASD funcione en cualquier teclado.
/// Los botones del mando van por posicion: A es Cruz, B Circulo, X Cuadrado e Y Triangulo en un DualShock 4.
/// </summary>
public static class Controls
{
    private const float StickDeadzone = 0.2f;
    private const int AnyDevice = -1;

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
        for (int i = 0; i < Emotes.All.Length; i++) Add($"emote_{i + 1}", Key.Key1 + i);

        Pad("jump", JoyButton.A);
        Pad("dive", JoyButton.B);
        Pad("walk", JoyButton.LeftShoulder);
        Pad("menu", JoyButton.Start); // Options
        // La cruceta hace los gestos 1 a 4; con R1 pulsado, los 5 a 8.
        Pad("emote_1", JoyButton.DpadUp);
        Pad("emote_2", JoyButton.DpadRight);
        Pad("emote_3", JoyButton.DpadDown);
        Pad("emote_4", JoyButton.DpadLeft);
        Pad("pad_more_emotes", JoyButton.RightShoulder);
        Pad("pad_recenter", JoyButton.RightStick);
        Pad("pad_back", JoyButton.B);
        Pad("ui_accept", JoyButton.A); // Godot no trae ningun boton de mando para aceptar

        Axis("pad_left", JoyAxis.LeftX, -1);
        Axis("pad_right", JoyAxis.LeftX, 1);
        Axis("pad_up", JoyAxis.LeftY, -1);
        Axis("pad_down", JoyAxis.LeftY, 1);
        Axis("look_left", JoyAxis.RightX, -1);
        Axis("look_right", JoyAxis.RightX, 1);
        Axis("look_up", JoyAxis.RightY, -1);
        Axis("look_down", JoyAxis.RightY, 1);
        Axis("zoom_out", JoyAxis.TriggerLeft, 1);
        Axis("zoom_in", JoyAxis.TriggerRight, 1);
    }

    /// <summary>Stick izquierdo: X a la derecha, Y hacia delante. Longitud de 0 a 1.</summary>
    public static Vector2 MoveStick => Input.GetVector("pad_left", "pad_right", "pad_down", "pad_up", StickDeadzone);

    /// <summary>Stick derecho: X a la derecha, Y hacia arriba. Al cuadrado, para apuntar fino con poco recorrido.</summary>
    public static Vector2 LookStick
    {
        get
        {
            var v = Input.GetVector("look_left", "look_right", "look_down", "look_up", StickDeadzone);
            return v * v.Length();
        }
    }

    private static void Add(string action, params Key[] keys)
    {
        if (InputMap.HasAction(action)) return;
        InputMap.AddAction(action);
        foreach (var k in keys) InputMap.ActionAddEvent(action, new InputEventKey { PhysicalKeycode = k });
    }

    private static void Pad(string action, JoyButton button) =>
        AddPadEvent(action, new InputEventJoypadButton { Device = AnyDevice, ButtonIndex = button });

    private static void Axis(string action, JoyAxis axis, float direction) =>
        AddPadEvent(action, new InputEventJoypadMotion { Device = AnyDevice, Axis = axis, AxisValue = direction });

    private static void AddPadEvent(string action, InputEvent e)
    {
        if (!InputMap.HasAction(action)) InputMap.AddAction(action, StickDeadzone);
        if (!InputMap.ActionHasEvent(action, e)) InputMap.ActionAddEvent(action, e);
    }
}
