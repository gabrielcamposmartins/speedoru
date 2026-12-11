extends SceneTree
## Tempo do pit stop, analógico direito no seletor de pneus e modo de câmera salvo (sem janela):
##   godot --headless --path . -s res://tests/pit_time_test.gd
## * a parada do jogador dura o tempo normal (2 a 4 s) mesmo com o carro amassado (o conserto sai
##   dentro dele) e só soma o tempo de recolocar peça quando falta alguma (arrancada numa batida);
## * o mesmo para os bots e quando o carro é levado ao box depois de uma batida (RaceControl);
## * seletor de pneus aberto no box: analógico direito para a direita = próximo pneu, para a
##   esquerda = anterior, um pneu por movimento; o botão da câmera não mexe mais no pneu;
## * o modo de câmera escolhido com o botão da câmera fica salvo e a câmera seguinte já nasce nele
##   (o segundo jogador da tela dividida tem o seu); a órbita e o modo espectador não gravam.

var failures := 0
var manager: RaceManager


func _check(ok: bool, msg: String) -> void:
	print(("  OK   " if ok else "  FALHA ") + msg)
	if not ok:
		failures += 1


func _initialize() -> void:
	var profile := root.get_node_or_null("Profile") as PlayerProfile
	if profile:
		PlayerProfile.save_path = "user://test_pittime_profile.cfg"
		profile.reset_profile()
	RaceSettings.track = "monza"
	RaceSettings.mode = RaceSettings.Mode.RACE
	RaceSettings.laps = 5
	RaceSettings.opponents = 2
	RaceSettings.quali_laps = 0
	RaceSettings.skip_menu = true
	RaceSettings.force_rain = 0
	var scene := (load("res://scenes/tracks/monza.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	manager = scene.get_node("RaceManager")
	_run.call_deferred()


## Sorteia a parada `n` vezes e devolve [menor, maior] tempo.
func _sample(e: RaceEntry, repair_time: float, n := 40) -> Array:
	var lo := INF
	var hi := 0.0
	for k in n:
		manager.begin_player_pit(e, repair_time)
		lo = minf(lo, e.pit_timer)
		hi = maxf(hi, e.pit_timer)
	return [lo, hi]


func _finish_stop(e: RaceEntry) -> void:
	var t := 0.0
	while e.in_pit_stop and t < 30.0:
		await physics_frame
		t += 1.0 / Engine.physics_ticks_per_second


## Primeira peça do carro que pode ser arrancada.
func _loose_piece(damage: CarDamage) -> String:
	for piece: String in damage._pieces:
		if damage._pieces[piece].detachable and not damage.detached.has(piece):
			return piece
	return ""


func _stick(value: float) -> void:
	var ev := InputEventJoypadMotion.new()
	ev.axis = JOY_AXIS_RIGHT_X
	ev.axis_value = value
	manager._input(ev)


func _run() -> void:
	while manager.state != RaceManager.State.RACING:
		await process_frame
	var pe := manager.player_entry
	var damage := pe.car.get_node("Damage") as CarDamage
	var lo_ok := RaceManager.PIT_STOP_MIN - 0.001
	var hi_ok := RaceManager.PIT_STOP_MAX + 0.001
	var swap := RaceManager.PART_SWAP_TIME
	await create_timer(1.0, false).timeout
	manager.teleport_to_box(pe)
	for k in 10:
		await physics_frame

	print("== Tempo do pit stop do jogador ==")
	var r := _sample(pe, 0.0)
	_check(r[0] >= lo_ok and r[1] <= hi_ok and damage.missing_parts() == 0, "carro inteiro: tempo normal (%.1f a %.1f s em 40 paradas)" % r)
	for piece: String in damage.health:
		damage.health[piece] = 0.4
	r = _sample(pe, 0.0)
	_check(damage.get_overall() < 0.97 and damage.missing_parts() == 0 and r[0] >= lo_ok and r[1] <= hi_ok,
		"carro amassado (dano %d%%), sem peça faltando: tempo normal (%.1f a %.1f s)" % [roundi((1.0 - damage.get_overall()) * 100.0), r[0], r[1]])

	print("== Analógico direito no seletor de pneus ==")
	_check(manager.tyre_select_mode(pe) == "pit", "parado no box o seletor de pneus está aberto")
	var before := int(pe.pit_compound)
	_stick(1.0)
	var next := int(pe.pit_compound)
	_check(next != before, "para a direita: próximo pneu (%s → %s)" % [CarConfig.COMPOUND_NAMES[before], CarConfig.COMPOUND_NAMES[next]])
	_stick(0.9)
	_stick(0.45)
	_stick(1.0)
	_check(int(pe.pit_compound) == next, "segurado para o lado vale um pneu só (precisa voltar ao centro)")
	_stick(0.0)
	_stick(-1.0)
	_check(int(pe.pit_compound) == before, "para a esquerda: volta ao anterior")
	_stick(0.0)
	_stick(-1.0)
	var wrapped := int(pe.pit_compound)
	_stick(0.0)
	_stick(1.0)
	_stick(0.0)
	_check(wrapped != before and int(pe.pit_compound) == before, "esquerda de novo e depois direita voltam ao mesmo pneu")
	var settings := root.get_node("Settings") as GameSettings
	var pad_event := settings.get_binding("camera_next", true)
	if pad_event is InputEventJoypadButton:
		var press := pad_event.duplicate() as InputEventJoypadButton
		press.pressed = true
		manager._input(press)
	_check(pad_event is InputEventJoypadButton and int(pe.pit_compound) == before, "o botão da câmera do controle não troca mais o pneu")

	print("== Conserto dentro do tempo normal; peça faltando demora mais ==")
	await _finish_stop(pe)
	_check(damage.get_overall() > 0.99 and pe.last_pit_time <= RaceManager.PIT_STOP_MAX + 0.3,
		"o carro amassado sai consertado no tempo normal (parada de %.1f s)" % pe.last_pit_time)
	var piece := _loose_piece(damage)
	damage.detach_piece(piece)
	await physics_frame
	_check(piece != "" and damage.missing_parts() >= 1, "peça arrancada: %s (%d faltando)" % [piece, damage.missing_parts()])
	r = _sample(pe, 0.0)
	_check(r[0] >= lo_ok + swap and r[1] <= hi_ok + swap, "com peça faltando a parada soma %.0f s (%.1f a %.1f s)" % [swap, r[0], r[1]])
	await _finish_stop(pe)
	_check(damage.missing_parts() == 0 and pe.last_pit_time >= RaceManager.PIT_STOP_MIN + swap - 0.3,
		"a peça volta ao carro (parada de %.1f s)" % pe.last_pit_time)

	print("== Bots ==")
	var bot_e: RaceEntry = manager.entries.filter(func(e: RaceEntry) -> bool: return e.bot != null)[0]
	var bot_damage := bot_e.car.get_node("Damage") as CarDamage
	bot_e.bot.set("_stop_timer", 3.0)
	manager.begin_pit_stop(bot_e)
	_check(is_equal_approx(float(bot_e.bot.get("_stop_timer")), 3.0), "bot com o carro inteiro: a parada fica no tempo sorteado")
	bot_e.in_pit_stop = false
	bot_damage.detach_piece(_loose_piece(bot_damage))
	bot_e.bot.set("_stop_timer", 3.0)
	manager.begin_pit_stop(bot_e)
	_check(is_equal_approx(float(bot_e.bot.get("_stop_timer")), 3.0 + swap), "bot com peça faltando: soma os mesmos %.0f s (%.1f s)" % [swap, float(bot_e.bot.get("_stop_timer"))])
	bot_e.bot.set("_stop_timer", 3.0 + RaceControl.REPAIR_TIME)
	manager.begin_pit_stop(bot_e)
	_check(is_equal_approx(float(bot_e.bot.get("_stop_timer")), 3.0 + RaceControl.REPAIR_TIME), "parada que já chega com o tempo do conserto não soma de novo")
	bot_e.in_pit_stop = false
	bot_e.car.repair()

	print("== Levado ao box depois de uma batida ==")
	var rc := manager.control
	rc.report_crash(pe)
	rc.send_to_pit(pe)
	_check(pe.in_pit_stop and pe.pit_timer >= lo_ok and pe.pit_timer <= hi_ok, "batido sem peça faltando: tempo normal (%.1f s)" % pe.pit_timer)
	await _finish_stop(pe)
	_check(not rc.is_involved(pe), "sai do box liberado")
	damage.detach_piece(_loose_piece(damage))
	await physics_frame
	rc.report_crash(pe)
	rc.send_to_pit(pe)
	_check(pe.in_pit_stop and pe.pit_timer >= lo_ok + RaceControl.REPAIR_TIME and pe.pit_timer <= hi_ok + RaceControl.REPAIR_TIME,
		"batido com peça faltando: soma o tempo do conserto (%.1f s)" % pe.pit_timer)
	await _finish_stop(pe)
	_check(damage.missing_parts() == 0 and not rc.is_involved(pe), "consertado e liberado")

	print("== Modo de câmera salvo ==")
	var was_persist := RaceCamera.persist
	var chase := int(RaceCamera.Mode.CHASE)
	var driver := int(RaceCamera.Mode.DRIVER)
	var hood := int(RaceCamera.Mode.HOOD)
	var t_cam := int(RaceCamera.Mode.T_CAM)
	_check(not was_persist, "sem janela (testes, servidor) o modo de câmera não é lido nem gravado")
	settings.set_value("race", "camera", driver, false)
	var plain := RaceCamera.new()
	root.add_child(plain)
	_check(int(plain.mode) == chase, "desligado: a câmera nasce no modo da cena")
	plain.free()
	RaceCamera.persist = true
	settings.set_value("race", "camera_2", t_cam, false)
	var cam := RaceCamera.new()
	root.add_child(cam)
	_check(int(cam.mode) == driver, "a câmera nasce no modo salvo (1ª pessoa)")
	cam.cycle_mode()
	_check(int(cam.mode) == hood and int(settings.get_value("race", "camera")) == hood, "o botão da câmera grava o modo novo (capô)")
	var cfg := ConfigFile.new()
	cfg.load(GameSettings.PATH)
	_check(int(cfg.get_value("race", "camera", -1)) == hood, "gravado no arquivo de configurações")
	cam.target = pe.car
	cam.set_mode(RaceCamera.Mode.ORBIT)
	_check(int(settings.get_value("race", "camera")) == hood, "a órbita não grava")
	cam.set_mode(RaceCamera.Mode.HOOD)
	cam.remember_mode = false
	cam.cycle_mode()
	_check(int(cam.mode) == chase and int(settings.get_value("race", "camera")) == hood, "no modo espectador trocar de câmera não grava")
	cam.free()
	var again := RaceCamera.new()
	root.add_child(again)
	_check(int(again.mode) == hood, "a câmera da corrida seguinte nasce no último modo escolhido")
	again.free()
	var second := RaceCamera.new()
	second.player_slot = 1
	root.add_child(second)
	_check(int(second.mode) == t_cam, "o segundo jogador da tela dividida tem o seu modo salvo")
	second.cycle_mode()
	_check(int(settings.get_value("race", "camera_2")) == driver and int(settings.get_value("race", "camera")) == hood,
		"e grava só o dele")
	second.free()
	settings.set_value("race", "camera", -1, false)
	var fresh := RaceCamera.new()
	fresh.mode = RaceCamera.Mode.CHASE_FAR
	root.add_child(fresh)
	_check(fresh.mode == RaceCamera.Mode.CHASE_FAR, "sem modo salvo vale o da cena")
	fresh.free()
	print("== Câmbio salvo junto com a câmera ==")
	var car := pe.car
	# (a câmera da própria corrida também segue este carro: fica de fora para o teste mexer sozinho)
	var scene_cams := root.find_children("*", "RaceCamera", true, false)
	for c: RaceCamera in scene_cams:
		c.remember_mode = false
	settings.set_value("race", "gearbox", -1, false)
	settings.set_value("race", "gearbox_2", -1, false)
	car.automatic = true
	var gcam := RaceCamera.new()
	root.add_child(gcam)
	gcam.target = car
	await process_frame
	await process_frame
	_check(car.automatic and int(settings.get_value("race", "gearbox")) == -1, "sem câmbio salvo o carro fica como está e nada é gravado")
	car.automatic = false
	await process_frame
	_check(int(settings.get_value("race", "gearbox")) == 0, "trocar para o manual grava o câmbio")
	gcam.free()
	car.automatic = true
	var gnext := RaceCamera.new()
	root.add_child(gnext)
	gnext.target = car
	await process_frame
	await process_frame
	_check(not car.automatic and int(settings.get_value("race", "gearbox")) == 0, "a corrida seguinte começa no câmbio salvo (manual)")
	car.automatic = true
	await process_frame
	_check(int(settings.get_value("race", "gearbox")) == 1, "voltar ao automático grava de novo")
	gnext.remember_mode = false
	await process_frame
	car.automatic = false
	await process_frame
	_check(int(settings.get_value("race", "gearbox")) == 1, "como espectador trocar o câmbio não grava")
	gnext.free()
	var g2 := RaceCamera.new()
	g2.player_slot = 1
	root.add_child(g2)
	g2.target = car
	await process_frame
	car.automatic = true
	await process_frame
	_check(int(settings.get_value("race", "gearbox_2")) == 1 and int(settings.get_value("race", "gearbox")) == 1,
		"o segundo jogador da tela dividida tem o seu câmbio salvo")
	g2.free()
	# (o arquivo de configurações do teste volta ao que era: sem modo nem câmbio salvo)
	settings.set_value("race", "gearbox", -1, false)
	settings.set_value("race", "gearbox_2", -1, false)
	settings.set_value("race", "camera_2", -1)
	RaceCamera.persist = was_persist
	for c: RaceCamera in scene_cams:
		if is_instance_valid(c):
			c.remember_mode = true

	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://test_pittime_profile.cfg"))
	print("Falhas: %d" % failures)
	quit(1 if failures > 0 else 0)
