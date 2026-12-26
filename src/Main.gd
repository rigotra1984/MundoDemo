extends Node
## Punto de entrada. El mismo proyecto es cliente o servidor segun los argumentos despues de "--":
##   --server            servidor, desde una terminal   --port=7777     puerto
##   --data=RUTA         carpeta de guardado            --lag=150       latencia artificial (cliente)
##   --bot               cliente que juega solo         --connect=IP    servidor para el bot
##   --offline           el bot juega sin conexion      --race[=MODO]   el bot corre (modos en RunnerBot)
##   --bots=4 --nivel=2  el bot: cuantos rivales pide y de que nivel, de 0 a 2
##   --clase=2           el bot: su clase, por posicion en CharacterOptions.CLASSES; sin esto, al azar
##   --espera=20         servidor: segundos que se espera a mas gente antes de una partida
##   --capturas=3        servidor o sin conexion: las que hacen falta para ganar en banderas
##   --minutos=8         servidor o sin conexion: lo que dura una partida por equipos
##   --puntos=200        servidor o sin conexion: los que hacen falta para ganar en Dominio
##   --abierto           servidor o sin conexion: ningun portal cerrado, aunque falten modos por terminar
##   --pruebas-banderas  comprueba los casos raros de ese modo y sale: ver FlagTrial
##   --pruebas-gallinero lo mismo con el Gran Gallinero: ver HenTrial
##   --pruebas-dominio  lo mismo con Dominio: ver DominionTrial
##   --pruebas-copa     lo mismo con la Copa: ver CupTrial
##   --pruebas-cueva    lo mismo con el Asalto a la Cueva: ver CaveTrial
##   --pruebas-premios  lo mismo con los premios y el guardado: ver AwardTrial
##   --torneo            mide el equilibrio entre clases y sale: ver Tournament


func _ready() -> void:
	if Platform.has_flag("torneo"):
		add_child(Tournament.new())
		return
	if Platform.has_flag("pruebas-banderas"):
		add_child(FlagTrial.new())
		return
	if Platform.has_flag("pruebas-gallinero"):
		add_child(HenTrial.new())
		return
	if Platform.has_flag("pruebas-dominio"):
		add_child(DominionTrial.new())
		return
	if Platform.has_flag("pruebas-copa"):
		add_child(CupTrial.new())
		return
	if Platform.has_flag("pruebas-cueva"):
		add_child(CaveTrial.new())
		return
	if Platform.has_flag("pruebas-premios"):
		add_child(AwardTrial.new())
		return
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
