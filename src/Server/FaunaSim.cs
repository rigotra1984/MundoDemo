using System;
using System.Collections.Generic;
using System.Linq;
using Godot;
using Mundo.Shared;

namespace Mundo.Server;

/// <summary>
/// La vida de los animales. No usan fisica: andan sobre las formulas del terreno y de la cueva, y
/// rodean los objetos por su radio, asi que cuestan muy poco. Cada especie tiene su rutina y su
/// manera de reaccionar. Si caminas despacio (Shift) o te quedas quieto, tardan mas en asustarse.
/// </summary>
public class FaunaSim
{
	/// <summary>Un jugador visto por los animales.</summary>
	public readonly record struct Person(int Id, Vector3 Position, float Speed);

	/// <summary>Sight: a que distancia reacciona. Body: radio del cuerpo.</summary>
	private record Species(float Walk, float Run, float Sight, float Body, float Turn);

	private static readonly Dictionary<AnimalKind, Species> Table = new()
	{
		[AnimalKind.Hen] = new(0.7f, 3.6f, 3.2f, 0.25f, 6), [AnimalKind.Chick] = new(0.9f, 3.2f, 2.6f, 0.15f, 8),
		[AnimalKind.Husky] = new(1.5f, 6.2f, 10, 0.45f, 5), [AnimalKind.Shiba] = new(1.4f, 5.8f, 8, 0.4f, 5),
		[AnimalKind.Cat] = new(1.0f, 5.5f, 4.5f, 0.3f, 7), [AnimalKind.Stag] = new(1.3f, 9, 15, 0.8f, 3.5f),
		[AnimalKind.Doe] = new(1.3f, 9, 16, 0.7f, 3.5f), [AnimalKind.Fox] = new(1.3f, 7.5f, 11, 0.45f, 5),
		[AnimalKind.Frog] = new(0.5f, 3.4f, 4.5f, 0.2f, 9),
		[AnimalKind.Trout] = new(0.9f, 5, 4.5f, 0.3f, 5), [AnimalKind.BlueFish] = new(0.7f, 4.5f, 4.5f, 0.3f, 5),
		[AnimalKind.OrangeFish] = new(0.8f, 4.5f, 4.5f, 0.3f, 5),
		[AnimalKind.BigSpider] = new(1.3f, 4.2f, 9, 0.9f, 4), [AnimalKind.SmallSpider] = new(0.8f, 3.4f, 4, 0.3f, 8),
		[AnimalKind.Bat] = new(2.6f, 7, 7, 0.3f, 4), [AnimalKind.Rat] = new(0.8f, 4.4f, 5, 0.25f, 8),
	};

	private class Animal
	{
		public byte Id;
		public AnimalKind Kind;
		public Vector3 Position, Home, Target, Velocity;
		public float Yaw, Roam;      // Roam: cuanto se aleja de casa
		public AnimalAct Act;
		public double Until;         // cuando toca decidir otra cosa
		public double Rested;        // no antes de esta hora vuelve a seguir a alguien, saltar, etc.
		public bool Scared;
		public int Friend = -1;      // jugador al que sigue un perro
		public double FriendUntil;
		public Animal? Leader;       // pollito con su gallina, cierva con su ciervo, pez con su banco
		public Vector3 From, To;     // salto de la rana
		public double JumpStart, JumpEnd;
	}

	private const float Dt = 3f / Protocol.TickRate; // Step se llama cada 3 ticks
	private readonly List<Animal> _animals = new();
	private readonly List<(Vector2 Center, float Radius)> _obstacles = new();
	private readonly Random _random = new();
	private double _now;

	public FaunaSim(Node3D world)
	{
		foreach (var prop in world.FindChildren("*", "StaticBody3D", true, false).OfType<Prop>())
			if (prop.Footprint > 0)
				_obstacles.Add((new Vector2(prop.GlobalPosition.X, prop.GlobalPosition.Z), prop.Footprint * prop.GlobalBasis.Scale.X));
		Populate(world);
	}

	// ---------- Poblacion: aqui se decide que animales hay y donde ----------

	private void Populate(Node3D world)
	{
		// Aldea
		for (int g = 0; g < 2; g++)
		{
			var yard = g == 0 ? new Vector2(-39, 20) : new Vector2(-31, 8);
			for (int i = 0; i < 3; i++)
			{
				var hen = Add(AnimalKind.Hen, yard, 6);
				if (i == 0) for (int c = 0; c < 3; c++) Add(AnimalKind.Chick, yard, 1.6f, hen);
			}
		}
		Add(AnimalKind.Husky, new(-33, 17), 12);
		Add(AnimalKind.Shiba, new(-44, 12), 10);
		Add(AnimalKind.Cat, new(-40, 9), 8);
		Add(AnimalKind.Cat, new(-30, 25), 8);

		// Bosque
		foreach (var glade in new Vector2[] { new(2, -48), new(-62, -32), new(-8, 52) })
		{
			var stag = Add(AnimalKind.Stag, glade, 14);
			for (int i = 0; i < 3; i++) Add(AnimalKind.Doe, glade, 6, stag);
		}
		foreach (var den in new Vector2[] { new(-46, -30), new(10, -64), new(-30, 58), new(-68, 36) }) Add(AnimalKind.Fox, den, 16);

		// Lago: ranas en la orilla y sobre algunos nenufares, y bancos de peces
		for (int i = 0; i < 9; i++)
		{
			var dir = Vector2.FromAngle(2.2f + i * 0.42f);
			var p = Terrain.Lake + dir * 15;
			while (Terrain.SurfaceAt(p.X, p.Y) < 0.2f && p.DistanceTo(Terrain.Lake) < 60) p += dir * 0.4f;
			Add(AnimalKind.Frog, p, 2.5f);
		}
		foreach (var pad in world.FindChildren("NenufarA*", "StaticBody3D", true, false).OfType<Node3D>().Where((_, i) => i % 3 == 0).Take(4))
			Add(AnimalKind.Frog, new(pad.GlobalPosition.X, pad.GlobalPosition.Z), 0, height: pad.GlobalPosition.Y + 0.05f);
		var schools = new[] { (new Vector2(16, 10), AnimalKind.Trout), (new Vector2(26, -8), AnimalKind.OrangeFish), (new Vector2(30, 22), AnimalKind.Trout), (new Vector2(38, 12), AnimalKind.BlueFish) };
		foreach (var (spot, kind) in schools)
		{
			var leader = Add(kind, spot, 12);
			for (int i = 0; i < 4; i++) Add(kind, spot, 1.4f, leader);
		}

		// Cueva
		var room = new Vector2(Cave.BigRoom.X, Cave.BigRoom.Z);
		var pool = new Vector2(Cave.PoolRoom.X, Cave.PoolRoom.Z);
		Add(AnimalKind.BigSpider, room + new Vector2(-1, -1), 4.5f);
		for (int i = 0; i < 4; i++) Add(AnimalKind.SmallSpider, room, 5.5f);
		for (int i = 0; i < 2; i++) Add(AnimalKind.SmallSpider, pool + new Vector2(-4, 0), 3);
		for (int i = 0; i < 2; i++) Add(AnimalKind.Rat, new(-18.2f, -45), 4);
		for (int i = 0; i < 6; i++) Add(AnimalKind.Bat, room, 4.2f, height: Cave.BigRoom.Y + 4.6f);
		for (int i = 0; i < 3; i++) Add(AnimalKind.Bat, pool, 3, height: Cave.PoolRoom.Y + 3.4f);
	}

	private Animal Add(AnimalKind kind, Vector2 home, float roam, Animal? leader = null, float? height = null)
	{
		var a = new Animal { Id = (byte)_animals.Count, Kind = kind, Roam = roam, Leader = leader, Yaw = Rand(-3, 3), Until = Rand(0, 4) };
		a.Home = new Vector3(home.X, 0, home.Y);
		a.Position = a.Home;
		for (int i = 0; i < 30 && roam > 0; i++)
		{
			var p = a.Home + Offset(roam);
			if (!CanStand(a, p)) continue;
			a.Position = p;
			break;
		}
		a.Position.Y = height ?? (IsFish(kind) ? -1.2f : GroundAt(a, a.Position));
		a.Home.Y = a.Position.Y;
		a.Target = a.Position;
		_animals.Add(a);
		return a;
	}

	// ---------- Simulacion ----------

	public void Step(IReadOnlyList<Person> people)
	{
		_now += Dt;
		foreach (var a in _animals)
		{
			if (IsFish(a.Kind)) StepFish(a, people);
			else if (a.Kind == AnimalKind.Bat) StepBat(a, people);
			else if (a.Kind == AnimalKind.Frog) StepFrog(a, people);
			else if (a.Kind is AnimalKind.Husky or AnimalKind.Shiba) StepDog(a, people);
			else if (a.Kind == AnimalKind.Cat) StepCat(a, people);
			else if (a.Kind == AnimalKind.BigSpider) StepBigSpider(a, people);
			else StepShy(a, people);
		}
	}

	public List<AnimalState> Near(Vector3 p, float radius)
	{
		var list = new List<AnimalState>();
		foreach (var a in _animals)
			if (a.Position.DistanceSquaredTo(p) < radius * radius)
				list.Add(new AnimalState { Id = a.Id, Kind = a.Kind, Act = a.Act, Position = a.Position, Yaw = a.Yaw });
		return list;
	}

	/// <summary>Gallinas, pollitos, ciervos, zorros, ratas y aranas pequenas: hacen su vida y huyen si te acercas.</summary>
	private void StepShy(Animal a, IReadOnlyList<Person> people)
	{
		if (FleeFrom(a, people)) return;
		Routine(a);
	}

	private bool FleeFrom(Animal a, IReadOnlyList<Person> people)
	{
		var s = Table[a.Kind];
		var threat = Nearest(a, people, out float felt, out float real);
		// Se asusta segun lo que nota (te mueves mucho o poco), pero no se calma hasta estar lejos de verdad.
		if (!a.Scared && felt < s.Sight) a.Scared = true;
		else if (a.Leader is { Scared: true } && real < s.Sight * 1.6f) a.Scared = true; // si uno corre, corre la manada
		else if (a.Scared && real > s.Sight * 1.7f) { a.Scared = false; a.Until = 0; }
		if (!a.Scared || threat is not { } t) return false;

		var away = Flat(a.Position - t.Position).Normalized();
		var home = Flat(a.Home - a.Position);
		if (home.Length() > a.Roam * 2) away = (away + home.Normalized() * 0.9f).Normalized(); // no se va del valle: da un rodeo
		Go(a, away.Rotated(Vector3.Up, 0.5f * Mathf.Sin((float)_now * 2 + a.Id)), s.Run, AnimalAct.Run);
		return true;
	}

	/// <summary>La vida tranquila: pasear a un sitio, comer, mirar alrededor y descansar.</summary>
	private void Routine(Animal a)
	{
		var s = Table[a.Kind];
		if (a.Leader is { } leader) // los que siguen a otro mueven su casa con el
		{
			a.Home = leader.Position;
			if (Flat(a.Position - a.Home).Length() > a.Roam * 2.2f && a.Act != AnimalAct.Walk) { a.Target = a.Home + Offset(a.Roam); Begin(a, AnimalAct.Walk, 8); }
		}
		if (_now > a.Until)
		{
			double roll = _random.NextDouble();
			if (roll < 0.42) { a.Target = a.Home + Offset(a.Roam); Begin(a, AnimalAct.Walk, 12); }
			else if (roll < 0.75) Begin(a, AnimalAct.Eat, Rand(4, 9));
			else if (roll < 0.9) Begin(a, AnimalAct.Look, Rand(3, 6));
			else Begin(a, AnimalAct.Idle, Rand(3, 7));
		}
		if (a.Act == AnimalAct.Run) Begin(a, AnimalAct.Look, Rand(2, 4)); // recien calmado: mira atras
		if (a.Act != AnimalAct.Walk) return;
		var to = Flat(a.Target - a.Position);
		bool late = a.Leader != null && to.Length() > a.Roam * 3;
		if (to.Length() < 0.4f || !Go(a, to.Normalized(), late ? s.Run * 0.6f : s.Walk, late ? AnimalAct.Run : AnimalAct.Walk)) a.Until = 0;
		if (a.Act == AnimalAct.Run) a.Act = AnimalAct.Walk;
	}

	/// <summary>El perro se acerca a saludar, ladra, te acompana un rato y vuelve a la aldea.</summary>
	private void StepDog(Animal a, IReadOnlyList<Person> people)
	{
		var s = Table[a.Kind];
		if (a.Friend < 0)
		{
			var seen = Nearest(a, people, out _, out float distance);
			if (seen is { } p && distance < s.Sight && _now > a.Rested)
			{
				a.Friend = p.Id;
				a.FriendUntil = _now + Rand(25, 45);
				Begin(a, AnimalAct.Alert, 1.3f);
				Face(a, p.Position - a.Position, 1);
				return;
			}
			Routine(a);
			return;
		}

		int index = -1;
		for (int i = 0; i < people.Count; i++) if (people[i].Id == a.Friend) index = i;
		if (index < 0 || _now > a.FriendUntil || Flat(people[index].Position - a.Home).Length() > 45 || a.Position.DistanceTo(people[index].Position) > 25)
		{
			a.Friend = -1;
			a.Rested = _now + Rand(20, 40);
			a.Target = a.Home;
			Begin(a, AnimalAct.Walk, 30);
			return;
		}
		var to = Flat(people[index].Position - a.Position);
		if (a.Act == AnimalAct.Alert && _now < a.Until) { Face(a, to, 4); return; }
		float d = to.Length();
		bool moving = a.Act is AnimalAct.Walk or AnimalAct.Run;
		if (d > (moving ? 2.1f : 3f))
		{
			bool hurry = d > 4.5f || people[index].Speed > 4;
			if (Go(a, to.Normalized(), hurry ? s.Run * 1.15f : s.Walk * 1.4f, hurry ? AnimalAct.Run : AnimalAct.Walk)) return;
		}
		Face(a, to, 3);
		if (moving || _now > a.Until) Begin(a, _random.NextDouble() < 0.2 ? AnimalAct.Alert : _random.NextDouble() < 0.6 ? AnimalAct.Look : AnimalAct.Idle, Rand(1.5f, 4));
	}

	/// <summary>El gato te observa si vas despacio y sale disparado si corres hacia el.</summary>
	private void StepCat(Animal a, IReadOnlyList<Person> people)
	{
		var s = Table[a.Kind];
		var p = Nearest(a, people, out _, out float d);
		if (p is { Speed: > 4 } && d < s.Sight) a.Scared = true;
		if (a.Scared) { if (FleeFrom(a, people)) return; }
		if (p is { } calm && d < s.Sight && d > 0.1f)
		{
			Face(a, calm.Position - a.Position, 3);
			if (calm.Speed < 0.3f && d > 1.3f && _now > a.Rested) // te quedaste quieto: se acerca con curiosidad
			{
				if (Go(a, Flat(calm.Position - a.Position).Normalized(), s.Walk, AnimalAct.Walk)) return;
			}
			if (a.Act is AnimalAct.Walk or AnimalAct.Run or AnimalAct.Eat || _now > a.Until) Begin(a, AnimalAct.Look, Rand(2, 5));
			return;
		}
		Routine(a);
	}

	/// <summary>La arana grande sale a tu encuentro y amenaza, pero no pasa de ahi: si la encaras, retrocede.</summary>
	private void StepBigSpider(Animal a, IReadOnlyList<Person> people)
	{
		var s = Table[a.Kind];
		var p = Nearest(a, people, out _, out float d);
		if (p is not { } t || d > s.Sight || Cave.DepthAt(t.Position) <= 0) { Routine(a); return; }
		var to = Flat(t.Position - a.Position);
		if (a.Act == AnimalAct.Alert && _now < a.Until) { Face(a, to, 4); return; }
		if (d < 2.2f && Go(a, -to.Normalized(), s.Run, AnimalAct.Run, turn: false)) { Face(a, to, 6); return; }
		if (d > 3.4f && Go(a, to.Normalized(), s.Run * 0.6f, AnimalAct.Walk)) return;
		Face(a, to, 4);
		if (a.Act is AnimalAct.Walk or AnimalAct.Run || _now > a.Until) Begin(a, a.Act == AnimalAct.Alert ? AnimalAct.Idle : AnimalAct.Alert, a.Act == AnimalAct.Alert ? Rand(1.2f, 2.5f) : 0.75f);
	}

	/// <summary>La rana toma el sol y da saltitos. Si te acercas, salta al agua, se esconde y vuelve al rato.</summary>
	private void StepFrog(Animal a, IReadOnlyList<Person> people)
	{
		var s = Table[a.Kind];
		if (a.Act == AnimalAct.Jump)
		{
			float f = Mathf.Clamp((float)((_now - a.JumpStart) / (a.JumpEnd - a.JumpStart)), 0, 1);
			a.Position = a.From.Lerp(a.To, f) + Vector3.Up * (1.6f * f * (1 - f));
			if (f < 1) return;
			Begin(a, AnimalAct.Idle, a.Scared ? 0.15f : Rand(4, 12));
			if (a.Scared && Terrain.SurfaceAt(a.Position.X, a.Position.Z) < -0.8f) // ya esta en lo hondo
			{
				a.Rested = _now + Rand(9, 16);
				a.Scared = false;
				Begin(a, AnimalAct.Walk, 999);
			}
			return;
		}
		if (_now < a.Rested) // buceando
		{
			a.Position.Y = Mathf.MoveToward(a.Position.Y, Mathf.Max(-1.6f, Terrain.SurfaceAt(a.Position.X, a.Position.Z) + 0.2f), 1.2f * Dt);
			return;
		}
		if (a.Act == AnimalAct.Walk) // fin del buceo: reaparece en su sitio si no hay nadie
		{
			if (people.Any(q => q.Position.DistanceTo(a.Home) < s.Sight * 2)) { a.Rested = _now + 4; return; }
			var back = Flat(a.Home - a.Position);
			if (back.Length() > 1.4f)
			{
				a.Position += back.Normalized() * 2.2f * Dt;
				a.Position.Y = Mathf.MoveToward(a.Position.Y, -0.25f, Dt);
				Face(a, back, s.Turn);
				return;
			}
			Leap(a, a.Home, 0.6f);
			return;
		}
		Nearest(a, people, out float felt, out _);
		if (felt < s.Sight) a.Scared = true;
		if (_now < a.Until && !(a.Scared && a.Act != AnimalAct.Idle) && !(felt < s.Sight)) return;
		if (a.Scared)
		{
			var lake = new Vector3(Terrain.Lake.X, 0, Terrain.Lake.Y);
			var to = a.Position + Flat(lake - a.Position).Normalized().Rotated(Vector3.Up, Rand(-0.4f, 0.4f)) * 2.4f;
			to.Y = Mathf.Max(Terrain.SurfaceAt(to.X, to.Z), -0.3f);
			Leap(a, to, 0.55f);
		}
		else if (a.Roam > 0 && _random.NextDouble() < 0.45)
		{
			var to = a.Home + Offset(a.Roam);
			var hop = a.Position + (to - a.Position).LimitLength(1);
			hop.Y = Terrain.SurfaceAt(hop.X, hop.Z);
			if (hop.Y > 0.05f && hop.Y < 1.4f) Leap(a, hop, 0.5f);
			else a.Until = _now + 1;
		}
		else Begin(a, _random.NextDouble() < 0.5 ? AnimalAct.Alert : AnimalAct.Idle, Rand(2, 6)); // Alert = croar
	}

	private void Leap(Animal a, Vector3 to, float seconds)
	{
		(a.From, a.To, a.JumpStart, a.JumpEnd) = (a.Position, to, _now, _now + seconds);
		Face(a, to - a.Position, 99);
		a.Act = AnimalAct.Jump;
	}

	/// <summary>Los peces nadan en banco, se dispersan cuando te acercas y a veces saltan fuera del agua.</summary>
	private void StepFish(Animal a, IReadOnlyList<Person> people)
	{
		var s = Table[a.Kind];
		if (a.Act == AnimalAct.Jump)
		{
			a.Velocity.Y -= 9 * Dt;
			a.Position += a.Velocity * Dt;
			if (a.Position.Y < -0.7f) { a.Act = AnimalAct.Walk; a.Rested = _now + Rand(25, 80); }
			return;
		}
		if (a.Rested == 0) a.Rested = _now + Rand(5, 60);

		Vector3 wish;
		float speed = s.Walk;
		var threat = Nearest(a, people, out float felt, out _);
		a.Act = AnimalAct.Walk;
		if (threat is { } t && felt < s.Sight)
		{
			wish = a.Position - t.Position;
			wish.Y *= 0.3f;
			speed = s.Run;
			a.Act = AnimalAct.Run;
		}
		else
		{
			var center = a.Leader?.Position ?? a.Home;
			if (_now > a.Until || a.Leader == null && a.Position.DistanceTo(a.Target) < 1)
			{
				a.Until = _now + Rand(3, 9);
				a.Target = a.Leader == null ? center + Offset(a.Roam) : Offset(a.Roam) + Vector3.Up * Rand(-0.5f, 0.5f);
				if (a.Leader == null) a.Target.Y = Rand(-2.2f, -0.7f);
			}
			wish = (a.Leader == null ? a.Target : center + a.Target) - a.Position;
			if (a.Leader != null && wish.Length() > 2.5f) speed *= 2;
			if (_now > a.Rested && a.Position.Y < -0.6f) wish.Y += 3; // sube a la superficie para coger impulso
			else if (_now > a.Rested && a.Velocity.Length() > 0.3f)
			{
				a.Act = AnimalAct.Jump;
				a.Velocity = Flat(a.Velocity).Normalized() * 1.8f + Vector3.Up * 4.6f;
				return;
			}
		}
		var ahead = a.Position + wish.Normalized() * 1.5f;
		if (Terrain.HeightAt(ahead.X, ahead.Z) > -1.4f) // orilla: media vuelta hacia lo hondo
			wish = wish.Normalized() + Flat(new Vector3(27 - a.Position.X, 0, 6 - a.Position.Z)).Normalized() * 2.5f;
		a.Velocity = a.Velocity.MoveToward(wish.Normalized() * speed, s.Run * 1.6f * Dt);
		a.Position += a.Velocity * Dt;
		a.Position.Y = Mathf.Clamp(a.Position.Y, Mathf.Min(Terrain.HeightAt(a.Position.X, a.Position.Z) + 0.35f, -0.45f), -0.45f);
		Face(a, a.Velocity, s.Turn);
	}

	/// <summary>Los murcielagos dan vueltas junto al techo; si entras en su sala, la bandada se revuelve.</summary>
	private void StepBat(Animal a, IReadOnlyList<Person> people)
	{
		var s = Table[a.Kind];
		Nearest(a, people, out _, out float d);
		if (d < s.Sight && _now > a.Rested) { a.Until = _now + Rand(4, 7); a.Rested = _now + 14; }
		bool wild = _now < a.Until && a.Rested > 0;
		float pace = (wild ? 2.4f : 0.9f) * (a.Id % 2 == 0 ? 1 : -1), phase = (float)_now * pace + a.Id * 1.7f;
		float r = a.Roam * (0.55f + 0.4f * Mathf.Sin((float)_now * 0.7f + a.Id * 2.1f));
		var goal = a.Home + new Vector3(Mathf.Cos(phase) * r, 0, Mathf.Sin(phase) * r);
		Cave.Locate(goal.X, goal.Z, out _, out float u, out _);
		goal.Y = a.Home.Y + Mathf.Sin((float)_now * 1.9f + a.Id) * 0.6f - (wild ? 1.5f : 0);
		if (Mathf.Abs(u) > 0.7f) goal = goal.Lerp(new Vector3(a.Home.X, goal.Y, a.Home.Z), 0.4f);
		a.Velocity = a.Velocity.Lerp((goal - a.Position).LimitLength(1) * (wild ? s.Run : s.Walk), 6 * Dt);
		a.Position += a.Velocity * Dt;
		a.Act = wild ? AnimalAct.Run : AnimalAct.Walk;
		Face(a, a.Velocity, s.Turn * 2);
	}

	// ---------- Moverse ----------

	/// <summary>Avanza hacia una direccion rodeando obstaculos. Devuelve false si no hay por donde pasar.</summary>
	private bool Go(Animal a, Vector3 dir, float speed, AnimalAct act, bool turn = true)
	{
		var s = Table[a.Kind];
		foreach (float angle in stackalloc[] { 0f, 0.5f, -0.5f, 1.1f, -1.1f, 1.8f, -1.8f, 2.6f, -2.6f })
		{
			var d = dir.Rotated(Vector3.Up, a.Id % 2 == 0 ? angle : -angle);
			var look = a.Position + d * (s.Body + 0.35f + speed * 0.12f);
			if (!CanStand(a, look)) continue;
			if (turn)
			{
				Face(a, d, s.Turn);
				// Avanza hacia donde mira, y frena si aun esta girando: asi describe curvas y no patina.
				var facing = new Vector3(-Mathf.Sin(a.Yaw), 0, -Mathf.Cos(a.Yaw));
				float aligned = Mathf.Clamp(facing.Dot(d), 0.15f, 1);
				var step = a.Position + facing * (speed * aligned * Dt);
				if (!CanStand(a, step)) step = a.Position + d * (speed * 0.5f * Dt);
				a.Position = step;
			}
			else a.Position += d * (speed * Dt);
			a.Position.Y = GroundAt(a, a.Position);
			a.Act = act;
			return true;
		}
		return false;
	}

	private bool CanStand(Animal a, Vector3 p)
	{
		float body = Table[a.Kind].Body;
		var flat = new Vector2(p.X, p.Z);
		foreach (var (center, radius) in _obstacles)
		{
			float reach = radius + body;
			if (flat.DistanceSquaredTo(center) >= reach * reach) continue;
			// Si ya estaba dentro (aparecio pegado a una pared), se le deja salir.
			if (flat.DistanceSquaredTo(center) <= new Vector2(a.Position.X, a.Position.Z).DistanceSquaredTo(center)) return false;
		}
		if (IsFish(a.Kind)) return Terrain.HeightAt(p.X, p.Z) < -1.6f;
		if (LivesInCave(a.Kind))
		{
			Cave.Locate(p.X, p.Z, out float t, out float u, out float half);
			return t > 0.8f && Mathf.Abs(u) * half < half - body - 0.7f && Cave.FloorAt(p.X, p.Z) > Cave.PoolSurface + 0.05f;
		}
		if (Mathf.Abs(p.X) > 84 || Mathf.Abs(p.Z) > 84) return false;
		if (Mathf.Abs(p.X - Cave.MouthX) < 6 && p.Z is < -27 and > -40) return false; // la trinchera de la cueva
		float h = Terrain.HeightAt(p.X, p.Z);
		if (h < 0.6f) return false;
		float run = Mathf.Max(0.2f, flat.DistanceTo(new Vector2(a.Position.X, a.Position.Z)));
		return run > 3 || Mathf.Abs(h - Terrain.HeightAt(a.Position.X, a.Position.Z)) < run * 0.8f;
	}

	private static float GroundAt(Animal a, Vector3 p) => LivesInCave(a.Kind) ? Cave.FloorAt(p.X, p.Z) : Terrain.SurfaceAt(p.X, p.Z);
	private static bool LivesInCave(AnimalKind k) => k is AnimalKind.BigSpider or AnimalKind.SmallSpider or AnimalKind.Rat or AnimalKind.Bat;
	private static bool IsFish(AnimalKind k) => k is AnimalKind.Trout or AnimalKind.BlueFish or AnimalKind.OrangeFish;
	private static Vector3 Flat(Vector3 v) => new(v.X, 0, v.Z);

	private static void Face(Animal a, Vector3 dir, float turn)
	{
		if (Flat(dir).LengthSquared() > 0.0001f) a.Yaw = Mathf.RotateToward(a.Yaw, Mathf.Atan2(-dir.X, -dir.Z), turn * Dt);
	}

	private void Begin(Animal a, AnimalAct act, float seconds) { a.Act = act; a.Until = _now + seconds; }

	/// <summary>El jugador mas cercano. "felt" es la distancia que el animal nota: quieto o despacio pareces mas lejos.</summary>
	private static Person? Nearest(Animal a, IReadOnlyList<Person> people, out float felt, out float real)
	{
		Person? best = null;
		felt = real = float.MaxValue;
		foreach (var p in people)
		{
			float d = p.Position.DistanceTo(a.Position), f = d * (p.Speed < 0.3f ? 2.2f : p.Speed < 3.2f ? 1.7f : 1);
			if (f < felt) { felt = f; best = p; }
			real = Mathf.Min(real, d);
		}
		return best;
	}

	private float Rand(float a, float b) => a + (b - a) * _random.NextSingle();
	private Vector3 Offset(float r) => new Vector3(Mathf.Sqrt(_random.NextSingle()) * r, 0, 0).Rotated(Vector3.Up, Rand(0, Mathf.Tau));
}
