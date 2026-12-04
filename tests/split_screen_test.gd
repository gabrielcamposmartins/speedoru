extends SceneTree
## Teste da tela dividida (dois jogadores neste computador), sem janela:
##   godot --headless --path . -s res://tests/split_screen_test.gd -- [pista]
## Carrega a cena da tela dividida e confere: as duas metades com o mesmo mundo, a pista dentro da
## primeira, os dois jogadores locais lado a lado no grid (carros sem ler o mapa de ações, cada um
## com o seu LocalInput), a câmera e o HUD do segundo jogador na segunda metade, os contornos em
## camadas separadas, os comandos por dispositivo (teclado WASD só no jogador 1; controle 2 só no
## jogador 2: acelerador, direção, marcha e câmera; o controle 1 não mexe em ninguém) e, numa corrida
## de uma volta com os dois carros pilotados por bots, que a corrida só acaba quando os dois
## jogadores chegam, que o prêmio é pago uma vez e que no fim a primeira metade ocupa a tela.

const PROFILE := "user://test_split_profile.cfg"
const ACCOUNT := "user://test_split_account.cfg"

var scene: Node
var manager: RaceManager
var failures := 0


func _initialize() -> void:
	var args := Array(OS.get_cmdline_user_args()).filter(func(a: String) -> bool: return not a.begins_with("--"))
	var net := root.get_node_or_null("Net")
	if net:
		net.account_file = ACCOUNT
		net.server_host = "127.0.0.1"
		net.server_port = 9
	RaceSettings.mode = RaceSettings.Mode.RACE
	RaceSettings.track = RaceSettings.valid_track(args[0]) if args.size() > 0 else "monza"
	RaceSettings.laps = 1
	RaceSettings.opponents = 3
	RaceSettings.difficulty = 1
	RaceSettings.grid = RaceSettings.Grid.MIDDLE
	RaceSettings.quali_laps = 0
	RaceSettings.mandatory_pits = 0
	RaceSettings.local_players = 2
	RaceSettings.local_devices = [0, 3]
	RaceSettings.skip_menu = true
	# Tempo seco: sem isto a corrida tem 10% de chance de chuva e o teste muda de uma rodada para outra
	RaceSettings.force_rain = 0
	Engine.max_physics_steps_per_frame = 200
	var profile := root.get_node_or_null("Profile") as PlayerProfile
	if profile:
		PlayerProfile.save_path = PROFILE
		profile.reset_profile()
	_check(RaceSettings.race_scene() == RaceSettings.SPLIT_SCENE, "com dois jogadores locais a corrida abre na cena da tela dividida")
	scene = (load(RaceSettings.race_scene()) as PackedScene).instantiate()
	root.add_child(scene)
	current_scene = scene
	_run.call_deferred()


func _check(ok: bool, msg: String) -> void:
	print(("  OK   " if ok else "  FALHA ") + msg)
	if not ok:
		failures += 1


## Deixa os eventos simulados chegarem (são entregues uma vez por quadro) e roda `n` passos de física.
func _physics(n: int) -> void:
	await process_frame
	await process_frame
	for k in n:
		await physics_frame
	await process_frame


func _key(code: Key, pressed: bool) -> void:
	var ev := InputEventKey.new()
	ev.physical_keycode = code
	ev.keycode = code
	ev.pressed = pressed
	Input.parse_input_event(ev)


func _axis(device: int, axis: JoyAxis, value: float) -> void:
	var ev := InputEventJoypadMotion.new()
	ev.device = device
	ev.axis = axis
	ev.axis_value = value
	Input.parse_input_event(ev)


func _button(device: int, button: JoyButton, pressed: bool) -> void:
	var ev := InputEventJoypadButton.new()
	ev.device = device
	ev.button_index = button
	ev.pressed = pressed
	Input.parse_input_event(ev)


func _run() -> void:
	manager = scene.get("manager") as RaceManager
	_check(manager != null and manager.split, "a pista roda dentro da tela dividida (RaceManager.split)")
	if manager == null:
		quit(1)
		return
	var waited := 0
	# (o estado vira GRID logo no começo da montagem: espera os jogadores locais e as câmeras)
	while (manager.local_entries.size() < 2 or (scene.get("cameras") as Array).size() < 2) and waited < 40000:
		await process_frame
		waited += 1
	await process_frame
	var views: Array = scene.get("views")
	var cameras: Array = scene.get("cameras")
	var locals := manager.local_entries
	_check(views.size() == 2 and (views[0] as SubViewport).find_world_3d() == (views[1] as SubViewport).find_world_3d(),
		"duas metades com o mesmo mundo 3D")
	_check((scene.get("track_scene") as Node).get_viewport() == views[0], "a cena da pista fica dentro da primeira metade")
	_check(locals.size() == 2 and locals[0] == manager.player_entry and locals[0].name == "Jogador 1" and locals[1].name == "Jogador 2",
		"dois jogadores locais: Jogador 1 (o do perfil) e Jogador 2")
	if locals.size() < 2 or cameras.size() < 2:
		print("Falhas: %d" % (failures + 1))
		quit(1)
		return
	var car1 := locals[0].car
	var car2 := locals[1].car
	_check(manager.entries.size() == RaceSettings.opponents + 2, "grid com os dois jogadores e %d bots (%d carros)" % [RaceSettings.opponents, manager.entries.size()])
	_check(absi(locals[0].grid_slot - locals[1].grid_slot) == 1 and locals[0].garage != locals[1].garage,
		"os dois largam lado a lado (vagas %d e %d) e têm boxes diferentes" % [locals[0].grid_slot + 1, locals[1].grid_slot + 1])
	_check(not car1.player_controlled and not car2.player_controlled and car1.get_node_or_null("LocalInput") != null
		and car2.get_node_or_null("LocalInput") != null, "os dois carros recebem os comandos do LocalInput (sem ler o mapa de ações)")
	_check(car2.get_node_or_null("Onboard") != null and car2.config != null and car2.config.primary_color != car1.config.primary_color,
		"o carro do jogador 2 tem retrovisores e pintura própria")
	var cam1 := cameras[0] as RaceCamera
	var cam2 := cameras[1] as RaceCamera
	_check(cam1.target == car1 and cam2.target == car2 and cam2.get_viewport() == views[1] and cam1.get_viewport() == views[0]
		and cam2.current, "cada metade com a câmera do seu jogador")
	var out1 := cam1.get_node_or_null("Outline") as MeshInstance3D
	var out2 := cam2.get_node_or_null("Outline") as MeshInstance3D
	_check(out1 != null and out2 != null and out1.layers != out2.layers and cam1.cull_mask & out2.layers == 0 and cam2.cull_mask & out1.layers == 0
		and cam1.cull_mask & out1.layers != 0, "o contorno de cada câmera só aparece na metade dela")
	var hud2 := (views[1] as SubViewport).get_node_or_null("HUD") as RaceHud
	var race2 := (views[1] as SubViewport).get_node_or_null("RaceHud") as RaceModeHud
	_check(hud2 != null and hud2.car == car2 and race2 != null and race2.secondary and race2.my_entry() == locals[1]
		and manager.hud != null and manager.hud.my_entry() == locals[0], "HUD do jogador 2 na segunda metade, cada um mostrando o seu jogador")
	# Comandos por dispositivo: teclado WASD = jogador 1; controle 2 (dispositivo 1) = jogador 2
	_key(KEY_W, true)
	_key(KEY_A, true)
	await _physics(4)
	_check(car1.throttle_input > 0.9 and car1.steer_input > 0.9 and car2.throttle_input < 0.05 and absf(car2.steer_input) < 0.05,
		"W e A aceleram e viram só o carro do jogador 1")
	_key(KEY_W, false)
	_key(KEY_A, false)
	_key(KEY_UP, true)
	await _physics(4)
	_check(car1.throttle_input < 0.05 and car2.throttle_input < 0.05, "as setas não mexem em ninguém (nenhum jogador está com elas)")
	_key(KEY_UP, false)
	_axis(1, JOY_AXIS_TRIGGER_RIGHT, 1.0)
	_axis(1, JOY_AXIS_LEFT_X, 1.0)
	await _physics(4)
	_check(car2.throttle_input > 0.9 and car2.steer_input < -0.9 and car1.throttle_input < 0.05,
		"gatilho e analógico do controle 2 aceleram e viram só o carro do jogador 2")
	_axis(1, JOY_AXIS_TRIGGER_RIGHT, 0.0)
	_axis(1, JOY_AXIS_LEFT_X, 0.0)
	_axis(0, JOY_AXIS_TRIGGER_RIGHT, 1.0)
	await _physics(4)
	_check(car1.throttle_input < 0.05 and car2.throttle_input < 0.05, "o controle 1 não mexe em ninguém (nenhum jogador está com ele)")
	_axis(0, JOY_AXIS_TRIGGER_RIGHT, 0.0)
	var mode1 := cam1.mode
	var mode2 := cam2.mode
	var auto2 := car2.automatic
	# No grid o seletor de pneus está aberto: o analógico direito do controle para o lado passa
	# para o próximo pneu daquele jogador (as câmeras ficam); o teclado tem as teclas dos cartões
	var tyre1 := car1.config.tyre_compound
	var tyre2 := car2.config.tyre_compound
	_axis(1, JOY_AXIS_RIGHT_X, 1.0)
	_button(1, JOY_BUTTON_X, true)
	await _physics(4)
	_axis(1, JOY_AXIS_RIGHT_X, 0.0)
	_button(1, JOY_BUTTON_X, false)
	await _physics(2)
	_check(car2.config.tyre_compound != tyre2 and car1.config.tyre_compound == tyre1 and cam2.mode == mode2 and cam1.mode == mode1,
		"no grid, o analógico direito do controle 2 passa para o próximo pneu só do jogador 2 (as câmeras ficam)")
	_check(car2.automatic != auto2, "X do controle 2 troca o câmbio do jogador 2")
	# O botão da câmera do controle troca a câmera daquele jogador, mesmo com o seletor aberto
	var tyre2_now := car2.config.tyre_compound
	_button(1, JOY_BUTTON_Y, true)
	await _physics(4)
	_button(1, JOY_BUTTON_Y, false)
	await _physics(2)
	_check(cam2.mode != mode2 and cam1.mode == mode1 and car2.config.tyre_compound == tyre2_now,
		"Y do controle 2 troca a câmera só do jogador 2 (o pneu fica)")
	_key(KEY_C, true)
	await _physics(4)
	_key(KEY_C, false)
	await _physics(2)
	_check(cam1.mode != mode1, "C troca a câmera do jogador 1")
	car2.automatic = true
	# Corrida de uma volta com os dois carros pilotados por bots (no lugar dos controles)
	var bots: Array[BotDriver] = []
	for e in locals:
		e.car.get_node("LocalInput").free()
		var bot := BotDriver.new()
		e.car.add_child(bot)
		bot.setup(e.car, manager.track, manager.line, manager._profile(BotDriver.Difficulty.HARD), BotDriver.Difficulty.HARD, e, manager)
		bot.pit_lap = 99
		e.bot = bot
		bots.append(bot)
	while manager.state != RaceManager.State.RACING:
		await process_frame
	for bot in bots:
		bot.released = true
	Engine.physics_ticks_per_second = 240
	Engine.time_scale = 2.0
	var early_end := false
	var one_done_seen := false
	var limit := 400.0
	while manager.state == RaceManager.State.RACING and manager.race_time < limit:
		await process_frame
		var done := 0
		for e in locals:
			done += 1 if e.finished else 0
		if done == 1:
			one_done_seen = true
	early_end = manager.state == RaceManager.State.FINISHED and not (locals[0].finished and locals[1].finished)
	Engine.time_scale = 1.0
	Engine.physics_ticks_per_second = 120
	print("  corrida: %.1f s · J1 %s · J2 %s · viu um só chegado: %s" % [manager.race_time, "chegou" if locals[0].finished else "não chegou",
		"chegou" if locals[1].finished else "não chegou", one_done_seen])
	_check(manager.state == RaceManager.State.FINISHED and locals[0].finished and locals[1].finished and not early_end,
		"a corrida só termina quando os dois jogadores chegam")
	var names := manager.final_classification().map(func(e: RaceEntry) -> String: return e.name)
	_check(names.has("Jogador 1") and names.has("Jogador 2") and names.size() == manager.entries.size(), "os dois aparecem na classificação final")
	_check(manager.player_reward >= 0, "prêmio do perfil pago uma vez, pela corrida do jogador 1 (%d)" % manager.player_reward)
	for k in 3:
		await process_frame
	var boxes: Array = scene.get("boxes")
	_check(not (boxes[1] as Control).visible and (boxes[0] as Control).visible and (views[0] as SubViewport).size.y > (views[1] as SubViewport).size.y,
		"no fim a primeira metade ocupa a tela inteira (resultado e pódio)")
	for f: String in [PROFILE, ACCOUNT]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(f))
	print("Falhas: %d" % failures)
	quit(1 if failures > 0 else 0)
