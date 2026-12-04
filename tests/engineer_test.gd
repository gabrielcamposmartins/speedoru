extends SceneTree
## godot --headless --path . -s res://tests/engineer_test.gd
## Engenheiro no rádio (scripts/race/race_engineer.gd).
## 1. Regras das falas, com o relógio adiantado à mão: as falas de início/fim e de colisão saem
##    sempre e se alternam (nenhuma repete antes de todas terem sido ditas); as outras só com o
##    rádio livre e depois do intervalo de 10 a 30 s; fala obrigatória com o rádio ocupado entra
##    na fila; os avisos da direção de prova viram o evento certo; o painel mostra a expressão da
##    fala e a legenda em português.
## 2. Configurações: desligado não fala; só o áudio não cria o painel; só a foto cria.
## 3. Numa corrida de verdade (Monza, sem janela): fala no grid e na largada.
## Não grava as configurações do jogador.

const ENGINEER := preload("res://scripts/race/race_engineer.gd")

var failures := 0


func _check(ok: bool, msg: String) -> void:
	print(("  OK   " if ok else "  FALHA ") + msg)
	if not ok:
		failures += 1


func _initialize() -> void:
	_run.call_deferred()


## Engenheiro novo, ligado a um RaceManager solto (só os sinais), com falas de 1 s e sem áudio.
func _make(entry: Dictionary, holder: Node) -> Node:
	var m := RaceManager.new()
	var e := ENGINEER.new()
	holder.add_child(e)
	e.test_duration = 1.0
	e.set_meta("manager", m)
	if not e.setup(m, holder, entry):
		return null
	return e


func _advance(e: Node, seconds: float) -> void:
	var t := 0.0
	while t < seconds:
		e._process(0.1)
		t += 0.1


func _run() -> void:
	var list := ENGINEER.engineers()
	_check(list.size() >= 1, "há engenheiros no jogo (%d)" % list.size())
	if list.is_empty():
		print("Falhas: %d" % failures)
		quit(1)
		return
	var settings := root.get_node("Settings") as GameSettings
	for item: Dictionary in list:
		ENGINEER.set_mode(str(item["id"]), ENGINEER.Mode.BOTH, false)
	var entry: Dictionary = list.filter(func(x: Dictionary) -> bool: return x["id"] == "kaede").front() if list.any(
		func(x: Dictionary) -> bool: return x["id"] == "kaede") else list[0]
	var holder := Node.new()
	root.add_child(holder)

	print("== Falas ==")
	var e := _make(entry, holder)
	_check(e != null and not e.data.is_empty(), "engenheiro %s carregado" % entry["id"])
	var data: Dictionary = e.data
	var all_pt := true
	var all_audio := true
	for line: Dictionary in data["lines"]:
		if str(line.get("text", {}).get("pt", "")) == "":
			all_pt = false
		for lang: String in ENGINEER.LANGUAGES:
			var path := str(line.get("audio", {}).get(lang, ""))
			if path == "" or not FileAccess.file_exists(path):
				all_audio = false
	_check(all_pt, "toda fala tem legenda em português")
	_check(all_audio, "toda fala tem o áudio em inglês e em japonês no disco")
	# Colisão: sempre, alternando
	var pool: Array = e.lines_for("crash_heavy")
	var seen := {}
	var order := []
	for k in pool.size() * 2:
		e._collision_wait = 0.0
		var spoke: bool = e.say("crash_heavy")
		if k == 0:
			_check(spoke, "batida forte: fala")
		order.append(e.said[-1] if not e.said.is_empty() else "")
		_advance(e, 1.6)
	for k in pool.size():
		seen[order[k]] = true
	_check(seen.size() == pool.size(), "as %d falas de batida forte saem todas antes de repetir (%s)" % [pool.size(), ", ".join(order.slice(0, pool.size()))])
	_check(pool.size() < 2 or order[pool.size()] != order[pool.size() - 1], "a rodada seguinte não começa pela fala que acabou de sair")
	_check(e.said.size() == pool.size() * 2, "colisão falou todas as vezes, mesmo dentro do intervalo (%d de %d)" % [e.said.size(), pool.size() * 2])
	# Momento-chave: só com o rádio livre e depois do intervalo
	_advance(e, 31.0)
	var before: int = e.said.size()
	_check(e.say("overtake_made"), "ultrapassagem com o rádio livre: fala")
	_check(not e.say("overtaken"), "outro momento-chave enquanto ele fala: fica de fora")
	_advance(e, 1.6)
	_check(not e.speaking() and e._cooldown >= 10.0 - 0.3 and e._cooldown <= 30.0, "depois da fala, intervalo sorteado entre 10 e 30 s (%.1f s)" % e._cooldown)
	_check(not e.say("fastest_lap"), "momento-chave dentro do intervalo: não fala")
	_check(e.say("lights_out"), "fala de início dentro do intervalo: fala assim mesmo")
	e._collision_wait = 0.0
	_check(e.say("crash_heavy") and e.said.size() == before + 2, "fala de colisão com o rádio ocupado: entra na fila")
	_advance(e, 1.6)
	_check(e.said.size() == before + 3 and e.speaking(), "a fala da fila sai quando a anterior acaba")
	_check(e.say("finish_win") and e.said.size() == before + 4, "fala de fim corta a que está no ar e sai na hora")
	_advance(e, 32.0)
	_check(e.say("fastest_lap"), "passado o intervalo, o momento-chave fala")
	# Intervalos sorteados ficam todos entre 10 e 30 s
	var lo := 99.0
	var hi := 0.0
	for k in 40:
		e._end_line()
		lo = minf(lo, e._cooldown)
		hi = maxf(hi, e._cooldown)
	_check(lo >= 10.0 and hi <= 30.0 and hi - lo > 5.0, "40 intervalos sorteados: de %.1f a %.1f s" % [lo, hi])
	# Avisos da direção de prova
	var m: RaceManager = e.get_meta("manager")
	var me := RaceEntry.new()
	m.player_entry = me
	_advance(e, 31.0)
	e._collision_wait = 0.0
	m.infraction.emit(me, "COLISÃO  +5s", "Causou um acidente com SAT", true)
	var last: Dictionary = data["lines"].filter(func(l: Dictionary) -> bool: return l["id"] == e.said[-1]).front()
	_check(str(last["event"]) in ["collision_penalty", "contact_light", "crash_heavy"], "penalidade por colisão vira fala de colisão (%s)" % last["event"])
	_advance(e, 32.0)
	m.infraction.emit(me, "LIMITES DE PISTA", "Aviso 1/3", false)
	last = data["lines"].filter(func(l: Dictionary) -> bool: return l["id"] == e.said[-1]).front()
	_check(str(last["event"]).begins_with("track_limits"), "aviso de limites de pista vira a fala dele (%s)" % last["event"])
	var other := RaceEntry.new()
	_advance(e, 32.0)
	var count: int = e.said.size()
	m.infraction.emit(other, "LIMITES DE PISTA", "Aviso 1/3", false)
	_check(e.said.size() == count, "aviso de outro piloto não gera fala")
	# Painel: expressão da fala e legenda em português
	var panel := holder.find_child("EngineerRadio", true, false)
	_check(panel != null, "foto e áudio: o painel do retrato existe")
	if panel:
		_advance(e, 32.0)
		e.say("finish_win")
		last = data["lines"].filter(func(l: Dictionary) -> bool: return l["id"] == e.said[-1]).front()
		_check(panel.call("showing") and panel.call("expression") == str(last["expression"]),
			"o painel mostra a expressão da fala (%s)" % last["expression"])
		_check(panel.call("caption") == str(last["text"]["pt"]), "a legenda é o texto em português da fala")
		for ex in (data["portraits"] as Dictionary).keys():
			if panel.call("_texture", ex) == null:
				_check(false, "retrato da expressão %s não carregou" % ex)
		_check((data["portraits"] as Dictionary).size() >= 5, "retratos de %d expressões" % (data["portraits"] as Dictionary).size())
	var bus := AudioServer.get_bus_index("Radio")
	_check(bus >= 0 and AudioServer.get_bus_effect_count(bus) >= 6, "canal Radio criado com o filtro de rádio (%d efeitos)" % AudioServer.get_bus_effect_count(bus))
	# Voz de rádio ajustável: as características viram os parâmetros dos efeitos do canal
	var hp := AudioServer.get_bus_effect(bus, 0) as AudioEffectHighPassFilter
	var lp := AudioServer.get_bus_effect(bus, 1) as AudioEffectLowPassFilter
	var eq := AudioServer.get_bus_effect(bus, 2) as AudioEffectEQ6
	ENGINEER.ensure_bus({"low_cut": 450.0, "high_cut": 2800.0, "body": -3.0, "mids": 5.0, "presence": 2.0, "drive": 0.0, "crush": 0.5, "compress": 0.0})
	_check(is_equal_approx(hp.cutoff_hz, 450.0) and is_equal_approx(lp.cutoff_hz, 2800.0), "cortes de graves e de agudos aplicados (%d e %d Hz)" % [hp.cutoff_hz, lp.cutoff_hz])
	_check(is_equal_approx(hp.resonance, 0.5) and is_equal_approx(lp.resonance, 0.5), "filtros sem ressonância (sem pico estridente no corte)")
	_check(is_equal_approx(eq.get_band_gain_db(2), -3.0) and is_equal_approx(eq.get_band_gain_db(3), 5.0) and is_equal_approx(eq.get_band_gain_db(4), 2.0),
		"timbre aplicado: corpo %.0f, médios %.0f e presença %.0f dB" % [eq.get_band_gain_db(2), eq.get_band_gain_db(3), eq.get_band_gain_db(4)])
	_check(not AudioServer.is_bus_effect_enabled(bus, 3) and AudioServer.is_bus_effect_enabled(bus, 4) and not AudioServer.is_bus_effect_enabled(bus, 5),
		"saturação e compressão em zero desligam os efeitos; serrilhado ligado")
	var limits: Dictionary = ENGINEER.radio_params({"low_cut": 5.0, "high_cut": 99999.0, "mids": "x", "hiss": 3.0})
	_check(is_equal_approx(limits["low_cut"], 60.0) and is_equal_approx(limits["high_cut"], 9000.0) and is_equal_approx(limits["hiss"], 1.0)
		and is_equal_approx(limits["mids"], ENGINEER.RADIO_DEFAULT["mids"]), "valores fora da faixa são limitados; o que não é número fica no padrão")
	_check(ENGINEER.hiss_db(1.0) > ENGINEER.hiss_db(0.0) + 15.0, "mais chiado, mais volume dele (%.0f → %.0f dB)" % [ENGINEER.hiss_db(0.0), ENGINEER.hiss_db(1.0)])
	var wanted: Dictionary = ENGINEER.radio_params(data.get("radio"))
	_check(e.radio == wanted, "o engenheiro usa a voz de rádio da ficha dele (graves %d Hz, agudos %d Hz)" % [e.radio["low_cut"], e.radio["high_cut"]])
	ENGINEER.ensure_bus(e.radio)
	_check(is_equal_approx(hp.cutoff_hz, float(wanted["low_cut"])) and is_equal_approx(lp.cutoff_hz, float(wanted["high_cut"])), "canal de volta à voz de rádio do engenheiro")
	_check(float(ENGINEER.RADIO_DEFAULT["low_cut"]) <= 350.0 and float(ENGINEER.RADIO_DEFAULT["presence"]) <= 0.0,
		"padrão menos agudo: graves a partir de %d Hz e presença de %.0f dB" % [ENGINEER.RADIO_DEFAULT["low_cut"], ENGINEER.RADIO_DEFAULT["presence"]])

	print("== Configurações ==")
	for c in holder.get_children():
		c.queue_free()
	await process_frame
	ENGINEER.set_mode(str(entry["id"]), ENGINEER.Mode.AUDIO, false)
	var only_audio := _make(entry, holder)
	_check(only_audio != null and holder.find_child("EngineerRadio", true, false) == null, "só o áudio: fala, sem painel")
	for c in holder.get_children():
		c.queue_free()
	await process_frame
	ENGINEER.set_mode(str(entry["id"]), ENGINEER.Mode.PHOTO, false)
	var only_photo := _make(entry, holder)
	_check(only_photo != null and holder.find_child("EngineerRadio", true, false) != null, "só a foto: painel, sem áudio")
	for item: Dictionary in list:
		ENGINEER.set_mode(str(item["id"]), ENGINEER.Mode.OFF, false)
	_check(ENGINEER.pick().is_empty(), "todos desligados: nenhum engenheiro na corrida")
	ENGINEER.set_mode(str(entry["id"]), ENGINEER.Mode.BOTH, false)
	_check(str(ENGINEER.pick().get("id", "")) == str(entry["id"]), "só um ligado: é ele o da corrida")
	settings.set_value("engineer", "volume", 0.0, false)
	ENGINEER.ensure_bus()
	_check(AudioServer.is_bus_mute(AudioServer.get_bus_index("Radio")), "volume da voz em zero: canal da voz mudo")
	var fx_bus := AudioServer.get_bus_index("RadioFx")
	_check(fx_bus >= 0 and not AudioServer.is_bus_mute(fx_bus), "os efeitos do rádio têm canal próprio e continuam com a voz em zero")
	_check(AudioServer.get_bus_effect_count(fx_bus) == AudioServer.get_bus_effect_count(AudioServer.get_bus_index("Radio")),
		"o canal dos efeitos passa pela mesma voz de rádio")
	settings.set_value("engineer", "volume", 1.0, false)
	settings.set_value("engineer", "fx_volume", 0.5, false)
	ENGINEER.ensure_bus()
	var voice_db := AudioServer.get_bus_volume_db(AudioServer.get_bus_index("Radio"))
	var fx_db := AudioServer.get_bus_volume_db(fx_bus)
	_check(is_equal_approx(voice_db - fx_db, -linear_to_db(0.5)), "efeitos a 50%%: %.1f dB abaixo da voz, que não muda" % (voice_db - fx_db))
	settings.set_value("engineer", "fx_volume", 0.0, false)
	ENGINEER.ensure_bus()
	_check(AudioServer.is_bus_mute(fx_bus) and not AudioServer.is_bus_mute(AudioServer.get_bus_index("Radio")), "efeitos em zero: só o canal deles fica mudo")
	settings.set_value("engineer", "fx_volume", 1.0, false)
	ENGINEER.ensure_bus()
	if is_instance_valid(only_photo):
		_check(only_photo._voice.bus == &"Radio" and only_photo._fx.bus == &"RadioFx" and only_photo._hiss.bus == &"RadioFx" and only_photo._roger.bus == &"RadioFx",
			"a voz toca no canal Radio; clique, chiado e bipe no RadioFx")
	# Arquivo de configurações de antes do volume separado: o volume único vale para os dois
	var had := FileAccess.file_exists(GameSettings.PATH)
	var backup := FileAccess.get_file_as_bytes(GameSettings.PATH) if had else PackedByteArray()
	var old_cfg := ConfigFile.new()
	old_cfg.set_value("engineer", "volume", 0.4)
	old_cfg.save(GameSettings.PATH)
	settings.load_settings()
	_check(is_equal_approx(float(settings.get_value("engineer", "volume")), 0.4) and is_equal_approx(float(settings.get_value("engineer", "fx_volume")), 0.4),
		"configuração antiga (só \"volume\"): voz e efeitos ficam no valor salvo")
	old_cfg.set_value("engineer", "fx_volume", 0.9)
	old_cfg.save(GameSettings.PATH)
	settings.load_settings()
	_check(is_equal_approx(float(settings.get_value("engineer", "volume")), 0.4) and is_equal_approx(float(settings.get_value("engineer", "fx_volume")), 0.9),
		"configuração nova: cada volume com o seu valor")
	if had:
		var f := FileAccess.open(GameSettings.PATH, FileAccess.WRITE)
		f.store_buffer(backup)
		f.close()
	else:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(GameSettings.PATH))
	settings.load_settings()
	for item: Dictionary in list:
		ENGINEER.set_mode(str(item["id"]), ENGINEER.Mode.OFF, false)
	ENGINEER.set_mode(str(entry["id"]), ENGINEER.Mode.BOTH, false)
	for c in holder.get_children():
		c.queue_free()

	print("== Corrida ==")
	RaceSettings.mode = RaceSettings.Mode.RACE
	RaceSettings.opponents = 3
	RaceSettings.laps = 3
	RaceSettings.skip_menu = true
	# Tempo seco: sem isto a corrida tem 10% de chance de chuva e o teste muda de uma rodada para outra
	RaceSettings.force_rain = 0
	RaceSettings.track = "monza"
	var scene := (load("res://scenes/tracks/monza.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	current_scene = scene
	var manager := scene.get_node("RaceManager") as RaceManager
	var t := 0.0
	while manager.state != RaceManager.State.RACING and t < 90.0:
		await create_timer(0.2).timeout
		t += 0.2
	var eng: Node = manager.hud.engineer if manager.hud else null
	_check(eng != null, "a corrida tem engenheiro (%s)" % (eng.data.get("id", "?") if eng else "nenhum"))
	if eng:
		await create_timer(1.0).timeout
		var events := []
		for id: String in eng.said:
			events.append(str(eng.data["lines"].filter(func(l: Dictionary) -> bool: return l["id"] == id).front()["event"]))
		_check(events.size() >= 1 and (events[0] in ["grid", "grid_pole"] or str(events[0]).begins_with("track_")), "primeira fala: a do grid (%s)" % ", ".join(events))
		_check("lights_out" in events, "largada: a fala sai na hora (corta a do grid se ainda estava no ar)")
		_check(scene.find_child("EngineerRadio", true, false) != null, "painel do rádio no HUD")
	print("Falhas: %d" % failures)
	quit(1 if failures > 0 else 0)
