extends SceneTree
## Ultrapassagem (torcida e brilho verde), motores a 10% nas telas de resultado, botão ASSISTIR e a
## tela única do torneio:
##   godot --headless --path . -s res://tests/finish_screens_test.gd [-- <pasta das capturas>]
## Com uma pasta (e janela), salva capturas: ultrapassagem.png, torneio_esperando.png,
## torneio_placar.png e torneio_detalhes.png.
## Corrida em Monza com 5 bots:
## * passar um carro na pista comemora uma vez (e não de novo logo em seguida); ganhar a posição
##   de um carro que ficou longe (parou, bateu) não comemora;
## * a tela do torneio aberta por cima da corrida: PRÓXIMA CORRIDA desligado com o aviso de espera,
##   sem botão de voltar, "sair do torneio" pequeno, o resultado ao vivo com os pontos, as abas, os
##   botões das telas antigas e os motores a 10%;
## * "Continuar dirigindo" esconde a tela e devolve o som; quando o placar chega ela volta com a aba
##   do placar e o botão ligado;
## * fora de torneio: a tela de resultado baixa os motores, tem ASSISTIR enquanto há carros
##   correndo e "Continuar dirigindo" devolve o som.

const TOURNAMENT_SCREEN := preload("res://scripts/ui/tournament_screen.gd")

var scene: Node3D
var manager: RaceManager
var failures := 0
var out_dir := ""


func _initialize() -> void:
	var args := Array(OS.get_cmdline_user_args()).filter(func(a: String) -> bool: return not a.begins_with("--"))
	if args.size() > 0:
		out_dir = args[0]
		DirAccess.make_dir_recursive_absolute(out_dir)
		DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, true)
		DisplayServer.window_set_position(Vector2i(0, 0))
		DisplayServer.window_set_size(Vector2i(1600, 900))
	RaceSettings.mode = RaceSettings.Mode.RACE
	RaceSettings.laps = 5
	RaceSettings.opponents = 5
	RaceSettings.difficulty = 1
	RaceSettings.quali_laps = 0
	RaceSettings.track = "monza"
	RaceSettings.grid = RaceSettings.Grid.BACK
	RaceSettings.local_players = 1
	RaceSettings.skip_menu = true
	RaceSettings.force_rain = 0
	RaceSettings.formation_lap = false
	Engine.max_physics_steps_per_frame = 200
	var profile := root.get_node_or_null("Profile") as PlayerProfile
	if profile:
		PlayerProfile.save_path = "user://test_finish_screens_profile.cfg"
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


func _shot(file: String) -> void:
	if out_dir == "":
		return
	for k in 3:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png(out_dir.path_join(file))
	print("salvo ", file)


## Os dois carros andando juntos na reta: `me` a `gap` metros de `rival` (negativo = atrás).
func _together(me: RaceEntry, rival: RaceEntry, s: float, gap: float, frames: int) -> float:
	var p := manager.track.path
	for k in frames:
		s += 60.0 / Engine.physics_ticks_per_second
		rival.car.global_transform = p.frame_at(s, -2.0, 0.3)
		me.car.global_transform = p.frame_at(s + gap, 2.0, 0.3)
		rival.car.linear_velocity = p.tangent_at(s) * 60.0
		me.car.linear_velocity = p.tangent_at(s + gap) * 60.0
		await physics_frame
	return s


func _duck() -> float:
	var settings := root.get_node_or_null("Settings") as GameSettings
	return settings.engine_duck if settings else -1.0


func _find(parent: Node, node_name: String) -> Node:
	return parent.find_child(node_name, true, false)


func _run() -> void:
	while manager.state != RaceManager.State.RACING or manager.player_entry == null or LoadingScreen.is_loading():
		await process_frame
	var pe := manager.player_entry
	var hud := scene.get_node("RaceHud") as RaceModeHud
	var fx: Control = hud.overtake_fx
	pe.car.player_controlled = false
	# Os outros bots ficam parados no grid; um rival anda com o jogador
	var rival: RaceEntry = null
	for e in manager.entries:
		if e != pe:
			e.bot.released = false
			e.car.hold = true
			if rival == null or e.position > rival.position:
				rival = e
	rival.car.hold = false
	print("== Ultrapassagem ==")
	_check(fx != null and int(fx.get("count")) == 0, "o HUD tem o efeito de ultrapassagem, ainda sem comemorar")
	var s := 900.0
	s = await _together(pe, rival, s, -12.0, 90)
	_check(pe.position > rival.position and int(fx.get("count")) == 0, "atrás do rival (P%d contra P%d): nada" % [pe.position, rival.position])
	s = await _together(pe, rival, s, 12.0, 60)
	_check(pe.position < rival.position and int(fx.get("count")) == 1, "passou o rival na pista: a torcida comemora uma vez (%d)" % int(fx.get("count")))
	_check(float(fx.call("glow")) > 0.02, "e as bordas da tela ficam verdes (%.2f)" % float(fx.call("glow")))
	await _shot("ultrapassagem.png")
	s = await _together(pe, rival, s, -12.0, 60)
	s = await _together(pe, rival, s, 12.0, 60)
	_check(int(fx.get("count")) == 1, "trocar de posição de novo logo em seguida não repete a comemoração")
	for k in 300:
		await physics_frame
	_check(float(fx.call("glow")) <= 0.001, "o brilho some sozinho")
	# Rival longe (parou, bateu): ganhar a posição não é ultrapassagem
	s = await _together(pe, rival, s, -12.0, 60)
	fx.set("_rival_time", {})
	fx.set("_since", 99.0)
	s = await _together(pe, rival, s, 60.0, 60)
	_check(pe.position < rival.position and int(fx.get("count")) == 1, "ganhar a posição de um carro que ficou longe não comemora")

	print("== Tela única do torneio (esperando os outros) ==")
	var screen: CanvasLayer = TOURNAMENT_SCREEN.new()
	screen.name = "TournamentScreen"
	screen.set("manager", manager)
	screen.set("hud", hud)
	screen.set("my_id", "eu")
	root.add_child(screen)
	for k in 5:
		await process_frame
	var next := _find(screen, "Next") as Button
	var status := _find(screen, "Status") as Label
	var quit_b := _find(screen, "QuitTournament") as Button
	_check(next != null and next.disabled and next.text.contains("PRÓXIMA CORRIDA"), "PRÓXIMA CORRIDA aparece desligado")
	_check(status != null and status.text.contains("Aguardando os outros"), "com o aviso de espera (\"%s\")" % (status.text if status else ""))
	var texts := []
	for b in screen.find_children("*", "Button", true, false):
		texts.append((b as Button).text.to_lower())
	_check(not texts.any(func(x: String) -> bool: return x.contains("voltar")), "não há botão de voltar (%s)" % [texts])
	_check(quit_b != null and quit_b.flat and quit_b.get_theme_font_size("font_size") <= 12 and quit_b.text == "sair do torneio",
		"\"sair do torneio\" pequeno e discreto")
	_check(_find(screen, "Tab0") != null and _find(screen, "Tab1") != null and _find(screen, "Tab2") != null, "três abas: resultado da corrida, placar e detalhes")
	_check(_find(screen, "Podium") != null and _find(screen, "Watch") != null and _find(screen, "Drive") != null,
		"com os botões das telas antigas: Pódio, Assistir e Continuar dirigindo")
	var board: Control = screen.get("_race_board")
	var rows: Array = board.call("rows")
	_check(rows.size() == manager.entries.size() and int(rows[0]["points"]) == -1 and str(rows[0]["time"]) == "em pista",
		"resultado ao vivo: %d carros, quem ainda corre aparece \"em pista\"" % rows.size())
	_check(_duck() < 1.0, "os motores começam a baixar com a tela aberta (%.2f)" % _duck())
	await create_timer(0.9).timeout
	_check(is_equal_approx(_duck(), 0.1), "até 10%% (%.2f)" % _duck())
	await _shot("torneio_esperando.png")
	# Sair do torneio pede confirmação
	quit_b.pressed.emit()
	_check(quit_b.text.contains("confirmar") and is_instance_valid(screen) and screen.is_inside_tree(), "\"sair do torneio\" pede confirmação antes de sair")
	# Continuar dirigindo: a tela some e o som volta
	(_find(screen, "Drive") as Button).pressed.emit()
	await create_timer(0.9).timeout
	_check(not screen.visible and is_equal_approx(_duck(), 1.0), "\"Continuar dirigindo\" esconde a tela e devolve o som dos motores (%.2f)" % _duck())
	# O jogador e o rival terminam; o placar chega
	pe.finished = true
	pe.finish_time = 100.0
	rival.finished = true
	rival.finish_time = 104.5
	rows = board.call("rows")
	var mine: Dictionary = rows.filter(func(r: Dictionary) -> bool: return bool(r["mine"]))[0]
	_check(int(mine["points"]) > 0, "quem terminou aparece com os pontos da posição (+%d)" % int(mine["points"]))
	var table := []
	for k in manager.entries.size():
		var e := manager.entries[k]
		table.append({"key": "eu" if e == pe else "bot%d" % k, "name": e.name, "bot": e != pe, "pos": k + 1, "prev_pos": k + 1, "points": 25 - k * 3,
			"prev_points": 0, "gained": 25 - k * 3, "last_pos": k + 1, "fastest": k == 0, "tyres": [2, 1, 2] if e == pe else null})
	screen.call("set_standings", {"round": 1, "total": 3, "track": "monza", "next": "suzuka", "rows": table, "final": false, "wait": 0.0, "in": 24.0,
		"next_mood": {"time_of_day": 2, "biome": 0, "weather": 0, "rain": true}})
	for k in 5:
		await process_frame
	next = _find(screen, "Next") as Button
	_check(screen.visible and int(screen.get("tab")) == 1 and next != null and not next.disabled,
		"o placar chegou: a tela volta, na aba do placar, com PRÓXIMA CORRIDA ligado")
	_check((_find(screen, "Title") as Label).text == "PLACAR" and _find(screen, "Drive") == null, "título PLACAR, e já não dá para continuar dirigindo")
	screen.set("t", 5.0)
	await _shot("torneio_placar.png")
	screen.call("_select_tab", 2)
	await _shot("torneio_detalhes.png")
	_check((screen.get("_details") as Control).visible, "a aba DETALHES tem a tabela completa, as penalidades e o prêmio")
	screen.queue_free()
	await create_timer(0.9).timeout
	_check(is_equal_approx(_duck(), 1.0), "fechando a tela os motores voltam ao normal (%.2f)" % _duck())

	print("== Fora de torneio: resultado, ASSISTIR e motores ==")
	hud.call("_show_results")
	await create_timer(0.9).timeout
	_check(is_equal_approx(_duck(), 0.1), "a tela de resultado baixa os motores para 10%% (%.2f)" % _duck())
	var watch := _find(hud, "Watch") as Button
	_check(watch != null and bool(hud.call("can_watch_others")), "tem o botão ASSISTIR enquanto há carros correndo")
	if watch:
		watch.pressed.emit()
		await create_timer(0.9).timeout
		_check(hud.spectator.active and not (hud.results as Control).visible and is_equal_approx(_duck(), 1.0),
			"ASSISTIR: esconde o resultado, abre o modo espectador e devolve o som")
		var followed: RaceEntry = manager.entries[hud.spectator.follow]
		_check(followed != pe and not followed.finished, "seguindo um carro que ainda não terminou (%s)" % followed.name)
		hud.spectator.exit()
		await create_timer(0.9).timeout
		_check(not hud.spectator.active and (hud.results as Control).visible and is_equal_approx(_duck(), 0.1),
			"saindo do modo espectador o resultado volta (e os motores baixam de novo)")
	var keep: Button = null
	for b in hud.results.find_children("*", "Button", true, false):
		if (b as Button).text == "Continuar dirigindo":
			keep = b
	_check(keep != null, "o resultado tem \"Continuar dirigindo\"")
	if keep:
		keep.pressed.emit()
		await create_timer(0.9).timeout
		_check(is_equal_approx(_duck(), 1.0), "que devolve o som dos motores (%.2f)" % _duck())
	RaceSettings.force_rain = -1
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://test_finish_screens_profile.cfg"))
	print("Falhas: %d" % failures)
	quit(1 if failures > 0 else 0)
