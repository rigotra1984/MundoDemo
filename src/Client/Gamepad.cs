using Godot;
using Mundo.Client.UI;

namespace Mundo.Client;

/// <summary>
/// Detecta si se juega con mando o con teclado y raton, y hace que los menus se puedan recorrer con el mando:
/// siempre hay un control enfocado, y aceptar en un campo de texto abre el teclado en pantalla.
/// </summary>
public partial class Gamepad : Node
{
    /// <summary>Lo ultimo que se toco fue un mando.</summary>
    public static bool Active { get; private set; }

    /// <summary>Pantalla visible, para saber que enfocar.</summary>
    public Control? Screen { get; set; }

    public override void _Input(InputEvent e)
    {
        switch (e)
        {
            case InputEventJoypadButton { Pressed: true }:
            case InputEventJoypadMotion m when Mathf.Abs(m.AxisValue) > 0.5f:
                SetActive(true);
                break;
            case InputEventKey or InputEventMouseButton:
            case InputEventMouseMotion mm when mm.Relative.Length() > 2:
                SetActive(false);
                return;
            default:
                return;
        }

        var focus = GetViewport().GuiGetFocusOwner();
        if (focus == null)
        {
            // La primera pulsacion en un menu solo ensena donde estas.
            if (FocusScreen() && !e.IsActionPressed("menu") && !e.IsActionPressed("pad_back")) GetViewport().SetInputAsHandled();
        }
        else if (focus is LineEdit { Editable: true } field && Screen != null && e.IsActionPressed("ui_accept"))
        {
            Screen.AddChild(new OnScreenKeyboard(field));
            GetViewport().SetInputAsHandled();
        }
    }

    /// <summary>Enfoca el control inicial de la pantalla. Devuelve false si no hay ninguno, como al jugar.</summary>
    public bool FocusScreen()
    {
        if (!Active || (Screen as IPadScreen)?.FirstFocus is not { } first) return false;
        first.GrabFocus();
        return true;
    }

    private static void SetActive(bool active)
    {
        Active = active;
        // Con mando el cursor estorba. Si la camara lo tiene capturado, no se toca.
        if (active && Input.MouseMode == Input.MouseModeEnum.Visible) Input.MouseMode = Input.MouseModeEnum.Hidden;
        if (!active && Input.MouseMode == Input.MouseModeEnum.Hidden) Input.MouseMode = Input.MouseModeEnum.Visible;
    }
}
