namespace Mundo.Shared;

/// <summary>Los gestos del jugador, en el orden de las teclas 1 a 8. Los clips estan en CharacterVisual.</summary>
public static class Emotes
{
	/// <summary>Seconds = 0 significa que dura hasta que te muevas.</summary>
	public record Info(string Name, MoveAnim Anim, float Seconds);

	public static readonly Info[] All =
	{
		new("Saludar", MoveAnim.Wave, 2.6f), new("Bailar", MoveAnim.Dance, 0), new("Rascarse", MoveAnim.Scratch, 2.8f),
		new("Celebrar", MoveAnim.Cheer, 1.6f), new("Sentarse", MoveAnim.Sit, 0), new("Estirarse", MoveAnim.Stretch, 3.4f),
		new("Reverencia", MoveAnim.Bow, 2.4f), new("Aplaudir", MoveAnim.Clap, 2.4f),
	};
}
