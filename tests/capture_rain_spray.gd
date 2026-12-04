extends SceneTree
## Captura a chuva com os carros andando (com janela): o spray atrás dos carros, os riscos da chuva
## e o chão molhado, numa corrida com bots (o carro do jogador também é levado por um bot).
##   godot --path . -s res://tests/capture_rain_spray.gd -- <pasta> [horário 0/1/2] [telas 1/2] [pista] --offline
## Salva chuva_spray_<horário>_1.png … _3.png (ou chuva_spray_dividida_….png com duas telas).

var out_dir := "user://captures"
var scene: Node
var manager: RaceManager
var _split := false
var _tag := "0"


func _initialize() -> void:
	var args := Array(OS.get_cmdline_user_args()).filter(func(a: String) -> bool: return not a.begins_with("--"))
	if args.size() > 0:
		out_dir = args[0]
	RaceSettings.time_of_day = int(args[1]) if args.size() > 1 else 0
	_split = args.size() > 2 and str(args[2]) == "2"
	_tag = ("dividida_" if _split else "") + ["dia", "entardecer", "noite"][clampi(RaceSettings.time_of_day, 0, 2)]
	DirAccess.make_dir_recursive_absolute(out_dir)
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, true)
	DisplayServer.window_set_position(Vector2i(0, 0))
	DisplayServer.window_set_size(Vector2i(1600, 900))
	var net := root.get_node_or_null("Net")
	if net:
		net.account_file = "user://test_rain_spray_account.cfg"
	var profile := root.get_node_or_null("Profile") as PlayerProfile
	if profile:
		PlayerProfile.save_path = "user://test_rain_spray_profile.cfg"
		profile.reset_profile()
	RaceSettings.mode = RaceSettings.Mode.RACE
	RaceSettings.laps = 3
	RaceSettings.opponents = 7
	RaceSettings.difficulty = 1
	RaceSettings.quali_laps = 0
	RaceSettings.grid = RaceSettings.Grid.BACK
	RaceSettings.local_players = 2 if _split else 1
	RaceSettings.skip_menu = true
	RaceSettings.force_rain = 1
	RaceSettings.tyre_stock = []
	RaceSettings.track = RaceSettings.valid_track(args[3]) if args.size() > 3 else "monza"
	scene = (load(RaceSettings.race_scene()) as PackedScene).instantiate()
	root.add_child(scene)
	current_scene = scene
	_run.call_deferred()


func _shot(k: int) -> void:
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png(out_dir.path_join("chuva_spray_%s_%d.png" % [_tag, k]))
	print("salvo chuva_spray_%s_%d" % [_tag, k])


func _run() -> void:
	var settings := root.get_node_or_null("Settings") as GameSettings
	var intro: Variant = null
	if settings and settings.values.has("gameplay"):
		intro = settings.values["gameplay"].get("race_intro", true)
		settings.values["gameplay"]["race_intro"] = false
	while manager == null:
		manager = scene.get("manager") as RaceManager if _split else scene.get_node("RaceManager") as RaceManager
		await process_frame
	while manager.state != RaceManager.State.GRID or manager.player_entry == null or LoadingScreen.is_loading() \
			or (_split and manager.local_entries.size() < 2):
		await process_frame
	# Os carros dos jogadores andam sozinhos
	var mine: Array = manager.local_entries if _split else [manager.player_entry]
	var drivers := []
	for e: RaceEntry in mine:
		var bot := BotDriver.new()
		e.car.player_controlled = false
		e.car.add_child(bot)
		bot.setup(e.car, manager.track, manager.line, manager._profile(BotDriver.Difficulty.MEDIUM), BotDriver.Difficulty.MEDIUM, e, manager)
		e.bot = bot
		drivers.append(bot)
	while manager.state != RaceManager.State.RACING:
		await process_frame
	for bot: BotDriver in drivers:
		bot.released = true
	print("chuva: %s · spray nos carros: %d" % [manager.rain, root.find_children("Spray", "CPUParticles3D", true, false).size()])
	var k := 0
	for wait: float in [5.0, 4.0, 6.0]:
		await create_timer(wait).timeout
		k += 1
		var on := 0
		for p in root.find_children("Spray", "CPUParticles3D", true, false):
			on += 1 if (p as CPUParticles3D).emitting else 0
		print("t=%.0f s: %.0f km/h, %d carros soltando spray" % [manager.race_time, manager.player_entry.car.speed_kmh, on])
		await _shot(k)
	if settings and intro != null:
		settings.values["gameplay"]["race_intro"] = intro
	RaceSettings.force_rain = -1
	for path in ["user://test_rain_spray_profile.cfg", "user://test_rain_spray_account.cfg"]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	quit()
