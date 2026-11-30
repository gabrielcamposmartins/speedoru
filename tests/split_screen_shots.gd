extends SceneTree
## Capturas da tela dividida para conferência visual (com janela, não entra na bateria de testes):
##   godot --path . -s res://tests/split_screen_shots.gd -- <pasta de saída> [pista] [horário] --offline
## Abre uma corrida em tela dividida, põe um bot para pilotar cada jogador e salva a tela no grid,
## alguns segundos depois da largada (cada metade com o seu carro) e com o jogo pausado (a primeira
## metade ocupa a tela).

const PROFILE := "user://test_split_shots_profile.cfg"
const ACCOUNT := "user://test_split_shots_account.cfg"

var scene: Node
var out_dir := ""


func _initialize() -> void:
	var net := root.get_node_or_null("Net")
	if net:
		net.account_file = ACCOUNT
		net.server_host = "127.0.0.1"
		net.server_port = 9
	var args := Array(OS.get_cmdline_user_args()).filter(func(a: String) -> bool: return not a.begins_with("--"))
	out_dir = args[0] if args.size() > 0 else OS.get_user_data_dir()
	RaceSettings.track = RaceSettings.valid_track(args[1]) if args.size() > 1 else "monza"
	RaceSettings.time_of_day = int(args[2]) if args.size() > 2 and str(args[2]).is_valid_int() else 0
	RaceSettings.mode = RaceSettings.Mode.RACE
	RaceSettings.laps = 3
	RaceSettings.opponents = 5
	RaceSettings.difficulty = 1
	RaceSettings.grid = RaceSettings.Grid.MIDDLE
	RaceSettings.quali_laps = 0
	RaceSettings.local_players = 2
	RaceSettings.local_devices = [0, 2]
	RaceSettings.skip_menu = true
	var profile := root.get_node_or_null("Profile") as PlayerProfile
	if profile:
		PlayerProfile.save_path = PROFILE
		profile.reset_profile()
	scene = (load(RaceSettings.race_scene()) as PackedScene).instantiate()
	root.add_child(scene)
	current_scene = scene
	_run.call_deferred()


func _shot(shot_name: String) -> void:
	for k in 6:
		await process_frame
	root.get_viewport().get_texture().get_image().save_png(out_dir.path_join("split_%s.png" % shot_name))
	print("captura: ", shot_name)


func _run() -> void:
	var manager := scene.get("manager") as RaceManager
	while manager.local_entries.size() < 2 or (scene.get("cameras") as Array).size() < 2:
		await process_frame
	for e in manager.local_entries:
		e.car.get_node("LocalInput").free()
		var bot := BotDriver.new()
		e.car.add_child(bot)
		bot.setup(e.car, manager.track, manager.line, manager._profile(BotDriver.Difficulty.MEDIUM), BotDriver.Difficulty.MEDIUM, e, manager)
		bot.pit_lap = 99
		e.bot = bot
	while LoadingScreen.is_loading():
		await process_frame
	await create_timer(1.5).timeout
	await _shot("grid")
	while manager.state != RaceManager.State.RACING:
		await process_frame
	for e in manager.local_entries:
		e.bot.released = true
	await create_timer(9.0).timeout
	await _shot("corrida")
	print("fps em tela dividida: %d" % Engine.get_frames_per_second())
	# Câmera do piloto no jogador 2 (retrovisores) e mais um pouco de corrida
	var cameras: Array = scene.get("cameras")
	(cameras[1] as RaceCamera).set_mode(RaceCamera.Mode.DRIVER)
	await create_timer(6.0).timeout
	await _shot("cameras")
	# Pausa pela ação (como o Esc): tem de chegar no HUD que está dentro da primeira metade
	for pressed: bool in [true, false]:
		var ev := InputEventAction.new()
		ev.action = "pause"
		ev.pressed = pressed
		Input.parse_input_event(ev)
		await process_frame
	await _shot("pausa")
	print("pausa pela ação: %s (menu de pausa: %s)" % [paused, manager.hud.pause_menu != null])
	paused = false
	for f: String in [PROFILE, ACCOUNT]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(f))
	quit()
