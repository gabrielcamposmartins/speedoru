extends SceneTree
## godot --headless --path . -s res://tests/pad_context_test.gd -- --offline
## Botão de contexto do controle (Touchpad): com o carro inteiro não faz nada; com o carro quebrado
## leva direto ao box (sem perguntar); o quadro de votação abre e fecha sem erro.

var scene: Node3D
var manager: RaceManager
var fails := 0


func _initialize() -> void:
	RaceSettings.mode = RaceSettings.Mode.RACE
	RaceSettings.laps = 5
	RaceSettings.opponents = 2
	RaceSettings.skip_menu = true
	# Tempo seco: sem isto a corrida tem 10% de chance de chuva e o teste muda de uma rodada para outra
	RaceSettings.force_rain = 0
	scene = (load("res://scenes/tracks/monza.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	manager = scene.get_node("RaceManager")
	_run.call_deferred()


func _check(ok: bool, text: String) -> void:
	print("  %s %s" % ["OK  " if ok else "FALHA", text])
	if not ok:
		fails += 1


func _press() -> void:
	for pressed in [true, false]:
		var ev := InputEventJoypadButton.new()
		ev.button_index = JOY_BUTTON_TOUCHPAD
		ev.pressed = pressed
		Input.parse_input_event(ev)
		for k in 3:
			await physics_frame


func _run() -> void:
	while manager.state != RaceManager.State.RACING:
		await process_frame
	var pe := manager.player_entry
	pe.car.player_controlled = false
	for k in 30:
		await physics_frame
	var before := pe.car.global_position
	await _press()
	_check(not pe.in_pit_stop and pe.car.global_position.distance_to(before) < 30.0, "carro inteiro: o Touchpad não leva ao box")
	var damage := pe.car.get_node("Damage") as CarDamage
	for k in 8:
		damage._hit(Vector3(0.3 - 0.1 * k, 0.3, 2.6), Vector3(0, 0, -1), 1.0, pe.car.global_position, Vector3.BACK)
	print("  dano: ", damage.get_overall(), " · pode voltar ao box: ", manager.can_return_to_pit())
	await _press()
	var box := manager.track.get_pit_box_transform(pe.garage)
	_check(pe.in_pit_stop and pe.car.global_position.distance_to(box.origin) < 3.0,
		"carro quebrado: o Touchpad leva direto ao box (sem confirmação; parado no box: %s)" % pe.in_pit_stop)
	_check(manager.hud.pit_confirm == null, "nenhuma pergunta de confirmação aberta")
	manager.hud._open_vote_popup("restart")
	for k in 20:
		await process_frame
	_check(manager.hud.vote_popup == null, "sem votação aberta, o quadro de votação fecha sozinho")
	print("pad_context_test: %d falhas" % fails)
	quit(1 if fails > 0 else 0)
