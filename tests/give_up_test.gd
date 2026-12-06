extends SceneTree
## Desistir da corrida e quadros à esquerda (sem janela):
##   godot --headless --path . -s res://tests/give_up_test.gd
## * a bandeira/safety car e a votação ficam à esquerda (fora do meio da tela);
## * antes de o primeiro chegar, a pausa não tem "Desistir da corrida";
## * depois da bandeirada do primeiro, tem; desistindo, o jogador termina com as voltas que
##   completou e a corrida acaba para ele (resultado).

var scene: Node3D
var manager: RaceManager
var failures := 0


func _check(ok: bool, msg: String) -> void:
	print(("  OK   " if ok else "  FALHA ") + msg)
	if not ok:
		failures += 1


func _initialize() -> void:
	RaceSettings.mode = RaceSettings.Mode.RACE
	RaceSettings.laps = 3
	RaceSettings.opponents = 3
	RaceSettings.difficulty = 1
	RaceSettings.quali_laps = 0
	RaceSettings.track = "monza"
	RaceSettings.grid = RaceSettings.Grid.MIDDLE
	RaceSettings.local_players = 1
	RaceSettings.skip_menu = true
	RaceSettings.force_rain = 0
	RaceSettings.formation_lap = false
	var profile := root.get_node_or_null("Profile") as PlayerProfile
	if profile:
		PlayerProfile.save_path = "user://test_give_up_profile.cfg"
		profile.reset_profile()
	var settings := root.get_node_or_null("Settings") as GameSettings
	if settings and settings.values.has("gameplay"):
		settings.values["gameplay"]["race_intro"] = false
	scene = (load(RaceSettings.track_scene(RaceSettings.track)) as PackedScene).instantiate()
	root.add_child(scene)
	manager = scene.get_node("RaceManager")
	_run.call_deferred()


func _buttons(node: Node) -> Array:
	var out := []
	for c in node.find_children("*", "Button", true, false):
		out.append((c as Button).text)
	return out


func _run() -> void:
	while manager.state != RaceManager.State.RACING or manager.player_entry == null:
		await process_frame
	var hud := manager.hud
	var pe := manager.player_entry
	print("== Quadros à esquerda ==")
	_check(is_equal_approx(hud.flag_panel.position.x, RaceModeHud.MARGIN) and is_equal_approx(hud.vote_bar.position.x, RaceModeHud.MARGIN)
		and hud.flag_panel.position.y > 240.0,
		"bandeira/safety car e votação à esquerda, embaixo da classificação (%s, %s)" % [hud.flag_panel.position, hud.vote_bar.position])
	print("== Desistir ==")
	await create_timer(2.0, false).timeout
	_check(not manager.can_give_up(pe), "antes da bandeirada do primeiro não dá para desistir")
	hud._toggle_pause()
	_check(not _buttons(hud.pause_menu).has("Desistir da corrida"), "e a pausa não mostra o botão")
	hud._toggle_pause()
	# O primeiro recebe a bandeirada (simulado: um bot)
	manager.leader_finished = true
	_check(manager.can_give_up(pe), "com o primeiro já chegado, dá para desistir")
	hud._toggle_pause()
	var names := _buttons(hud.pause_menu)
	_check(names.has("Desistir da corrida"), "a pausa mostra \"Desistir da corrida\" (%s)" % [names])
	var give: Button = null
	for c in hud.pause_menu.find_children("*", "Button", true, false):
		if (c as Button).text == "Desistir da corrida":
			give = c
	var laps_done := pe.laps_completed()
	if give:
		give.pressed.emit()
	await process_frame
	_check(hud.pause_menu == null and not paused, "a pausa fecha")
	_check(pe.finished and not pe.retired and pe.finish_laps == laps_done, "o jogador termina com as voltas que completou (%d)" % pe.finish_laps)
	_check(manager.state == RaceManager.State.FINISHED, "a corrida acaba para ele (resultado)")
	_check(manager.final_classification().find(pe) >= 0, "e ele entra na classificação final (P%d)" % (manager.final_classification().find(pe) + 1))
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://test_give_up_profile.cfg"))
	print("Falhas: %d" % failures)
	quit(1 if failures > 0 else 0)
