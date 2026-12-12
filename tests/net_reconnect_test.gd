extends SceneTree
## Servidor que liga depois do jogo (sem janela):  godot --headless --path . -s res://tests/net_reconnect_test.gd
## Com o servidor desligado o jogo desiste rápido de cada tentativa e tenta de novo logo; quando o
## servidor liga, a conexão sai em poucos segundos. O nome do servidor é resolvido de novo a cada
## tentativa (o servidor oficial muda de IP a cada vez que liga; o cache do Godot guardava o velho).

var failures := 0
var net: Node
var host: ENetConnection


func _check(ok: bool, msg: String) -> void:
	print(("  OK   " if ok else "  FALHA ") + msg)
	if not ok:
		failures += 1


func _initialize() -> void:
	_run.call_deferred()


func _secs_until(cond: Callable, limit: float) -> float:
	var t0 := Time.get_ticks_msec()
	while not cond.call() and Time.get_ticks_msec() - t0 < limit * 1000.0:
		if host:
			host.service()
		await process_frame
	return (Time.get_ticks_msec() - t0) / 1000.0


func _peer_connected() -> bool:
	var p: MultiplayerPeer = root.multiplayer.multiplayer_peer
	return p != null and p.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED


func _run() -> void:
	net = root.get_node("Net")
	var port := 27350 + randi() % 2000
	# Nome, não IP: passa pela resolução de nome a cada tentativa
	net.server_host = "localhost"
	net.server_port = port
	IP.resolve_hostname("localhost")
	net.connect_to_server()
	_check(net._connecting and net._resolve >= 0, "tentativa com nome: resolve o nome fora do quadro antes de conectar")
	var failed := await _secs_until(func() -> bool: return not net._connecting, 15.0)
	_check(not net._connecting and failed < 9.0, "servidor desligado: a tentativa desiste em %.1f s (antes: até 30 s)" % failed)
	_check(net._retry > 0.0 and net._retry <= 3.0, "e tenta de novo em %.1f s (antes: 15 s)" % net._retry)
	# Agora o servidor liga
	host = ENetConnection.new()
	_check(host.create_host_bound("*", port, 4) == OK, "servidor de teste ouvindo na porta %d" % port)
	var t := await _secs_until(_peer_connected, 20.0)
	_check(_peer_connected(), "servidor ligado: o jogo conecta sozinho em %.1f s" % t)
	_check(t < 12.0, "em menos de 12 s depois de o servidor ligar (%.1f s)" % t)
	net.disconnect_from_server()
	net._retry = 0.0
	# Troca de servidor no meio de uma resolução: a antiga é descartada
	net.server_host = "localhost"
	net.connect_to_server()
	net.switch_server("127.0.0.1", port, false)
	_check(net._resolve == -1, "trocar de servidor descarta a resolução pendente; IP direto conecta sem resolver")
	t = await _secs_until(_peer_connected, 10.0)
	_check(_peer_connected(), "conectou no endereço novo (%.1f s)" % t)
	net.disconnect_from_server()
	net._retry = 0.0
	host.destroy()
	print("Falhas: %d" % failures)
	quit(1 if failures > 0 else 0)
