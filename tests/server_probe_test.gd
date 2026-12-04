extends SceneTree
## Sonda de servidor e cartão do servidor oficial (sem janela, sem tocar no servidor de verdade):
##   godot --headless --path . -s res://tests/server_probe_test.gd
## * a sonda (scripts/net/server_probe.gd) diz "up" para um servidor ENet que responde neste
##   computador e "down" para uma porta em que ninguém escuta, dentro do tempo limite;
## * a tela de multiplayer não sonda o servidor oficial nos testes sem janela;
## * offline, a tela mostra o cartão do servidor oficial com o estado e CONECTAR; as opções de
##   outro endereço só aparecem com a engrenagem aberta.

const PROBE := preload("res://scripts/net/server_probe.gd")

var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, msg: String) -> void:
	print(("  OK   " if ok else "  FALHA ") + msg)
	if not ok:
		failures += 1


func _wait_probe(probe: Node, limit: float) -> void:
	var left := limit
	while probe.get("state") == "checking" and left > 0.0:
		await create_timer(0.05).timeout
		left -= 0.05


func _run() -> void:
	print("== Sonda ==")
	var port := 17961
	var server := ENetMultiplayerPeer.new()
	_check(server.create_server(port, 4) == OK, "servidor ENet de teste na porta %d" % port)
	var poll := Timer.new()
	poll.wait_time = 0.02
	poll.autostart = true
	poll.timeout.connect(server.poll)
	root.add_child(poll)
	var probe: Node = PROBE.new()
	root.add_child(probe)
	var results := []
	probe.connect("finished", func(up: bool) -> void: results.append(up))
	probe.call("start", "127.0.0.1", port, 3.0)
	_check(probe.get("state") == "checking", "a sonda começa verificando")
	await _wait_probe(probe, 4.0)
	_check(probe.get("state") == "up" and results == [true], "servidor que responde: online (%s)" % probe.get("state"))
	probe.call("start", "localhost", port, 3.0)
	await _wait_probe(probe, 4.0)
	_check(probe.get("state") == "up", "pelo nome (localhost) também (%s)" % probe.get("state"))
	poll.stop()
	server.close()
	await create_timer(0.2).timeout
	var started := Time.get_ticks_msec()
	probe.call("start", "127.0.0.1", port, 1.5)
	await _wait_probe(probe, 4.0)
	var took := (Time.get_ticks_msec() - started) / 1000.0
	_check(probe.get("state") == "down" and took < 2.5, "porta sem servidor: sem resposta dentro do tempo limite (%.1f s)" % took)
	probe.queue_free()
	poll.queue_free()
	print("== Cartão do servidor oficial ==")
	root.size = Vector2i(1600, 900)
	var scene := (load("res://scenes/menu/main_menu.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	current_scene = scene
	for i in 10:
		await process_frame
	var ui: MenuUI = scene.ui
	MultiplayerPanel.server_advanced = false
	ui.show_screen("multiplayer")
	for i in 6:
		await process_frame
	var panel := scene.find_children("*", "MultiplayerPanel", true, false).front() as MultiplayerPanel
	_check(panel != null and panel.get_node_or_null("ServerProbe") == null and MultiplayerPanel._probe_state == "",
		"sem janela a tela não sonda o servidor oficial")
	var status := scene.find_child("OfficialStatus", true, false) as Label
	_check(status != null and status.text.contains(NetProtocol.DEFAULT_HOST), "o cartão mostra o endereço oficial (%s)" % (status.text if status else ""))
	_check(scene.find_child("ConnectOfficial", true, false) != null and scene.find_child("ServerGear", true, false) != null,
		"com o botão CONECTAR e a engrenagem")
	var edits := scene.find_children("*", "LineEdit", true, false).filter(func(n: Node) -> bool:
		return (n as Control).is_visible_in_tree() and not n.is_queued_for_deletion())
	_check(edits.is_empty(), "engrenagem fechada: nenhum campo de endereço à mostra (%d)" % edits.size())
	(scene.find_child("ServerGear", true, false) as Button).pressed.emit()
	for i in 6:
		await process_frame
	edits = scene.find_children("*", "LineEdit", true, false).filter(func(n: Node) -> bool:
		return (n as Control).is_visible_in_tree() and not n.is_queued_for_deletion())
	_check(MultiplayerPanel.server_advanced and edits.size() >= 2, "engrenagem aberta: endereço e nome aparecem (%d campos)" % edits.size())
	MultiplayerPanel.server_advanced = false
	print("Falhas: %d" % failures)
	quit(1 if failures > 0 else 0)
