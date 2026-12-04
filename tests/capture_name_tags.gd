extends SceneTree
## Captura o nome dos outros jogadores acima do carro (com janela):
##   godot --path . -s res://tests/capture_name_tags.gd -- <pasta> [horário] [prefixo] --offline
## Larga uma corrida em Monza em que os bots do grid fazem de jogadores em rede (nome acima do
## carro a menos de 2 s) e salva a largada e a primeira freada. horário: 0 dia, 2 noite.

var out_dir := "user://captures"
var prefix := "nomes"
var scene: Node3D
var manager: RaceManager


func _initialize() -> void:
	var args := Array(OS.get_cmdline_user_args()).filter(func(a: String) -> bool: return not a.begins_with("--"))
	if args.size() > 0:
		out_dir = args[0]
	RaceSettings.time_of_day = int(args[1]) if args.size() > 1 and str(args[1]).is_valid_int() else 0
	if args.size() > 2:
		prefix = args[2]
	DirAccess.make_dir_recursive_absolute(out_dir)
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, true)
	DisplayServer.window_set_position(Vector2i(0, 0))
	DisplayServer.window_set_size(Vector2i(1600, 900))
	var net := root.get_node_or_null("Net")
	if net:
		net.account_file = "user://test_name_tags_account.cfg"
		net.server_host = "127.0.0.1"
		net.server_port = 9
	var profile := root.get_node_or_null("Profile") as PlayerProfile
	if profile:
		PlayerProfile.save_path = "user://test_name_tags_profile.cfg"
		profile.reset_profile()
	RaceSettings.mode = RaceSettings.Mode.RACE
	RaceSettings.laps = 5
	RaceSettings.opponents = 7
	RaceSettings.difficulty = 1
	RaceSettings.grid = RaceSettings.Grid.BACK
	RaceSettings.skip_menu = true
	RaceSettings.track = "monza"
	scene = (load("res://scenes/tracks/monza.tscn") as PackedScene).instantiate()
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
	while manager.state != RaceManager.State.RACING:
		await process_frame
	var pe := manager.player_entry
	pe.car.player_controlled = false
	var bot := BotDriver.new()
	pe.car.add_child(bot)
	bot.setup(pe.car, manager.track, manager.line, manager._profile(BotDriver.Difficulty.MEDIUM), BotDriver.Difficulty.MEDIUM, pe, manager)
	pe.bot = bot
	bot.released = true
	var names := ["Aline", "Bruno_77", "Carol", "Dudu", "ÉricaGP", "Fábio", "Gi"]
	var k := 0
	for e in manager.entries:
		if e != pe:
			e.net_id = "fake%d" % k
			e.name = names[k % names.size()]
			k += 1
	await create_timer(3.0).timeout
	await _shot("%s_largada.png" % prefix)
	await create_timer(6.0).timeout
	await _shot("%s_reta.png" % prefix)
	await create_timer(5.0).timeout
	await _shot("%s_freada.png" % prefix)
	quit()
