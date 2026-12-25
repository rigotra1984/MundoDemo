using System;
using Godot;

namespace Mundo.Client.UI;

/// <summary>Estilo comun de la interfaz y atajos para construirla.</summary>
public static class Ui
{
	public static readonly Color Gold = new("e8c46a"), Text = new("ece4d2"), Muted = new("a9a291"), Danger = new("ff9c86");
	private static readonly Color PanelBg = new(0.055f, 0.07f, 0.095f, 0.86f), Edge = new("5d4d2c");
	private static Theme? _theme;
	private static FontFile? _title;

	public static FontFile TitleFont => _title ??= GD.Load<FontFile>("res://assets/fuentes/Cinzel.ttf");
	public static Theme Theme => _theme ??= Build();

	private static StyleBoxFlat Style(Color bg, Color border, int margin = 10, int width = 1) => new()
	{
		BgColor = bg, BorderColor = border,
		BorderWidthLeft = width, BorderWidthRight = width, BorderWidthTop = width, BorderWidthBottom = width,
		CornerRadiusTopLeft = 4, CornerRadiusTopRight = 4, CornerRadiusBottomLeft = 4, CornerRadiusBottomRight = 4,
		ContentMarginLeft = margin + 4, ContentMarginRight = margin + 4, ContentMarginTop = margin, ContentMarginBottom = margin,
	};

	private static Theme Build()
	{
		var t = new Theme { DefaultFontSize = 16 };
		t.SetStylebox("panel", "PanelContainer", Style(PanelBg, Edge, 16));
		t.SetColor("font_color", "Label", Text);
		t.SetStylebox("normal", "Button", Style(new Color("28231a"), Edge, 7));
		t.SetStylebox("hover", "Button", Style(new Color("3d3421"), Gold, 7));
		t.SetStylebox("pressed", "Button", Style(new Color("5a4724"), Gold, 7));
		t.SetStylebox("hover_pressed", "Button", Style(new Color("6a542b"), Gold, 7));
		t.SetStylebox("disabled", "Button", Style(new Color("1d1b18"), new Color("35322c"), 7));
		t.SetStylebox("focus", "Button", Style(Colors.Transparent, Gold, 7, 2));
		t.SetColor("font_color", "Button", Text);
		t.SetColor("font_hover_color", "Button", Colors.White);
		t.SetColor("font_pressed_color", "Button", Colors.White);
		t.SetColor("font_disabled_color", "Button", new Color("6f6a5f"));
		t.SetStylebox("normal", "LineEdit", Style(new Color("12161d"), Edge, 8));
		t.SetStylebox("focus", "LineEdit", Style(Colors.Transparent, Gold, 8));
		t.SetColor("font_color", "LineEdit", Text);
		// Con el mando hay que ver cuando el deslizador tiene el foco.
		t.SetStylebox("grabber_area_highlight", "HSlider", new StyleBoxFlat { BgColor = Gold, ContentMarginTop = 4, ContentMarginBottom = 4 });
		t.SetConstant("separation", "VBoxContainer", 8);
		t.SetConstant("separation", "HBoxContainer", 8);
		return t;
	}

	public static Label Label(string text, int size = 16, Color? color = null, bool title = false)
	{
		var l = new Label { Text = text };
		l.AddThemeFontSizeOverride("font_size", size);
		l.AddThemeColorOverride("font_color", color ?? Text);
		if (title) l.AddThemeFontOverride("font", TitleFont);
		return l;
	}

	public static Button Button(string text, Action onPress, bool big = false)
	{
		var b = new Button { Text = text };
		if (big)
		{
			b.CustomMinimumSize = new Vector2(240, 52);
			b.AddThemeFontOverride("font", TitleFont);
			b.AddThemeFontSizeOverride("font_size", 21);
			b.AddThemeColorOverride("font_color", Gold);
		}
		b.Pressed += onPress;
		return b;
	}

	/// <summary>Panel con una columna dentro, anclado a un lado de la pantalla.</summary>
	public static VBoxContainer Panel(Control parent, Control.LayoutPreset anchor, float width, int margin = 28)
	{
		var p = new PanelContainer { CustomMinimumSize = new Vector2(width, 0) };
		parent.AddChild(p);
		p.SetAnchorsAndOffsetsPreset(anchor, Control.LayoutPresetMode.Minsize, margin);
		p.GrowHorizontal = anchor is Control.LayoutPreset.TopRight or Control.LayoutPreset.CenterRight or Control.LayoutPreset.BottomRight ? Control.GrowDirection.Begin
			: anchor is Control.LayoutPreset.Center or Control.LayoutPreset.CenterBottom or Control.LayoutPreset.CenterTop ? Control.GrowDirection.Both : Control.GrowDirection.End;
		p.GrowVertical = anchor is Control.LayoutPreset.CenterBottom or Control.LayoutPreset.BottomLeft or Control.LayoutPreset.BottomRight ? Control.GrowDirection.Begin
			: anchor is Control.LayoutPreset.Center or Control.LayoutPreset.CenterLeft or Control.LayoutPreset.CenterRight ? Control.GrowDirection.Both : Control.GrowDirection.End;
		var box = new VBoxContainer();
		p.AddChild(box);
		return box;
	}

	/// <summary>Capa a pantalla completa que deja pasar el raton al mundo.</summary>
	public static void FillScreen(Control c)
	{
		c.Theme = Theme;
		c.SetAnchorsAndOffsetsPreset(Control.LayoutPreset.FullRect);
		c.MouseFilter = Control.MouseFilterEnum.Ignore;
	}
}
