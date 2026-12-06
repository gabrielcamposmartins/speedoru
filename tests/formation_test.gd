extends SceneTree
## Volta de aquecimento numa corrida de verdade (sem janela):
##   godot --headless --path . -s res://tests/formation_test.gd
## Monza, 5 bots, o jogador no meio do grid e pilotado por um bot (que tenta andar no ritmo de
## corrida, para provar que o jogo segura):
## * a fila começa bem antes das vagas, na ordem do grid, e o estado é FORMATION;
## * ninguém passa do limite dos boxes (80 km/h) e nenhum carro passa o BOT que larga à frente
##   (jogador não segura ninguém: isso é o formation_free_test);
## * o seletor de pneus fica aberto e o jogador pode trocar de composto;
## * os pneus esquentam e não se gastam (jogador e bots);
## * todos param na sua vaga, o jogador sem ser colocado à força;
## * depois vêm o grid e a largada de sempre, e o pneu volta a se gastar;
## * os pneus do fim da volta ficam guardados: reiniciando a corrida ela larga direto do grid, sem
##   repetir a volta, com o composto e a temperatura que cada carro tinha.

const TYRES := preload("res://scripts/car/tyre_model.gd")
const FORMATION := preload("res://scripts/race/formation_lap.gd")

var scene: Node3D
var manager: RaceManager
var failures := 0
var notices := []


func _initialize() -> void:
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
	Engine.max_physics_steps_per_frame = 200
	var profile := root.get_node_or_null("Profile") as PlayerProfile
	if profile:
		PlayerProfile.save_path = "user://test_formation_profile.cfg"
		profile.reset_profile()
	var settings := root.get_node_or_null("Settings") as GameSettings
	if settings and settings.values.has("gameplay"):
		settings.values["gameplay"]["race_intro"] = false
	scene = (load(RaceSettings.track_scene(RaceSettings.track)) as PackedScene).instantiate()
	root.add_child(scene)
	manager = scene.get_node("RaceManager")
	_run.call_deferred()


func _check(ok: bool, msg: String) -> void:
	print(("  OK   " if ok else "  FALHA ") + msg)
	if not ok:
		failures += 1


func _mean(a: PackedFloat32Array) -> float:
	return (a[0] + a[1] + a[2] + a[3]) * 0.25


func _run() -> void:
	while manager.state != RaceManager.State.FORMATION or manager.player_entry == null or LoadingScreen.is_loading():
		await process_frame
		if manager.state == RaceManager.State.GRID and not LoadingScreen.is_loading() and manager.formation == null and manager.player_entry:
			await process_frame
	var pe := manager.player_entry
	var lap: Node = manager.formation
	print("== Volta de aquecimento ==")
	_check(lap != null and manager.state == RaceManager.State.FORMATION, "a corrida começa pela volta de aquecimento (estado FORMATION)")
	if lap == null:
		print("Falhas: %d" % (failures + 1))
		quit(1)
		return
	var order: Array = lap.get("order")
	var path := manager.track.path
	var far := true
	var in_order := true
	for k in order.size():
		var e: RaceEntry = order[k]
		var slot := manager.track.get_grid_transform(e.grid_slot).origin
		far = far and e.car.global_position.distance_to(slot) > 300.0
		in_order = in_order and e.grid_slot == k
	_check(far and float(lap.get("distance")) > 300.0, "a fila sai bem antes das vagas (%.0f m)" % float(lap.get("distance")))
	_check(in_order and order.size() == manager.entries.size(), "na ordem do grid (%d carros)" % order.size())
	_check(pe.car.formation and pe.car.limiter_on and is_zero_approx(pe.car.tyre_wear_rate), "carro do jogador: limitador ligado e desgaste parado")
	_check(manager.tyre_select_mode(pe) == "grid", "o seletor de pneus fica aberto na volta de aquecimento")
	var other: int = CarConfig.TyreCompound.HARD if pe.car.config.tyre_compound != CarConfig.TyreCompound.HARD else CarConfig.TyreCompound.MEDIUM
	_check(manager.choose_compound(pe, other) and pe.car.config.tyre_compound == other, "e dá para trocar de composto (%s)" % CarConfig.COMPOUND_NAMES[other])
	manager.infraction.connect(func(e: RaceEntry, t: String, d: String, _pen: bool) -> void:
		if e == pe:
			notices.append(t + " — " + d))
	# O jogador pilotado por um bot que quer andar no ritmo de corrida: o jogo tem de segurar
	var bot := BotDriver.new()
	pe.car.player_controlled = false
	pe.car.add_child(bot)
	bot.setup(pe.car, manager.track, manager.line, manager._profile(BotDriver.Difficulty.HARD), BotDriver.Difficulty.HARD, pe, manager)
	bot.released = true
	var start_temp := _mean(pe.car.tire_temp)
	var start_wear := _mean(pe.car.tire_wear)
	Engine.physics_ticks_per_second = 240
	Engine.time_scale = 2.0
	var top := 0.0
	var worst_gap := INF
	var t := 0.0
	var peak_temp := start_temp
	# Bots no trilho: quanto o carro chega a ficar de lado em relação à pista (graus) e o quanto as
	# rodas escorregam de lado (m/s)
	var worst_yaw := 0.0
	var worst_slide := 0.0
	while manager.state == RaceManager.State.FORMATION and t < 150.0:
		await physics_frame
		t += 1.0 / 240.0 * 2.0
		if manager.formation == null:
			break
		for k in order.size():
			var e: RaceEntry = order[k]
			top = maxf(top, e.car.linear_velocity.length() * 3.6)
			if not e.is_player and not bool(lap.call("parked", e)) and e.car.linear_velocity.length() > 3.0:
				var ahead_dir := path.tangent_at(path.project(e.car.global_position).x)
				worst_yaw = maxf(worst_yaw, rad_to_deg(e.car.global_basis.z.angle_to(ahead_dir)))
				worst_slide = maxf(worst_slide, absf(e.car.linear_velocity.dot(e.car.global_basis.x)))
			# (só a distância até o bot da frente: um jogador não segura ninguém)
			var bot_ahead: RaceEntry = null
			for j in range(k - 1, -1, -1):
				if not (order[j] as RaceEntry).is_player:
					bot_ahead = order[j]
					break
			if bot_ahead and not bool(lap.call("parked", e)):
				worst_gap = minf(worst_gap, float(lap.call("_along", bot_ahead)) - float(lap.call("_along", e)))
		peak_temp = maxf(peak_temp, _mean(pe.car.tire_temp))
	Engine.time_scale = 1.0
	Engine.physics_ticks_per_second = 120
	print("    volta de aquecimento: %.0f s, velocidade máxima %.1f km/h, menor distância para o carro da frente %.1f m" % [t, top, worst_gap])
	_check(t < 140.0 and manager.state != RaceManager.State.FORMATION, "a volta termina sozinha (%.0f s)" % t)
	_check(top <= 81.5, "ninguém passa de 80 km/h (máxima %.1f km/h)" % top)
	_check(worst_yaw < 12.0, "os bots andam de frente para a pista, levados pela velocidade (no máximo %.1f° de lado)" % worst_yaw)
	_check(worst_gap > 2.0, "ninguém ultrapassa nem encosta no bot que larga à frente (mínimo %.1f m)" % worst_gap)
	_check(notices.any(func(n: String) -> bool: return n.contains("NA VAGA") and n.contains("aquecidos")),
		"o jogador parou na vaga sozinho (%s)" % [notices])
	_check(is_equal_approx(_mean(pe.car.tire_wear), start_wear), "os pneus do jogador não se gastaram (%.2f%%)" % (_mean(pe.car.tire_wear) * 100.0))
	print("    pneus do jogador: %.0f °C no começo, até %.0f °C na volta" % [start_temp, peak_temp])
	var end_temp := _mean(pe.car.tire_temp)
	_check(end_temp > start_temp + 3.0 and end_temp >= peak_temp - 0.5,
		"e esquentaram, sem esfriar no caminho, mesmo andando reto (%.0f → %.0f °C)" % [start_temp, end_temp])
	var hottest := 0.0
	for i in 4:
		hottest = maxf(hottest, pe.car.tire_temp[i])
	_check(hottest <= TYRES.WINDOW[other].y + 0.5, "sem passar do topo da janela (%.0f °C)" % hottest)
	var on_slots := true
	var bots_warm := true
	var no_wear := true
	for e in manager.entries:
		on_slots = on_slots and e.car.global_position.distance_to(manager.track.get_grid_transform(e.grid_slot).origin) < 0.3
		no_wear = no_wear and _mean(e.car.tire_wear) < 0.001
		if not e.is_player:
			var w: Vector2 = TYRES.WINDOW[e.car.config.tyre_compound]
			bots_warm = bots_warm and _mean(e.car.tire_temp) >= w.x
	_check(on_slots, "todos os carros estão nas suas vagas do grid")
	_check(bots_warm, "os pneus dos bots chegaram à janela ideal")
	_check(no_wear, "nenhum carro gastou pneu na volta de aquecimento")
	_check(manager.state == RaceManager.State.GRID and manager.formation == null and not pe.car.formation,
		"depois dela vem o grid de sempre (e o modo de aquecimento desliga)")
	print("== Largada ==")
	t = 0.0
	while manager.state != RaceManager.State.RACING and t < 30.0:
		await physics_frame
		t += 1.0 / 120.0
	_check(manager.state == RaceManager.State.RACING, "as luzes apagam e a corrida larga (%.1f s depois)" % t)
	for k in 240:
		await physics_frame
	_check(pe.car.tyre_wear_rate > 0.5 and _mean(pe.car.tire_wear) > start_wear, "na corrida o pneu volta a se gastar")
	print("== Reinício: direto no grid, com os pneus guardados ==")
	var saved: Dictionary = RaceManager.formation_saved.get("local", {})
	var cars: Dictionary = saved.get("cars", {})
	var mine: Dictionary = cars.get("local:0", {})
	var kept_temps := PackedFloat32Array(mine.get("t", [0.0, 0.0, 0.0, 0.0]))
	_check(cars.size() == manager.entries.size() and int(mine.get("c", -1)) == other and _mean(kept_temps) > TYRES.BLANKET,
		"os pneus do fim da volta ficaram guardados (%d carros; os do jogador: %s a %.0f °C)" % [cars.size(), CarConfig.COMPOUND_NAMES[other], _mean(kept_temps)])
	var bot_key := "bot:0" if cars.has("bot:0") else "bot:1"
	var bot_temps := PackedFloat32Array((cars.get(bot_key, {}) as Dictionary).get("t", [0.0, 0.0, 0.0, 0.0]))
	# O mesmo que o botão Reiniciar faz: arma o reinício e recarrega a pista
	RaceManager.formation_restore = true
	RaceSettings.skip_menu = true
	scene.queue_free()
	await process_frame
	await process_frame
	scene = (load(RaceSettings.track_scene(RaceSettings.track)) as PackedScene).instantiate()
	root.add_child(scene)
	manager = scene.get_node("RaceManager")
	var saw_formation := false
	var t0 := Time.get_ticks_msec()
	while (manager.state != RaceManager.State.GRID or manager.player_entry == null or LoadingScreen.is_loading()) and Time.get_ticks_msec() - t0 < 90000:
		saw_formation = saw_formation or manager.state == RaceManager.State.FORMATION
		await process_frame
	for k in 30:
		saw_formation = saw_formation or manager.state == RaceManager.State.FORMATION
		await physics_frame
	pe = manager.player_entry
	_check(not saw_formation and manager.state == RaceManager.State.GRID and manager.formation == null,
		"a corrida reiniciada começa no grid, sem repetir a volta de aquecimento")
	_check(not RaceManager.formation_restore, "o reinício vale uma vez só")
	var same := pe != null and pe.car.config.tyre_compound == other
	if pe:
		for i in 4:
			same = same and absf(pe.car.tire_temp[i] - kept_temps[i]) < 1.5
	_check(same, "o carro do jogador volta com o composto e a temperatura guardados (%s)" % [pe.car.tire_temp if pe else "-"])
	var bot_same := false
	for e in manager.entries:
		if not e.is_player and "bot:%d" % e.grid_slot == bot_key:
			bot_same = true
			for i in 4:
				bot_same = bot_same and absf(e.car.tire_temp[i] - bot_temps[i]) < 1.5
	_check(bot_same, "e os bots também (%s)" % bot_key)
	t = 0.0
	while manager.state != RaceManager.State.RACING and t < 30.0:
		await physics_frame
		t += 1.0 / 120.0
	_check(manager.state == RaceManager.State.RACING, "e larga normalmente")
	RaceSettings.formation_lap = false
	RaceSettings.force_rain = -1
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://test_formation_profile.cfg"))
	print("Falhas: %d" % failures)
	quit(1 if failures > 0 else 0)
