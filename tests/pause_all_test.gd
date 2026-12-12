extends SceneTree
## Pausa congela tudo (sem janela):  godot --headless --path . -s res://tests/pause_all_test.gd
## Pausa da corrida: nenhum som da pista segue tocando e a música para junto (volta de onde estava).
## Pausa da sala online (votação): a árvore pausa no cliente, e os menus (pausa, boxes, configurações)
## não a despausam ao fechar; ao retomar, tudo volta.

var failures := 0


func _check(ok: bool, msg: String) -> void:
	print(("  OK   " if ok else "  FALHA ") + msg)
	if not ok:
		failures += 1


func _initialize() -> void:
	RaceSettings.mode = RaceSettings.Mode.RACE
	RaceSettings.opponents = 2
	RaceSettings.laps = 3
	RaceSettings.skip_menu = true
	RaceSettings.force_rain = 1
	var profile := root.get_node_or_null("Profile") as PlayerProfile
	if profile:
		PlayerProfile.save_path = "user://test_pause_all_profile.cfg"
		profile.reset_profile()
	var scene := (load("res://scenes/tracks/monza.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	_run.call_deferred(scene.get_node("RaceManager"))


func _walk(n: Node, out: Array) -> void:
	out.append(n)
	for c in n.get_children():
		_walk(c, out)


## Sons da pista que ainda tocam (tocando e com o nó processando).
func _sounding(scene: Node) -> Array:
	var all: Array = []
	_walk(scene, all)
	var out := []
	for n in all:
		if (n is AudioStreamPlayer or n is AudioStreamPlayer2D or n is AudioStreamPlayer3D) and n.playing and n.can_process():
			out.append(str(scene.get_path_to(n)))
	return out


## Música parada pela pausa: algum tocador com stream_paused e nenhum tocando de fato.
func _music_held() -> bool:
	var music := root.get_node_or_null("Music")
	var held := false
	for p in music.get_children():
		if p is AudioStreamPlayer:
			if p.stream_paused:
				held = true
			elif p.playing:
				return false
	return held


func _music_running() -> bool:
	var music := root.get_node_or_null("Music")
	for p in music.get_children():
		if p is AudioStreamPlayer and p.playing and not p.stream_paused:
			return true
	return false


func _run(manager: RaceManager) -> void:
	var scene := manager.get_parent()
	var t := 0.0
	while manager.state != RaceManager.State.RACING and t < 40.0:
		await create_timer(0.1).timeout
		t += 0.1
	await create_timer(3.0).timeout
	_check(_music_running(), "correndo: a música toca")
	var playing_before := _sounding(scene).size()

	# Pausa do jogo (Start/Esc)
	manager.hud._toggle_pause()
	await create_timer(0.5, true).timeout
	var left := _sounding(scene)
	_check(paused and left.is_empty(), "pausado: nenhum som da pista toca (antes %d, agora %s)" % [playing_before, left])
	_check(_music_held(), "pausado: a música para")
	var pos := (root.get_node("Music").get_child(0) as AudioStreamPlayer).get_playback_position()
	await create_timer(1.0, true).timeout
	var pos2 := (root.get_node("Music").get_child(0) as AudioStreamPlayer).get_playback_position()
	_check(absf(pos2 - pos) < 0.05, "pausado: a música não anda (%.2f → %.2f s)" % [pos, pos2])
	manager.hud._toggle_pause()
	await create_timer(0.5).timeout
	_check(not paused and _music_running(), "despausado: o jogo e a música voltam")

	# Pausa da sala online (votação aprovada): simulada com o evento do servidor
	RaceManager.online_race = true
	manager.apply_net_event({"event": "paused", "paused": true, "max": 180.0})
	await create_timer(0.5, true).timeout
	_check(paused and RaceManager.net_hold, "sala pausada: a árvore pausa no cliente")
	_check(_sounding(scene).is_empty() and _music_held(), "sala pausada: sons e música param")
	manager.hud._toggle_pause()
	manager.hud._toggle_pause()
	_check(paused, "sala pausada: abrir e fechar o menu de pausa não despausa")
	manager.hud.ask_return_to_pit()
	manager.hud._close_pit_confirm(false)
	_check(paused, "sala pausada: abrir e fechar a pergunta dos boxes não despausa")
	var settings := root.get_node("Settings") as GameSettings
	settings.open_menu()
	await process_frame
	settings.toggle_menu()
	await process_frame
	_check(paused, "sala pausada: abrir e fechar as configurações não despausa")
	var before := manager.pause_left()
	manager.tick_pause(1.0)
	_check(is_equal_approx(before - manager.pause_left(), 1.0), "sala pausada: o relógio da pausa anda pelo tick_pause")
	manager.apply_net_event({"event": "paused", "paused": false, "max": 180.0})
	await create_timer(0.5).timeout
	_check(not paused and not RaceManager.net_hold and _music_running(), "sala retomada: a árvore e a música voltam")
	settings.open_menu()
	await process_frame
	_check(not paused, "online sem pausa da sala: as configurações não pausam")
	settings.toggle_menu()
	await process_frame
	RaceManager.online_race = false

	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://test_pause_all_profile.cfg"))
	print("Falhas: %d" % failures)
	quit(1 if failures > 0 else 0)
