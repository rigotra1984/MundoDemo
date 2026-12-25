using System;
using System.Collections.Generic;
using System.Linq;
using Godot;
using Mundo.Shared;

namespace Mundo.Client.UI;

/// <summary>Primera pantalla: a que servidor conectarse.</summary>
public partial class ConnectScreen : Control, IPadScreen
{
	public event Action<string>? Join;
	public event Action? Host;
	private readonly LineEdit _address = new() { PlaceholderText = "IP del servidor", VirtualKeyboardType = LineEdit.VirtualKeyboardTypeEnum.Url };
	private readonly Label _status = Ui.Label("", 15, Ui.Danger);
	private readonly List<Button> _buttons = new();

	public Control? FirstFocus => _buttons[0];

	public ConnectScreen(string address) => _address.Text = address;

	public override void _Ready()
	{
		Ui.FillScreen(this);
		var box = Ui.Panel(this, LayoutPreset.Center, 420);
		var title = Ui.Label("Valle del Lago", 40, Ui.Gold, title: true);
		title.HorizontalAlignment = HorizontalAlignment.Center;
		box.AddChild(title);
		if (Platform.CanHost)
		{
			var host = Ui.Button("Jugar en este equipo", () => Host?.Invoke(), big: true);
			box.AddChild(host);
			_buttons.Add(host);
			var hint = Ui.Label("Arranca un servidor local y entra. Otros en tu red pueden unirse con tu IP.", 14, Ui.Muted);
			hint.AutowrapMode = TextServer.AutowrapMode.WordSmart;
			box.AddChild(hint);
			box.AddChild(new HSeparator());
		}
		box.AddChild(Ui.Label("Unirse a un servidor"));
		var row = new HBoxContainer();
		_address.SizeFlagsHorizontal = SizeFlags.ExpandFill;
		_address.TextSubmitted += t => Join?.Invoke(t);
		row.AddChild(_address);
		var join = Ui.Button("Conectar", () => Join?.Invoke(_address.Text));
		row.AddChild(join);
		box.AddChild(row);
		_status.AutowrapMode = TextServer.AutowrapMode.WordSmart;
		box.AddChild(_status);
		_buttons.Add(join);
	}

	public void SetStatus(string text, bool busy)
	{
		_status.Text = text;
		_status.AddThemeColorOverride("font_color", busy ? Ui.Muted : Ui.Danger);
		foreach (var b in _buttons) b.Disabled = busy;
	}
}

/// <summary>Lista de personajes de la cuenta.</summary>
public partial class SelectScreen : Control, IPadScreen
{
	public event Action<CharacterData>? Selected;
	public event Action<CharacterData>? Enter;
	public event Action<CharacterData>? Delete;
	public event Action? Create;
	public event Action? Back;
	private readonly List<CharacterData> _list;
	private CharacterData _current;
	private bool _confirmDelete;
	private Button _enter = null!;
	public Control? FirstFocus => _enter;
	private readonly Label _error = Ui.Label("", 16, Ui.Danger);

	public SelectScreen(List<CharacterData> list, CharacterData current) { _list = list; _current = current; }

	public override void _Ready()
	{
		Ui.FillScreen(this);
		var box = Ui.Panel(this, LayoutPreset.CenterRight, 300);
		box.AddChild(Ui.Label("Personajes", 26, Ui.Gold, title: true));
		var group = new ButtonGroup();
		foreach (var c in _list)
		{
			var b = Ui.Button($"{c.Name}\n{CharacterOptions.Classes[c.Class].Name}", () => { _current = c; Selected?.Invoke(c); });
			b.ToggleMode = true; b.ButtonGroup = group; b.Alignment = HorizontalAlignment.Left;
			b.ButtonPressed = c == _current;
			box.AddChild(b);
		}
		box.AddChild(new HSeparator());
		var create = Ui.Button("Crear personaje", () => Create?.Invoke());
		create.Disabled = _list.Count >= Protocol.MaxCharactersPerAccount;
		box.AddChild(create);
		Button delete = null!;
		delete = Ui.Button("Borrar", () =>
		{
			if (_confirmDelete) { Delete?.Invoke(_current); return; }
			_confirmDelete = true;
			delete.Text = "¿Seguro? Pulsa otra vez para borrar";
		});
		Selected += _ => { _confirmDelete = false; delete.Text = "Borrar"; };
		box.AddChild(delete);
		box.AddChild(Ui.Button("Desconectar", () => Back?.Invoke()));

		var bottom = new VBoxContainer();
		AddChild(bottom);
		_error.HorizontalAlignment = HorizontalAlignment.Center;
		bottom.AddChild(_error);
		_enter = Ui.Button("Entrar al mundo", () => Enter?.Invoke(_current), big: true);
		bottom.AddChild(_enter);
		bottom.SetAnchorsAndOffsetsPreset(LayoutPreset.CenterBottom, LayoutPresetMode.Minsize, 36);
		bottom.GrowHorizontal = GrowDirection.Both; bottom.GrowVertical = GrowDirection.Begin;
	}

	public void ShowError(string text) => _error.Text = text;
}

/// <summary>Creador de personajes. Cada cambio avisa con Changed para redibujar el modelo.</summary>
public partial class CreateScreen : Control, IPadScreen
{
	public event Action<CharacterData>? Changed;
	public event Action<CharacterData>? Create;
	public event Action? Back;
	public CharacterData Data { get; } = new();

	private readonly bool _canGoBack;
	private readonly LineEdit _name = new() { PlaceholderText = "Nombre", MaxLength = 14, Alignment = HorizontalAlignment.Center };
	private readonly Label _error = Ui.Label("", 16, Ui.Danger);
	private readonly Label _description = Ui.Label("", 14, Ui.Muted);
	private readonly List<(Button Button, Func<bool> IsOn)> _swatches = new();
	private CheckButton _gear = null!;
	private Button _firstClass = null!;
	public Control? FirstFocus => _firstClass;

	public CreateScreen(bool canGoBack)
	{
		_canGoBack = canGoBack;
		PickClass((int)(GD.Randi() % CharacterOptions.Classes.Length));
		Data.Skin = (int)(GD.Randi() % 6);
	}

	private void PickClass(int i)
	{
		Data.Class = i;
		Data.Cloth = CharacterOptions.Classes[i].DefaultCloth;
		Data.Hair = CharacterOptions.Classes[i].DefaultHair;
	}

	public override void _Ready()
	{
		Ui.FillScreen(this);

		var left = Ui.Panel(this, LayoutPreset.CenterLeft, 270);
		left.AddChild(Ui.Label("Clase", 26, Ui.Gold, title: true));
		var group = new ButtonGroup();
		for (int i = 0; i < CharacterOptions.Classes.Length; i++)
		{
			int index = i;
			var b = Ui.Button(CharacterOptions.Classes[i].Name, () => { PickClass(index); Refresh(); });
			b.ToggleMode = true; b.ButtonGroup = group; b.ButtonPressed = Data.Class == i; b.Alignment = HorizontalAlignment.Left;
			left.AddChild(b);
			if (Data.Class == i) _firstClass = b;
		}
		_description.AutowrapMode = TextServer.AutowrapMode.WordSmart;
		_description.CustomMinimumSize = new Vector2(230, 64);
		left.AddChild(_description);

		var right = Ui.Panel(this, LayoutPreset.CenterRight, 300);
		right.AddChild(Ui.Label("Apariencia", 26, Ui.Gold, title: true));
		Swatches(right, "Piel", CharacterOptions.Skins, () => Data.Skin, v => Data.Skin = v);
		Swatches(right, "Pelo", CharacterOptions.Hairs, () => Data.Hair, v => Data.Hair = v);
		Swatches(right, "Ropa", CharacterOptions.Cloths, () => Data.Cloth, v => Data.Cloth = v);
		right.AddChild(Ui.Label("Altura", 15, Ui.Muted));
		var height = new HSlider { MinValue = 0.9, MaxValue = 1.1, Step = 0.01, Value = 1, CustomMinimumSize = new Vector2(0, 24) };
		height.ValueChanged += v => { Data.Height = (float)v; Refresh(); };
		right.AddChild(height);
		var cape = new CheckButton { Text = "Capa", ButtonPressed = Data.Cape };
		cape.Toggled += v => { Data.Cape = v; Refresh(); };
		right.AddChild(cape);
		_gear = new CheckButton { ButtonPressed = Data.HeadGear };
		_gear.Toggled += v => { Data.HeadGear = v; Refresh(); };
		right.AddChild(_gear);

		var bottom = new VBoxContainer { CustomMinimumSize = new Vector2(300, 0) };
		AddChild(bottom);
		_error.HorizontalAlignment = HorizontalAlignment.Center;
		bottom.AddChild(_error);
		bottom.AddChild(_name);
		bottom.AddChild(Ui.Button("Crear personaje", Submit, big: true));
		if (_canGoBack) bottom.AddChild(Ui.Button("Volver", () => Back?.Invoke()));
		bottom.SetAnchorsAndOffsetsPreset(LayoutPreset.CenterBottom, LayoutPresetMode.Minsize, 30);
		bottom.GrowHorizontal = GrowDirection.Both; bottom.GrowVertical = GrowDirection.Begin;
		_name.TextSubmitted += _ => Submit();
		if (!Gamepad.Active) _name.GrabFocus();
		Refresh();
	}

	private void Submit()
	{
		Data.Name = _name.Text.Trim();
		string? error = CharacterData.ValidateName(Data.Name);
		ShowError(error ?? "");
		if (error == null) Create?.Invoke(Data);
	}

	private void Swatches(Container parent, string title, Color[] colors, Func<int> get, Action<int> set)
	{
		parent.AddChild(Ui.Label(title, 15, Ui.Muted));
		var row = new HBoxContainer();
		row.AddThemeConstantOverride("separation", 5);
		for (int i = 0; i < colors.Length; i++)
		{
			int index = i;
			var b = new Button { CustomMinimumSize = new Vector2(30, 30), TooltipText = $"{title} {i + 1}" };
			foreach (string state in new[] { "normal", "hover", "pressed" })
				b.AddThemeStyleboxOverride(state, new StyleBoxFlat { BgColor = colors[i], BorderColor = Colors.White, CornerRadiusTopLeft = 4, CornerRadiusTopRight = 4, CornerRadiusBottomLeft = 4, CornerRadiusBottomRight = 4 });
			b.Pressed += () => { set(index); Refresh(); };
			row.AddChild(b);
			_swatches.Add((b, () => get() == index));
		}
		parent.AddChild(row);
	}

	private void Refresh()
	{
		var info = CharacterOptions.Classes[Data.Class];
		_description.Text = info.Description;
		_gear.Visible = info.HeadGear != "";
		_gear.Text = info.HeadGear;
		foreach (var (button, isOn) in _swatches)
			foreach (string state in new[] { "normal", "hover", "pressed" })
				((StyleBoxFlat)button.GetThemeStylebox(state)).SetBorderWidthAll(isOn() ? 3 : 0);
		Changed?.Invoke(Data);
	}

	public void ShowError(string text) => _error.Text = text;
}

/// <summary>Lo que se ve mientras juegas.</summary>
public partial class Hud : Control, IPadScreen
{
	public event Action? Leave;
	public event Action? Resume;
	public event Action<int>? Emote;
	public event Action<float>? VolumeChanged;
	private readonly CharacterData _me;
	private readonly Label _state = Ui.Label("", 15, Ui.Muted), _net = Ui.Label("", 14, Ui.Muted);
	private readonly Label _help = Ui.Label("", 14, Ui.Text);
	private readonly ColorRect _underwater = new() { Color = new Color(0.03f, 0.25f, 0.36f, 0.45f), Visible = false, MouseFilter = MouseFilterEnum.Ignore };
	private Control _menu = null!;
	private Button _resume = null!;
	private readonly List<Button> _emotes = new();
	private bool? _padHelp; // para que dispositivo esta escrita la ayuda
	public Control? FirstFocus => MenuOpen ? _resume : null;

	public Hud(CharacterData me) => _me = me;

	public override void _Ready()
	{
		Ui.FillScreen(this);
		AddChild(_underwater);
		_underwater.SetAnchorsAndOffsetsPreset(LayoutPreset.FullRect);

		var me = Ui.Panel(this, LayoutPreset.TopLeft, 210, 18);
		me.AddChild(Ui.Label(_me.Name, 21, Ui.Gold, title: true));
		me.AddChild(_state);
		Ui.Panel(this, LayoutPreset.TopRight, 190, 18).AddChild(_net);

		var help = _help;
		help.AddThemeColorOverride("font_shadow_color", new Color(0, 0, 0, 0.8f));
		help.HorizontalAlignment = HorizontalAlignment.Center;
		help.AutowrapMode = TextServer.AutowrapMode.WordSmart;
		AddChild(help);
		help.SetAnchorsPreset(LayoutPreset.BottomWide);
		(help.OffsetLeft, help.OffsetRight, help.OffsetTop, help.OffsetBottom) = (20, -20, -52, -10);
		help.VerticalAlignment = VerticalAlignment.Bottom;

		var emotes = new HBoxContainer { MouseFilter = MouseFilterEnum.Ignore };
		emotes.AddThemeConstantOverride("separation", 4);
		for (int i = 0; i < Emotes.All.Length; i++)
		{
			int index = i;
			var b = Ui.Button("", () => Emote?.Invoke(index));
			b.AddThemeFontSizeOverride("font_size", 13);
			b.FocusMode = FocusModeEnum.None; // si no, el espacio volveria a pulsar el boton al saltar
			emotes.AddChild(b);
			_emotes.Add(b);
		}
		ShowHelp(Gamepad.Active);
		AddChild(emotes);
		emotes.SetAnchorsAndOffsetsPreset(LayoutPreset.CenterBottom, LayoutPresetMode.Minsize, 0);
		emotes.GrowHorizontal = GrowDirection.Both; emotes.GrowVertical = GrowDirection.Begin;
		(emotes.OffsetTop, emotes.OffsetBottom) = (-92, -58);

		var menu = Ui.Panel(this, LayoutPreset.Center, 280);
		_menu = menu.GetParent<Control>();
		_resume = Ui.Button("Seguir jugando", () => Resume?.Invoke(), big: true);
		menu.AddChild(_resume);
		menu.AddChild(Ui.Label("Volumen", 15, Ui.Muted));
		var volume = new HSlider { MinValue = 0, MaxValue = 1, Step = 0.05, Value = Sfx.Volume, CustomMinimumSize = new Vector2(0, 24) };
		volume.ValueChanged += v => VolumeChanged?.Invoke((float)v);
		menu.AddChild(volume);
		menu.AddChild(Ui.Button("Cambiar de personaje", () => Leave?.Invoke()));
		menu.AddChild(Ui.Button("Salir del juego", () => GetTree().Quit()));
		_menu.Visible = false;
	}

	public bool MenuOpen { get => _menu.Visible; set => _menu.Visible = value; }

	private void ShowHelp(bool pad)
	{
		if (_padHelp == pad) return;
		_padHelp = pad;
		_help.Text = pad
			? "Stick izquierdo moverse   Stick derecho cámara   Cruz saltar o subir   Círculo bucear   L1 paso lento   L2 R2 zoom   R3 centrar cámara   Cruceta gestos   Options menú"
			: "W S caminar   A D girar   Q E de lado   Espacio saltar o subir   X bucear   Shift paso lento   Botón derecho girar con el ratón   Rueda zoom   1-8 gestos   Esc menú";
		for (int i = 0; i < _emotes.Count; i++)
			_emotes[i].Text = $"{(pad ? (i < 4 ? "" : "R1 ") + "↑→↓←"[i % 4] : i + 1)} {Emotes.All[i].Name}";
	}

	public void Refresh(PlayerMotor m, int players, int ping, int corrections, bool underwater)
	{
		_state.Text = $"{CharacterOptions.Classes[_me.Class].Name} · " + m.Anim switch
		{
			MoveAnim.Idle => "En pie", MoveAnim.Walk or MoveAnim.Back => "Caminando", MoveAnim.Air => "En el aire",
			MoveAnim.SwimIdle => "Flotando", MoveAnim.Swim => "Nadando",
			>= MoveAnim.Wave => Emotes.All.First(e => e.Anim == m.Anim).Name, _ => "Corriendo",
		};
		_net.Text = $"Jugadores: {players}\nPing: {ping} ms\nCorrecciones: {corrections}";
		_underwater.Visible = underwater;
		ShowHelp(Gamepad.Active);
	}
}
