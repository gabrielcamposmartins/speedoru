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


## Um toque de navegação (ação de interface), como o D-pad.
func _key(action: String) -> void:
	var down := InputEventAction.new()
	down.action = action
	down.pressed = true
	Input.parse_input_event(down)
	await process_frame
	await process_frame
	var up := InputEventAction.new()
	up.action = action
	up.pressed = false
	Input.parse_input_event(up)
	await create_timer(0.08).timeout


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
	# Tela de criação de partida: sem o contador de créditos nem o logo, com o painel até o topo
	print("salvo [sala] %s sem o contador de créditos nem o logo, painel até o topo (%.0f px)" % [
		"OK" if not ui._wallet_node.visible and not ui._logo_node.visible and is_equal_approx(ui._main_panel.offset_top, MenuUI.PANEL_TOP_TALL) else "FALHA",
		ui._main_panel.offset_top])
	# Com o controle em uso: as dicas de botão aparecem
	PAD.active = true
	PAD.events().changed.emit()
	await _frames(10)
	await _snap("room_2_pad")
	# Navegando com o controle: o marcador de seleção acompanha o foco (o mesmo toque e destaque do
	# seletor de pneus)
	var options: Array[Node] = ui.find_children("*", "OptionButton", true, false).filter(func(n: Node) -> bool:
		return (n as Control).is_visible_in_tree() and not (n as OptionButton).disabled)
	if not options.is_empty():
		(options[0] as Control).grab_focus()
		for k in 4:
			var down := InputEventAction.new()
			down.action = "ui_down"
			down.pressed = true
			Input.parse_input_event(down)
			await _frames(3)
			var up := InputEventAction.new()
			up.action = "ui_down"
			up.pressed = false
			Input.parse_input_event(up)
			await create_timer(0.12).timeout
		await _snap("room_2b_pad_foco")
		await create_timer(0.5).timeout
		await _snap("room_2c_pad_foco_parado")
		# Os quatro lados andam na direção apertada (MultiplayerPanel.link_spatial): cada lado só leva
		# a um item que está daquele lado, e por eles chega-se a todos os itens da sala
		var panel := ui.find_children("*", "MultiplayerPanel", true, false).front() as MultiplayerPanel
		var cards := ui.find_child("PlayerCards", true, false) as Control
		var items: Array[Control] = []
		for group: Node in [panel._tabs, panel._content, panel._footer]:
			MultiplayerPanel._collect_focusable(group, items)
		var wrong := PackedStringArray()
		for c in items:
			for side: int in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
				var n := c.find_valid_focus_neighbor(side as Side)
				# (para cima das abas não há ligação: vale a busca do motor)
				if n == null or n == c or (side == SIDE_TOP and panel._tabs.is_ancestor_of(c)):
					continue
				var a := c.get_global_rect()
				var b := n.get_global_rect()
				var fits := false
				match side:
					SIDE_LEFT:
						fits = b.end.x <= a.position.x + 2.0
					SIDE_RIGHT:
						fits = b.position.x >= a.end.x - 2.0
					SIDE_TOP:
						fits = b.end.y <= a.position.y + 2.0 or panel._tabs.is_ancestor_of(n)
					_:
						fits = b.position.y >= a.end.y - 2.0 or panel._footer.is_ancestor_of(n)
				if not fits:
					wrong.append("%s lado %d -> %s" % [c.name, side, n.name])
		print("salvo [navegação] %s cada lado só leva a um item que está daquele lado (%d itens%s)" % [
			"OK" if wrong.is_empty() and items.size() >= 20 else "FALHA", items.size(), "" if wrong.is_empty() else ": " + ", ".join(wrong)])
		var reached := {}
		var queue: Array[Control] = [items[0]]
		while not queue.is_empty():
			var c: Control = queue.pop_back()
			if reached.has(c):
				continue
			reached[c] = true
			for side: int in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
				var n := c.find_valid_focus_neighbor(side as Side)
				if n != null and not reached.has(n) and n in items:
					queue.append(n)
		var missing := items.filter(func(c: Control) -> bool: return not reached.has(c)).map(func(c: Control) -> String:
			return "%s (%s)" % [c.name, c.get_class()])
		print("salvo [navegação] %s pelos quatro lados chega-se a todos os itens da sala (%d de %d%s)" % [
			"OK" if missing.is_empty() else "FALHA", reached.size(), items.size(), "" if missing.is_empty() else ": faltam " + ", ".join(missing)])
		# BAIXO na coluna dos pilotos: desce pelos botões dos cards até a classificatória, a senha e
		# o rodapé, sem passar para a coluna da corrida
		var first_right: Control = null
		for c in items:
			if cards != null and cards.is_ancestor_of(c):
				first_right = c
				break
		var below_cards: Control = null
		var crossed_left := false
		var footer_hit := false
		var steps := 0
		if first_right != null:
			first_right.grab_focus()
			await _frames(3)
			for k in 20:
				var f := root.gui_get_focus_owner()
				if f == null:
					break
				if panel._footer.is_ancestor_of(f):
					footer_hit = true
					break
				if f.global_position.x < cards.global_position.x - 4.0:
					crossed_left = true
				if below_cards == null and f is OptionButton and f.global_position.y > cards.global_position.y + cards.size.y:
					below_cards = f
					await create_timer(0.3).timeout
					await _snap("room_2d_pad_classificatoria")
				await _key("ui_down")
				steps += 1
		print("salvo [navegação] %s BAIXO na coluna dos pilotos desce pelos cards até a classificatória e o rodapé, sem sair da coluna (%d toques)" % [
			"OK" if below_cards != null and footer_hit and not crossed_left else "FALHA", steps])
		# BAIXO na coluna da corrida: desce por ela até o rodapé, sem passar pela dos pilotos
		cards = ui.find_child("PlayerCards", true, false) as Control
		options = ui.find_children("*", "OptionButton", true, false).filter(func(n: Node) -> bool:
			return (n as Control).is_visible_in_tree() and not (n as OptionButton).disabled and not n.is_queued_for_deletion())
		var first := options[0] as OptionButton
		var value := first.selected
		first.grab_focus()
		await _frames(3)
		var crossed_right := false
		footer_hit = false
		steps = 0
		for k in 20:
			var f := root.gui_get_focus_owner()
			if f == null:
				break
			if panel._footer.is_ancestor_of(f):
				footer_hit = true
				break
			if cards != null and f.global_position.x >= cards.global_position.x - 4.0:
				crossed_right = true
			await _key("ui_down")
			steps += 1
		print("salvo [navegação] %s BAIXO na coluna da corrida desce por ela até o rodapé, sem passar pela dos pilotos (%d toques)" % [
			"OK" if footer_hit and not crossed_right and steps >= 4 else "FALHA", steps])
		# Os lados: da primeira opção da coluna da corrida para a coluna dos pilotos
		options = ui.find_children("*", "OptionButton", true, false).filter(func(n: Node) -> bool:
			return (n as Control).is_visible_in_tree() and not (n as OptionButton).disabled and not n.is_queued_for_deletion())
		first = options[0] as OptionButton
		value = first.selected
		first.grab_focus()
		await _frames(3)
		var crossed := false
		for k in 6:
			await _key("ui_right")
			var f := root.gui_get_focus_owner()
			if f != null and cards != null and f.global_position.x >= cards.global_position.x - 4.0:
				crossed = true
				break
		print("salvo [navegação] %s DIREITA leva o foco para a coluna dos pilotos e não troca o valor da opção" % [
			"OK" if crossed and first.selected == value else "FALHA"])
		await create_timer(0.3).timeout
		await _snap("room_2e_pad_direita")
	# Torneio de quatro pistas
	await net.request("room_settings", {"tournament": ["suzuka", "monaco", "rainbow_raceway", "monza"]})
	# Cada pista com o seu horário, ambiente e clima (na Rainbow Raceway não chove)
	await net.request("room_settings", {"tournament_mood": {"index": 0, "time_of_day": 2, "weather": 1}})
	await net.request("room_settings", {"tournament_mood": {"index": 1, "time_of_day": 1, "biome": 1}})
	await net.request("room_settings", {"tournament_mood": {"index": 3, "biome": 2, "weather": 1}})
	await create_timer(1.5).timeout
	await _snap("room_3_tournament")
	PAD.active = false
	PAD.events().changed.emit()
	await _frames(10)
	await _snap("room_4_tournament_mouse")
	# Visto por quem não é o anfitrião: uma sala de torneio de outro jogador
	await net.request("room_leave", {})
	await bots[0].request("room_leave", {})
	var other: Dictionary = await bots[0].request("room_create", {"kind": "custom", "name": "Torneio do Bruno"})
	await bots[0].request("room_settings", {"laps": 5, "track": "monza", "tournament": ["monza", "las_vegas", "sky_aerobase"]})
	await bots[0].request("room_settings", {"tournament_mood": {"index": 0, "weather": 1}})
	await bots[0].request("room_settings", {"tournament_mood": {"index": 1, "time_of_day": 2}})
	await bots[0].request("room_settings", {"tournament_mood": {"index": 2, "time_of_day": 1, "biome": 3}})
	await net.request("room_join", {"id": other.get("room", "")})
	await create_timer(1.5).timeout
	await _snap("room_4b_tournament_guest")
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
	await create_timer(0.6).timeout
	await _snap("room_8_solo_pad")
	ui.show_screen("split")
	await create_timer(0.6).timeout
	await _snap("room_8b_split_pad")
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
	for shot: Array in [[1, "manual_2_controles"], [2, "manual_3_pneus"], [4, "manual_3b_boxes"], [6, "manual_4_multiplayer"]]:
		manual.call("open", shot[0])
		await _frames(10)
		await _snap(shot[1])
	# O capítulo dos pneus rolado até a chuva e os pneus do torneio
	manual.call("open", 2)
	await _frames(6)
	for sc in manual.find_children("*", "ScrollContainer", true, false):
		(sc as ScrollContainer).scroll_vertical = 420
	await _frames(6)
	await _snap("manual_3c_pneus_chuva")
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
	# Pneus que restam a cada jogador (os bots não têm estoque) e como será a próxima pista
	var stocks := {me: [1, 4, 2], "a1": [2, 2, 3], "a2": [0, 3, 4], "a3": [3, 3, 1], "a4": [2, 0, 4]}
	for row: Dictionary in rows:
		if stocks.has(row["key"]):
			row["tyres"] = stocks[row["key"]]
	var screen := TOURNAMENT_SCREEN.new()
	screen.name = "TournamentScreen"
	screen.data = {"round": 2, "total": 4, "track": "monaco", "next": "monza", "rows": rows, "final": false, "wait": 0.0, "in": 24.0,
		"next_mood": {"time_of_day": 2, "biome": 1, "weather": 1, "rain": true}}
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
