extends SceneTree
## Capturas do HUD novo (precisa de janela):
##   godot --path . -s res://tests/capture_hud_alerts.gd -- <pasta> --offline
## A plaqueta e a faixa do DRS (disponível e aberto), o medidor de temperatura dos pneus com as
## cinco cores, o nome dos outros jogadores acima do carro (os bots do grid fazem de jogadores em
## rede) e o rastro arco-íris translúcido.

var out_dir := "user://captures"
var scene: Node3D
var manager: RaceManager


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if not arg.begins_with("--"):
			out_dir = arg
	DirAccess.make_dir_recursive_absolute(out_dir)
	# (pelo SSH a tela da sessão é pequena: janela sem borda no tamanho da captura)
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, true)
	DisplayServer.window_set_position(Vector2i(0, 0))
	DisplayServer.window_set_size(Vector2i(1600, 900))
	var profile := root.get_node_or_null("Profile") as PlayerProfile
	if profile:
		PlayerProfile.save_path = "user://test_hud_alerts_profile.cfg"
		profile.reset_profile()
	RaceSettings.mode = RaceSettings.Mode.RACE
	RaceSettings.laps = 5
	RaceSettings.opponents = 7
	RaceSettings.difficulty = 1
	RaceSettings.grid = RaceSettings.Grid.MIDDLE
	RaceSettings.skip_menu = true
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


func _frames(n: int) -> void:
	for k in n:
		await process_frame


func _run() -> void:
	while manager.state != RaceManager.State.RACING:
		await process_frame
	var pe := manager.player_entry
	pe.car.player_controlled = false
	pe.car.config.trail = "rainbow"
	var bot := BotDriver.new()
	pe.car.add_child(bot)
	bot.setup(pe.car, manager.track, manager.line, manager._profile(BotDriver.Difficulty.MEDIUM), BotDriver.Difficulty.MEDIUM, pe, manager)
	pe.bot = bot
	bot.released = true
	# Os bots fazem de outros jogadores em rede (nome acima do carro a menos de 2 s)
	var names := ["Aline", "Bruno_77", "Carol", "Dudu", "ÉricaGP", "Fábio", "Gi"]
	var k := 0
	for e in manager.entries:
		if e != pe:
			e.net_id = "fake%d" % k
			e.name = names[k % names.size()]
			k += 1
	await create_timer(4.0).timeout
	await _shot("hud_nomes_largada.png")
	await create_timer(5.0).timeout
	var hud := scene.get_node("HUD") as RaceHud
	hud.cluster.drs_cue()
	hud.cluster.drs_ready = true
	await create_timer(0.5).timeout
	await _shot("hud_drs_disponivel.png")
	pe.car.drs_requested = true
	await create_timer(0.45).timeout
	await _shot("hud_drs_aberto.png")
	pe.car.drs_requested = false
	# Medidor de temperatura: uma cor em cada pneu (gelado, frio, ideal, superaquecido)
	for i in 30:
		pe.car.tire_temp = PackedFloat32Array([52.0, 78.0, 101.0, 140.0])
		pe.car.tire_wear = PackedFloat32Array([0.12, 0.35, 0.58, 0.81])
		await process_frame
	await _shot("hud_pneus_temperatura.png")
	for i in 30:
		pe.car.tire_temp = PackedFloat32Array([96.0, 99.0, 120.0, 108.0])
		await process_frame
	await _shot("hud_pneus_quente.png")
	await create_timer(6.0).timeout
	await _shot("hud_rastro_arco_iris.png")
	var cam := scene.get_node("RaceCamera") as RaceCamera
	cam.set_mode(RaceCamera.Mode.CHASE_FAR)
	await create_timer(1.5).timeout
	await _shot("hud_rastro_arco_iris_longe.png")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PlayerProfile.save_path))
	quit()
