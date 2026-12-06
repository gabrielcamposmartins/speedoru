extends SceneTree
## Tutorial (sem janela):
##   godot --headless --path . -s res://tests/tutorial_test.gd
## Abre o tutorial como o botão do menu (treino livre em Monza, sem bots) e passa pelas etapas:
## * o Gerald fala no rádio (engenheiro do tutorial, só com as falas pedidas) e o quadro da tarefa
##   aparece; todas as falas "tutorial_*" existem, com voz em inglês e japonês;
## * as tarefas de verdade avançam a etapa: velocidade, freio, câmera, câmbio, controle de tração,
##   pneus, balanço de freio, recolocar o carro (as de distância/boxes são puladas pela pausa);
## * a pausa do tutorial tem "Pular esta etapa", "Recomeçar o tutorial" e "Sair do tutorial";
## * no fim, o tutorial termina (sinal completed) e cada etapa teve a sua fala.

var scene: Node3D
var manager: RaceManager
var failures := 0
var tut: Node


func _check(ok: bool, msg: String) -> void:
	print(("  OK   " if ok else "  FALHA ") + msg)
	if not ok:
		failures += 1


func _initialize() -> void:
	RaceSettings.tutorial = true
	RaceSettings.mode = RaceSettings.Mode.PRACTICE
	RaceSettings.track = "monza"
	RaceSettings.time_of_day = 0
	RaceSettings.local_players = 1
	RaceSettings.skip_menu = true
	RaceSettings.force_rain = 0
	Engine.max_physics_steps_per_frame = 200
	var profile := root.get_node_or_null("Profile") as PlayerProfile
	if profile:
		PlayerProfile.save_path = "user://test_tutorial_profile.cfg"
		profile.reset_profile()
	scene = (load(RaceSettings.track_scene(RaceSettings.track)) as PackedScene).instantiate()
	root.add_child(scene)
	manager = scene.get_node("RaceManager")
	_run.call_deferred()


func _step_id() -> String:
	return str((tut.call("step") as Array)[0])


## Espera a etapa mudar para `id` (s de jogo).
func _wait_step(id: String, timeout := 40.0) -> bool:
	var t := 0.0
	while _step_id() != id and t < timeout:
		await physics_frame
		t += 1.0 / Engine.physics_ticks_per_second
	return _step_id() == id


func _tap(action: String) -> void:
	Input.action_press(action)
	await physics_frame
	await physics_frame
	Input.action_release(action)
	await physics_frame


## Põe o carro a `kmh` ao longo da pista (reta principal) por alguns passos.
func _speed(kmh: float, frames := 12) -> void:
	var car := manager.player
	for k in frames:
		var dir := manager.track.path.tangent_at(manager.track.path.project(car.global_position).x)
		car.linear_velocity = dir * kmh / 3.6
		await physics_frame


func _run() -> void:
	while manager.state != RaceManager.State.PRACTICE or manager.tutorial == null:
		await process_frame
	tut = manager.tutorial
	var eng: Node = tut.get("engineer")
	print("== Tutorial ==")
	_check(eng != null and str((eng.get("data") as Dictionary).get("id", "")) == "genzo", "o Gerald está no rádio")
	_check(manager.hud.engineer == null, "sem o engenheiro sorteado da corrida (só o do tutorial)")
	_check(tut.get("panel") != null and (tut.get("panel") as Control).is_inside_tree(), "quadro da tarefa na tela")
	_check(_step_id() == "intro" and (eng.get("said") as Array).has("tutorial_intro"), "começa pela apresentação")
	# Falas e vozes
	var ids := {}
	var missing := []
	for line: Dictionary in (eng.get("data") as Dictionary).get("lines", []):
		var id := str(line.get("id", ""))
		if not id.begins_with("tutorial_"):
			continue
		ids[id] = true
		var audio: Dictionary = line.get("audio", {})
		for lang in ["en", "ja"]:
			var p := str(audio.get(lang, ""))
			if p == "" or not FileAccess.file_exists(p):
				missing.append("%s/%s" % [id, lang])
	var needed := ["tutorial_good_01", "tutorial_good_02", "tutorial_good_03", "tutorial_hint_offtrack", "tutorial_hint_limiter", "tutorial_hint_slow"]
	for sid in tut.call("step_ids"):
		needed.append("tutorial_" + str(sid))
	var absent := needed.filter(func(n: String) -> bool: return not ids.has(n))
	_check(absent.is_empty(), "todas as falas do tutorial existem na ficha do Gerald (%d; faltam %s)" % [ids.size(), absent])
	_check(missing.is_empty(), "com voz em inglês e japonês (sem voz: %s)" % [missing])
	eng.set("test_duration", 0.05)
	# Pausa do tutorial
	manager.hud._toggle_pause()
	var names := []
	for c in manager.hud.pause_menu.find_children("*", "Button", true, false):
		names.append((c as Button).text)
	_check(names.has("Pular esta etapa") and names.has("Recomeçar o tutorial") and names.has("Sair do tutorial"),
		"pausa do tutorial com pular / recomeçar / sair (%s)" % [names])
	manager.hud._toggle_pause()
	manager.player.player_controlled = true
	_check(await _wait_step("throttle", 30.0), "a apresentação passa sozinha")
	await _speed(160.0)
	_check(await _wait_step("brake", 15.0), "acelerar até 150 km/h passa a etapa")
	await _speed(120.0, 6)
	await _speed(50.0, 6)
	_check(await _wait_step("steer", 15.0), "frear de 110 para 60 passa a etapa")
	tut.call("skip_step")
	_check(_step_id() == "line", "pular etapa pela pausa")
	tut.call("skip_step")
	_check(await _wait_step("camera", 5.0), "etapa da câmera")
	await create_timer(0.3, false).timeout
	await _tap("camera_next")
	_check(await _wait_step("gears", 10.0), "trocar a câmera passa a etapa")
	var car := manager.player
	await create_timer(0.3, false).timeout
	var was_auto := car.automatic
	await _tap("toggle_gearbox")
	await _tap("shift_up")
	await _tap("toggle_gearbox")
	if not await _wait_step("tc", 10.0):
		print("    câmbio: automático antes %s, agora %s, tarefa %s" % [was_auto, car.automatic, tut.get("_acc")])
	_check(_step_id() == "tc", "manual, uma marcha e de volta ao automático passa a etapa")
	await create_timer(0.3, false).timeout
	await _tap("toggle_tc")
	await _tap("toggle_tc")
	_check(await _wait_step("drs", 10.0), "desligar e ligar o controle de tração passa a etapa")
	tut.call("skip_step")
	tut.call("skip_step")
	_check(_step_id() == "tyres", "etapa dos pneus")
	var t := 0.0
	while _step_id() == "tyres" and t < 15.0:
		var temps := car.tire_temp
		for i in 4:
			temps[i] = 100.0
		car.tire_temp = temps
		await physics_frame
		t += 1.0 / Engine.physics_ticks_per_second
	_check(await _wait_step("limits", 5.0), "pneus na janela passa a etapa")
	_check(await _wait_step("bias", 15.0), "a etapa só de ouvir (limites) passa sozinha")
	await create_timer(0.3, false).timeout
	await _tap("brake_bias_forward")
	await _tap("brake_bias_rearward")
	_check(await _wait_step("reset", 10.0), "balanço de freio para os dois lados passa a etapa")
	await create_timer(0.3, false).timeout
	await _tap("reset_car")
	_check(await _wait_step("pit_in", 10.0), "recolocar o carro passa a etapa")
	var done := {"v": false}
	tut.connect("completed", func() -> void: done["v"] = true)
	for k in 4:
		tut.call("skip_step")
	_check(_step_id() == "end" and not bool(tut.call("can_skip")), "a última etapa não se pula")
	t = 0.0
	while not done["v"] and t < 20.0:
		await physics_frame
		t += 1.0 / Engine.physics_ticks_per_second
	_check(done["v"] and bool(tut.call("finished")), "o tutorial termina")
	var said: Array = eng.get("said")
	var spoken := needed.filter(func(n: String) -> bool: return said.has(n) and not n.contains("hint") and not n.contains("good"))
	_check(spoken.size() == int(tut.call("step_count")), "cada etapa teve a sua fala (%d de %d)" % [spoken.size(), int(tut.call("step_count"))])
	_check(said.any(func(n: String) -> bool: return n.begins_with("tutorial_good")), "e um \"boa\" depois das tarefas")
	RaceSettings.tutorial = false
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://test_tutorial_profile.cfg"))
	print("Falhas: %d" % failures)
	quit(1 if failures > 0 else 0)
