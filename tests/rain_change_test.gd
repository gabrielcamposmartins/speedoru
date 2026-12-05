extends SceneTree
## Chuva que começa e para no meio da corrida (sem janela), com o carro do jogador pilotado por um
## bot:
##   godot --headless --path . -s res://tests/rain_change_test.gd -- [voltas] [adversários] [pista]
## O plano é fixado pelo teste (RaceSettings.rain_plan): a chuva começa aos 17% do percurso e para
## aos 55%. Confere que:
## * a corrida larga seca (pneus de seco, pista seca, céu do horário), com o aviso de previsão;
## * a chuva começa no ponto do plano: aviso, pneu de chuva marcado para o pit stop do jogador, a
##   chuva engrossa e a pista molha aos poucos, igual para todos os carros, céu e chão juntos;
## * os bots vão buscar o pneu de chuva (inclusive quem já tinha feito a parada dele) e o ritmo é
##   recalculado enquanto andam de pneu de seco na pista molhada;
## * a chuva para no ponto do plano: aviso, pneu de seco marcado, a pista seca aos poucos e os bots
##   voltam ao pneu de seco;
## * o estado que vai para os clientes (net_state "wx") acompanha e um cliente o aplica
##   (_net_weather);
## * todos terminam, sem abandonos nem um monte de batidas.

const TYRES := preload("res://scripts/car/tyre_model.gd")
const Weather := preload("res://scripts/race/weather.gd")
const WET := CarConfig.TyreCompound.WET
const PLAN := [0.17, 0.55]

var scene: Node3D
var manager: RaceManager
var failures := 0
var notices: Array = []
var crashes := 0
## Batidas com a aderência baixa (pneu errado para a pista): as que a mudança do tempo causa.
var weather_crashes := 0


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	RaceSettings.mode = RaceSettings.Mode.RACE
	RaceSettings.laps = int(args[0]) if args.size() > 0 and args[0].is_valid_int() else 6
	RaceSettings.opponents = int(args[1]) if args.size() > 1 and args[1].is_valid_int() else 4
	RaceSettings.difficulty = 3
	RaceSettings.quali_laps = 0
	RaceSettings.track = RaceSettings.valid_track(args[2]) if args.size() > 2 and not args[2].begins_with("--") else "monza"
	RaceSettings.grid = RaceSettings.Grid.MIDDLE
	RaceSettings.local_players = 1
	RaceSettings.skip_menu = true
	RaceSettings.weather = 0
	RaceSettings.force_rain = 1
	RaceSettings.rain_plan = PLAN
	RaceSettings.tyre_stock = []
	Engine.max_physics_steps_per_frame = 200
	var profile := root.get_node_or_null("Profile") as PlayerProfile
	if profile:
		PlayerProfile.save_path = "user://test_rain_change_profile.cfg"
		profile.reset_profile()
	scene = (load(RaceSettings.track_scene(RaceSettings.track)) as PackedScene).instantiate()
	root.add_child(scene)
	manager = scene.get_node("RaceManager")
	manager.infraction.connect(_on_notice)
	_run.call_deferred()


func _check(ok: bool, msg: String) -> void:
	print(("  OK   " if ok else "  FALHA ") + msg)
	if not ok:
		failures += 1


func _on_notice(e: RaceEntry, title: String, detail: String, penalty: bool) -> void:
	if e.is_player:
		notices.append(title)
	if title.contains("BATIDA"):
		crashes += 1
		if TYRES.car_grip(e.car) < 0.8:
			weather_crashes += 1
	if penalty or title.contains("BATIDA") or title.contains("CHOVER") or title.contains("CHUVA"):
		var at: Vector2 = manager.track.path.project(e.car.global_position)
		print("  [%6.1f s] %s %s: %s — %s (s=%.0f m, %.0f km/h, aderência %.2f, pista molhada %.2f)" % [manager.race_time, e.code,
			"PENALIDADE" if penalty else "aviso", title, detail, at.x, e.car.speed_kmh, TYRES.car_grip(e.car), manager.wet])


func _fraction() -> float:
	var lead := 0.0
	for e in manager.entries:
		lead = maxf(lead, e.progress)
	return lead / (manager.laps * manager.track.path.length)


func _on_wet() -> int:
	var n := 0
	for e in manager.entries:
		if e.car.config.tyre_compound == WET:
			n += 1
	return n


func _status() -> String:
	var line := "t=%5.0f s (%2.0f%%) chuva %.2f pista %.2f:" % [manager.race_time, _fraction() * 100.0, manager.rain_level, manager.wet]
	for e in manager.entries:
		line += " %s(v%d %s g%.2f%s)" % [e.code, e.crossings, str(CarConfig.COMPOUND_NAMES[e.car.config.tyre_compound]).left(3), TYRES.car_grip(e.car),
			" BOX" if e.in_pit else ""]
	return line


## Espera `cond` (com a corrida andando); devolve falso se o tempo de corrida passar de `limit`.
func _until(cond: Callable, limit: float) -> bool:
	var last := manager.race_time
	while not cond.call() and manager.race_time < limit and not manager._all_finished():
		await process_frame
		if manager.race_time - last > 30.0:
			last = manager.race_time
			print(_status())
	return cond.call()


func _run() -> void:
	while manager.state != RaceManager.State.GRID or manager.player_entry == null or LoadingScreen.is_loading():
		await process_frame
	var pe := manager.player_entry
	var daylight := get_first_node_in_group("daylight") as Daylight
	var n := manager.entries.size()
	print("== Largada seca, com previsão de chuva ==")
	_check(manager.rain_planned and RaceSettings.rain and manager.rain_plan == PLAN, "o sorteio deu chuva e o plano é o do teste (começa aos %d%%, para aos %d%%)" % [
		roundi(PLAN[0] * 100.0), roundi(PLAN[1] * 100.0)])
	_check(not manager.rain and is_zero_approx(manager.rain_level) and is_zero_approx(manager.wet), "no grid não chove e a pista está seca")
	var dry_cars := true
	for e in manager.entries:
		dry_cars = dry_cars and is_zero_approx(e.car.track_wet) and not Weather.is_wet_tyre(e.car.config.tyre_compound)
	_check(dry_cars and _on_wet() == 0, "todos os carros largam de pneu de seco, na pista seca")
	_check(daylight != null and not daylight.rain and is_zero_approx(daylight.rain_amount) and is_zero_approx(Daylight.current_wet), "céu do horário e chão seco")
	_check(not Weather.is_wet_tyre(pe.pit_compound), "o pit stop do jogador começa marcado com pneu de seco (%s)" % CarConfig.COMPOUND_NAMES[pe.pit_compound])
	_check(notices.has("PREVISÃO DE CHUVA") and not notices.has("CHUVA"), "o jogador é avisado da previsão de chuva no grid")
	var wx: Array = manager.net_state().get("wx", [])
	_check(wx == [0, 0.0, 0.0], "o estado para os clientes diz: sem chuva, pista seca")
	# Jogador pilotado por um bot difícil, sem parada planejada: quem o manda ao box é o clima
	var bot := BotDriver.new()
	pe.car.player_controlled = false
	pe.car.add_child(bot)
	bot.setup(pe.car, manager.track, manager.line, manager._profile(BotDriver.Difficulty.HARD), BotDriver.Difficulty.HARD, pe, manager)
	bot.pit_lap = -1
	pe.bot = bot
	while manager.state != RaceManager.State.RACING:
		await process_frame
	bot.released = true
	Engine.physics_ticks_per_second = 240
	Engine.time_scale = 2.0
	var t0 := Time.get_ticks_msec()
	var limit := RaceSettings.laps * 200.0 + 200.0

	print("== A chuva começa ==")
	var started: bool = await _until(func() -> bool: return manager.rain, limit)
	var at_start := _fraction()
	var t_start := manager.race_time
	_check(started and at_start >= PLAN[0] and at_start < PLAN[0] + 0.01, "começa a chover aos %.1f%% do percurso (t = %.0f s)" % [at_start * 100.0, t_start])
	_check(notices.has("COMEÇOU A CHOVER"), "aviso COMEÇOU A CHOVER")
	_check(pe.pit_compound == WET and manager.pit_compound == WET, "o pit stop do jogador passa a estar marcado com o pneu de chuva")
	_check(manager.rain_level < 0.1 and manager.wet < 0.05 and _on_wet() == 0, "no primeiro instante a chuva é fina e a pista ainda está seca (ninguém de pneu de chuva)")
	await _until(func() -> bool: return manager.rain_level >= 1.0, t_start + 60.0)
	var t_level := manager.race_time - t_start
	_check(absf(t_level - Weather.RAIN_FADE) < 1.0, "a chuva engrossa até o máximo em %.1f s" % t_level)
	_check(manager.wet > 0.1 and manager.wet < 0.5, "a essa altura a pista está só começando a molhar (%.2f)" % manager.wet)
	var grip := {"low": 9.0}
	await _until(func() -> bool:
		for e in manager.entries:
			if not Weather.is_wet_tyre(e.car.config.tyre_compound) and not e.in_pit:
				grip["low"] = minf(float(grip["low"]), TYRES.car_grip(e.car))
		return manager.wet >= 1.0, t_start + 90.0)
	var t_wet := manager.race_time - t_start
	_check(t_wet > Weather.WET_TIME and t_wet < Weather.WET_TIME + Weather.RAIN_FADE + 1.0, "a pista fica toda molhada %.1f s depois de a chuva começar" % t_wet)
	var all_wet := true
	for e in manager.entries:
		all_wet = all_wet and is_equal_approx(e.car.track_wet, 1.0)
	_check(all_wet, "molhada igual para todos os carros")
	_check(daylight.rain and is_equal_approx(daylight.rain_amount, 1.0) and is_equal_approx(Daylight.current_wet, 1.0), "céu de chuva fechado e chão molhado")
	wx = manager.net_state().get("wx", [])
	_check(wx == [1, 1.0, 1.0], "o estado para os clientes diz: chove, pista molhada")
	_check(float(grip["low"]) < 0.8, "de pneu de seco na pista molhando a aderência caiu (até %.2f) e o ritmo dos bots foi junto" % float(grip["low"]))

	print("== Os bots vão buscar o pneu de chuva; a chuva para ==")
	var stopped: bool = await _until(func() -> bool: return not manager.rain, limit)
	var at_stop := _fraction()
	var t_stop := manager.race_time
	print(_status())
	_check(stopped and at_stop >= PLAN[1] and at_stop < PLAN[1] + 0.01, "para de chover aos %.1f%% do percurso (t = %.0f s)" % [at_stop * 100.0, t_stop])
	_check(_on_wet() == n, "antes de a chuva parar todos os %d carros já tinham posto o pneu de chuva (%d)" % [n, _on_wet()])
	_check(notices.has("A CHUVA PAROU"), "aviso A CHUVA PAROU")
	_check(not Weather.is_wet_tyre(pe.pit_compound), "o pit stop do jogador volta a estar marcado com pneu de seco (%s)" % CarConfig.COMPOUND_NAMES[pe.pit_compound])
	await _until(func() -> bool: return manager.wet <= 0.0, t_stop + 120.0)
	var t_dry := manager.race_time - t_stop
	_check(is_zero_approx(manager.rain_level) and t_dry > Weather.DRY_TIME and t_dry < Weather.DRY_TIME + Weather.RAIN_FADE + 1.0, "a pista seca %.1f s depois de a chuva parar" % t_dry)
	_check(not daylight.rain and is_zero_approx(daylight.rain_amount) and is_zero_approx(Daylight.current_wet) and is_zero_approx(pe.car.track_wet),
		"céu do horário de volta e chão seco")

	print("== Até a bandeirada ==")
	await _until(func() -> bool: return manager._all_finished(), limit)
	Engine.time_scale = 1.0
	Engine.physics_ticks_per_second = 120
	print("Tempo real: %.1f s para %.1f s de corrida" % [(Time.get_ticks_msec() - t0) / 1000.0, manager.race_time])
	print("POS PILOTO          VOLTAS  TEMPO       MELHOR     PITS PNEUS                       PENAL")
	var back_on_dry := 0
	var used_wet := 0
	var retired := 0
	var penalties := 0
	var pitted := true
	for e in manager.final_classification():
		print("%2d  %-15s %3d   %-10s  %-9s  %d    %-27s %ds %s" % [e.position, e.name, e.laps_completed(), RaceManager.format_time(e.total_time()),
			RaceManager.format_time(e.best_lap), e.pit_count, ",".join(e.compounds_used.map(func(c: int) -> String: return CarConfig.COMPOUND_NAMES[c])),
			roundi(e.penalty_seconds), ("DSQ " + e.dsq_reason) if e.disqualified else ""])
		retired += 1 if e.retired or e.disqualified else 0
		penalties += e.penalties.size()
		pitted = pitted and e.pit_count >= 1
		used_wet += 1 if e.compounds_used.has(WET) else 0
		back_on_dry += 1 if not Weather.is_wet_tyre(e.car.config.tyre_compound) else 0
	_check(manager._all_finished(), "todos terminaram")
	_check(retired == 0, "ninguém abandonou nem foi desclassificado")
	_check(pitted and used_wet == n, "todos pararam e usaram o pneu de chuva")
	_check(back_on_dry >= n - 1, "com a pista seca, %d de %d voltaram ao pneu de seco" % [back_on_dry, n])
	_check(penalties <= n and weather_crashes <= 1, "poucas penalidades (%d) e batidas com o pneu errado (%d de %d batidas)" % [penalties,
		weather_crashes, crashes])

	print("== Um cliente aplica o estado que vem do servidor ==")
	manager._net_weather(true, 0.5, 0.25)
	_check(manager.rain and is_equal_approx(manager.rain_level, 0.5) and is_equal_approx(manager.wet, 0.25) and is_equal_approx(pe.car.track_wet, 0.25)
		and is_equal_approx(Daylight.current_wet, 0.25) and is_equal_approx(daylight.rain_amount, 0.5), "chuva pela metade: carros, céu e chão recebem os valores")
	manager._net_weather(true, 0.51, 0.26)
	_check(is_equal_approx(manager.rain_level, 0.5) and is_equal_approx(manager.wet, 0.25), "diferença pequena: o cliente segue na transição dele, sem saltos")
	manager._net_weather(false, 0.0, 0.0)
	_check(not manager.rain and is_zero_approx(manager.rain_level) and is_zero_approx(manager.wet) and is_zero_approx(pe.car.track_wet), "tempo seco de novo")
	RaceSettings.force_rain = -1
	RaceSettings.rain_plan = []
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://test_rain_change_profile.cfg"))
	print("Falhas: %d" % failures)
	quit(1 if failures > 0 else 0)
