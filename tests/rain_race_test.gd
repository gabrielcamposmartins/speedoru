extends SceneTree
## Corrida na chuva (sem janela), com o carro do jogador também pilotado por um bot:
##   godot --headless --path . -s res://tests/rain_race_test.gd -- [voltas] [adversários] [pista]
## Confere que chove para todos (pista molhada em todos os carros, céu de chuva), que os bots
## largam e param com o pneu de chuva, completam as voltas num ritmo mais lento que o do seco
## (o ritmo é recalculado pela aderência), fazem o pit stop obrigatório e não se acumulam em
## batidas ou penalidades.

const TYRES := preload("res://scripts/car/tyre_model.gd")
const Weather := preload("res://scripts/race/weather.gd")
const WET := CarConfig.TyreCompound.WET

var scene: Node3D
var manager: RaceManager
var failures := 0
var collisions := 0


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	RaceSettings.mode = RaceSettings.Mode.RACE
	RaceSettings.laps = int(args[0]) if args.size() > 0 else 3
	RaceSettings.opponents = int(args[1]) if args.size() > 1 else 5
	RaceSettings.difficulty = 3
	RaceSettings.quali_laps = 0
	RaceSettings.track = RaceSettings.valid_track(args[2]) if args.size() > 2 else "monza"
	RaceSettings.grid = RaceSettings.Grid.MIDDLE
	RaceSettings.local_players = 1
	RaceSettings.skip_menu = true
	RaceSettings.weather = 1
	RaceSettings.force_rain = -1
	RaceSettings.tyre_stock = []
	Engine.max_physics_steps_per_frame = 200
	var profile := root.get_node_or_null("Profile") as PlayerProfile
	if profile:
		PlayerProfile.save_path = "user://test_rain_profile.cfg"
		profile.reset_profile()
	scene = (load(RaceSettings.track_scene(RaceSettings.track)) as PackedScene).instantiate()
	root.add_child(scene)
	manager = scene.get_node("RaceManager")
	_run.call_deferred()


func _check(ok: bool, msg: String) -> void:
	print(("  OK   " if ok else "  FALHA ") + msg)
	if not ok:
		failures += 1


## Tempo de uma volta andando exatamente no perfil de velocidade (m/s ao longo da pista).
func _profile_time(profile: PackedFloat32Array) -> float:
	var path := manager.track.path
	var t := 0.0
	var s := 0.0
	while s < path.length:
		t += 2.0 / maxf(RacingLine.sample(profile, path, s), 5.0)
		s += 2.0
	return t


func _run() -> void:
	while manager.state != RaceManager.State.GRID or manager.player_entry == null or LoadingScreen.is_loading():
		await process_frame
	var pe := manager.player_entry
	print("== Grid na chuva ==")
	_check(manager.rain and RaceSettings.rain, "clima \"Chuva\": a corrida é na chuva")
	var daylight := get_first_node_in_group("daylight") as Daylight
	_check(daylight != null and daylight.rain and is_equal_approx(Daylight.current_wet, 1.0), "céu e chão de chuva ligados")
	var all_wet := true
	var bots_on_wet := true
	for e in manager.entries:
		all_wet = all_wet and is_equal_approx(e.car.track_wet, 1.0)
		if not e.is_player:
			bots_on_wet = bots_on_wet and e.car.config.tyre_compound == WET and e.bot.pit_compound == WET
	_check(all_wet, "a pista está molhada para todos os carros")
	_check(bots_on_wet, "os bots largam com o pneu de chuva e param para outro de chuva")
	_check(pe.car.config.tyre_compound == WET and pe.pit_compound == WET, "o carro do jogador já vem com o pneu de chuva (e o pit stop também)")
	_check(manager.tyre_select_mode(pe) == "grid" and manager.choose_compound(pe, CarConfig.TyreCompound.SOFT) and manager.choose_compound(pe, WET),
		"o jogador ainda pode trocar no grid (e voltar para o de chuva)")
	# Jogador pilotado por um bot difícil
	var bot := BotDriver.new()
	pe.car.player_controlled = false
	pe.car.add_child(bot)
	bot.setup(pe.car, manager.track, manager.line, manager._profile(BotDriver.Difficulty.HARD), BotDriver.Difficulty.HARD, pe, manager)
	bot.pit_lap = 2
	bot.pit_compound = WET
	pe.bot = bot
	manager.infraction.connect(func(e: RaceEntry, t: String, d: String, pen: bool) -> void:
		if pen and (t + d).to_lower().contains("colis"):
			collisions += 1
		print("  [%6.1f s] %s %s: %s — %s" % [manager.race_time, e.code, "PENALIDADE" if pen else "aviso", t, d])
		if t.contains("BATIDA") or t.contains("COLIS"):
			# Onde foi (metros desde a largada e distância do centro da pista), para achar o motivo
			var at: Vector2 = manager.track.path.project(e.car.global_position)
			print("             em s=%.0f m (lateral %.1f m), %.0f km/h, aderência %.2f%s · entrada dos boxes em s=%.0f m" % [at.x, at.y,
				e.car.speed_kmh, TYRES.car_grip(e.car), ", nos boxes" if e.in_pit else "", manager.track.layout.pit_entry_s]))
	while manager.state != RaceManager.State.RACING:
		await process_frame
	bot.released = true
	Engine.physics_ticks_per_second = 240
	Engine.time_scale = 2.0
	var t0 := Time.get_ticks_msec()
	var last_report := 0.0
	var limit := RaceSettings.laps * 190.0 + 150.0
	var slowest_step := 99.0
	while not manager._all_finished() and manager.race_time < limit:
		await process_frame
		if manager.race_time - last_report > 30.0:
			last_report = manager.race_time
			var line := "t=%5.0f s:" % manager.race_time
			for e in manager.entries:
				line += " %s(v%d %.0fkm/h g%.2f%s)" % [e.code, e.crossings, e.car.speed_kmh, TYRES.car_grip(e.car), " BOX" if e.in_pit else ""]
				slowest_step = minf(slowest_step, TYRES.car_grip(e.car))
			print(line)
	Engine.time_scale = 1.0
	Engine.physics_ticks_per_second = 120
	print("Tempo real: %.1f s para %.1f s de corrida" % [(Time.get_ticks_msec() - t0) / 1000.0, manager.race_time])
	print("POS PILOTO          VOLTAS  TEMPO       MELHOR     PITS PNEUS             PENAL")
	var all_pitted := true
	var penalties := 0
	var best := 0.0
	var worst_best := 0.0
	var only_wet := true
	var retired := 0
	for e in manager.final_classification():
		print("%2d  %-15s %3d   %-10s  %-9s  %d    %-17s %ds %s" % [e.position, e.name, e.laps_completed(), RaceManager.format_time(e.total_time()),
			RaceManager.format_time(e.best_lap), e.pit_count, ",".join(e.compounds_used.map(func(c: int) -> String: return CarConfig.COMPOUND_NAMES[c])),
			roundi(e.penalty_seconds), ("DSQ " + e.dsq_reason) if e.disqualified else ""])
		all_pitted = all_pitted and e.pit_count >= 1
		penalties += e.penalties.size()
		retired += 1 if e.retired or e.disqualified else 0
		if e.best_lap > 0.0:
			best = e.best_lap if best <= 0.0 else minf(best, e.best_lap)
			worst_best = maxf(worst_best, e.best_lap)
		for c in e.compounds_used:
			only_wet = only_wet and c == WET
	# Ritmo planejado dos bots (tempo de volta do perfil de velocidade, sem tráfego): no seco com
	# aderência cheia e na chuva com a aderência do pneu de chuva
	var hard := BotDriver.Difficulty.HARD
	var dry_lap := _profile_time(manager._profile(hard))
	var wet_step := roundi(Weather.compound_pace(WET, 1.0) * Weather.BOT_PACE / RaceManager.TYRE_STEP)
	var wet_lap := _profile_time(manager._tyre_profile(hard, wet_step))
	print("Melhor volta na chuva: %s · pior melhor volta: %s · perfil dos bots: seco %s, chuva %s (+%.1f%%)" % [RaceManager.format_time(best),
		RaceManager.format_time(worst_best), RaceManager.format_time(dry_lap), RaceManager.format_time(wet_lap), (wet_lap / dry_lap - 1.0) * 100.0])
	_check(manager._all_finished(), "todos terminaram a corrida na chuva")
	_check(retired == 0, "ninguém abandonou nem foi desclassificado")
	_check(all_pitted, "todos fizeram o pit stop obrigatório")
	_check(only_wet, "todos os jogos usados foram de chuva")
	_check(penalties <= manager.entries.size(), "poucas penalidades (%d) · colisões punidas: %d" % [penalties, collisions])
	_check(slowest_step < 0.95, "o ritmo dos bots foi recalculado para a pista molhada (aderência %.2f de um médio no seco)" % slowest_step)
	_check(wet_lap > dry_lap * 1.03, "o perfil de velocidade dos bots na chuva é mais lento que o do seco (%.1f%%)" % ((wet_lap / dry_lap - 1.0) * 100.0))
	_check(best > dry_lap, "a melhor volta na chuva é mais lenta que a volta planejada no seco")
	RaceSettings.weather = 0
	print("Falhas: %d" % failures)
	quit(1 if failures > 0 else 0)
