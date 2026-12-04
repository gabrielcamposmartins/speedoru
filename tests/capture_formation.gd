extends SceneTree
## Capturas da volta de aquecimento (com janela):
##   godot --path . -s res://tests/capture_formation.gd -- <pasta> --offline
## Monza, 5 bots, o jogador no meio do grid pilotado por um bot. Salva aquecimento_fila.png (a fila
## andando), aquecimento_meio.png e aquecimento_vaga.png (chegando às vagas).

var out_dir := "user://captures"
var scene: Node3D
var manager: RaceManager


func _initialize() -> void:
	var args := Array(OS.get_cmdline_user_args()).filter(func(a: String) -> bool: return not a.begins_with("--"))
	if args.size() > 0:
		out_dir = args[0]
	DirAccess.make_dir_recursive_absolute(out_dir)
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, true)
	DisplayServer.window_set_position(Vector2i(0, 0))
	DisplayServer.window_set_size(Vector2i(1600, 900))
	RaceSettings.mode = RaceSettings.Mode.RACE
	RaceSettings.laps = 5
	RaceSettings.opponents = 5
	RaceSettings.difficulty = 1
	RaceSettings.quali_laps = 0
	RaceSettings.track = "monza"
	RaceSettings.grid = RaceSettings.Grid.MIDDLE
	RaceSettings.local_players = 1
	RaceSettings.skip_menu = true
	RaceSettings.force_rain = 0
	RaceSettings.formation_lap = true
	var profile := root.get_node_or_null("Profile") as PlayerProfile
	if profile:
		PlayerProfile.save_path = "user://test_capture_formation_profile.cfg"
		profile.reset_profile()
	var settings := root.get_node_or_null("Settings") as GameSettings
	if settings and settings.values.has("gameplay"):
		settings.values["gameplay"]["race_intro"] = false
	scene = (load(RaceSettings.track_scene(RaceSettings.track)) as PackedScene).instantiate()
	root.add_child(scene)
	manager = scene.get_node("RaceManager")
	_run.call_deferred()


func _shot(file: String) -> void:
	for k in 3:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png(out_dir.path_join(file))
	print("salvo ", file)


func _run() -> void:
	while manager.state != RaceManager.State.FORMATION or manager.player_entry == null or LoadingScreen.is_loading():
		await process_frame
	var pe := manager.player_entry
	var bot := BotDriver.new()
	pe.car.player_controlled = false
	pe.car.add_child(bot)
	bot.setup(pe.car, manager.track, manager.line, manager._profile(BotDriver.Difficulty.HARD), BotDriver.Difficulty.HARD, pe, manager)
	bot.released = true
	await create_timer(7.0).timeout
	await _shot("aquecimento_fila.png")
	await create_timer(12.0).timeout
	await _shot("aquecimento_meio.png")
	while manager.state == RaceManager.State.FORMATION and manager.formation and float(manager.formation.call("distance_left", pe)) > 14.0:
		await process_frame
	await _shot("aquecimento_vaga.png")
	RaceSettings.formation_lap = false
	RaceSettings.force_rain = -1
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://test_capture_formation_profile.cfg"))
	quit()
