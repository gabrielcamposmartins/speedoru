extends SceneTree
## Captura o seletor de pneus do HUD (com janela), no grid e nos boxes:
##   godot --path . -s res://tests/capture_tyre_selector.gd -- <pasta> [clima] [estoque] [prefixo] [telas] --offline
## clima: 0 seco, 1 chuva. estoque: "-" (sem limite) ou os jogos que restam de macio, médio e duro,
## por exemplo "2,0,1" (como num torneio). telas: 1 (padrão) ou 2 (tela dividida).
## Salva <prefixo>_grid.png, _troca.png (no meio da animação), _negado.png (composto esgotado),
## _largada.png e _box.png.

var out_dir := "user://captures"
var prefix := "pneus"
var scene: Node
var manager: RaceManager
var _intro: Variant
var _split := false


func _initialize() -> void:
	var args := Array(OS.get_cmdline_user_args()).filter(func(a: String) -> bool: return not a.begins_with("--"))
	if args.size() > 0:
		out_dir = args[0]
	RaceSettings.force_rain = 1 if args.size() > 1 and str(args[1]) == "1" else 0
	RaceSettings.tyre_stock = []
	if args.size() > 2 and str(args[2]).contains(","):
		for part in str(args[2]).split(","):
			RaceSettings.tyre_stock.append(int(part))
	if args.size() > 3:
		prefix = args[3]
	var split: bool = args.size() > 4 and str(args[4]) == "2"
	DirAccess.make_dir_recursive_absolute(out_dir)
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, true)
	DisplayServer.window_set_position(Vector2i(0, 0))
	DisplayServer.window_set_size(Vector2i(1600, 900))
	var net := root.get_node_or_null("Net")
	if net:
		net.account_file = "user://test_tyre_selector_account.cfg"
		net.server_host = "127.0.0.1"
		net.server_port = 9
	var profile := root.get_node_or_null("Profile") as PlayerProfile
	if profile:
		PlayerProfile.save_path = "user://test_tyre_selector_profile.cfg"
		profile.reset_profile()
	RaceSettings.mode = RaceSettings.Mode.RACE
	RaceSettings.laps = 5
	RaceSettings.opponents = 5
	RaceSettings.difficulty = 1
	RaceSettings.quali_laps = 0
	RaceSettings.grid = RaceSettings.Grid.MIDDLE
	RaceSettings.local_players = 2 if split else 1
	RaceSettings.skip_menu = true
	RaceSettings.track = "monza"
	scene = (load(RaceSettings.race_scene()) as PackedScene).instantiate()
	root.add_child(scene)
	current_scene = scene
	_split = split
	_run.call_deferred()


func _shot(file: String, frames := 3) -> void:
	for k in frames:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png(out_dir.path_join("%s_%s.png" % [prefix, file]))
	print("salvo ", file)


func _run() -> void:
	# Sem a apresentação dos carros (o HUD fica escondido durante ela)
	var settings := root.get_node_or_null("Settings") as GameSettings
	if settings and settings.values.has("gameplay"):
		_intro = settings.values["gameplay"].get("race_intro", true)
		settings.values["gameplay"]["race_intro"] = false
	# (na tela dividida a cena da pista fica dentro de um SubViewport e o RaceManager chega depois)
	while manager == null:
		manager = scene.get("manager") as RaceManager if _split else scene.get_node("RaceManager") as RaceManager
		await process_frame
	while manager.state != RaceManager.State.GRID or manager.player_entry == null or LoadingScreen.is_loading() \
			or (_split and manager.local_entries.size() < 2):
		await process_frame
	var pe := manager.player_entry
	await _shot("grid", 50)
	# Troca de composto: a captura pega o cartão no meio da animação
	var other: int = CarConfig.TyreCompound.MEDIUM if manager.selected_compound(pe) != CarConfig.TyreCompound.MEDIUM else CarConfig.TyreCompound.HARD
	for c: int in [other, CarConfig.TyreCompound.HARD, CarConfig.TyreCompound.SOFT]:
		if manager.choose_compound(pe, c):
			break
	await _shot("troca", 5)
	# Composto esgotado (se houver): o cartão treme
	for c in 3:
		if not manager.TyreStock.can_use(pe.tyre_stock, c):
			manager.choose_compound(pe, c)
			await _shot("negado", 5)
			break
	if manager.split and manager.local_entries.size() > 1:
		manager.choose_compound(manager.local_entries[1], CarConfig.TyreCompound.SOFT)
		await _shot("dividida", 20)
	while manager.state != RaceManager.State.RACING:
		await process_frame
	await _shot("largada", 8)
	# Boxes: o mesmo seletor com o pneu do pit stop
	manager.teleport_to_box(pe)
	await _shot("box", 70)
	manager.choose_compound(pe, CarConfig.TyreCompound.WET)
	await _shot("box_chuva", 30)
	if settings and _intro != null:
		settings.values["gameplay"]["race_intro"] = _intro
	for path in ["user://test_tyre_selector_profile.cfg", "user://test_tyre_selector_account.cfg"]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	quit()
