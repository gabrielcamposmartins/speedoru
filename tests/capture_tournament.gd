extends SceneTree
## Torneio de ponta a ponta no jogo (com janela), contra um servidor aberto pelo próprio teste:
##   godot --path . -s res://tests/capture_tournament.gd -- <pasta de saída> [porta] --offline
## O jogo ("Gabi") e um segundo cliente ("Bruno", sem cena) fazem um torneio de duas pistas: larga
## a primeira, os dois saem da corrida, o placar aparece por cima da pista (depois do tempo do
## pódio), os dois pedem a próxima, a segunda pista carrega sozinha, saem de novo, vem o resultado
## final e "VOLTAR À SALA" devolve o menu com a sala no lobby. Confere cada passo e captura as telas.

const Tournament := preload("res://scripts/net/tournament.gd")
const LOCAL_DIR := "user://test_tourshot_host"

var out_dir := "user://captures"
var port := 7374
var server_pid := -1
var failures := 0
var bot: Node
var bot_starts := 0


func _check(ok: bool, msg: String) -> void:
	print(("  OK   " if ok else "  FALHA ") + msg)
	if not ok:
		failures += 1


func _initialize() -> void:
	var args := Array(OS.get_cmdline_user_args()).filter(func(a: String) -> bool: return not a.begins_with("--"))
	if args.size() > 0:
		out_dir = args[0]
	if args.size() > 1:
		port = int(args[1])
	DirAccess.make_dir_recursive_absolute(out_dir)
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, true)
	DisplayServer.window_set_position(Vector2i(0, 0))
	DisplayServer.window_set_size(Vector2i(1600, 900))
	_run.call_deferred()


func _snap(name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out_dir, name])
	print("salvo ", name)


func _until(cond: Callable, timeout: float) -> bool:
	var t := 0.0
	while not cond.call() and t < timeout:
		await create_timer(0.1).timeout
		t += 0.1
	return cond.call()


func _clean() -> void:
	var dir := ProjectSettings.globalize_path(LOCAL_DIR)
	if DirAccess.dir_exists_absolute(dir):
		for f in DirAccess.get_files_at(dir):
			DirAccess.remove_absolute(dir.path_join(f))
	for f in ["user://test_tourshot_main.cfg", "user://test_tourshot_bot.cfg", "user://test_tourshot_profile.cfg"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(f))


func _manager() -> RaceManager:
	return current_scene.get_node_or_null("RaceManager") as RaceManager if current_scene else null


func _board() -> Node:
	return root.get_node_or_null("TournamentScreen")


## O segundo cliente não tem cena: só confirma que "carregou" a cada largada.
func _on_bot_message(type: String, _data: Dictionary) -> void:
	if type == "race_start":
		bot_starts += 1
		bot.send_to_server("race_cmd", {"cmd": "loaded"})


func _second_ready() -> bool:
	return bot_starts >= 2 and _manager() != null and RaceSettings.track == "sky_aerobase" and _manager().state == RaceManager.State.GRID


func _run() -> void:
	_clean()
	server_pid = OS.create_process(OS.get_executable_path(), ["--headless", "--path", ".", "--", "--server", "--port=%d" % port,
		"--host-dir=" + ProjectSettings.globalize_path(LOCAL_DIR)])
	await create_timer(6.0).timeout
	PlayerProfile.save_path = "user://test_tourshot_profile.cfg"
	(root.get_node("Profile") as PlayerProfile).load_profile()
	var net: Node = root.get_node("Net")
	net.account_file = "user://test_tourshot_main.cfg"
	var cfg := ConfigFile.new()
	cfg.set_value("account", "name", "Gabi")
	cfg.save(net.account_file)
	net.connect_to_server("127.0.0.1", port)
	var holder := Node.new()
	holder.name = "Friend"
	root.add_child(holder)
	set_multiplayer(SceneMultiplayer.new(), holder.get_path())
	bot = load("res://scripts/net/net.gd").new()
	bot.name = "Net"
	bot.account_file = "user://test_tourshot_bot.cfg"
	bot.auto_profile = false
	bot.auto_race = false
	holder.add_child(bot)
	bot.message.connect(_on_bot_message)
	bot.connect_to_server("127.0.0.1", port)
	var ok := await _until(func() -> bool: return net.online and bot.online, 25.0)
	_check(ok, "os dois conectados")
	await bot.request("set_name", {"name": "Bruno"})
	var scene := (load("res://scenes/menu/main_menu.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	current_scene = scene
	var r: Dictionary = await net.request("room_create", {"kind": "custom", "name": "Copa de teste"})
	await net.request("room_settings", {"tournament": ["monaco", "sky_aerobase"], "bots": true, "cars": 6, "laps": 3})
	await bot.request("room_join", {"id": r["room"]})
	await net.request("room_start")
	# Corrida 1
	ok = await _until(func() -> bool: return _manager() != null and _manager().state == RaceManager.State.GRID, 120.0)
	_check(ok and RaceSettings.track == "monaco", "primeira corrida carregada em Mônaco")
	await create_timer(4.0).timeout
	await _snap("tour_live_1_grid")
	net.send_to_server("race_cmd", {"cmd": "quit"})
	bot.send_to_server("race_cmd", {"cmd": "quit"})
	ok = await _until(func() -> bool: return _board() != null, 30.0)
	_check(ok, "o placar do torneio chegou (ainda escondido: tempo do pódio)")
	_check(ok and not (_board() as CanvasLayer).visible, "antes do tempo do pódio o placar não cobre a tela")
	ok = await _until(func() -> bool: return _board() != null and (_board() as CanvasLayer).visible, Tournament.PODIUM_TIME + 6.0)
	_check(ok, "placar na tela depois do pódio")
	await create_timer(1.2).timeout
	await _snap("tour_live_2_placar_contando")
	await create_timer(3.5).timeout
	await _snap("tour_live_3_placar")
	var rows: Array = _board().get("data").get("rows", [])
	_check(rows.size() == 6, "placar com os 6 carros (2 jogadores e 4 bots): %d linhas" % rows.size())
	# Os dois pedem a próxima corrida
	_board().call("_ask_next")
	bot.send_to_server("tour_ready")
	ok = await _until(_second_ready, 150.0)
	_check(ok, "segunda corrida carregou sozinha na Sky Aerobase")
	_check(_board() == null, "o placar saiu da tela ao carregar a próxima pista")
	var names_1 := rows.filter(func(x: Dictionary) -> bool: return x["bot"]).map(func(x: Dictionary) -> String: return x["name"])
	var names_2 := []
	if _manager():
		for e in _manager().roster:
			if not e.is_human and e.net_id == "":
				names_2.append(e.name)
	await create_timer(4.0).timeout
	names_2.clear()
	if _manager():
		for e in _manager().roster:
			if e.net_id == "":
				names_2.append(e.name)
	names_1.sort()
	names_2.sort()
	_check(names_1 == names_2 and names_2.size() == 4, "os mesmos bots nas duas corridas (%s)" % ", ".join(names_2))
	await _snap("tour_live_4_grid2")
	net.send_to_server("race_cmd", {"cmd": "quit"})
	bot.send_to_server("race_cmd", {"cmd": "quit"})
	ok = await _until(func() -> bool: return _board() != null and (_board() as CanvasLayer).visible, Tournament.PODIUM_TIME + 40.0)
	_check(ok and bool(_board().get("data").get("final", false)), "resultado final do torneio na tela")
	await create_timer(4.6).timeout
	await _snap("tour_live_5_final")
	if _board():
		_board().call("_leave")
	ok = await _until(func() -> bool: return current_scene != null and current_scene.scene_file_path.ends_with("main_menu.tscn"), 60.0)
	_check(ok, "VOLTAR À SALA devolve o menu")
	await create_timer(3.0).timeout
	_check((net.room as Dictionary).get("state", "") == "lobby", "a sala está de volta no lobby")
	await _snap("tour_live_6_sala")
	if server_pid > 0:
		OS.kill(server_pid)
	await create_timer(0.5).timeout
	_clean()
	print("capture_tournament: %d falhas" % failures)
	quit(1 if failures > 0 else 0)
