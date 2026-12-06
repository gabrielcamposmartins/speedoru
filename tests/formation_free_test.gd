extends SceneTree
## Volta de aquecimento: ninguém segura ninguém (sem janela):
##   godot --headless --path . -s res://tests/formation_free_test.gd
## Monza, 5 bots, o jogador na pole e PARADO a volta inteira:
## * os bots de trás passam por ele (sem colisão entre os carros nessa volta) e param nas vagas;
## * a volta acaba depois da espera (END_WAIT) e só então o jogador é levado para a vaga;
## * no fim todos estão nas vagas, de frente para a pista, e a colisão volta ao normal.

const FORMATION := preload("res://scripts/race/formation_lap.gd")

var scene: Node3D
var manager: RaceManager
var failures := 0
var notices := []


func _check(ok: bool, msg: String) -> void:
	print(("  OK   " if ok else "  FALHA ") + msg)
	if not ok:
		failures += 1


func _initialize() -> void:
	RaceSettings.mode = RaceSettings.Mode.RACE
	RaceSettings.laps = 3
	RaceSettings.opponents = 5
	RaceSettings.difficulty = 1
	RaceSettings.quali_laps = 0
	RaceSettings.track = "monza"
	RaceSettings.grid = RaceSettings.Grid.POLE
	RaceSettings.local_players = 1
	RaceSettings.skip_menu = true
	RaceSettings.force_rain = 0
	RaceSettings.formation_lap = true
	RaceManager.formation_restore = false
	Engine.max_physics_steps_per_frame = 200
	var profile := root.get_node_or_null("Profile") as PlayerProfile
	if profile:
		PlayerProfile.save_path = "user://test_formation_free_profile.cfg"
		profile.reset_profile()
	var settings := root.get_node_or_null("Settings") as GameSettings
	if settings and settings.values.has("gameplay"):
		settings.values["gameplay"]["race_intro"] = false
	scene = (load(RaceSettings.track_scene(RaceSettings.track)) as PackedScene).instantiate()
	root.add_child(scene)
	manager = scene.get_node("RaceManager")
	_run.call_deferred()


func _aligned(tag: String) -> void:
	var worst := 0.0
	var off := 0.0
	for e in manager.entries:
		var g := manager.track.get_grid_transform(e.grid_slot)
		worst = maxf(worst, rad_to_deg(e.car.global_basis.z.angle_to(g.basis.z)))
		off = maxf(off, e.car.global_position.distance_to(g.origin))
	_check(worst < 1.5 and off < 0.5, "%s: todos nas vagas e de frente (pior %.1f°, %.2f m)" % [tag, worst, off])


func _run() -> void:
	while manager.state != RaceManager.State.FORMATION or manager.player_entry == null or LoadingScreen.is_loading():
		await process_frame
	var pe := manager.player_entry
	var lap: Node = manager.formation
	print("== Volta de aquecimento: jogador parado na pole ==")
	_check(pe.grid_slot == 0, "jogador na pole")
	manager.infraction.connect(func(e: RaceEntry, t: String, d: String, _p: bool) -> void:
		if e == pe:
			notices.append(t + " — " + d))
	var bot: RaceEntry = null
	for e in manager.entries:
		if not e.is_player:
			bot = e
			break
	_check(pe.car.get_collision_exceptions().has(bot.car), "na volta os carros se atravessam (sem colisão)")
	pe.car.player_controlled = false
	var t := 0.0
	var bots_parked_at := -1.0
	while manager.state == RaceManager.State.FORMATION and t < 150.0:
		await physics_frame
		t += 1.0 / Engine.physics_ticks_per_second
		pe.car.throttle_input = 0.0
		pe.car.brake_input = 1.0
		if bots_parked_at < 0.0 and manager.formation:
			var all := true
			for e in manager.entries:
				if not e.is_player and not bool(manager.formation.call("parked", e)):
					all = false
			if all:
				bots_parked_at = t
	print("    bots nas vagas em %.1f s, volta acabou em %.1f s" % [bots_parked_at, t])
	_check(bots_parked_at > 0.0 and bots_parked_at < 70.0, "os bots de trás não ficaram presos atrás do jogador (%.1f s)" % bots_parked_at)
	_check(t - bots_parked_at >= FORMATION.END_WAIT - 1.0 and t - bots_parked_at <= FORMATION.END_WAIT + 2.0,
		"a volta espera o jogador e só acaba depois de %.0f s (%.1f s)" % [FORMATION.END_WAIT, t - bots_parked_at])
	_check(notices.any(func(n: String) -> bool: return n.contains("colocado")), "o jogador que não chegou é levado para a vaga (%s)" % [notices])
	_aligned("fim da volta")
	_check(not pe.car.get_collision_exceptions().has(bot.car), "depois da volta a colisão volta ao normal")
	pe.car.brake_input = 0.0
	var t2 := 0.0
	while manager.state != RaceManager.State.RACING and t2 < 30.0:
		await physics_frame
		t2 += 1.0 / Engine.physics_ticks_per_second
		pe.car.throttle_input = 0.0
	_aligned("luzes apagando")
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://test_formation_free_profile.cfg"))
	print("Falhas: %d" % failures)
	quit(1 if failures > 0 else 0)
