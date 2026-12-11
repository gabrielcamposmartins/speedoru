extends SceneTree
## Captura (com janela, sem servidor) o card do jogador no canto e os créditos embaixo (início, garagem,
## TICKETS) e o menu de perfil com a cópia da última conexão (Perfil, Card, Ranking, Missões).
##   godot --path . -s res://tests/capture_profile_menu.gd -- <pasta de saída> --offline

var out_dir := "user://captures"


func _initialize() -> void:
	var args := Array(OS.get_cmdline_user_args()).filter(func(a: String) -> bool: return not a.begins_with("--"))
	if args.size() > 0:
		out_dir = args[0]
	DirAccess.make_dir_recursive_absolute(out_dir)
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, true)
	DisplayServer.window_set_position(Vector2i(0, 0))
	DisplayServer.window_set_size(Vector2i(1600, 900))
	_run.call_deferred()


func _snap(name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out_dir, name])
	print("salvo ", name)


func _wait(seconds: float) -> void:
	await create_timer(seconds).timeout


func _run() -> void:
	await process_frame
	var profile := root.get_node("Profile") as PlayerProfile
	PlayerProfile.save_path = "user://capture_profile_menu.cfg"
	profile.reset_profile()
	var net := root.get_node("Net")
	net.account_file = "user://capture_profile_menu_account.cfg"
	for kind in ["icon", "banner", "title"]:
		for id in ShopCatalog.items_of_type(kind).slice(0, 4):
			profile.grant_item(id)
	var icons := ShopCatalog.items_of_type("icon").filter(func(id: String) -> bool: return not ShopCatalog.is_free(id))
	var banners := ShopCatalog.items_of_type("banner").filter(func(id: String) -> bool: return not ShopCatalog.is_free(id))
	profile.grant_item(icons[0])
	profile.grant_item(banners[0])
	profile.equip_card("icon", icons[0])
	profile.equip_card("banner", banners[0])
	net.cache_set("account", {"id": "abc", "name": "Gabi", "level": 12, "title": "Piloto de Testes", "wins": 9, "behavior": 92,
		"missions": {"missions": [{"text": "Complete 3 corridas", "goal": 3, "progress": 1, "credits": 500},
			{"text": "Faça 2 pódios", "goal": 2, "progress": 2, "credits": 800, "done": true},
			{"text": "Ultrapasse 15 carros", "goal": 15, "progress": 6, "credits": 600}], "week_done": 8, "week_goal": 21, "week_credits": 5000}})
	net.cache_set("profile", {"own": true, "name": "Gabi", "level": 12, "title": "Piloto de Testes", "code": "ABC-234", "xp": 340, "xp_next": 900,
		"records": {"monza": 96.4, "las_vegas": 101.2}, "behavior": 92, "traits": [0.7, 0.4, 0.8, 0.5, 0.6, 0.3],
		"history": [{"t": 1765390000, "track": "monza", "kind": "online", "pos": 2, "total": 8, "finished": true, "laps": 5, "best_lap": 96.4}],
		"achievements": [{"name": "Primeira vitória", "grade": 1, "done": true, "value": 1, "goal": 1, "title": "Vencedor", "credits": 1000}]})
	net.cache_set("ranking", {"me": "abc", "tabs": {"geral": {"rows": [
		{"id": "x1", "pos": 1, "name": "Bruno", "value": 2810}, {"id": "abc", "pos": 2, "name": "Gabi", "value": 2400},
		{"id": "x2", "pos": 3, "name": "Ana Clara", "value": 1990}]}}})
	var scene := (load("res://scenes/menu/main_menu.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	current_scene = scene
	var ui: MenuUI = scene.ui
	ui._update_card()
	var pad := InputEventJoypadButton.new()
	pad.button_index = JOY_BUTTON_DPAD_DOWN
	pad.pressed = true
	await _wait(3.0)
	root.get_node("Settings")._input(pad)
	await _wait(0.5)
	await _snap("p1_home")
	ui.show_screen("solo")
	await _wait(1.0)
	await _snap("p1b_solo")
	ui.show_screen("manual")
	await _wait(1.0)
	await _snap("p1c_manual")
	ui.show_screen("home")
	await _wait(0.5)
	scene.open_settings()
	await _wait(1.0)
	await _snap("p1d_settings")
	root.get_node("Settings").get("_menu").call("close")
	await _wait(0.5)
	for p in ["profile", "card", "ranking", "missions"]:
		ui.PROFILE_PANEL.page = p
		ui.open_profile()
		await _wait(1.5)
		await _snap("p2_profile_" + p)
	ui.close_profile()
	ui.garage_tab = 0
	ui.show_screen("garage")
	await _wait(2.0)
	await _snap("p3_garage")
	# A garagem espelhada (5ª aba: a lista à direita), no meio da troca de lado e depois
	var ids: Array = MenuUI._main_tab_list().map(func(c: Array) -> String: return c[0])
	ui._pick_main_tab(ids[4])
	await _wait(0.25)
	await _snap("p3a_garage_sliding")
	await _wait(1.8)
	await _snap("p3b_garage_mirror")
	ui._pick_main_tab(ids[9])
	await _wait(2.0)
	await _snap("p3d_garage_mirror_aura")
	ui._pick_main_tab(ids[0])
	await _wait(1.5)
	await _snap("p3c_garage_pad")
	ui.show_screen("tickets")
	await _wait(1.5)
	await _snap("p4_tickets")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(net.account_file))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PlayerProfile.car_saves_path()))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PlayerProfile.save_path))
	quit(0)
