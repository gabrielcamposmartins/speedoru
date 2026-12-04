extends SceneTree
## Alertas do HUD e nomes dos outros jogadores (sem janela):
##   godot --headless --path . -s res://tests/hud_alerts_test.gd
## * HudAlerts: o bipe de "DRS disponível" toca uma vez quando dá para abrir numa reta, o painel
##   fica aceso enquanto der, não repete antes do intervalo e some ao frear; "bateria cheia" só
##   depois de a bateria ter sido usada; "volta mais rápida" só quando a volta nova é do jogador.
## * NameTags: nome só para carros de outros jogadores em rede, a menos de 2 s na pista.

const ALERTS := preload("res://scripts/ui/hud_alerts.gd")
const TAGS := preload("res://scripts/ui/name_tags.gd")

var failures := 0
var car: F1Car


class FakeHud extends Node:
	var car: F1Car
	var cluster: CarCluster
	var manager: RaceManager
	var entry: RaceEntry


func _check(ok: bool, msg: String) -> void:
	print(("  OK   " if ok else "  FALHA ") + msg)
	if not ok:
		failures += 1


func _initialize() -> void:
	_run.call_deferred()


func _wait(seconds: float) -> void:
	for i in int(seconds * Engine.physics_ticks_per_second):
		await physics_frame


func _run() -> void:
	var root3d := Node3D.new()
	root.add_child(root3d)
	var ground := StaticBody3D.new()
	var gs := CollisionShape3D.new()
	gs.shape = WorldBoundaryShape3D.new()
	ground.add_child(gs)
	root3d.add_child(ground)
	car = (load("res://scenes/car/f1_car.tscn") as PackedScene).instantiate()
	car.player_controlled = false
	root3d.add_child(car)
	car.position = Vector3(0, 0.05, 0)
	var hud := FakeHud.new()
	hud.car = car
	hud.cluster = CarCluster.new()
	hud.add_child(hud.cluster)
	hud.cluster.setup(car)
	root.add_child(hud)
	var alerts: Node = ALERTS.new()
	alerts.set("hud", hud)
	hud.add_child(alerts)
	var counts: Dictionary = alerts.get("counts")
	for key: String in ALERTS.SOUNDS:
		_check(ALERTS.stream(ALERTS.SOUNDS[key]) != null, "som do aviso \"%s\" carregado" % key)
	await _wait(1.0)
	_check(counts["drs"] == 0 and counts["battery"] == 0 and counts["fastest"] == 0, "parado no começo: nenhum aviso (bateria já cheia não avisa)")
	_check(not hud.cluster.drs_ready, "parado: o DRS não está disponível")

	# --- DRS: acelera numa reta até passar da velocidade mínima
	car.throttle_input = 1.0
	while car.speed_kmh < car.drs_min_speed_kmh + 25.0:
		await physics_frame
	await _wait(0.6)
	_check(counts["drs"] == 1, "DRS disponível na reta: um bipe (%d)" % counts["drs"])
	_check(hud.cluster.drs_ready, "o painel acende o DRS disponível")
	_check(hud.cluster.get("_drs_cue_t") >= 0.0, "a faixa de aviso do DRS aparece")
	await _wait(1.0)
	_check(counts["drs"] == 1, "continua disponível: não repete o bipe")
	# Freou: deixa de estar disponível
	car.throttle_input = 0.0
	car.brake_input = 0.6
	await _wait(0.3)
	_check(not hud.cluster.drs_ready, "freando: o DRS deixa de estar disponível")
	car.brake_input = 0.0
	car.throttle_input = 1.0
	while car.speed_kmh < car.drs_min_speed_kmh + 25.0:
		await physics_frame
	await _wait(0.8)
	_check(hud.cluster.drs_ready and counts["drs"] == 1, "de novo disponível logo depois: acende, mas sem bipe (intervalo de %d s)" % ALERTS.COOLDOWN_S)
	# Esterçando não é reta
	car.throttle_input = 0.0
	car.brake_input = 0.6
	await _wait(0.3)
	car.brake_input = 0.0
	await _wait(ALERTS.COOLDOWN_S)
	car.throttle_input = 1.0
	car.steer_input = 0.4
	while car.speed_kmh < car.drs_min_speed_kmh + 10.0:
		await physics_frame
	await _wait(0.6)
	_check(counts["drs"] == 1 and not hud.cluster.drs_ready, "em curva (volante virado): sem aviso")
	car.steer_input = 0.0
	await _wait(0.8)
	_check(counts["drs"] == 2, "voltou para a reta depois do intervalo: bipe de novo (%d)" % counts["drs"])
	# Aberto: não é mais "disponível"
	car.drs_requested = true
	await _wait(0.3)
	_check(car.drs_open and not hud.cluster.drs_ready, "DRS aberto: o aviso de disponível apaga")
	_check(hud.cluster.get("_drs_cue_kind") == 1, "ao abrir, a faixa vira \"DRS ABERTO\"")
	car.drs_requested = false
	# Sem permissão (regra de 1 s): nada
	car.drs_allowed = false
	await _wait(ALERTS.COOLDOWN_S + 0.5)
	_check(counts["drs"] == 2 and not hud.cluster.drs_ready, "sem permissão da regra: sem aviso")
	car.drs_allowed = true

	# --- Bateria cheia: só depois de usada
	car.battery = 0.4
	await _wait(0.2)
	_check(counts["battery"] == 0, "bateria pela metade: sem aviso")
	car.battery = 1.0
	await _wait(0.2)
	_check(counts["battery"] == 1, "bateria encheu: um aviso (%d)" % counts["battery"])
	await _wait(0.5)
	_check(counts["battery"] == 1, "continua cheia: não repete")
	car.battery = 0.95
	await _wait(0.1)
	car.battery = 1.0
	await _wait(0.2)
	_check(counts["battery"] == 1, "oscilou perto do topo (95%%): não repete")

	# --- Volta mais rápida (a primeira leitura só guarda o estado)
	alerts.call("_note_fastest", 91.0, false, true)
	alerts.call("_note_fastest", 91.0, false, true)
	_check(counts["fastest"] == 0, "volta mais rápida de outro piloto: sem aviso")
	alerts.call("_note_fastest", 90.2, true, true)
	_check(counts["fastest"] == 1, "volta mais rápida do jogador: aviso")
	alerts.call("_note_fastest", 90.2, true, true)
	_check(counts["fastest"] == 1, "mesma volta: não repete")
	alerts.call("_note_fastest", 89.9, true, true)
	_check(counts["fastest"] == 2, "o jogador baixou a própria volta mais rápida: aviso de novo")
	alerts.call("_note_fastest", 89.5, false, true)
	alerts.call("_note_fastest", 89.1, true, false)
	_check(counts["fastest"] == 2, "fora da corrida (treino, classificação): sem aviso")

	# --- Nomes dos outros jogadores
	var length := 5000.0
	_check(is_equal_approx(TAGS.track_delta(4990.0, 20.0, length), 30.0), "distância pela pista atravessa a linha de chegada (+30 m)")
	_check(is_equal_approx(TAGS.track_delta(20.0, 4990.0, length), -30.0), "e para trás (−30 m)")
	_check(is_equal_approx(TAGS.gap_time(100.0, 50.0), 2.0), "100 m a 50 m/s = 2,0 s")
	_check(is_equal_approx(TAGS.gap_time(10.0, 0.0), 10.0 / TAGS.MIN_SPEED), "parado: usa a velocidade mínima")
	_check(TAGS.alpha_for(2.0) == 0.0 and TAGS.alpha_for(2.5) == 0.0, "a 2 s ou mais: sem nome")
	_check(TAGS.alpha_for(1.0) == 1.0 and TAGS.alpha_for(1.9) > 0.0 and TAGS.alpha_for(1.9) < 1.0, "a menos de 2 s: aparece (apagando perto do limite)")
	var me := RaceEntry.new()
	me.car = car
	me.is_player = true
	me.net_id = "eu"
	var other_car: F1Car = (load("res://scenes/car/f1_car.tscn") as PackedScene).instantiate()
	other_car.player_controlled = false
	other_car.position = Vector3(6, 0.05, 0)
	root3d.add_child(other_car)
	var human := RaceEntry.new()
	human.car = other_car
	human.net_id = "abc"
	human.name = "Rival"
	var bot := RaceEntry.new()
	bot.car = other_car
	_check(TAGS.wants_tag(me, human), "outro jogador em rede: tem nome")
	_check(not TAGS.wants_tag(me, bot), "bot: sem nome")
	_check(not TAGS.wants_tag(me, me), "o próprio carro: sem nome")
	human.retired = true
	_check(not TAGS.wants_tag(me, human), "jogador que abandonou: sem nome")
	human.retired = false
	me.s = 100.0
	human.s = 160.0
	await _wait(0.1)
	var gap: float = TAGS.gap_seconds(me, human, length)
	var my_speed := maxf(car.speed_kmh / 3.6, TAGS.MIN_SPEED)
	_check(is_equal_approx(gap, 60.0 / my_speed), "60 m à frente: %.2f s na velocidade de quem vem atrás (%.0f km/h)" % [gap, my_speed * 3.6])
	print("Falhas: %d" % failures)
	quit(1 if failures > 0 else 0)
