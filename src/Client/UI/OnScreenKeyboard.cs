using System;
using System.Collections.Generic;
using System.Linq;
using Godot;

namespace Mundo.Client.UI;

/// <summary>Pantalla que se puede recorrer con el mando.</summary>
public interface IPadScreen
{
	/// <summary>Donde empieza el foco, o null si ahora no hay nada que enfocar.</summary>
	Control? FirstFocus { get; }
}

/// <summary>Teclado en pantalla para escribir con el mando. Escribe directamente en el campo.</summary>
public partial class OnScreenKeyboard : Control
{
	private static readonly string[] Letters = { "qwertyuiop", "asdfghjklñ", "zxcvbnmáéíóú" };
	private static readonly string[] Address = { "1234567890", "qwertyuiop", "asdfghjkl-", "zxcvbnm.:" };

	private readonly LineEdit _field;
	private readonly bool _isAddress;
	private readonly Label _text = Ui.Label("", 24, Ui.Gold);
	private readonly List<Button> _letters = new();
	private bool _upper;

	public OnScreenKeyboard(LineEdit field)
	{
		_field = field;
		_isAddress = field.VirtualKeyboardType == LineEdit.VirtualKeyboardTypeEnum.Url;
	}

	public override void _Ready()
	{
		Ui.FillScreen(this);
		var shade = new ColorRect { Color = new Color(0, 0, 0, 0.55f) }; // tambien tapa el raton
		AddChild(shade);
		shade.SetAnchorsAndOffsetsPreset(LayoutPreset.FullRect);

		var box = Ui.Panel(this, LayoutPreset.Center, 620);
		box.AddChild(Ui.Label(_field.PlaceholderText, 15, Ui.Muted));
		_text.HorizontalAlignment = HorizontalAlignment.Center;
		box.AddChild(_text);

		var rows = new List<List<Button>>();
		foreach (string keys in _isAddress ? Address : Letters)
			rows.Add(Row(box, keys.Select(k => Key(k.ToString(), null)).ToArray()));
		var last = new List<Button>();
		if (!_isAddress) last.Add(Key("Mayúsculas", ToggleCase));
		last.Add(Key("Borrar", Erase));
		last.Add(Key("Listo", Close));
		rows.Add(Row(box, last.ToArray()));
		LinkFocus(rows);

		box.AddChild(Ui.Label(_isAddress ? "Cruz escribir   Cuadrado borrar   Options listo"
			: "Cruz escribir   Cuadrado borrar   Triángulo mayúsculas   Options listo", 14, Ui.Muted));
		Refresh();
		rows[0][0].GrabFocus();
	}

	private Button Key(string text, Action? action)
	{
		Button b = null!;
		b = Ui.Button(text, action ?? (() => Type(b.Text)));
		b.SizeFlagsHorizontal = SizeFlags.ExpandFill;
		b.CustomMinimumSize = new Vector2(44, 44);
		if (action == null) _letters.Add(b);
		return b;
	}

	private static List<Button> Row(Container box, Button[] keys)
	{
		var row = new HBoxContainer();
		foreach (var k in keys) row.AddChild(k);
		box.AddChild(row);
		return keys.ToList();
	}

	// El foco da la vuelta en los bordes: asi no se escapa a la pantalla de detras.
	private static void LinkFocus(List<List<Button>> rows)
	{
		for (int r = 0; r < rows.Count; r++)
			for (int c = 0; c < rows[r].Count; c++)
			{
				var (row, b) = (rows[r], rows[r][c]);
				b.FocusNeighborLeft = b.FocusPrevious = row[(c + row.Count - 1) % row.Count].GetPath();
				b.FocusNeighborRight = b.FocusNext = row[(c + 1) % row.Count].GetPath();
				b.FocusNeighborTop = Nearest(rows[(r + rows.Count - 1) % rows.Count]).GetPath();
				b.FocusNeighborBottom = Nearest(rows[(r + 1) % rows.Count]).GetPath();
				Button Nearest(List<Button> other) => other[(int)((c + 0.5f) * other.Count / row.Count)];
			}
	}

	public override void _Input(InputEvent e)
	{
		if (e is not InputEventJoypadButton { Pressed: true } pad) return;
		switch (pad.ButtonIndex)
		{
			case JoyButton.X: Erase(); break;
			case JoyButton.Y when !_isAddress: ToggleCase(); break;
			case JoyButton.B or JoyButton.Start: Close(); break;
			default: return;
		}
		GetViewport().SetInputAsHandled();
	}

	private void Type(string key)
	{
		if (_field.MaxLength > 0 && _field.Text.Length >= _field.MaxLength) return;
		_field.Text += key;
		Refresh();
	}

	private void Erase()
	{
		if (_field.Text.Length > 0) _field.Text = _field.Text[..^1];
		Refresh();
	}

	private void ToggleCase() => SetCase(!_upper);

	private void SetCase(bool upper)
	{
		_upper = upper;
		foreach (var b in _letters) b.Text = upper ? b.Text.ToUpperInvariant() : b.Text.ToLowerInvariant();
	}

	private void Refresh()
	{
		_text.Text = _field.Text + "_";
		SetCase(!_isAddress && _field.Text == ""); // los nombres empiezan con mayuscula
	}

	private void Close()
	{
		_field.CaretColumn = _field.Text.Length;
		(_field.FindNextValidFocus() ?? _field).GrabFocus(); // el boton que viene despues del campo
		QueueFree();
	}
}
