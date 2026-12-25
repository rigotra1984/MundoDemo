using System;
using System.Linq;
using Godot;
using Mundo.Client;
using Mundo.Server;
using Mundo.Shared;

namespace Mundo;

/// <summary>
/// Punto de entrada. El mismo proyecto es cliente o servidor segun los argumentos despues de "--":
///   --server            arranca como servidor          --port=7777     puerto
///   --data=RUTA         carpeta de guardado            --lag=150       latencia artificial (cliente)
///   --bot               cliente que juega solo         --connect=IP    servidor para el bot
/// </summary>
public partial class Main : Node
{
	public override void _Ready()
	{
		var net = GetNode<NetApi>("Net");
		int port = int.TryParse(Arg("port"), out int p) ? p : Protocol.DefaultPort;

		if (HasFlag("server"))
		{
			var server = new GameServer { Name = "Server" };
			AddChild(server);
			server.Start(net, port, Arg("data") ?? "user://servidor", HasFlag("auto-exit"));
			return;
		}

		net.FakeLagMs = int.TryParse(Arg("lag"), out int lag) ? lag : 0;
		var client = new GameClient { Name = "Client" };
		AddChild(client);
		client.Start(net, port, HasFlag("bot"), Arg("connect") ?? "127.0.0.1");
	}

	public static bool HasFlag(string name) => OS.GetCmdlineUserArgs().Contains("--" + name);

	public static string? Arg(string name)
	{
		string prefix = "--" + name + "=";
		return OS.GetCmdlineUserArgs().FirstOrDefault(a => a.StartsWith(prefix, StringComparison.Ordinal))?[prefix.Length..];
	}
}
