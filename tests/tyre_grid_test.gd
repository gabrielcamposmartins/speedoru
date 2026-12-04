extends SceneTree
## Pneu escolhido no grid e pneus limitados, numa corrida de verdade (sem janela):
##   godot --headless --path . -s res://tests/tyre_grid_test.gd
## O jogador começa com o estoque de um torneio quase no fim (1 macio, 0 médios, 2 duros):
## * no grid o seletor está aberto, o carro já sai com um composto que ele tem, o esgotado é
##   recusado, e trocar à vontade até as luzes apagarem não gasta nada;
## * quando as luzes apagam, o jogo que está no carro é descontado e o seletor fecha;
## * nos boxes o mesmo seletor escolhe o pneu do pit stop, cada jogo novo é descontado e o
##   esgotado não entra;
## * com os três compostos de seco esgotados entra o jogo de médios usado (já gasto);
## * o pneu de chuva nunca é descontado.

const TyreStock := preload("res://scripts/net/tyre_stock.gd")
const SOFT := CarConfig.TyreCompound.SOFT
const MEDIUM := CarConfig.TyreCompound.MEDIUM
const HARD := CarConfig.TyreCompound.HARD
const WET := CarConfig.TyreCompound.WET

var scene: Node3D
var manager: RaceManager
var failures := 0
var choices := []


func _initialize() -> void:
	RaceSettings.mode = RaceSettings.Mode.RACE
	RaceSettings.laps = 5
	RaceSettings.opponents = 1
	RaceSettings.difficulty = 0
	RaceSettings.quali_laps = 0
	RaceSettings.track = "monza"
	RaceSettings.grid = RaceSettings.Grid.BACK
	RaceSettings.local_players = 1
	RaceSettings.skip_menu = true
	RaceSettings.force_rain = 0
	RaceSettings.tyre_stock = [1, 0, 2]
	Engine.max_physics_steps_per_frame = 200
	var profile := root.get_node_or_null("Profile") as PlayerProfile
	if profile:
		PlayerProfile.save_path = "user://test_tyre_grid_profile.cfg"
		profile.reset_profile()
	scene = (load(RaceSettings.track_scene(RaceSettings.track)) as PackedScene).instantiate()
	root.add_child(scene)
	manager = scene.get_node("RaceManager")
	_run.call_deferred()


func _check(ok: bool, msg: String) -> void:
	print(("  OK   " if ok else "  FALHA ") + msg)
	if not ok:
		failures += 1


func _compound(e: RaceEntry) -> int:
	return e.car.config.tyre_compound


func _mean(a: PackedFloat32Array) -> float:
	return (a[0] + a[1] + a[2] + a[3]) * 0.25


## Um pit stop inteiro: leva o carro ao box, para e espera os pneus.
func _pit(e: RaceEntry) -> void:
	manager.teleport_to_box(e)
	for k in 10:
		await physics_frame
	manager.begin_player_pit(e, 0.0)
	var t := 0.0
	while e.in_pit_stop and t < 30.0:
		await physics_frame
		t += 1.0 / Engine.physics_ticks_per_second


func _run() -> void:
	while manager.state != RaceManager.State.GRID or manager.player_entry == null or LoadingScreen.is_loading():
		await process_frame
	var pe := manager.player_entry
	manager.tyre_choice.connect(func(e: RaceEntry, c: int, ok: bool) -> void:
		if e == pe:
			choices.append([c, ok]))
	print("== Grid ==")
	_check(not manager.rain and is_zero_approx(pe.car.track_wet), "corrida seca (clima fixado pelo teste)")
	_check(manager.tyre_select_mode(pe) == "grid", "no grid o seletor de pneus está aberto")
	_check(pe.tyre_stock == [1, 0, 2], "estoque do jogador: 1 macio, 0 médios, 2 duros")
	_check(_compound(pe) == HARD and manager.selected_compound(pe) == HARD,
		"o carro vinha com médios, que acabaram: sai com o melhor que resta (%s)" % CarConfig.COMPOUND_NAMES[_compound(pe)])
	_check(not manager.choose_compound(pe, MEDIUM) and _compound(pe) == HARD and choices.back() == [MEDIUM, false],
		"composto esgotado é recusado (e o seletor é avisado)")
	_check(manager.choose_compound(pe, SOFT) and _compound(pe) == SOFT and manager.selected_compound(pe) == SOFT and choices.back() == [SOFT, true],
		"macio escolhido: o carro troca na hora")
	_check(manager.choose_compound(pe, HARD) and manager.choose_compound(pe, WET) and manager.choose_compound(pe, SOFT) and _compound(pe) == SOFT,
		"dá para trocar à vontade antes da largada")
	_check(pe.tyre_stock == [1, 0, 2], "trocar no grid não gasta nenhum jogo")
	manager.cycle_compound(pe)
	var after_soft := _compound(pe)
	manager.cycle_compound(pe)
	var after_hard := _compound(pe)
	manager.cycle_compound(pe)
	_check(after_soft == HARD and after_hard == WET and _compound(pe) == SOFT, "botão do controle: passa para o próximo composto que ele pode usar (pula o esgotado)")
	# O analógico direito de verdade: o evento do controle entregue ao RaceManager. Para a direita
	# passa para o próximo pneu (pula o esgotado), para a esquerda volta; um pneu por movimento
	var stick := func(value: float) -> void:
		var ev := InputEventJoypadMotion.new()
		ev.axis = JOY_AXIS_RIGHT_X
		ev.axis_value = value
		manager._input(ev)
	stick.call(1.0)
	_check(_compound(pe) == HARD, "analógico direito para a direita: próximo pneu enquanto o seletor está aberto")
	stick.call(0.9)
	stick.call(0.45)
	stick.call(1.0)
	_check(_compound(pe) == HARD, "segurado para o lado vale um pneu só (precisa voltar ao centro)")
	stick.call(0.0)
	stick.call(-1.0)
	_check(_compound(pe) == SOFT, "analógico direito para a esquerda: volta ao pneu anterior")
	stick.call(0.0)
	# O botão da câmera do controle não mexe mais no pneu
	var settings := root.get_node_or_null("Settings") as GameSettings
	var pad_event := settings.get_binding("camera_next", true) if settings else null
	if pad_event is InputEventJoypadButton:
		var press := pad_event.duplicate() as InputEventJoypadButton
		press.pressed = true
		manager._input(press)
		_check(_compound(pe) == SOFT, "o botão da câmera do controle não troca mais o pneu")
	else:
		_check(false, "a ação da câmera tem um botão de controle")
	_check(is_zero_approx(_mean(pe.car.tire_wear)), "o jogo colocado no grid é novo")
	var rival: RaceEntry = manager.entries.filter(func(e: RaceEntry) -> bool: return not e.is_player)[0]
	_check(rival.tyre_stock.is_empty() and _compound(rival) in [SOFT, MEDIUM], "o bot não tem estoque e larga de macio ou médio")
	print("== Largada ==")
	while manager.state != RaceManager.State.RACING:
		await process_frame
	_check(pe.tyre_stock == [0, 0, 2], "as luzes apagaram: um jogo de macios foi descontado (%s)" % [pe.tyre_stock])
	_check(pe.compounds_used == [SOFT] and manager.tyre_select_mode(pe) == "", "o seletor fecha e a corrida começa com o macio")
	_check(not manager.choose_start_compound(pe, HARD) and _compound(pe) == SOFT, "depois da largada o pneu não troca mais fora do box")
	Engine.time_scale = 2.0
	print("== Boxes ==")
	_check(pe.pit_compound == HARD, "pneu do pit stop começa no duro")
	_check(not manager.choose_compound(pe, SOFT) and pe.pit_compound == HARD, "macio esgotado não entra no pit stop")
	_check(manager.choose_compound(pe, WET) and pe.pit_compound == WET and manager.choose_compound(pe, HARD), "chuva e duro podem")
	manager.teleport_to_box(pe)
	for k in 30:
		await physics_frame
	_check(pe.in_pit and manager.tyre_select_mode(pe) == "pit", "nos boxes o mesmo seletor abre para o pit stop")
	await _pit(pe)
	_check(_compound(pe) == HARD and pe.tyre_stock == [0, 0, 1] and pe.pit_count == 1, "pit stop com duros: um jogo descontado (%s)" % [pe.tyre_stock])
	await _pit(pe)
	_check(pe.tyre_stock == [0, 0, 0] and _compound(pe) == HARD, "segundo jogo de duros: estoque zerado")
	_check(pe.pit_compound == MEDIUM and TyreStock.is_used_set(pe.tyre_stock, MEDIUM),
		"com os três esgotados o pit stop passa para o jogo de médios usado (%s)" % CarConfig.COMPOUND_NAMES[pe.pit_compound])
	_check(not manager.choose_compound(pe, HARD) and not manager.choose_compound(pe, SOFT) and manager.choose_compound(pe, MEDIUM), "só o usado (e o de chuva) pode ser escolhido")
	await _pit(pe)
	var worn := _mean(pe.car.tire_wear)
	_check(_compound(pe) == MEDIUM and absf(worn - TyreStock.USED_WEAR) < 0.05 and pe.tyre_stock == [0, 0, 0],
		"jogo usado: médios já com %d%% de desgaste (%.0f%%), sem descontar nada" % [roundi(TyreStock.USED_WEAR * 100.0), worn * 100.0])
	manager.choose_compound(pe, WET)
	await _pit(pe)
	_check(_compound(pe) == WET and _mean(pe.car.tire_wear) < 0.02 and pe.tyre_stock == [0, 0, 0], "pneu de chuva: jogo novo, sempre disponível")
	_check(pe.compounds_used == [SOFT, HARD, HARD, MEDIUM, WET] and pe.pit_count == 4, "os compostos usados na corrida ficam registrados (%s)" % [pe.compounds_used])
	Engine.time_scale = 1.0
	RaceSettings.tyre_stock = []
	RaceSettings.force_rain = -1
	print("Falhas: %d" % failures)
	quit(1 if failures > 0 else 0)
