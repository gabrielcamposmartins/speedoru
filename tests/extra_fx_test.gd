extends SceneTree
## Efeitos extras e sons (sem janela): catálogo (tipo "fx" com fogo de escapamento e raios, cores de
## opção; tipo "signal" = Sons, com as buzinas), perfil (equipar, cor por efeito, trava, os Raios que
## eram aura, servidor antigo), os momentos em que o efeito dispara (Trigger), o nó no carro, as
## buzinas geradas e as abas do Estúdio e da Galeria; e a aura "Raios no chão" (a faixa de raios que
## fica no asfalto atrás das rodas traseiras). Usa um perfil de teste.
##   godot --headless --path . -s res://tests/extra_fx_test.gd [-- <pasta para gravar as buzinas em .wav>]

const EXTRA_FX := preload("res://scripts/car/car_extra_fx.gd")

var failures := 0


func _check(ok: bool, msg: String) -> void:
	print(("  OK   " if ok else "  FALHA ") + msg)
	if not ok:
		failures += 1


func _initialize() -> void:
	_run.call_deferred()


func _frames(n: int) -> void:
	for k in n:
		await process_frame


## Espera em tempo de verdade (sem janela os quadros passam muito mais depressa que 60 por segundo).
func _wait(seconds: float) -> void:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < seconds * 1000.0:
		await process_frame


## Amostras (−1 a 1) de um som de 16 bits mono.
func _samples(wav: AudioStreamWAV) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(wav.data.size() / 2)
	for i in out.size():
		out[i] = wav.data.decode_s16(i * 2) / 32768.0
	return out


## Maior valor absoluto das amostras entre dois instantes (s).
func _peak(s: PackedFloat32Array, rate: int, from: float, to: float) -> float:
	var top := 0.0
	for i in range(int(from * rate), mini(int(to * rate), s.size())):
		top = maxf(top, absf(s[i]))
	return top


func _tiles(node: Node) -> Array:
	var out := []
	for c in node.find_children("*", "Button", true, false):
		if c is StudioPanel.OptionTile and not c.is_queued_for_deletion():
			out.append(c)
	return out


## Acompanha a força do efeito por [param seconds] s: quantas vezes acendeu, o maior tempo aceso direto
## e o menor tempo apagado entre duas acesas (s).
func _watch(fx: Node, seconds: float) -> Dictionary:
	var out := {"starts": 0, "longest_on": 0.0, "shortest_off": 99.0}
	var was_on := false
	var since := Time.get_ticks_usec()
	var t0 := since
	while Time.get_ticks_usec() - t0 < seconds * 1000000.0:
		await process_frame
		var on := float(fx.call("level")) > 0.02
		if on == was_on:
			continue
		var now := Time.get_ticks_usec()
		var span := (now - since) / 1000000.0
		if on:
			out["starts"] += 1
			if out["starts"] > 1:
				out["shortest_off"] = minf(out["shortest_off"], span)
		else:
			out["longest_on"] = maxf(out["longest_on"], span)
		since = now
		was_on = on
	if was_on:
		out["longest_on"] = maxf(out["longest_on"], (Time.get_ticks_usec() - since) / 1000000.0)
	return out


## Quantos sons de estouro do escapamento o carro tem carregados nos tocadores de sons curtos.
func _bangs(audio: CarAudio) -> int:
	var n := 0
	for player: AudioStreamPlayer3D in audio._pool:
		for shot in ["backfire_1", "backfire_2", "backfire_3"]:
			if player.stream != null and player.stream == audio._shots[shot]:
				n += 1
	return n


## Discos de cor (StudioPanel.ColorSwatch) à vista num painel.
func _swatches(node: Node) -> Array:
	var out := []
	for c in node.find_children("*", "Button", true, false):
		if c is StudioPanel.ColorSwatch and not c.is_queued_for_deletion() and (c as Control).is_visible_in_tree():
			out.append(c)
	return out


func _run() -> void:
	await process_frame
	var profile := root.get_node("Profile") as PlayerProfile
	PlayerProfile.save_path = "user://test_extra_fx.cfg"
	profile.reset_profile()

	# --- Catálogo
	_check(ShopCatalog.type_info("fx")[1] == "Efeitos extras" and ShopCatalog.type_info("signal")[1] == "Sons",
		"tipos: Efeitos extras (fx) e Sons (signal)")
	var fx_items := ShopCatalog.items_of_type("fx")
	_check(fx_items.size() == 2 and "fx_exhaust_fire" in fx_items and "trail_lightning" in fx_items,
		"efeitos extras: fogo de escapamento e raios %s" % [fx_items])
	var fx_ok := true
	for id in fx_items:
		var effect := ShopCatalog.effect_of(id)
		if not EXTRA_FX.EFFECTS.has(effect) or ShopCatalog.fx_colors(effect).size() < 4 or not ShopCatalog.ITEMS[id]["roulette"] in ShopCatalog.shop_roulettes():
			fx_ok = false
		for o: Array in ShopCatalog.fx_colors(effect):
			if not Color.html_is_valid(str(o[1])) or str(o[0]) == "":
				fx_ok = false
	_check(fx_ok, "todo efeito extra existe, cai numa roleta da loja e tem cores de opção")
	_check(not CarParticles.EFFECTS.has("lightning") and not "trail_lightning" in ShopCatalog.items_of_type("trail"),
		"os raios saíram das auras")
	_check(ShopCatalog.fx_color("exhaust_fire", "").to_html(false) == "ff7a1a"
		and ShopCatalog.fx_color("exhaust_fire", "3a8dff").to_html(false) == "3a8dff"
		and ShopCatalog.fx_color("exhaust_fire", "123456").to_html(false) == "ff7a1a"
		and ShopCatalog.fx_color("lightning", "nada").to_html(false) == "8fd8ff",
		"cor do efeito: a pedida se for opção, senão a padrão")
	var horns := []
	for id in ShopCatalog.items_of_type("signal"):
		if ShopCatalog.signal_of(id) in CarSignalSounds.HORNS:
			horns.append(id)
			if not ShopCatalog.ITEMS[id]["roulette"] in ShopCatalog.shop_roulettes():
				fx_ok = false
	_check(horns.size() == 2 and fx_ok and ShopCatalog.signal_of("signal_police") == "police",
		"sons: duas buzinas nas roletas da loja e a Sirene %s" % [horns])

	# --- Perfil
	var cfg := CarConfig.new()
	profile.equip_fx("fx_exhaust_fire")
	_check(profile.equipped["fx"] == "", "efeito não ganho é recusado")
	profile.owned["fx_exhaust_fire"] = true
	profile.owned["trail_lightning"] = true
	profile.owned["trail_fire"] = true
	profile.equip_fx("fx_exhaust_fire")
	profile.equip_fx("trail_fire")
	profile.apply_to_config(cfg)
	_check(profile.equipped["fx"] == "fx_exhaust_fire" and cfg.extra_fx == "exhaust_fire" and cfg.extra_fx_color.to_html(false) == "ff7a1a",
		"efeito ganho é equipado e chega ao carro na cor padrão (item de outro tipo, não)")
	profile.set_fx_color("exhaust_fire", Color("3a8dff"))
	profile.apply_to_config(cfg)
	_check(cfg.extra_fx_color.to_html(false) == "3a8dff", "cor de opção escolhida chega ao carro")
	profile.set_fx_color("exhaust_fire", Color("123456"))
	profile.apply_to_config(cfg)
	_check(cfg.extra_fx_color.to_html(false) == "ff7a1a", "cor fora das opções volta à padrão")
	profile.set_fx_color("exhaust_fire", Color("b14dff"))
	profile.set_fx_color("lightning", Color("ffe14d"))
	profile.equip_fx("trail_lightning")
	profile.apply_to_config(cfg)
	var bolt_ok := cfg.extra_fx == "lightning" and cfg.extra_fx_color.to_html(false) == "ffe14d"
	profile.equip_fx("fx_exhaust_fire")
	profile.apply_to_config(cfg)
	_check(bolt_ok and cfg.extra_fx_color.to_html(false) == "b14dff", "cada efeito guarda a sua cor")
	profile.equip_trail("trail_fire")
	profile.apply_to_config(cfg)
	_check(cfg.trail == "fire" and cfg.extra_fx == "exhaust_fire", "aura e efeito extra ao mesmo tempo")
	profile.equip_trail("trail_lightning")
	_check(profile.equipped["trail"] == "trail_fire", "os raios não equipam mais como aura")
	profile.owned.erase("fx_exhaust_fire")
	profile.clamp_equipped()
	profile.apply_to_config(cfg)
	_check(profile.equipped["fx"] == "" and cfg.extra_fx == "", "trava: efeito perdido sai do carro")
	# Perfil antigo com os Raios como aura: viram o efeito extra equipado
	profile.equipped["trail"] = "trail_lightning"
	profile.equipped["fx"] = ""
	profile.clamp_equipped()
	_check(profile.equipped["trail"] == "" and profile.equipped["fx"] == "trail_lightning", "raios equipados como aura passam para efeito extra")
	var clean := PlayerProfile.sanitize_equipped({"fx": "fx_exhaust_fire",
		"fx_colors": {"exhaust_fire": "3A8DFF", "lightning": "123456", "nada": "ffffff"}})
	_check(clean["fx"] == "fx_exhaust_fire" and clean["fx_colors"] == {"exhaust_fire": "3a8dff"}
		and PlayerProfile.sanitize_equipped({"fx": "trail_fire", "fx_colors": 3})["fx"] == ""
		and PlayerProfile.sanitize_equipped({"trail": "trail_lightning"})["fx"] == "trail_lightning",
		"efeito e cores passam pela validação do servidor")
	# Conectado a um servidor de versão anterior (não manda os campos novos): vale o do aparelho
	profile.owned["fx_exhaust_fire"] = true
	profile.equip_fx("fx_exhaust_fire")
	profile.set_fx_color("exhaust_fire", Color("3dff7a"))
	var old_server := profile.to_dict()
	(old_server["equipped"] as Dictionary).erase("fx")
	(old_server["equipped"] as Dictionary).erase("fx_colors")
	profile.mode = "remote"
	profile.from_dict(old_server)
	_check(profile.equipped["fx"] == "fx_exhaust_fire" and profile.fx_color("exhaust_fire").to_html(false) == "3dff7a",
		"servidor que não conhece o efeito extra não o tira do carro")
	profile.mode = "local"
	profile.from_dict(old_server)
	_check(profile.equipped["fx"] == "", "fora da conexão, o que não vem na conta não fica")
	# Sons: buzina equipada chega ao carro
	profile.owned["signal_horn"] = true
	profile.equip_signal("signal_horn")
	profile.apply_to_config(cfg)
	_check(cfg.pass_light == "horn", "buzina equipada chega ao carro")
	# Aura com cores de opção (Raios no chão): a cor fica junto com as dos efeitos extras
	profile.owned["trail_volt"] = true
	profile.equip_trail("trail_volt")
	profile.apply_to_config(cfg)
	var volt_default := cfg.trail_color.to_html(false)
	profile.set_fx_color("volt", Color("ff5a4d"))
	profile.apply_to_config(cfg)
	_check(ShopCatalog.fx_colors("volt").size() >= 4 and cfg.trail == "volt" and volt_default == "8fd8ff"
		and cfg.trail_color.to_html(false) == "ff5a4d" and ShopCatalog.fx_colors("fire").is_empty(),
		"raios no chão: têm cores de opção e a escolhida chega ao carro (as outras auras não têm)")
	profile.equip_trail("")

	# --- Momentos (Trigger)
	var dt := 1.0 / 60.0
	var tr := EXTRA_FX.Trigger.new()
	var limit := 11900.0
	var seen := []
	for step in [[1, 9000.0, 1.0], [2, 9000.0, 1.0], [3, 9000.0, 1.0], [2, 9000.0, 1.0], [0, 6000.0, 0.0], [1, 6000.0, 0.0]]:
		seen.append(tr.step(step[0], step[1], step[2], limit, dt)[0])
	_check(seen == ["", "up", "up", "down", "", ""], "trocas: sobe = up, reduz = down, neutro e engatar a 1ª não contam %s" % [seen])
	tr = EXTRA_FX.Trigger.new()
	seen = []
	for k in 30:
		seen.append(tr.step(3, 7000.0, 0.0, limit, dt)[0])
	for k in 30:
		seen.append(tr.step(3, 7000.0, 1.0, limit, dt)[0])
	_check(seen.count("stomp") == 1 and seen[30] == "stomp", "pisar fundo depois de 0,5 s aliviado: um estouro, na hora")
	seen = []
	for k in 6:
		seen.append(tr.step(3, 7000.0, 0.0, limit, dt)[0])
	for k in 30:
		seen.append(tr.step(3, 7000.0, 1.0, limit, dt)[0])
	_check(not "stomp" in seen, "aliviar só um instante (0,1 s) e voltar não conta como pisada")
	tr = EXTRA_FX.Trigger.new()
	seen = []
	for k in 20:
		seen.append(tr.step(5, 11000.0, 1.0, limit, dt)[0])
	for k in 20:
		seen.append(tr.step(5, 10800.0, 0.0, limit, dt)[0])
	_check(seen.count("lift") == 1 and seen[20] == "lift", "aliviar em giro alto: um estouro")
	tr = EXTRA_FX.Trigger.new()
	seen = []
	for k in 20:
		seen.append(tr.step(5, 6500.0, 1.0, limit, dt)[0])
	for k in 20:
		seen.append(tr.step(5, 6400.0, 0.0, limit, dt)[0])
	_check(not "lift" in seen, "aliviar em giro baixo não estoura")
	tr = EXTRA_FX.Trigger.new()
	_check(tr.step(4, limit - 300.0, 1.0, limit, dt)[1] and not tr.step(4, limit - 700.0, 1.0, limit, dt)[1]
		and not tr.step(4, limit - 100.0, 0.3, limit, dt)[1] and not tr.step(-1, limit, 1.0, limit, dt)[1],
		"no limite da marcha: giro encostado no limite e acelerando (a ré não conta)")
	_check(tr.step(0, 12000.0, 1.0, 12125.0, dt)[1] and not tr.step(0, 9000.0, 1.0, 12125.0, dt)[1]
		and not tr.step(0, 12000.0, 0.2, 12125.0, dt)[1], "em neutro também: motor acelerado até o teto do giro")
	tr = EXTRA_FX.Trigger.new()
	seen = []
	for k in 20:
		seen.append(tr.step(0, 11000.0, 1.0, 12125.0, dt)[0])
	for k in 20:
		seen.append(tr.step(0, 10500.0, 0.0, 12125.0, dt)[0])
	_check(seen.count("lift") == 1, "aliviar em giro alto estoura também em neutro")
	_check(EXTRA_FX.POPS["lightning"].keys() == ["up"] and EXTRA_FX.POPS["exhaust_fire"].has("down")
		and EXTRA_FX.POPS["exhaust_fire"].has("stomp"), "raios só nas subidas de marcha; o fogo em todas as trocas e pisadas")

	# --- O nó no carro
	var car := (load("res://scenes/car/f1_car.tscn") as PackedScene).instantiate() as F1Car
	root.add_child(car)
	await _frames(4)
	car.set_puppet(true)
	var fx := car.get_node_or_null("Effects/ExtraFx")
	_check(fx != null and fx.get("effect") == "", "todo carro tem o nó dos efeitos extras, vazio sem efeito")
	if fx:
		car.gear = 2
		car.rpm = 9000.0
		car.throttle_input = 1.0
		car.config.extra_fx = "exhaust_fire"
		car.config.extra_fx_color = Color("3a8dff")
		await _wait(0.5)
		var flames: Array = fx.get("_flames")
		_check(fx.get("effect") == "exhaust_fire" and flames.size() == 2 and not (flames[0]["pivot"] as Node3D).visible
			and float(fx.call("level")) < 0.01, "fogo montado: duas chamas, apagadas com o carro rodando normal")
		var left: Node3D = flames[0]["pivot"]
		var right: Node3D = flames[1]["pivot"]
		_check(is_equal_approx(left.position.x, -right.position.x) and left.position.z < -2.3 and left.position.y > 0.2,
			"as duas chamas saem da traseira, uma de cada lado")
		_check(((flames[0]["outer_mat"] as ShaderMaterial).get_shader_parameter("tint") as Color).to_html(false) == "3a8dff",
			"chama na cor escolhida")
		var audio := car.get_node("Audio") as CarAudio
		_check(audio != null and not audio.backfires and _bangs(audio) == 0,
			"com o fogo equipado os estalos avulsos do motor ficam desligados (o estalo é o do estouro)")
		car.gear = 3
		await _wait(0.05)
		var up_level := float(fx.call("level"))
		_check(up_level > 0.8 and left.visible and right.visible, "subir a marcha acende as duas chamas (%.2f)" % up_level)
		_check(_bangs(audio) >= 1, "o estouro faz o estalo do escapamento")
		# Uma chama nunca emenda na outra: um estouro pedido com a chama acesa não sai (ela já vale por
		# ele); com a chama apagada há um instante, sai de novo
		await _wait(0.2)
		fx.call("_pop", 1.0)
		var joined: Dictionary = await _watch(fx, 1.0)
		_check(joined["starts"] == 1 and joined["longest_on"] < 0.5,
			"estouro pedido com a chama acesa não emenda nem vira outra chama (acesa por %.2f s)" % joined["longest_on"])
		fx.call("_pop", 1.0)
		await _wait(0.05)
		_check(float(fx.call("level")) > 0.8, "com a chama apagada há um instante, o fogo estoura de novo")
		await _wait(0.8)
		await _wait(0.8)
		_check(float(fx.call("level")) < 0.01 and not left.visible, "o estouro acaba e as chamas apagam")
		car.gear = 2
		await _wait(0.05)
		var down_level := float(fx.call("level"))
		_check(down_level > 0.3 and down_level < up_level, "reduzir acende as chamas, mais fracas (%.2f)" % down_level)
		await _wait(0.8)
		car.rpm = car.upshift_rpm - 100.0
		var at_limit: Dictionary = await _watch(fx, 3.0)
		_check(at_limit["starts"] >= 3 and at_limit["longest_on"] < 0.6 and at_limit["shortest_off"] > 0.15,
			"no limite da marcha o fogo estoura, some e estoura de novo, nunca fica aceso direto (%d estouros em 3 s, no máximo %.2f s aceso, no mínimo %.2f s apagado)" % [
				at_limit["starts"], at_limit["longest_on"], at_limit["shortest_off"]])
		car.throttle_input = 0.0
		car.rpm = 5000.0
		await _wait(0.8)
		_check(float(fx.call("level")) < 0.01, "saindo do limite elas apagam")
		# Em neutro, acelerando até o teto do giro (o motor solto vai a 97% do giro máximo)
		car.gear = F1Car.GEAR_NEUTRAL
		await _wait(0.3)
		_check(is_equal_approx(EXTRA_FX.rev_limit(car), car.max_rpm * 0.97) and float(fx.call("level")) < 0.01,
			"em neutro o teto é o do motor girando solto")
		car.throttle_input = 1.0
		car.rpm = car.max_rpm * 0.97 - 50.0
		var in_neutral: Dictionary = await _watch(fx, 2.5)
		_check(in_neutral["starts"] >= 2 and in_neutral["longest_on"] < 0.6,
			"em neutro, acelerando no teto do giro, o fogo estoura de tempos em tempos (%d estouros em 2,5 s)" % in_neutral["starts"])
		car.rpm = 8000.0
		await _wait(0.8)
		_check(float(fx.call("level")) < 0.01, "em neutro, abaixo do teto, apagam")
		car.throttle_input = 0.0
		car.gear = 1
		car.rpm = 5000.0
		await _wait(0.3)
		_check(is_equal_approx(EXTRA_FX.rev_limit(car), minf(minf(car.upshift_rpm, car.max_rpm), car.launch_rpm)),
			"parado em 1ª o teto é o giro de largada")
		car.gear = 2
		await _wait(0.8)
		# Raios: outro efeito no mesmo nó, só nas subidas
		car.throttle_input = 1.0
		car.rpm = 9000.0
		car.config.extra_fx = "lightning"
		car.config.extra_fx_color = Color("ffe14d")
		await _wait(0.5)
		var emitters: Array = fx.get("_emitters")
		var arcs: Array = fx.get("_arcs")
		_check(fx.get("effect") == "lightning" and arcs.size() >= 6 and (fx.get("_flames") as Array).is_empty()
			and not (arcs[0] as MeshInstance3D).visible and not (emitters[0] as GPUParticles3D).emitting,
			"raios montados (%d arcos), apagados com o carro rodando normal" % arcs.size())
		var across := true
		var front := -99.0
		var n_across := 0
		var n_along := 0
		var along_ok := true
		var xs := []
		for arc: MeshInstance3D in arcs:
			var am := arc.material_override as ShaderMaterial
			if float(am.get_shader_parameter("width")) > 0.12:
				across = false
			if bool(arc.get_meta("along", false)):
				# De trás para a frente: comprido, por cima da carroceria, nos dois lados e no meio
				n_along += 1
				xs.append(snappedf(arc.position.x, 0.1))
				if float(am.get_shader_parameter("lengthwise")) < 0.5 or float(am.get_shader_parameter("span")) < 0.8 \
						or float(am.get_shader_parameter("foot")) + float(am.get_shader_parameter("rise")) < 0.7:
					along_ok = false
				continue
			# De um lado ao outro por cima do carro: largo, alto o bastante para passar da carroceria, fino
			n_across += 1
			if float(am.get_shader_parameter("span")) < 0.5 or float(am.get_shader_parameter("foot")) + float(am.get_shader_parameter("rise")) < 0.8 \
					or absf(arc.position.x) > 0.001 or arc.position.z <= front or float(am.get_shader_parameter("lengthwise")) > 0.5:
				across = false
			front = arc.position.z
		_check(across and n_across >= 5 and (arcs[0] as MeshInstance3D).position.z < -2.0 and front > 1.5
			and ((arcs[0] as MeshInstance3D).material_override as ShaderMaterial).get_shader_parameter("tint") == Color("ffe14d"),
			"arcos finos atravessam o carro de um lado ao outro, da traseira à frente, na cor escolhida (%d)" % n_across)
		_check(along_ok and n_along >= 4 and xs.any(func(x: float) -> bool: return x > 0.5) and xs.any(func(x: float) -> bool: return x < -0.5)
			and xs.has(0.0), "arcos também correm de trás para a frente, no meio e dos dois lados do carro (%d)" % n_along)
		# (giro baixo: parado em 1ª o teto é o giro de largada, e a 9.000 rpm já contaria como limite)
		car.rpm = 7000.0
		car.gear = 1
		await _wait(0.05)
		_check(float(fx.call("level")) < 0.01, "raios não aparecem na redução")
		car.gear = 2
		await _wait(0.05)
		_check(float(fx.call("level")) > 0.8 and (arcs[0] as MeshInstance3D).visible and (arcs[arcs.size() - 1] as MeshInstance3D).visible
			and float(((arcs[0] as MeshInstance3D).material_override as ShaderMaterial).get_shader_parameter("power")) > 0.8
			and (emitters[0] as GPUParticles3D).emitting, "raios aparecem na subida de marcha")
		await _wait(1.0)
		_check(not (arcs[0] as MeshInstance3D).visible and not (emitters[0] as GPUParticles3D).emitting, "e param depois do estouro")
		car.rpm = car.upshift_rpm - 100.0
		await _wait(0.5)
		_check((arcs[0] as MeshInstance3D).visible and (emitters[0] as GPUParticles3D).emitting, "raios acesos acelerando no limite da marcha")
		car.config.extra_fx = ""
		await _wait(0.5)
		_check(fx.get("effect") == "" and fx.get_child_count() == 0 and audio.backfires, "tirar o efeito desmonta tudo (e os estalos do motor voltam)")
		# Vitrine da garagem: o efeito se repete sozinho com o carro parado
		car.gear = 0
		car.rpm = 4000.0
		car.throttle_input = 0.0
		car.set_meta("showcase", true)
		car.config.extra_fx = "exhaust_fire"
		var top := 0.0
		var t0 := Time.get_ticks_msec()
		while Time.get_ticks_msec() - t0 < 3800:
			await process_frame
			top = maxf(top, float(fx.call("level")))
		_check(top > 0.8, "na garagem o efeito aparece sozinho, de amostra (%.2f)" % top)
		car.remove_meta("showcase")

	# --- Aura "Raios no chão" (CarParticles): a faixa de raios que fica no asfalto atrás das rodas traseiras
	var volt: Dictionary = ShopCatalog.ITEMS.get("trail_volt", {})
	_check(volt.get("type", "") == "trail" and ShopCatalog.effect_of("trail_volt") == "volt" and volt.get("roulette", "") == "neon"
		and CarParticles.EFFECTS.get("volt", "") == "Raios no chão" and CarParticles.EFFECTS.has("fire"),
		"aura Raios no chão no catálogo (Roleta Neon), ao lado do Fogo no chão")
	var particles := car.get_node_or_null("Effects/Particles") as CarParticles
	car.config.extra_fx = ""
	car.config.trail = "volt"
	car.config.trail_color = Color("ff5a4d")
	await _wait(0.5)
	var ribbons: Array = particles.get("_ribbons")
	var streaks: Array = particles.get("_streaks")
	var ground := particles.effect == "volt" and ribbons.size() == 2 and streaks.size() == 2
	for r: TrailRibbon in ribbons:
		var rm := r.material_override as ShaderMaterial
		if r.mode != TrailRibbon.Mode.GROUND or r.lifetime < 2.0 or rm == null or not rm.shader.resource_path.ends_with("car_bolt_trail.gdshader"):
			ground = false
	_check(ground, "raios no chão: uma faixa deitada no asfalto por roda traseira, que fica mais de 2 s")
	if ground:
		_check(((ribbons[0] as TrailRibbon).material_override as ShaderMaterial).get_shader_parameter("tint") == Color("ff5a4d")
			and ((streaks[0] as MeshInstance3D).material_override as ShaderMaterial).get_shader_parameter("tint") == Color("ff5a4d"),
			"a faixa de raios sai na cor escolhida")
		car.config.trail_color = Color("5dff9a")
		await _wait(0.5)
		ribbons = particles.get("_ribbons")
		streaks = particles.get("_streaks")
		_check(ribbons.size() == 2 and ((ribbons[0] as TrailRibbon).material_override as ShaderMaterial).get_shader_parameter("tint") == Color("5dff9a"),
			"trocar a cor remonta a faixa na cor nova")
	if ground:
		var left_wheel: Node3D = (ribbons[0] as TrailRibbon).get_meta("wheel")
		var right_wheel: Node3D = (ribbons[1] as TrailRibbon).get_meta("wheel")
		_check(left_wheel.position.z < 0.0 and is_equal_approx(left_wheel.position.x, -right_wheel.position.x),
			"as duas faixas saem das rodas traseiras")
		_check((ribbons[0] as TrailRibbon).mesh.get_surface_count() == 0 and not (streaks[0] as MeshInstance3D).visible,
			"parado na pista não há faixa nenhuma")
		# Andando a 30 m/s (o rastro mede a velocidade pelo quanto o carro andou)
		var t_move := Time.get_ticks_usec()
		var t_last := t_move
		while Time.get_ticks_usec() - t_move < 700000:
			await process_frame
			var now := Time.get_ticks_usec()
			car.global_position += car.global_basis.z * 30.0 * (now - t_last) / 1000000.0
			t_last = now
		_check((ribbons[0] as TrailRibbon).mesh.get_surface_count() > 0 and (ribbons[1] as TrailRibbon).mesh.get_surface_count() > 0,
			"andando, a faixa de raios fica no asfalto atrás das duas rodas")
		# Parado na vitrine da garagem: a amostra atrás de cada roda
		car.set_meta("showcase", true)
		await _wait(1.2)
		_check((streaks[0] as MeshInstance3D).visible and (streaks[1] as MeshInstance3D).visible
			and (streaks[0] as MeshInstance3D).position.y < 0.1, "na garagem, parado, aparece a amostra da faixa atrás de cada roda")
		car.remove_meta("showcase")
		await _wait(0.2)
		_check(not (streaks[0] as MeshInstance3D).visible, "fora da garagem a amostra some")
	car.config.trail = ""
	car.queue_free()

	# --- Buzinas
	var rate: int = CarSignalSounds.HORN_RATE
	var horn := CarSignalSounds.horn("horn")
	var s := _samples(horn)
	_check(horn.mix_rate == rate and horn.loop_mode == AudioStreamWAV.LOOP_DISABLED and absf(s.size() / float(rate) - 0.64) < 0.01,
		"buzina clássica: 0,64 s, sem loop")
	_check(_peak(s, rate, 0.02, 0.09) > 0.5 and _peak(s, rate, 0.125, 0.175) < 0.02 and _peak(s, rate, 0.2, 0.55) > 0.5
		and _peak(s, rate, 0.0, 0.64) <= 0.8, "buzina clássica: dois toques com silêncio no meio, sem estourar")
	_check(CarSignalSounds.horn("horn") == horn and CarSignalSounds.horn("nao_existe") == horn, "buzina gerada uma vez só (e estilo desconhecido = a clássica)")
	var air := CarSignalSounds.horn("airhorn")
	var sa := _samples(air)
	_check(air != horn and absf(sa.size() / float(rate) - 1.74) < 0.01 and _peak(sa, rate, 0.3, 1.3) > 0.5
		and _peak(sa, rate, 0.0, 0.01) < 0.2 and _peak(sa, rate, 1.72, 1.74) < 0.05 and _peak(sa, rate, 0.0, 1.74) <= 0.82,
		"buzina a ar: 1,74 s, entra e sai sem estalo")
	# Tom: a clássica cruza o zero bem mais vezes por segundo que a buzina a ar (mais aguda)
	var cross := [0, 0]
	for i in range(int(0.25 * rate), int(0.55 * rate)):
		if s[i - 1] < 0.0 and s[i] >= 0.0:
			cross[0] += 1
		if sa[i + int(0.3 * rate) - 1] < 0.0 and sa[i + int(0.3 * rate)] >= 0.0:
			cross[1] += 1
	_check(cross[0] > cross[1] * 1.3, "a clássica é mais aguda que a buzina a ar (%d e %d cruzamentos em 0,3 s)" % [cross[0], cross[1]])
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		DirAccess.make_dir_recursive_absolute(args[0])
		horn.save_to_wav(str(args[0]).path_join("buzina_classica.wav"))
		air.save_to_wav(str(args[0]).path_join("buzina_a_ar.wav"))
		print("  buzinas gravadas em ", args[0])
	# O toque não recomeça enquanto soa nem antes do intervalo mínimo
	var player := F1Car.SignalSound.new()
	root.add_child(player)
	player.horn("horn", 0.0)
	var first: float = player.get("_horn_at")
	player.horn("horn", 0.0)
	_check(player.stream == horn and first > 0.0 and is_equal_approx(float(player.get("_horn_at")), first),
		"a buzina toca e a piscada seguinte não a recomeça")
	player.queue_free()

	# --- Estúdio e Galeria
	profile.mode = "local"
	profile.reset_profile()
	profile.owned["fx_exhaust_fire"] = true
	profile.owned["trail_lightning"] = true
	profile.owned["signal_horn"] = true
	profile.equip_fx("fx_exhaust_fire")
	var cats := StudioPanel.CATEGORIES.map(func(c: Array) -> String: return c[0])
	_check(cats.find("fx") == cats.find("trail") + 1 and cats.find("signal") == cats.find("fx") + 1
		and StudioPanel.CATEGORIES[cats.find("signal")][1] == "Sons", "Estúdio: abas Aura, Efeitos extras e Sons, nessa ordem")
	var studio := StudioPanel.new()
	root.add_child(studio)
	# (sem carro: a aba de engenharia, a primeira, precisa de um; abre direto na dos efeitos)
	studio.category = "fx"
	studio.setup(null)
	await _frames(3)
	var tiles := _tiles(studio)
	var colors := _swatches(studio)
	_check(tiles.size() == 3 and colors.size() == ShopCatalog.fx_colors("exhaust_fire").size(),
		"aba Efeitos extras: Nenhum, os dois efeitos e, acima da lista, as %d cores do efeito equipado" % colors.size())
	var chosen := colors.filter(func(t: StudioPanel.ColorSwatch) -> bool: return t.selected)
	_check(chosen.size() == 1 and (chosen[0] as StudioPanel.ColorSwatch).color.to_html(false) == "ff7a1a"
		and (chosen[0] as StudioPanel.ColorSwatch).tooltip_text == "Chama", "a cor padrão vem marcada")
	(colors[1] as StudioPanel.ColorSwatch).pressed.emit()
	await _frames(3)
	_check(profile.fx_color("exhaust_fire").to_html(false) == Color(str(ShopCatalog.fx_colors("exhaust_fire")[1][1])).to_html(false),
		"clicar numa cor troca a cor do efeito")
	profile.equip_fx("")
	await _frames(3)
	_check(_swatches(studio).is_empty(), "sem efeito equipado não há cores para escolher")
	# Aba Aura: a aura que tem cores (Raios no chão) mostra as cores dela; as outras, não
	profile.owned["trail_volt"] = true
	profile.owned["trail_fire"] = true
	profile.equip_trail("trail_volt")
	studio.category = "trail"
	studio._build()
	await _frames(3)
	var aura_colors := _swatches(studio)
	_check(aura_colors.size() == ShopCatalog.fx_colors("volt").size(), "aba Aura: com os Raios no chão equipados aparecem as %d cores dele" % aura_colors.size())
	if aura_colors.size() > 2:
		(aura_colors[2] as StudioPanel.ColorSwatch).pressed.emit()
		await _frames(3)
		_check(profile.fx_color("volt").to_html(false) == Color(str(ShopCatalog.fx_colors("volt")[2][1])).to_html(false),
			"clicar numa cor troca a cor dos raios no chão")
	profile.equip_trail("trail_fire")
	await _frames(3)
	_check(_swatches(studio).is_empty(), "aura sem cores (Fogo no chão) não mostra cores")
	profile.equip_trail("")
	studio.category = "signal"
	studio._build()
	await _frames(3)
	tiles = _tiles(studio)
	_check(tiles.size() == 2 and (tiles[0] as StudioPanel.OptionTile).title == "Pisca" and (tiles[1] as StudioPanel.OptionTile).item_id == "signal_horn",
		"aba Sons: o pisca padrão e a buzina ganha")
	(tiles[1] as StudioPanel.OptionTile).pressed.emit()
	await _frames(3)
	_check(profile.equipped["signal"] == "signal_horn", "clicar na buzina equipa")
	studio.queue_free()
	var gallery := GalleryPanel.new()
	root.add_child(gallery)
	gallery.type = "fx"
	gallery.setup(null)
	await _frames(3)
	_check(_tiles(gallery).size() == 2 and GalleryPanel.TYPE_ICONS.has("fx"), "Galeria: aba Efeitos extras com os dois efeitos")
	gallery.type = "signal"
	gallery._rebuild()
	await _frames(3)
	_check(_tiles(gallery).size() == 3, "Galeria: aba Sons com a Sirene e as duas buzinas")
	gallery.queue_free()

	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://test_extra_fx.cfg"))
	print("Falhas: %d" % failures)
	quit(1 if failures > 0 else 0)
