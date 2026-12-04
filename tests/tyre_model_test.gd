extends SceneTree
## Pneus: temperatura, desgaste e aderência (sem janela):
##   godot --headless --path . -s res://tests/tyre_model_test.gd
## * desgaste pela duração da corrida (3 voltas 300%, 5 voltas 200%, 10 voltas 100%);
## * aderência pela temperatura (total na janela, perdas limitadas fora dela) e as cores do medidor;
## * dirigindo: o pneu esquenta com o esforço e esfria parado; o macio esquenta e se gasta mais
##   depressa que o médio, e o médio mais que o duro; o desgaste segue o multiplicador da corrida;
##   pneu acima da janela se gasta mais; pneus novos voltam à temperatura do cobertor;
## * a aderência de cada roda junta o dano da suspensão com a temperatura;
## * o instantâneo de rede leva a temperatura.

const TYRES := preload("res://scripts/car/tyre_model.gd")
const CAR := preload("res://scenes/car/f1_car.tscn")

var failures := 0
var root3d: Node3D


func _check(ok: bool, msg: String) -> void:
	print(("  OK   " if ok else "  FALHA ") + msg)
	if not ok:
		failures += 1


func _initialize() -> void:
	_run.call_deferred()


func _spawn(x: float, compound: int, wear_scale: float) -> F1Car:
	var car: F1Car = CAR.instantiate()
	car.player_controlled = false
	var cfg := CarConfig.new()
	cfg.tyre_compound = compound as CarConfig.TyreCompound
	car.config = cfg
	car.tyre_wear_scale = wear_scale
	root3d.add_child(car)
	car.position = Vector3(x, 0.05, 0)
	return car


## Todos os carros com os mesmos comandos por `seconds` (steer: função do tempo).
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
	# --- Contas
	_check(is_equal_approx(TYRES.race_scale(3), 3.0) and is_equal_approx(TYRES.race_scale(5), 2.0) and is_equal_approx(TYRES.race_scale(10), 1.0),
		"desgaste pela duração: 3 voltas 300%, 5 voltas 200%, 10 voltas 100%")
	_check(is_equal_approx(TYRES.race_scale(1), 3.0) and is_equal_approx(TYRES.race_scale(4), 2.5) and is_equal_approx(TYRES.race_scale(8), 1.4)
		and is_equal_approx(TYRES.race_scale(20), 1.0), "entre os pontos, em linha reta; abaixo de 3 e acima de 10 não passa dos extremos")
	for c in 5:
		var w: Vector2 = TYRES.WINDOW[c]
		var ok := TYRES.temp_grip(w.x, c) == 1.0 and TYRES.temp_grip(w.y, c) == 1.0 and TYRES.temp_grip((w.x + w.y) * 0.5, c) == 1.0
		ok = ok and is_equal_approx(TYRES.temp_grip(w.x - TYRES.COLD_SPAN, c), 1.0 - TYRES.COLD_LOSS)
		ok = ok and is_equal_approx(TYRES.temp_grip(w.y + TYRES.HOT_SPAN, c), 1.0 - TYRES.HOT_LOSS)
		ok = ok and TYRES.temp_grip(TYRES.TEMP_MIN, c) >= 1.0 - TYRES.COLD_LOSS - 0.0001 and TYRES.temp_grip(TYRES.TEMP_MAX, c) >= 1.0 - TYRES.HOT_LOSS - 0.0001
		var prev := 0.0
		var mono := true
		for t in range(int(TYRES.TEMP_MIN), int(w.x) + 1):
			mono = mono and TYRES.temp_grip(t, c) >= prev
			prev = TYRES.temp_grip(t, c)
		_check(ok and mono, "%s: aderência total na janela %d–%d °C, no máximo −%d%% frio e −%d%% superaquecido" % [
			CarConfig.COMPOUND_NAMES[c], w.x, w.y, roundi(TYRES.COLD_LOSS * 100.0), roundi(TYRES.HOT_LOSS * 100.0)])
	_check(TYRES.WINDOW[0].x < TYRES.WINDOW[1].x and TYRES.WINDOW[1].x < TYRES.WINDOW[2].x, "janela do macio mais baixa que a do médio, e a do duro mais alta")
	_check(TYRES.THERMAL_MASS[0] < TYRES.THERMAL_MASS[1] and TYRES.THERMAL_MASS[1] < TYRES.THERMAL_MASS[2], "o macio tem menos inércia térmica que o médio, e o duro mais")
	var wm: Vector2 = TYRES.WINDOW[1]
	var icy: Color = TYRES.temp_color(wm.x - TYRES.COLD_SPAN, 1)
	var cold: Color = TYRES.temp_color(wm.x - TYRES.COLD_SPAN * 0.6, 1)
	var ideal: Color = TYRES.temp_color((wm.x + wm.y) * 0.5, 1)
	var warm: Color = TYRES.temp_color(wm.y + TYRES.HOT_SPAN * 0.5, 1)
	var hot: Color = TYRES.temp_color(wm.y + TYRES.HOT_SPAN, 1)
	_check(icy.r > 0.9 and icy.g > 0.9 and icy.b > 0.9, "medidor gelado: branco")
	_check(cold.b > 0.9 and cold.r < 0.4, "medidor frio: azul")
	_check(ideal.r > 0.9 and ideal.g > 0.8 and ideal.b < 0.3, "medidor na janela ideal: amarelo")
	_check(warm.r > 0.9 and warm.g > 0.4 and warm.g < 0.7 and warm.b < 0.2, "medidor quente: laranja")
	_check(hot.r > 0.9 and hot.g < 0.3 and hot.b < 0.3, "medidor superaquecido: vermelho")
	_check(TYRES.temp_name(wm.x - 30.0, 1) == "gelado" and TYRES.temp_name(wm.x - 5.0, 1) == "frio" and TYRES.temp_name(wm.x + 5.0, 1) == "ideal"
		and TYRES.temp_name(wm.y + 5.0, 1) == "quente" and TYRES.temp_name(wm.y + 25.0, 1) == "superaquecido", "nomes dos estados do medidor")

	# --- Dirigindo
	root3d = Node3D.new()
	root.add_child(root3d)
	var ground := StaticBody3D.new()
	var gs := CollisionShape3D.new()
	gs.shape = WorldBoundaryShape3D.new()
	ground.add_child(gs)
	root3d.add_child(ground)
	var soft := _spawn(-60.0, CarConfig.TyreCompound.SOFT, 1.0)
	var medium := _spawn(-20.0, CarConfig.TyreCompound.MEDIUM, 1.0)
	var hard := _spawn(20.0, CarConfig.TyreCompound.HARD, 1.0)
	var medium3 := _spawn(60.0, CarConfig.TyreCompound.MEDIUM, 3.0)
	var cars := [soft, medium, hard, medium3]
	await _drive(cars, 1.0, 0.0, 0.0)
	_check(absf(_mean(medium.tire_temp) - TYRES.BLANKET) < 1.5, "pneus novos saem na temperatura do cobertor (%d °C)" % TYRES.BLANKET)
	_check(is_equal_approx(medium.tyre_wear_rate, TYRES.BASE_WEAR) and is_equal_approx(medium3.tyre_wear_rate, TYRES.BASE_WEAR * 3.0),
		"ritmo de desgaste do carro = base × multiplicador da corrida (%.2f e %.2f)" % [medium.tyre_wear_rate, medium3.tyre_wear_rate])
	# Com o carro segurado (grid, pit stop) a temperatura não muda
	medium.hold = true
	var held := _mean(medium.tire_temp)
	await _drive(cars, 2.0, 0.0, 0.0)
	_check(is_equal_approx(_mean(medium.tire_temp), held), "carro segurado no grid: a temperatura não muda")
	medium.hold = false
	# Acelera e depois anda em zigue-zague (aquecendo os pneus), com freadas
	await _drive(cars, 6.0, 1.0, 0.0)
	for k in 4:
		await _drive(cars, 6.0, 0.55, 0.0, 0.28)
		await _drive(cars, 1.2, 0.0, 0.8)
		await _drive(cars, 2.5, 1.0, 0.0)
	var ts := _mean(soft.tire_temp)
	var tm := _mean(medium.tire_temp)
	var th := _mean(hard.tire_temp)
	print("    depois de ~45 s forçando: macio %.0f °C, médio %.0f °C, duro %.0f °C" % [ts, tm, th])
	_check(tm > TYRES.BLANKET + 5.0, "forçando (zigue-zague e freadas) os pneus esquentam (%.0f °C)" % tm)
	_check(ts > tm + 2.0 and tm > th + 2.0, "o macio esquenta mais depressa que o médio, e o médio mais que o duro")
	var ws := _mean(soft.tire_wear)
	var wmed := _mean(medium.tire_wear)
	var wh := _mean(hard.tire_wear)
	var w3 := _mean(medium3.tire_wear)
	print("    desgaste: macio %.2f%%, médio %.2f%%, duro %.2f%%, médio em corrida de 3 voltas %.2f%%" % [ws * 100.0, wmed * 100.0, wh * 100.0, w3 * 100.0])
	_check(wmed > 0.001, "dirigindo os pneus se gastam")
	_check(ws > wmed * 1.25 and wmed > wh * 1.25, "o macio se gasta mais que o médio, e o médio mais que o duro")
	# (na corrida curta o pneu também esquenta 3× mais depressa: com este abuso ele passa da janela
	# antes e o superaquecido se gasta até HOT_WEAR a mais, por isso o teto acima de 3×)
	_check(w3 > wmed * 2.5 and w3 < wmed * 3.0 * (1.0 + TYRES.HOT_WEAR),
		"corrida de 3 voltas: desgaste 3× ou um pouco mais, com o pneu superaquecido (%.1f×)" % (w3 / maxf(wmed, 0.00001)))
	_check(medium.tire_load[2] > medium.tire_load[0], "com o peso atrás, os traseiros carregam mais")
	# A aderência de cada roda segue a temperatura
	var expect: float = TYRES.temp_grip(medium.tire_temp[0], 1)
	_check(absf(medium.wheel_grip[0] - expect) < 0.002, "aderência da roda = aderência pela temperatura (%.3f)" % expect)
	medium.wheel_damage_grip[0] = 0.8
	await _drive(cars, 0.1, 0.5, 0.0)
	expect = 0.8 * TYRES.temp_grip(medium.tire_temp[0], 1)
	_check(absf(medium.wheel_grip[0] - expect) < 0.002, "com a suspensão danificada: dano × temperatura (%.3f)" % medium.wheel_grip[0])
	medium.wheel_damage_grip[0] = 1.0
	# Corrida curta: abaixo da janela o pneu esquenta na mesma proporção em que se gasta. Dois médios
	# com os mesmos comandos e a mesma temperatura de partida, um em corrida longa e outro de 3 voltas
	var rate1: float = medium.get_node("Tyres").get("warmup_rate")
	var rate3: float = medium3.get_node("Tyres").get("warmup_rate")
	_check(is_equal_approx(rate1, 1.0) and is_equal_approx(rate3, 3.0),
		"ritmo do aquecimento = multiplicador da corrida, o mesmo do desgaste (%.1f e %.1f)" % [rate1, rate3])
	var keep1 := medium.tire_temp.duplicate()
	var keep3 := medium3.tire_temp.duplicate()
	var cold_start := 60.0
	medium.tire_temp = PackedFloat32Array([cold_start, cold_start, cold_start, cold_start])
	medium3.tire_temp = PackedFloat32Array([cold_start, cold_start, cold_start, cold_start])
	await _drive(cars, 1.2, 0.55, 0.0, 0.28)
	var rise1 := _mean(medium.tire_temp) - cold_start
	var rise3 := _mean(medium3.tire_temp) - cold_start
	print("    1,2 s forçando a partir de %d °C: corrida longa +%.1f °C, corrida de 3 voltas +%.1f °C" % [roundi(cold_start), rise1, rise3])
	_check(rise1 > 0.3 and rise3 > rise1 * 2.5 and rise3 < rise1 * 3.2,
		"corrida de 3 voltas: abaixo da janela o pneu esquenta ~3× mais depressa (%.1f×)" % (rise3 / maxf(rise1, 0.001)))
	# Esfriar não muda com a duração da corrida (o pneu não perde o calor do cobertor mais depressa)
	var hot_start := 100.0
	medium.tire_temp = PackedFloat32Array([hot_start, hot_start, hot_start, hot_start])
	medium3.tire_temp = PackedFloat32Array([hot_start, hot_start, hot_start, hot_start])
	await _drive(cars, 1.5, 0.0, 0.0)
	var fall1 := hot_start - _mean(medium.tire_temp)
	var fall3 := hot_start - _mean(medium3.tire_temp)
	_check(fall1 > 0.2 and absf(fall3 - fall1) < fall1 * 0.15,
		"e esfria no mesmo ritmo nas duas corridas (−%.1f °C e −%.1f °C em 1,5 s sem acelerar)" % [fall1, fall3])
	medium.tire_temp = keep1
	medium3.tire_temp = keep3
	# Parado esfria
	await _drive(cars, 6.0, 0.0, 1.0)
	var before_cool := _mean(medium.tire_temp)
	await _drive(cars, 20.0, 0.0, 1.0)
	_check(_mean(medium.tire_temp) < before_cool - 3.0 and _mean(medium.tire_temp) > TYRES.AMBIENT,
		"parado o pneu esfria aos poucos (%.0f → %.0f °C)" % [before_cool, _mean(medium.tire_temp)])
	# Pneu acima da janela se gasta mais depressa: dois médios iguais, um deles superaquecido
	var hot_car := medium
	var ref_car := medium3
	ref_car.tyre_wear_scale = 1.0
	await _drive(cars, 0.6, 0.0, 0.0)
	hot_car.tire_wear = PackedFloat32Array([0.2, 0.2, 0.2, 0.2])
	ref_car.tire_wear = PackedFloat32Array([0.2, 0.2, 0.2, 0.2])
	await _drive(cars, 0.1, 0.0, 0.0)
	var over: float = TYRES.WINDOW[1].y + TYRES.HOT_SPAN
	for k in 60:
		hot_car.tire_temp = PackedFloat32Array([over, over, over, over])
		ref_car.tire_temp = PackedFloat32Array([100.0, 100.0, 100.0, 100.0])
		await _drive(cars, 0.1, 0.7, 0.0, 0.25)
	var extra := (_mean(hot_car.tire_wear) - 0.2) / maxf(_mean(ref_car.tire_wear) - 0.2, 0.000001)
	# (o carro superaquecido tem menos aderência e esterça diferente: a conta não dá os +40% exatos)
	_check(extra > 1.1 and extra < 1.0 + TYRES.HOT_WEAR * 1.5, "superaquecido se gasta mais depressa (%.2f×; até +%d%%)" % [extra, roundi(TYRES.HOT_WEAR * 100.0)])
	_check(hot_car.wheel_grip[1] < ref_car.wheel_grip[1] - 0.08, "e tem menos aderência (%.2f contra %.2f)" % [hot_car.wheel_grip[1], ref_car.wheel_grip[1]])
	# Aderência do carro pelos pneus (o que os bots usam)
	var fresh := _spawn(100.0, CarConfig.TyreCompound.MEDIUM, 1.0)
	fresh.tire_temp = PackedFloat32Array([100.0, 100.0, 100.0, 100.0])
	_check(is_equal_approx(TYRES.car_grip(fresh), 1.0), "médios novos na janela: aderência 1,00")
	fresh.tire_wear = PackedFloat32Array([1.0, 1.0, 1.0, 1.0])
	_check(is_equal_approx(TYRES.car_grip(fresh), 1.0 - fresh.worn_grip_loss), "médios no fim: −%d%%" % roundi(fresh.worn_grip_loss * 100.0))
	fresh.tire_temp = PackedFloat32Array([TYRES.TEMP_MIN, TYRES.TEMP_MIN, TYRES.TEMP_MIN, TYRES.TEMP_MIN])
	_check(TYRES.car_grip(fresh) > 0.55, "no fim e gelados: ainda sobra %.0f%% (o carro completa a volta)" % (TYRES.car_grip(fresh) * 100.0))
	# Pneus novos (pit stop): temperatura do cobertor e desgaste zerado
	await _drive([fresh], 0.2, 0.0, 0.0)
	fresh.tire_temp = PackedFloat32Array([120.0, 120.0, 120.0, 120.0])
	fresh.change_tyres(CarConfig.TyreCompound.HARD)
	await _drive([fresh], 0.1, 0.0, 0.0)
	_check(absf(_mean(fresh.tire_temp) - TYRES.BLANKET) < 0.5 and _mean(fresh.tire_wear) < 0.001 and fresh.config.tyre_compound == CarConfig.TyreCompound.HARD,
		"pit stop: pneus novos na temperatura do cobertor")
	# Instantâneo de rede com a temperatura
	var e := RaceEntry.new()
	e.car = medium
	e.index = 3
	medium.tire_temp = PackedFloat32Array([71.4, 88.6, 104.2, 131.0])
	var data := NetSnapshot.encode(12.5, [e])
	var snap := NetSnapshot.decode(data)
	var got: PackedFloat32Array = snap["cars"][3]["temp"]
	_check(got == PackedFloat32Array([71.0, 89.0, 104.0, 131.0]), "instantâneo de rede leva a temperatura dos 4 pneus (%s)" % str(got))
	_check(data.size() == 9 + 72, "72 bytes por carro no instantâneo (%d)" % (data.size() - 9))
	var wear_ok := true
	for k in 4:
		wear_ok = wear_ok and absf(float(snap["cars"][3]["wear"][k]) - medium.tire_wear[k]) < 0.003
	_check(wear_ok, "e o desgaste continua no mesmo lugar")
	print("Falhas: %d" % failures)
	quit(1 if failures > 0 else 0)
