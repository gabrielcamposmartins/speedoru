extends SceneTree
## Captura o engenheiro no rádio (com janela):
##   godot --path . -s res://tests/capture_engineer.gd -- <pasta de saída> [id do engenheiro] --offline
## Larga uma corrida em Monza e captura o painel do rádio no grid, na largada e numa batida, com a
## expressão de cada fala, e depois a aba ENGENHEIRO das configurações. Não grava as configurações.

const ENGINEER := preload("res://scripts/race/race_engineer.gd")

var out_dir := "user://captures"
var who := "kaede"


func _initialize() -> void:
	var args := Array(OS.get_cmdline_user_args()).filter(func(a: String) -> bool: return not a.begins_with("--"))
	if args.size() > 0:
		out_dir = args[0]
	if args.size() > 1:
		who = args[1]
	DirAccess.make_dir_recursive_absolute(out_dir)
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, true)
	DisplayServer.window_set_position(Vector2i(0, 0))
	DisplayServer.window_set_size(Vector2i(1600, 900))
	_run.call_deferred()


func _snap(name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out_dir, name])
	print("salvo ", name)


func _run() -> void:
	for item: Dictionary in ENGINEER.engineers():
		ENGINEER.set_mode(str(item["id"]), ENGINEER.Mode.BOTH if str(item["id"]) == who else ENGINEER.Mode.OFF, false)
	RaceSettings.mode = RaceSettings.Mode.RACE
	RaceSettings.opponents = 5
	RaceSettings.laps = 3
	RaceSettings.skip_menu = true
	RaceSettings.track = "monza"
	var scene := (load("res://scenes/tracks/monza.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	current_scene = scene
	var manager := scene.get_node("RaceManager") as RaceManager
	var t := 0.0
	while manager.state != RaceManager.State.GRID and t < 90.0:
		await create_timer(0.2).timeout
		t += 0.2
	var eng: Node = manager.hud.engineer
	print("engenheiro: ", eng.data.get("id", "?") if eng else "nenhum")
	await create_timer(3.0).timeout
	await _snap("eng_%s_1_grid" % who)
	t = 0.0
	while manager.state != RaceManager.State.RACING and t < 60.0:
		await create_timer(0.2).timeout
		t += 0.2
	await create_timer(1.5).timeout
	await _snap("eng_%s_2_largada" % who)
	# Uma batida forte e uma boa notícia (fora do intervalo, para a captura)
	eng._collision_wait = 0.0
	eng.say("crash_heavy")
	await create_timer(1.5).timeout
	await _snap("eng_%s_3_batida" % who)
	eng._speak_left = 0.01
	await create_timer(0.3).timeout
	eng._cooldown = 0.0
	eng.say("took_lead")
	await create_timer(1.5).timeout
	await _snap("eng_%s_4_lideranca" % who)
	print("falas: ", ", ".join(eng.said))
	# Configurações › Engenheiro
	var settings := root.get_node("Settings") as GameSettings
	for item: Dictionary in ENGINEER.engineers():
		ENGINEER.set_mode(str(item["id"]), ENGINEER.Mode.BOTH, false)
	settings.open_menu()
	await create_timer(0.5).timeout
	for menu in settings.find_children("*", "SettingsMenu", true, false):
		(menu as SettingsMenu)._show_tab(6)
	await create_timer(0.5).timeout
	await _snap("eng_5_configuracoes")
	quit()
