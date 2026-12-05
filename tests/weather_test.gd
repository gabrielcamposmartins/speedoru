extends SceneTree
## Clima (chuva) e pneus limitados do torneio (sem janela):
##   godot --headless --path . -s res://tests/weather_test.gd
## * sorteio: com o clima no padrão chove em ~10% das corridas (sorteio com semente), "Chuva" chove
##   sempre, e nas pistas sem chuva (Atlantis Abyss, Sky Aerobase, Rainbow Raceway) nunca;
## * plano da chuva (Weather.timing): no padrão ela começa durante a corrida e para antes do fim em
##   parte das vezes; com "Chuva" vai da largada ao fim; a chuva engrossa e a pista molha e seca
##   aos poucos (next_level, next_wet); o céu de chuva em qualquer ponto do caminho (rainy);
## * física: na pista molhada o pneu de chuva é claramente o melhor e os de seco perdem muita
##   aderência; no seco o pneu de chuva é o mais lento, esquenta e se gasta mais depressa;
## * estoque do torneio (TyreStock): N jogos de cada composto, gasto na largada e no pit stop,
##   composto esgotado não pode, jogo usado quando os três acabam, chuva sem limite;
## * torneio (Tournament): horário, ambiente e clima por pista (com validação e padrão para
##   mensagens antigas), clima sorteado uma vez por corrida, estoque por conta.

const Weather := preload("res://scripts/race/weather.gd")
const TyreStock := preload("res://scripts/net/tyre_stock.gd")
const Tournament := preload("res://scripts/net/tournament.gd")
const TYRES := preload("res://scripts/car/tyre_model.gd")
const CAR := preload("res://scenes/car/f1_car.tscn")

const SOFT := CarConfig.TyreCompound.SOFT
const MEDIUM := CarConfig.TyreCompound.MEDIUM
const HARD := CarConfig.TyreCompound.HARD
const WET := CarConfig.TyreCompound.WET

var failures := 0
var root3d: Node3D


func _check(ok: bool, msg: String) -> void:
	print(("  OK   " if ok else "  FALHA ") + msg)
	if not ok:
		failures += 1


func _initialize() -> void:
	_run.call_deferred()


func _spawn(x: float, compound: int, wet: float) -> F1Car:
	var car: F1Car = CAR.instantiate()
	car.player_controlled = false
	var cfg := CarConfig.new()
	cfg.tyre_compound = compound as CarConfig.TyreCompound
	car.config = cfg
	car.track_wet = wet
	root3d.add_child(car)
	car.position = Vector3(x, 0.05, 0)
	return car


func _drive(cars: Array, seconds: float, throttle: float, brake: float, weave := 0.0) -> void:
	var steps := int(seconds * Engine.physics_ticks_per_second)
	for i in steps:
		var t := float(i) / Engine.physics_ticks_per_second
		for car: F1Car in cars:
			car.throttle_input = throttle
			car.brake_input = brake
			car.steer_input = weave * signf(sin(t * TAU / 2.4)) if weave > 0.0 else 0.0
		await physics_frame


func _mean(a: PackedFloat32Array) -> float:
	return (a[0] + a[1] + a[2] + a[3]) * 0.25


func _run() -> void:
	_draws()
	_timing()
	_stock()
	_tournament()
	await _physics()
	print("Falhas: %d" % failures)
	quit(1 if failures > 0 else 0)


func _draws() -> void:
	print("== Sorteio do clima ==")
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261204
	var rainy := 0
	var total := 20000
	for k in total:
		if Weather.draw(Weather.Setting.AUTO, "monza", rng):
			rainy += 1
	var share := float(rainy) / total
	print("    padrão: choveu em %d de %d corridas (%.1f%%)" % [rainy, total, share * 100.0])
	_check(absf(share - Weather.RAIN_CHANCE) < 0.01 and is_equal_approx(Weather.RAIN_CHANCE, 0.1), "clima padrão: chove em 10% das corridas (sorteio com semente)")
	rng.seed = 99
	var again := []
	for k in 12:
		again.append(Weather.draw(Weather.Setting.AUTO, "monza", rng))
	rng.seed = 99
	var same := true
	for k in 12:
		same = same and Weather.draw(Weather.Setting.AUTO, "monza", rng) == again[k]
	_check(same, "a mesma semente dá o mesmo clima")
	var always := true
	for k in 200:
		always = always and Weather.draw(Weather.Setting.RAIN, "suzuka", rng)
	_check(always, "clima \"Chuva\": chove sempre")
	_check(Weather.resolve(Weather.Setting.AUTO, "monza", 0.0999) and not Weather.resolve(Weather.Setting.AUTO, "monza", 0.1),
		"o limite do sorteio é exatamente 10%")
	var dry := true
	for id: String in Weather.NO_RAIN:
		dry = dry and RaceSettings.valid_track(id) == id and not Weather.allows(id)
		for k in 200:
			dry = dry and not Weather.draw(Weather.Setting.RAIN, id, rng) and not Weather.draw(Weather.Setting.AUTO, id, rng)
		dry = dry and Weather.clean(Weather.Setting.RAIN, id) == Weather.Setting.AUTO and Weather.label(1, id) == "Sem chuva"
	_check(dry and Weather.NO_RAIN.size() == 3, "pistas sem chuva (Atlantis Abyss, Sky Aerobase, Rainbow Raceway): nunca chove, nem pedindo")
	for id: String in ["monza", "monaco", "suzuka", "las_vegas", "vale_real"]:
		_check(Weather.allows(id) and Weather.clean(1, id) == 1, "%s pode ter chuva" % RaceSettings.track_name(id))
	_check(Weather.clean(7) == Weather.Setting.RAIN and Weather.clean(-3) == 0 and Weather.clean("x") == 0 and Weather.clean(null) == 0 and Weather.clean([1]) == 0,
		"clima recebido errado (fora da faixa, texto, nulo) vira um valor válido")
	# As pistas veem a mesma coisa pelo próprio traçado (o RaceManager confere por ele)
	var flags := {"atlantis_abyss": "undersea", "sky_aerobase": "sky", "rainbow_raceway": "clouds"}
	for id: String in flags:
		var layout := load("res://resources/tracks/%s_layout.tres" % id) as TrackLayout
		_check(layout != null and bool(layout.get(flags[id])), "%s: o traçado marca que ali não chove (%s)" % [id, flags[id]])
	for id: String in ["monza", "monaco", "suzuka", "las_vegas", "vale_real"]:
		var layout := load("res://resources/tracks/%s_layout.tres" % id) as TrackLayout
		_check(layout != null and not (layout.sky or layout.undersea or layout.clouds), "%s: o traçado aceita chuva" % id)

	print("== Aderência por composto ==")
	var wet_pace := []
	var dry_pace := []
	for c: int in [SOFT, MEDIUM, HARD, WET]:
		wet_pace.append(Weather.compound_pace(c, 1.0))
		dry_pace.append(Weather.compound_pace(c, 0.0))
	print("    seco:  macio %.2f, médio %.2f, duro %.2f, chuva %.2f" % dry_pace)
	print("    chuva: macio %.2f, médio %.2f, duro %.2f, chuva %.2f" % wet_pace)
	_check(wet_pace[3] > wet_pace[0] * 1.25 and wet_pace[3] > wet_pace[1] * 1.25 and wet_pace[3] > wet_pace[2] * 1.25,
		"na chuva o pneu de chuva tem pelo menos 25%% a mais de aderência que qualquer um de seco")
	_check(wet_pace[0] < dry_pace[0] * 0.7 and wet_pace[1] < dry_pace[1] * 0.7 and wet_pace[2] < dry_pace[2] * 0.7,
		"na chuva os compostos de seco perdem mais de 30% da aderência")
	_check(dry_pace[3] < dry_pace[2] and dry_pace[3] < dry_pace[1] * 0.85, "no seco o pneu de chuva é o mais lento")
	_check(wet_pace[3] < dry_pace[1], "na chuva, mesmo com o pneu certo, há menos aderência que no seco com médios")
	_check(Weather.best_compound(1.0) == WET and Weather.best_compound(0.0) == SOFT and Weather.best_compound(0.0, [MEDIUM, HARD, WET]) == MEDIUM,
		"melhor composto: chuva na pista molhada; no seco, o mais macio entre os que restam")
	_check(Weather.is_wet_tyre(WET) and Weather.is_wet_tyre(CarConfig.TyreCompound.INTERMEDIATE) and not Weather.is_wet_tyre(MEDIUM),
		"pneus de pista molhada: chuva (e o intermediário, que o jogador não escolhe)")


func _stock() -> void:
	print("== Estoque de pneus do torneio ==")
	var s := TyreStock.new_stock(3)
	_check(s == [3, 3, 3], "torneio de 3 pistas: 3 jogos de macio, 3 de médio e 3 de duro")
	_check(TyreStock.left(s, SOFT) == 3 and TyreStock.left(s, WET) == -1 and TyreStock.left([], SOFT) == -1,
		"o pneu de chuva não tem limite; fora de torneio (estoque vazio) nenhum composto tem")
	_check(TyreStock.can_use([], SOFT) and TyreStock.can_use([], WET) and not TyreStock.can_use([], CarConfig.TyreCompound.INTERMEDIATE),
		"fora de torneio todos os compostos do seletor podem (o intermediário não é oferecido)")
	_check(is_zero_approx(TyreStock.spend(s, SOFT)) and s == [2, 3, 3], "a largada gasta um jogo do composto que está no carro")
	_check(is_zero_approx(TyreStock.spend(s, HARD)) and s == [2, 3, 2], "cada jogo novo no pit stop também gasta")
	_check(is_zero_approx(TyreStock.spend(s, WET)) and s == [2, 3, 2], "o pneu de chuva não desconta nada")
	TyreStock.spend(s, SOFT)
	TyreStock.spend(s, SOFT)
	_check(s == [0, 3, 2] and not TyreStock.can_use(s, SOFT) and TyreStock.can_use(s, MEDIUM) and TyreStock.can_use(s, WET),
		"composto sem jogos não pode ser escolhido; os outros continuam")
	_check(TyreStock.pick(s, SOFT, false) == MEDIUM and TyreStock.pick(s, HARD, false) == HARD and TyreStock.pick(s, SOFT, true) == WET,
		"sem o composto pedido: entra o melhor que resta (na chuva, o de chuva)")
	var out := [0, 0, 0]
	_check(TyreStock.all_out(out) and TyreStock.can_use(out, MEDIUM) and TyreStock.is_used_set(out, MEDIUM) and not TyreStock.can_use(out, SOFT)
		and not TyreStock.can_use(out, HARD) and TyreStock.can_use(out, WET), "os três esgotados: sobra o jogo de médios usado (e o de chuva)")
	_check(is_equal_approx(TyreStock.spend(out, MEDIUM), TyreStock.USED_WEAR) and out == [0, 0, 0] and TyreStock.pick(out, SOFT, false) == MEDIUM,
		"o jogo usado começa com %d%% de desgaste e nunca acaba (ninguém fica sem opção de seco)" % roundi(TyreStock.USED_WEAR * 100.0))
	var valid := true
	for a in 4:
		for b in 4:
			for c in 4:
				var st := [a, b, c]
				for wanted in 5:
					for wet: bool in [false, true]:
						valid = valid and TyreStock.can_use(st, TyreStock.pick(st, wanted, wet))
	_check(valid, "em qualquer estoque e clima a escolha automática é um composto permitido")
	_check(TyreStock.clean([2, "x", 1.0]) == [2, 0, 1] and TyreStock.clean([1, 2]).is_empty() and TyreStock.clean("abc").is_empty()
		and TyreStock.clean(null).is_empty() and TyreStock.clean([-4, 500, 1]) == [0, 99, 1], "estoque recebido errado vira um válido (ou sem limite)")
	_check(TyreStock.text([2, 0, 1]) == "Macio 2 · Médio 0 · Duro 1" and TyreStock.text([]) == "", "texto do estoque para as telas")


func _tournament() -> void:
	print("== Torneio: horário, ambiente e clima por pista ==")
	var tracks := ["monza", "sky_aerobase", "suzuka"]
	var moods := Tournament.clean_moods([{"time_of_day": 2, "biome": 1, "weather": 1}, {"time_of_day": 1, "weather": 1}], tracks)
	_check(moods.size() == 3 and moods[0] == {"time_of_day": 2, "biome": 1, "weather": 1}, "pista 1: noite, outono e chuva, como pedido")
	_check(moods[1] == {"time_of_day": 1, "biome": 0, "weather": 0}, "pista sem chuva: o clima volta ao padrão; o que faltou (ambiente) usa o padrão")
	_check(moods[2] == {"time_of_day": 0, "biome": 0, "weather": 0}, "pista sem dados (mensagem antiga): dia, ambiente da pista, clima padrão")
	var odd := Tournament.clean_moods([{"time_of_day": 99, "biome": -5, "weather": "chuva"}, "x", null], tracks)
	_check(odd[0] == {"time_of_day": 2, "biome": 0, "weather": 0} and odd[1]["time_of_day"] == 0 and odd[2]["biome"] == 0,
		"valores fora da faixa ou de tipo errado são corrigidos pelo servidor")
	_check(Tournament.clean_moods("nada", tracks).size() == 3 and Tournament.clean_moods(null, []).is_empty(), "lista de moods ausente: uma entrada padrão por pista")
	var room_mood := {"time_of_day": 1, "biome": 2, "weather": 1}
	_check(Tournament.clean_moods([], ["monza"], room_mood)[0] == room_mood, "pista nova entra com o horário, o ambiente e o clima da sala")
	# A lista muda sem os moods (cliente antigo, adicionar/tirar): cada pista leva o seu
	var old_moods := [{"time_of_day": 2, "biome": 1, "weather": 1}, {"time_of_day": 1, "biome": 0, "weather": 0}, {"time_of_day": 0, "biome": 3, "weather": 1}]
	var removed := Tournament.remap_moods(tracks, old_moods, ["monza", "suzuka"])
	_check(removed[0] == old_moods[0] and removed[1] == old_moods[2], "tirar a pista do meio: as outras continuam com os seus")
	var added := Tournament.remap_moods(tracks, old_moods, ["monza", "sky_aerobase", "suzuka", "monaco"], room_mood)
	_check(added[2] == old_moods[2] and added[3] == room_mood, "adicionar uma pista: as antigas ficam; a nova entra com os da sala")
	var twice := Tournament.remap_moods(["monza", "monza"], [old_moods[0], old_moods[2]], ["monza", "monza"])
	_check(twice[0] == old_moods[0] and twice[1] == old_moods[2], "pista repetida: cada ocorrência com o seu")
	var st := Tournament.new_state(tracks, moods)
	_check(Tournament.mood_at(st, 0) == moods[0] and Tournament.mood_at(st, 2) == moods[2] and Tournament.mood_at(st, 9) == moods[2],
		"o torneio guarda o mood de cada corrida")
	var legacy := Tournament.new_state(["monza", "monaco"])
	_check(Tournament.mood_at(legacy, 1) == {"time_of_day": 0, "biome": 0, "weather": 0}, "torneio criado sem moods (sala antiga): tudo no padrão")
	legacy.erase("moods")
	legacy.erase("rain")
	legacy.erase("tyres")
	_check(Tournament.mood_at(legacy, 0)["time_of_day"] == 0 and Tournament.rain_at(legacy, 0, _rng(1)) in [true, false] and Tournament.tyres_of(legacy, "a") == [2, 2, 2],
		"estado de torneio antigo (sem os campos novos) continua funcionando")
	var rng := _rng(5)
	_check(Tournament.rain_at(st, 0, rng), "pista com clima \"Chuva\": chove")
	_check(not Tournament.rain_at(st, 1, rng), "pista sem chuva: seco")
	var third := Tournament.rain_at(st, 2, rng)
	var stable := true
	for k in 30:
		stable = stable and Tournament.rain_at(st, 2, rng) == third and Tournament.rain_at(st, 0, rng)
	_check(stable and (st["rain"] as Array).size() == 3, "o clima de cada corrida é sorteado uma vez só (recomeçar não muda)")
	# Estoque por conta
	var mine: Array = Tournament.tyres_of(st, "conta_a")
	_check(mine == [3, 3, 3], "quem começa o torneio de 3 pistas recebe 3 jogos de cada")
	TyreStock.spend(mine, SOFT)
	_check(Tournament.tyres_of(st, "conta_a") == [2, 3, 3], "o estoque fica guardado por conta (sobrevive a sair e voltar)")
	st["round"] = 2
	_check(Tournament.tyres_of(st, "conta_b") == [1, 1, 1], "quem entra com uma pista pela frente recebe um jogo de cada")
	_check(Tournament.tyres_of(st, "conta_a") == [2, 3, 3], "e quem já estava continua com o que tinha")


func _timing() -> void:
	print("== Chuva que começa e para durante a corrida ==")
	_check(Weather.timing(Weather.Setting.RAIN) == [0.0, Weather.NEVER], "clima \"Chuva\": chove da largada ao fim")
	var rng := _rng(20261205)
	var n := 4000
	var stop_count := 0
	var first := 1.0
	var last := 0.0
	var shortest := 9.0
	var longest := 0.0
	var late_stop := 0.0
	var bad := 0
	for k in n:
		var plan: Array = Weather.timing(Weather.Setting.AUTO, rng)
		var start := float(plan[0])
		first = minf(first, start)
		last = maxf(last, start)
		if plan.size() != 2 or start <= 0.0 or float(plan[1]) <= start:
			bad += 1
		if Weather.stops(plan):
			stop_count += 1
			shortest = minf(shortest, float(plan[1]) - start)
			longest = maxf(longest, float(plan[1]) - start)
			late_stop = maxf(late_stop, float(plan[1]))
		elif float(plan[1]) != Weather.NEVER:
			bad += 1
	_check(bad == 0, "todo plano tem início e fim em ordem (%d sorteios)" % n)
	_check(first >= Weather.START_MIN and first < Weather.START_MIN + 0.02 and last <= Weather.START_MAX and last > Weather.START_MAX - 0.02,
		"no padrão a chuva começa durante a corrida: entre %.0f%% e %.0f%% do percurso" % [first * 100.0, last * 100.0])
	var share := float(stop_count) / n
	_check(share > 0.3 and share < 0.5, "ela para antes do fim em %.0f%% das vezes e nas outras vai até a bandeirada" % (share * 100.0))
	_check(shortest >= Weather.SPELL_MIN - 0.001 and longest <= Weather.SPELL_MAX + 0.001 and late_stop <= Weather.LAST_STOP + 0.001,
		"quando para, chove por %.0f%% a %.0f%% do percurso (para no máximo aos %.0f%%)" % [shortest * 100.0, longest * 100.0, late_stop * 100.0])
	_check(not Weather.raining_at([0.3, 0.6], 0.29) and Weather.raining_at([0.3, 0.6], 0.3) and Weather.raining_at([0.3, 0.6], 0.59)
		and not Weather.raining_at([0.3, 0.6], 0.6) and Weather.raining_at([0.3, Weather.NEVER], 1.0) and not Weather.raining_at([], 0.5),
		"chove só entre o início e o fim do plano (sem fim: até a bandeirada)")
	# Transição: a chuva engrossa em RAIN_FADE e a pista molha e seca aos poucos
	var level := 0.0
	var wet := 0.0
	var t := 0.0
	var t_level := -1.0
	var t_wet := -1.0
	var half_wet := -1.0
	while t < 120.0 and t_wet < 0.0:
		level = Weather.next_level(level, true, 0.1)
		wet = Weather.next_wet(wet, level, 0.1)
		t += 0.1
		if t_level < 0.0 and level >= 1.0:
			t_level = t
		if half_wet < 0.0 and wet >= Weather.WET_LINE:
			half_wet = t
		if wet >= 1.0:
			t_wet = t
	_check(absf(t_level - Weather.RAIN_FADE) < 0.3, "a chuva chega ao máximo em %.0f s" % t_level)
	_check(half_wet > 10.0 and t_wet > Weather.WET_TIME and t_wet < Weather.WET_TIME + Weather.RAIN_FADE,
		"a pista molha aos poucos: passa do ponto do pneu de chuva em %.0f s e fica toda molhada em %.0f s" % [half_wet, t_wet])
	t = 0.0
	var t_dry := -1.0
	while t < 200.0 and t_dry < 0.0:
		level = Weather.next_level(level, false, 0.1)
		wet = Weather.next_wet(wet, level, 0.1)
		t += 0.1
		if wet <= 0.0:
			t_dry = t
	_check(is_zero_approx(level) and t_dry > Weather.DRY_TIME and t_dry < Weather.DRY_TIME + Weather.RAIN_FADE,
		"sem chuva a pista seca em %.0f s" % t_dry)
	_check(Weather.surface_grip(MEDIUM, 0.5) < 1.0 and Weather.surface_grip(MEDIUM, 0.5) > Weather.surface_grip(MEDIUM, 1.0)
		and Weather.compound_pace(WET, Weather.WET_LINE) > Weather.compound_pace(MEDIUM, Weather.WET_LINE)
		and Weather.compound_pace(WET, 0.3) < Weather.compound_pace(MEDIUM, 0.3),
		"com a pista meio molhada a aderência fica no meio: o pneu de chuva passa a valer a pena perto de %.0f%% de pista molhada" % (Weather.WET_LINE * 100.0))
	# Céu: no meio do caminho entre o céu do horário e o de chuva
	for time in DaylightPresets.TIME_NAMES.size():
		var base: Dictionary = DaylightPresets.TIMES[time]
		var full := DaylightPresets.rainy(time)
		var none := DaylightPresets.rainy(time, 0.0)
		var half := DaylightPresets.rainy(time, 0.5)
		var same := true
		var between := true
		for key in ["sun_energy", "fog_density", "cloud_coverage", "fill", "rim"]:
			same = same and is_equal_approx(float(none[key]), float(base[key]))
			var lo := minf(float(base[key]), float(full[key]))
			var hi := maxf(float(base[key]), float(full[key]))
			between = between and float(half[key]) >= lo - 0.0001 and float(half[key]) <= hi + 0.0001
		_check(same and between and (none["sky_top"] as Color).is_equal_approx(base["sky_top"]),
			"céu (%s): sem chuva é o do horário; com meia chuva fica entre ele e o céu fechado" % DaylightPresets.TIME_NAMES[time])


func _rng(seed_value: int) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	return rng


func _physics() -> void:
	print("== Carros na pista molhada e seca ==")
	root3d = Node3D.new()
	root.add_child(root3d)
	var ground := StaticBody3D.new()
	var gs := CollisionShape3D.new()
	gs.shape = WorldBoundaryShape3D.new()
	ground.add_child(gs)
	root3d.add_child(ground)
	var rain_medium := _spawn(-60.0, MEDIUM, 1.0)
	var rain_wet := _spawn(-20.0, WET, 1.0)
	var dry_medium := _spawn(20.0, MEDIUM, 0.0)
	var dry_wet := _spawn(60.0, WET, 0.0)
	var cars := [rain_medium, rain_wet, dry_medium, dry_wet]
	await _drive(cars, 1.5, 0.0, 0.0)
	var g_rm := _mean(rain_medium.wheel_grip)
	var g_rw := _mean(rain_wet.wheel_grip)
	var g_dm := _mean(dry_medium.wheel_grip)
	print("    aderência das rodas (modelo de pneus): chuva com médio %.2f, chuva com pneu de chuva %.2f, seco com médio %.2f" % [g_rm, g_rw, g_dm])
	_check(g_rw > g_rm * 1.6, "na chuva as rodas com pneu de chuva seguram muito mais que com médios")
	_check(g_rm < g_dm * 0.7, "o mesmo médio perde mais de 30% de aderência quando chove")
	var c_rw := TYRES.car_grip(rain_wet)
	var c_rm := TYRES.car_grip(rain_medium)
	var c_dm := TYRES.car_grip(dry_medium)
	var c_dw := TYRES.car_grip(dry_wet)
	print("    ritmo dos bots (aderência do carro): chuva/chuva %.2f, chuva/médio %.2f, seco/médio %.2f, seco/chuva %.2f" % [c_rw, c_rm, c_dm, c_dw])
	_check(c_rw > c_rm * 1.25 and c_rw < c_dm and c_dw < c_dm, "a conta que dá o ritmo dos bots segue a pista: chuva certa > seco na chuva; seco é mais rápido")
	# Força os quatro carros do mesmo jeito
	await _drive(cars, 6.0, 1.0, 0.0)
	for k in 4:
		await _drive(cars, 6.0, 0.55, 0.0, 0.28)
		await _drive(cars, 1.2, 0.0, 0.8)
		await _drive(cars, 2.5, 1.0, 0.0)
	var t_dw := _mean(dry_wet.tire_temp)
	var t_dm := _mean(dry_medium.tire_temp)
	var t_rw := _mean(rain_wet.tire_temp)
	var w_dw := _mean(dry_wet.tire_wear)
	var w_dm := _mean(dry_medium.tire_wear)
	var w_rw := _mean(rain_wet.tire_wear)
	print("    depois de ~45 s forçando: pneu de chuva no seco %.0f °C e %.2f%% gasto; médio no seco %.0f °C e %.2f%%; pneu de chuva na chuva %.0f °C e %.2f%%" % [
		t_dw, w_dw * 100.0, t_dm, w_dm * 100.0, t_rw, w_rw * 100.0])
	var w: Vector2 = TYRES.WINDOW[WET]
	var wm: Vector2 = TYRES.WINDOW[MEDIUM]
	_check(t_dw > w.y + 15.0 and TYRES.temp_grip(t_dw, WET) < 0.97 and t_dm <= wm.y + 3.0,
		"no seco o pneu de chuva superaquece (%.0f °C para uma janela de %d–%d) enquanto o médio fica na dele" % [t_dw, w.x, w.y])
	_check(w_dw > w_dm * 1.8, "no seco o pneu de chuva se gasta bem mais depressa (%.1f× o médio)" % (w_dw / maxf(w_dm, 0.00001)))
	_check(t_rw < t_dw - 10.0 and w_rw < w_dw * 0.7, "na chuva o mesmo pneu trabalha frio e dura")
	_check(t_rw > w.x - TYRES.COLD_SPAN, "na chuva o pneu de chuva não fica gelado (%.0f °C; janela %d–%d)" % [t_rw, w.x, w.y])
