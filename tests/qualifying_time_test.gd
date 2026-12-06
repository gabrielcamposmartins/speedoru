extends SceneTree
## Classificatória com tempo limite e sem anular volta por infração (sem janela):
##   godot --headless --path . -s res://tests/qualifying_time_test.gd
## Monza, voltas livres, 2 bots + o jogador pilotado por bot. Infrações não anulam a volta; quando o
## tempo acaba (encurtado no meio da segunda volta cronometrada do jogador) a sessão acaba na hora:
## a volta em andamento não vale e o grid sai das voltas já completadas. Também confere o tempo
## "Automático" (sempre há um limite).

var failures := 0
var manager: RaceManager


func _check(ok: bool, msg: String) -> void:
	print(("  OK   " if ok else "  FALHA ") + msg)
	if not ok:
		failures += 1


func _initialize() -> void:
	RaceSettings.track = "monza"
	RaceSettings.mode = RaceSettings.Mode.RACE
	RaceSettings.laps = 3
	RaceSettings.opponents = 2
	RaceSettings.difficulty = 2
	RaceSettings.quali_laps = RaceSettings.QUALI_FREE
	RaceSettings.quali_time = 1
	RaceSettings.quali_strict = false
	RaceSettings.quali_collisions = false
	RaceSettings.skip_menu = true
	# Tempo seco: sem isto a corrida tem 10% de chance de chuva e o teste muda de uma rodada para outra
	RaceSettings.force_rain = 0
	var profile := root.get_node_or_null("Profile") as PlayerProfile
	if profile:
		PlayerProfile.save_path = "user://test_qualitime_profile.cfg"
		profile.reset_profile()
	var scene := (load(RaceSettings.track_scene("monza")) as PackedScene).instantiate()
	root.add_child(scene)
	manager = scene.get_node("RaceManager")
	_run.call_deferred()


func _run() -> void:
	while manager.state != RaceManager.State.QUALIFYING:
		await process_frame
	var q := manager.quali
	_check(q.laps < 0 and is_equal_approx(q.time_limit, 180.0) and not q.strict,
		"voltas livres, 3 min, infração não anula (laps %d, %.0f s, strict %s)" % [q.laps, q.time_limit, q.strict])
	_check(manager.quali_time_left() > 170.0, "relógio da sessão correndo (%.0f s)" % manager.quali_time_left())
	var pe := manager.player_entry
	var bot := BotDriver.new()
	pe.car.player_controlled = false
	pe.car.add_child(bot)
	bot.setup(pe.car, manager.track, manager.line, manager._profile(BotDriver.Difficulty.HARD), BotDriver.Difficulty.HARD, pe, manager)
	bot.pit_lap = -1
	bot.released = true
	pe.bot = bot
	manager.infraction.connect(func(e: RaceEntry, t: String, d: String, _pen: bool) -> void:
		if e == pe:
			print("  [%6.1f s] %s — %s" % [manager.race_time, t, d]))
	Engine.physics_ticks_per_second = 240
	Engine.time_scale = 2.0
	while q.data[pe]["start"] < 0.0:
		await physics_frame
	await create_timer(3.0, false).timeout
	manager.penalize_entry(pe, 5.0, "TESTE", "penalidade de teste")
	q.invalidate(pe, "SAIU DA PISTA")
	_check(not q.data[pe]["invalid"] and pe.penalty_seconds == 0.0, "infração não anula a volta nem soma segundos")
	# Primeira volta cronometrada completa; o tempo acaba no meio da segunda
	while int(q.data[pe]["laps"]) < 1:
		await physics_frame
	var first := q.best_of(pe)
	await create_timer(3.0, false).timeout
	var t_end := manager.race_time + 0.5
	q.time_limit = t_end
	var waited := 0.0
	while manager.state == RaceManager.State.QUALIFYING and waited < 3.0:
		await physics_frame
		waited += 1.0 / Engine.physics_ticks_per_second
	Engine.time_scale = 1.0
	Engine.physics_ticks_per_second = 120
	_check(q.time_up, "tempo esgotado")
	_check(manager.state != RaceManager.State.QUALIFYING, "a sessão acabou na hora, sem esperar a volta em andamento (%.2f s depois)" % waited)
	print("  jogador: ", q.data[pe])
	_check(int(q.data[pe]["laps"]) == 1 and is_equal_approx(q.best_of(pe), first) and first > 0.0,
		"a volta interrompida não conta; vale a que já tinha (%s)" % RaceManager.format_time(q.best_of(pe)))
	_check(pe.grid_slot == 0 or q.classification().find(pe) == pe.grid_slot, "grid montado pela classificatória")
	# "Automático": sempre há um limite, pelo tamanho da pista
	_check(is_equal_approx(Qualifying.auto_limit(5793.0, 1), 360.0) and is_equal_approx(Qualifying.auto_limit(3337.0, 1), 240.0),
		"tempo automático: Monza 1 volta %.0f s, Mônaco %.0f s" % [Qualifying.auto_limit(5793.0, 1), Qualifying.auto_limit(3337.0, 1)])
	var auto := Qualifying.new()
	auto.setup(manager, 2, true, 0.0, true)
	_check(auto.time_limit > 0.0 and is_equal_approx(auto.time_limit, Qualifying.auto_limit(manager.track.path.length, 2)),
		"sem tempo escolhido, a sessão usa o automático (%.0f s para 2 voltas)" % auto.time_limit)
	auto.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://test_qualitime_profile.cfg"))
	print("Falhas: %d" % failures)
	quit(1 if failures > 0 else 0)
