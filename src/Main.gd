extends Node
## Punto de entrada. El mismo proyecto es cliente o servidor segun los argumentos despues de "--":
##   --server            servidor, desde una terminal   --port=7777     puerto
##   --data=RUTA         carpeta de guardado            --lag=150       latencia artificial (cliente)
##   --bot               cliente que juega solo         --connect=IP    servidor para el bot
##   --offline           el bot juega sin conexion      --race[=MODO]   el bot corre (modos en RunnerBot)
##   --bots=4 --nivel=2  el bot: cuantos rivales pide y de que nivel, de 0 a 2
##   --espera=20         servidor: segundos que se espera a mas gente antes de una partida


func _ready() -> void:
	var net: NetApi = $Net
	var port := Platform.arg("port", str(Protocol.DEFAULT_PORT)).to_int()

	if Platform.has_flag("server") and not OS.has_feature("ps4"): # la consola solo juega
		var server := GameServer.new()
		server.name = "Server"
		add_child(server)
		server.start_alone(net, port, Platform.arg("data", "user://servidor"))
		return

	net.fake_lag_ms = Platform.arg("lag", "0").to_int()
	var client := GameClient.new()
	client.name = "Client"
	add_child(client)
	client.start(net, port, Platform.has_flag("bot"))
