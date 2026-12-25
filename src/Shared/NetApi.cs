using System;
using Godot;
using Godot.Collections;

namespace Mundo.Shared;

/// <summary>
/// TODOS los mensajes entre cliente y servidor, en un solo sitio. Existe en ambos lados con la
/// misma ruta (/root/Main/Net), que es lo que Godot exige para los RPC.
/// ToServer... lo manda el cliente; ToClient... lo manda el servidor.
/// </summary>
public partial class NetApi : Node
{
	// ---------- Cliente -> Servidor ----------
	public event Action<int, int, string>? LoginReceived;
	public event Action<int, CharacterData>? CreateReceived;
	public event Action<int, string>? DeleteReceived;
	public event Action<int, string>? EnterReceived;
	public event Action<int>? LeaveReceived;
	public event Action<int, byte[]>? InputReceived;

	[Rpc(MultiplayerApi.RpcMode.AnyPeer)]
	private void ToServerLogin(int version, string token) { if (Server) LoginReceived?.Invoke(Sender, version, token); }
	[Rpc(MultiplayerApi.RpcMode.AnyPeer)]
	private void ToServerCreate(Dictionary character) { if (Server) CreateReceived?.Invoke(Sender, CharacterData.FromDict(character)); }
	[Rpc(MultiplayerApi.RpcMode.AnyPeer)]
	private void ToServerDelete(string id) { if (Server) DeleteReceived?.Invoke(Sender, id); }
	[Rpc(MultiplayerApi.RpcMode.AnyPeer)]
	private void ToServerEnter(string id) { if (Server) EnterReceived?.Invoke(Sender, id); }
	[Rpc(MultiplayerApi.RpcMode.AnyPeer)]
	private void ToServerLeave() { if (Server) LeaveReceived?.Invoke(Sender); }
	// Los datos que cambian 60 veces por segundo van sin garantia de entrega: si uno se pierde, ya viene otro.
	[Rpc(MultiplayerApi.RpcMode.AnyPeer, TransferMode = MultiplayerPeer.TransferModeEnum.Unreliable, TransferChannel = 1)]
	private void ToServerInput(byte[] data) { if (Server) InputReceived?.Invoke(Sender, data); }
	[Rpc(MultiplayerApi.RpcMode.AnyPeer, TransferMode = MultiplayerPeer.TransferModeEnum.Unreliable, TransferChannel = 1)]
	private void ToServerPing(long sentAt) { if (Server) RpcId(Sender, MethodName.ToClientPong, sentAt); }

	public void SendLogin(string token) => RpcId(1, MethodName.ToServerLogin, Protocol.Version, token);
	public void SendCreate(CharacterData c) => RpcId(1, MethodName.ToServerCreate, c.ToDict());
	public void SendDelete(string id) => RpcId(1, MethodName.ToServerDelete, id);
	public void SendEnter(string id) => RpcId(1, MethodName.ToServerEnter, id);
	public void SendLeave() => RpcId(1, MethodName.ToServerLeave);
	public void SendInput(byte[] data) => Delayed(() => RpcId(1, MethodName.ToServerInput, data));
	public void SendPing() { long now = (long)Time.GetTicksMsec(); Delayed(() => RpcId(1, MethodName.ToServerPing, now)); }

	// ---------- Servidor -> Cliente ----------
	public event Action<Array<Dictionary>>? CharactersReceived;
	public event Action<string>? ErrorReceived;
	public event Action<int, Vector3, float>? EnteredWorld;
	public event Action? LeftWorld;
	public event Action<int, CharacterData>? PlayerJoined;
	public event Action<int>? PlayerLeft;
	public event Action<byte[]>? SnapshotReceived;
	public event Action<byte[]>? FaunaReceived;
	public event Action<int>? PongReceived;

	[Rpc] private void ToClientCharacters(Array<Dictionary> list) => CharactersReceived?.Invoke(list);
	[Rpc] private void ToClientError(string message) => ErrorReceived?.Invoke(message);
	[Rpc] private void ToClientEntered(int id, Vector3 pos, float yaw) => EnteredWorld?.Invoke(id, pos, yaw);
	[Rpc] private void ToClientLeft() => LeftWorld?.Invoke();
	[Rpc] private void ToClientPlayerJoined(int id, Dictionary c) => PlayerJoined?.Invoke(id, CharacterData.FromDict(c));
	[Rpc] private void ToClientPlayerLeft(int id) => PlayerLeft?.Invoke(id);
	[Rpc(TransferMode = MultiplayerPeer.TransferModeEnum.Unreliable, TransferChannel = 1)]
	private void ToClientSnapshot(byte[] data) => Delayed(() => SnapshotReceived?.Invoke(data));
	[Rpc(TransferMode = MultiplayerPeer.TransferModeEnum.Unreliable, TransferChannel = 1)]
	private void ToClientFauna(byte[] data) => Delayed(() => FaunaReceived?.Invoke(data));
	[Rpc(TransferMode = MultiplayerPeer.TransferModeEnum.Unreliable, TransferChannel = 1)]
	private void ToClientPong(long sentAt) => Delayed(() => PongReceived?.Invoke((int)((long)Time.GetTicksMsec() - sentAt)));

	public void SendCharacters(int peer, Array<Dictionary> list) => RpcId(peer, MethodName.ToClientCharacters, list);
	public void SendError(int peer, string message) => RpcId(peer, MethodName.ToClientError, message);
	public void SendEntered(int peer, Vector3 pos, float yaw) => RpcId(peer, MethodName.ToClientEntered, peer, pos, yaw);
	public void SendLeft(int peer) => RpcId(peer, MethodName.ToClientLeft);
	public void SendPlayerJoined(int peer, int id, CharacterData c) => RpcId(peer, MethodName.ToClientPlayerJoined, id, c.ToDict());
	public void SendPlayerLeft(int peer, int id) => RpcId(peer, MethodName.ToClientPlayerLeft, id);
	public void SendSnapshot(int peer, byte[] data) => RpcId(peer, MethodName.ToClientSnapshot, data);
	public void SendFauna(int peer, byte[] data) => RpcId(peer, MethodName.ToClientFauna, data);

	// ---------- Utilidades ----------
	private bool Server => Multiplayer.IsServer();
	private int Sender => Multiplayer.GetRemoteSenderId();

	/// <summary>Latencia artificial de ida y vuelta (argumento --lag=150) para probar como en internet.</summary>
	public int FakeLagMs { get; set; }

	private void Delayed(Action action)
	{
		if (FakeLagMs <= 0) { action(); return; }
		GetTree().CreateTimer(FakeLagMs / 2000.0).Timeout += () =>
		{
			if (Multiplayer.MultiplayerPeer?.GetConnectionStatus() == MultiplayerPeer.ConnectionStatus.Connected) action();
		};
	}
}
