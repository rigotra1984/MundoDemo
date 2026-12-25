using Godot;

namespace Mundo.Client;

/// <summary>Camara en tercera persona con el raton como en los MMO clasicos.</summary>
public partial class FollowCamera : Camera3D
{
	/// <summary>Hacia donde mira la camara, en radianes.</summary>
	public float Yaw { get; set; }
	public float Pitch { get; private set; } = -0.3f;
	public bool Steering { get; private set; }  // boton derecho: el personaje gira contigo
	public bool Orbiting { get; private set; }  // boton izquierdo: solo giras la camara
	public bool Enabled { get; set; }

	private const float Sensitivity = 0.0042f;
	private float _distance = 7.5f, _shown = 7.5f;
	private Vector2 _restore;

	public override void _UnhandledInput(InputEvent e)
	{
		if (!Enabled) return;
		if (e is InputEventMouseButton mb)
		{
			if (mb.ButtonIndex == MouseButton.WheelUp && mb.Pressed) _distance = Mathf.Max(2.2f, _distance * 0.89f);
			if (mb.ButtonIndex == MouseButton.WheelDown && mb.Pressed) _distance = Mathf.Min(16f, _distance * 1.12f);
			if (mb.ButtonIndex == MouseButton.Right && mb.Pressed) { Capture(); Steering = true; }
			if (mb.ButtonIndex == MouseButton.Left && mb.Pressed) { Capture(); Orbiting = true; }
		}
		if (e is InputEventMouseMotion mm && (Steering || Orbiting))
		{
			Yaw = Mathf.Wrap(Yaw - mm.Relative.X * Sensitivity, -Mathf.Pi, Mathf.Pi);
			Pitch = Mathf.Clamp(Pitch - mm.Relative.Y * Sensitivity, -1.35f, 0.9f);
		}
	}

	// La suelta se mira en _Input: debe llegar aunque el cursor este sobre la interfaz.
	public override void _Input(InputEvent e)
	{
		if (e is not InputEventMouseButton { Pressed: false } mb) return;
		if (mb.ButtonIndex == MouseButton.Right) Steering = false;
		if (mb.ButtonIndex == MouseButton.Left) Orbiting = false;
		Release();
	}

	private void Capture()
	{
		if (Steering || Orbiting) return;
		_restore = GetViewport().GetMousePosition();
		Input.MouseMode = Input.MouseModeEnum.Captured;
	}

	private void Release()
	{
		if (Steering || Orbiting || Input.MouseMode != Input.MouseModeEnum.Captured) return;
		Input.MouseMode = Input.MouseModeEnum.Visible;
		GetViewport().WarpMouse(_restore);
	}

	public void Disable()
	{
		Enabled = Steering = Orbiting = false;
		Release();
	}

	/// <summary>Coloca la camara detras del personaje, acercandola si hay una pared en medio.</summary>
	public void Follow(Vector3 feet, float delta)
	{
		var target = feet + Vector3.Up * 1.55f;
		var back = new Basis(Vector3.Up, Yaw) * new Basis(Vector3.Right, Pitch) * Vector3.Back;
		var query = PhysicsRayQueryParameters3D.Create(target, target + back * (_distance + 0.3f), 1);
		var hit = GetWorld3D().DirectSpaceState.IntersectRay(query);
		float free = hit.Count > 0 ? Mathf.Max(0.6f, target.DistanceTo(hit["position"].AsVector3()) - 0.3f) : _distance;
		// Acercarse es instantaneo (nunca atravesar una pared); alejarse, suave.
		_shown = free < _shown ? free : Mathf.Lerp(_shown, free, 1 - Mathf.Exp(-6 * delta));
		GlobalPosition = target + back * _shown;
		LookAt(target, Vector3.Up);
	}
}
