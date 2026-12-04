extends SceneTree
## Captura a sala de multiplayer nova (com janela), contra um servidor aberto pelo próprio teste
## (banco em arquivo, user://test_room_host):
##   godot --path . -s res://tests/capture_room.gd -- <pasta de saída> [porta] --offline
## O jogo entra como "Gabi" e cria uma sala Custom; cinco clientes no mesmo processo entram com
## cards diferentes (ícone e banner). Capturas: a sala (corrida única e torneio), com as dicas do
## controle, o perfil com o editor do card, a Galeria com os ícones e o placar do torneio em vários
## instantes da animação. Contas de teste em user://test_room_*.cfg (apagadas no fim).

const PAD := preload("res://scripts/ui/pad_hints.gd")
const TOURNAMENT_SCREEN := preload("res://scripts/ui/tournament_screen.gd")
const Tournament := preload("res://scripts/net/tournament.gd")
const LOCAL_DIR := "user://test_room_host"
const FRIENDS := [
	["Bruno", "icon_flame", "banner_flames", true, false],
	["Ana Clara", "icon_cat", "banner_sakura", true, false],
	["Léo", "icon_dragon_eye", "banner_magma", false, false],
	["Edu", "icon_tyre", "banner_carbon", true, false],
	["Mika", "icon_ghost", "banner_aurora", false, true],
]

var out_dir := "user://captures"
var port := 7373
var server_pid := -1
var bots: Array[Node] = []


func _initialize() -> void:
	var args := Array(OS.get_cmdline_user_args()).filter(func(a: String) -> bool: return not a.begins_with("--"))
	if args.size() > 0:
		out_dir = args[0]
	if args.size() > 1:
		port = int(args[1])
	DirAccess.make_dir_recursive_absolute(out_dir)
	# Janela sem borda no tamanho base da interface (pode passar do tamanho da tela)
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, true)
	DisplayServer.window_set_position(Vector2i(0, 0))
	DisplayServer.window_set_size(Vector2i(1600, 900))
	_run.call_deferred()


func _snap(name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out_dir, name])
	print("salvo ", name)


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _until(cond: Callable, timeout: float) -> bool:
	var t := 0.0
	while not cond.call() and t < timeout:
		await create_timer(0.1).timeout
		t += 0.1
	return cond.call()


func _client(tag: String) -> Node:
	var holder := Node.new()
	holder.name = "Client" + tag
	root.add_child(holder)
	set_multiplayer(SceneMultiplayer.new(), holder.get_path())
	var n: Node = load("res://scripts/net/net.gd").new()
	n.name = "Net"
	n.account_file = "user://test_room_%s.cfg" % tag
	DirAccess.remove_absolute(ProjectSettings.globalize_path(n.account_file))
	n.auto_profile = false
	n.auto_race = false
	holder.add_child(n)
	return n


func _clean() -> void:
	var dir := ProjectSettings.globalize_path(LOCAL_DIR)
	if DirAccess.dir_exists_absolute(dir):
		for f in DirAccess.get_files_at(dir):
			DirAccess.remove_absolute(dir.path_join(f))
	for f in ["user://test_room_main.cfg", "user://test_room_profile.cfg"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(f))
	for k in FRIENDS.size():
		DirAccess.remove_absolute(ProjectSettings.globalize_path("user://test_room_%d.cfg" % k))


func _run() -> void:
	_clean()
	server_pid = OS.create_process(OS.get_executable_path(), ["--headless", "--path", ".", "--", "--server", "--port=%d" % port,
		"--host-dir=" + ProjectSettings.globalize_path(LOCAL_DIR)])
	await create_timer(6.0).timeout
	# Perfil do aparelho com alguns ícones e banners (o servidor aceita a coleção do aparelho)
	PlayerProfile.save_path = "user://test_room_profile.cfg"
	var profile := root.get_node("Profile") as PlayerProfile
	profile.load_profile()
	for id in ["icon_star", "icon_gem", "icon_crown", "icon_cat", "banner_stripes", "banner_stars", "banner_sunset", "banner_aurora"]:
		profile.owned[id] = true
	profile.equipped["card_icon"] = "icon_gem"
	profile.equipped["card_banner"] = "banner_stars"
	profile.equipped["edited"] = Time.get_unix_time_from_system()
	profile.save_profile()
	var net: Node = root.get_node("Net")
	net.account_file = "user://test_room_main.cfg"
	var cfg := ConfigFile.new()
	cfg.set_value("account", "name", "Gabi")
	cfg.save(net.account_file)
	net.connect_to_server("127.0.0.1", port)
	for k in FRIENDS.size():
		var b := _client(str(k))
		b.connect_to_server("127.0.0.1", port)
		bots.append(b)
	var ok := await _until(func() -> bool: return net.online and bots.all(func(b: Node) -> bool: return b.online), 25.0)
	print("conectados: ", ok)
	for k in FRIENDS.size():
		var f: Array = FRIENDS[k]
		await bots[k].request("set_name", {"name": f[0]})
		var eq := PlayerProfile.default_equipped()
		eq["card_icon"] = f[1]
		eq["card_banner"] = f[2]
		eq["edited"] = Time.get_unix_time_from_system()
		bots[k].send_to_server("equip", {"equipped": eq})
	# Algumas corridas solo para o nível e as vitórias aparecerem nos cards
	for k in 5:
		await net.request("solo_result", {"laps": 5, "laps_total": 5, "difficulty": 0, "race_time": 520.0 + k, "best_lap": 97.5 - k,
			"finished": true, "pos": [1, 3, 2, 1, 1][k], "total": 10, "grid": 5, "lap_times": [105.0, 101.0, 99.0, 98.0, 97.5 - k]})
	await bots[0].request("solo_result", {"laps": 5, "laps_total": 5, "difficulty": 0, "race_time": 530.0, "best_lap": 96.1,
		"finished": true, "pos": 1, "total": 10, "lap_times": [104.0, 99.0, 98.0, 97.0, 96.1]})

	var scene := (load("res://scenes/menu/main_menu.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	current_scene = scene
	await _frames(60)
	var ui: MenuUI = scene.ui
	var r: Dictionary = await net.request("room_create", {"kind": "custom", "name": "Noite de corrida"})
	await net.request("room_settings", {"laps": 5, "difficulty": 1, "time_of_day": 2, "track": "suzuka"})
	for k in FRIENDS.size():
		var f: Array = FRIENDS[k]
		await bots[k].request("room_join", {"id": r["room"]})
		if f[4]:
			await bots[k].request("room_spectate", {"on": true})
		elif f[3]:
			await bots[k].request("room_ready", {"ready": true})
	MultiplayerPanel.tab = "rooms"
	ui.show_screen("multiplayer")
	await create_timer(2.0).timeout
	await _snap("room_1_single")
	# Com o controle em uso: as dicas de botão aparecem
	PAD.active = true
	PAD.events().changed.emit()
	await _frames(10)
	await _snap("room_2_pad")
	# Torneio de quatro pistas
	await net.request("room_settings", {"tournament": ["suzuka", "monaco", "rainbow_raceway", "monza"]})
	await create_timer(1.5).timeout
	await _snap("room_3_tournament")
	PAD.active = false
	PAD.events().changed.emit()
	await _frames(10)
	await _snap("room_4_tournament_mouse")
	# Visto por quem não é o anfitrião: a mesma sala, sem editar (o payload da sala do primeiro bot)
	MultiplayerPanel.tab = "profile"
	ui.show_screen("multiplayer")
	await create_timer(2.0).timeout
	await _snap("room_5_profile_card")
	MultiplayerPanel.tab = "rooms"
	# Galeria: os ícones e os banners do card
	ui.garage_tab = 1
	ui.show_screen("garage")
	await _frames(20)
	for g in root.find_children("*", "GalleryPanel", true, false):
		(g as GalleryPanel).type = "icon"
		(g as GalleryPanel)._rebuild()
	await _frames(20)
	await _snap("room_6_gallery_icons")
	for g in root.find_children("*", "GalleryPanel", true, false):
		(g as GalleryPanel).type = "banner"
		(g as GalleryPanel)._rebuild()
	await _frames(20)
	await _snap("room_7_gallery_banners")
	# Tela solo com as dicas do controle
	PAD.active = true
	PAD.events().changed.emit()
	ui.show_screen("solo")
	await _frames(30)
	await _snap("room_8_solo_pad")
	ui.show_screen("home")
	await _frames(30)
	await _snap("room_9_home_pad")
	# Manual do jogo (botão "?"): primeiros passos, controles (com o controle) e multiplayer
	ui.show_screen("manual")
	await _frames(20)
	await _snap("manual_1_pad")
	PAD.active = false
	PAD.events().changed.emit()
	var manual := root.find_child("Manual", true, false)
	for shot: Array in [[1, "manual_2_controles"], [2, "manual_3_pneus"], [6, "manual_4_multiplayer"]]:
		manual.call("open", shot[0])
		await _frames(10)
		await _snap(shot[1])
	ui.show_screen("multiplayer")
	await _frames(20)
	# Placar do torneio: duas corridas somadas com as regras de verdade
	var state := Tournament.new_state(["suzuka", "monaco", "rainbow_raceway", "monza"])
	var me: String = net.account["id"]
	var names := [[me, "Gabi", false], ["a1", "Bruno", false], ["a2", "Ana Clara", false], ["a3", "Léo", false], ["bot:SAT", "Hikari Sato", true],
		["bot:KUR", "Ren Kuroda", true], ["bot:ROS", "Luna Rossi", true], ["bot:MUL", "Kai Müller", true], ["a4", "Edu", false], ["bot:PET", "Nina Petrova", true]]
	var first := []
	for k in names.size():
		first.append({"key": names[k][0], "name": names[k][1], "bot": names[k][2], "pos": k + 1, "scored": k < 9, "fastest": k == 1})
	Tournament.apply_round(state, first)
	var order := [3, 0, 5, 1, 8, 2, 4, 6, 9, 7]
	var second := []
	for k in order.size():
		var n: Array = names[order[k]]
		second.append({"key": n[0], "name": n[1], "bot": n[2], "pos": k + 1, "scored": k < 8, "fastest": k == 0})
	var rows := Tournament.apply_round(state, second)
	var screen := TOURNAMENT_SCREEN.new()
	screen.name = "TournamentScreen"
	screen.data = {"round": 2, "total": 4, "track": "monaco", "next": "rainbow_raceway", "rows": rows, "final": false, "wait": 0.0, "in": 24.0}
	screen.my_id = me
	root.add_child(screen)
	screen.set_process(false)
	for shot: Array in [["tour_1_antes", 0.7], ["tour_2_contando", 1.7], ["tour_3_trocando", 3.35], ["tour_4_depois", 5.0]]:
		screen.t = shot[1]
		screen._board.t = shot[1]
		screen._board.queue_redraw()
		await _frames(4)
		await _snap(shot[0])
	screen.queue_free()
	await _frames(4)
	var final := TOURNAMENT_SCREEN.new()
	final.name = "TournamentScreen"
	final.data = {"round": 4, "total": 4, "track": "monza", "next": "", "rows": rows, "final": true, "wait": 0.0, "in": 0.0,
		"prizes": {rows[0]["key"]: Tournament.prize(1, 4), rows[1]["key"]: Tournament.prize(2, 4), rows[2]["key"]: Tournament.prize(3, 4)}}
	final.my_id = me
	root.add_child(final)
	await create_timer(4.6).timeout
	await _snap("tour_5_final")
	final.queue_free()
	if server_pid > 0:
		OS.kill(server_pid)
	await create_timer(0.5).timeout
	_clean()
	quit()
