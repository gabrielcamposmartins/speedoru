extends SceneTree
## Direção em baixa (sem janela):
##   godot --headless --path . -s res://tests/steer_low_speed_test.gd
## O carro do jogador (ajuste padrão), num chão plano longe da pista, com o volante todo virado: o
## raio de curva em baixa ficou menor (o grampo do Fairmont em Mônaco tem ~10 m de raio na linha
## central) e de 60 km/h para cima continua o de antes. Confere também a conta do limite
## (F1Car.steer_limit, no código nativo) contra a curva antiga acima de 60 km/h, e que os bots
## ficam sem o reforço.

var failures := 0
var scene: Node3D
var manager: RaceManager


func _check(ok: bool, msg: String) -> void:
	print(("  OK   " if ok else "  FALHA ") + msg)
	if not ok:
		failures += 1


func _initialize() -> void:
	RaceSettings.mode = RaceSettings.Mode.PRACTICE
	RaceSettings.track = "monaco"
	RaceSettings.skip_menu = true
	RaceSettings.force_rain = 0
	var profile := root.get_node_or_null("Profile") as PlayerProfile
	if profile:
		PlayerProfile.save_path = "user://test_steer_profile.cfg"
		profile.reset_profile()
	scene = (load(RaceSettings.track_scene(RaceSettings.track)) as PackedScene).instantiate()
	root.add_child(scene)
	manager = scene.get_node("RaceManager")
	_run.call_deferred()


func _radius(car: F1Car, kmh: float) -> float:
	car.global_transform = Transform3D(Basis(), Vector3(0, -2999.2, 0))
	car.linear_velocity = Vector3(0, 0, kmh / 3.6)
	car.angular_velocity = Vector3.ZERO
	car.reset_physics_interpolation()
	var temps := car.tire_temp
	for i in 4:
		temps[i] = 95.0
	car.tire_temp = temps
	var yaw := 0.0
	var spd := 0.0
	var n := 0
	for k in 600:
		await physics_frame
		var v := car.linear_velocity.length()
		car.steer_input = 1.0
		var err: float = kmh / 3.6 - v
		car.throttle_input = clampf(err * 0.5, 0.0, 1.0)
		car.brake_input = clampf(-err * 0.3, 0.0, 1.0)
		if k > 360:
			yaw += absf(car.angular_velocity.y)
			spd += v
			n += 1
	return (spd / n) / maxf(yaw / n, 1e-3)


func _run() -> void:
	while manager.state != RaceManager.State.PRACTICE or manager.player_entry == null:
		await process_frame
	var car := manager.player
	print("== Direção em baixa ==")
	var old_limit := func(v: float) -> float:
		return lerpf(car.max_steer_angle, car.high_speed_steer_angle, sqrt(clampf(v / car.steer_speed_reference, 0.0, 1.0)))
	var same := true
	for kmh in [60.0, 80.0, 120.0, 200.0, 300.0]:
		same = same and absf(car.steer_limit(kmh / 3.6) - old_limit.call(kmh / 3.6)) < 1e-4
	_check(same, "de 60 km/h para cima o limite é o de antes")
	_check(car.steer_limit(20.0 / 3.6) > old_limit.call(20.0 / 3.6) + 0.05 and is_equal_approx(car.steer_limit(1.0), car.max_steer_angle),
		"em baixa o limite volta ao ângulo todo (20 km/h: %.1f° antes %.1f°)" % [rad_to_deg(car.steer_limit(20.0 / 3.6)), rad_to_deg(old_limit.call(20.0 / 3.6))])
	# Bot (carro de fábrica, sem o ajuste do jogador): sem o reforço
	var bot_car := manager.car_scene.instantiate() as F1Car
	scene.add_child(bot_car)
	var bot_old := lerpf(bot_car.max_steer_angle, bot_car.high_speed_steer_angle, sqrt(clampf((20.0 / 3.6) / bot_car.steer_speed_reference, 0.0, 1.0)))
	_check(absf(bot_car.steer_limit(20.0 / 3.6) - bot_old) < 1e-4, "os bots continuam com a direção de antes (sem o reforço)")
	bot_car.queue_free()
	var ground := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(4000, 2, 4000)
	shape.shape = box
	ground.add_child(shape)
	ground.position = Vector3(0, -3001, 0)
	scene.add_child(ground)
	car.player_controlled = false
	var r30: float = await _radius(car, 30.0)
	var r40: float = await _radius(car, 40.0)
	var r80: float = await _radius(car, 80.0)
	print("    raio com o volante todo: 30 km/h %.1f m · 40 km/h %.1f m · 80 km/h %.1f m" % [r30, r40, r80])
	_check(r30 < 12.0, "a 30 km/h o carro faz um grampo de ~10 m (raio %.1f m; antes 15,5 m)" % r30)
	_check(r40 < 14.0, "a 40 km/h também fecha mais (raio %.1f m; antes 16,9 m)" % r40)
	_check(absf(r80 - 28.5) < 2.0, "a 80 km/h a direção é a de antes (raio %.1f m, era 28,5 m)" % r80)
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://test_steer_profile.cfg"))
	print("Falhas: %d" % failures)
	quit(1 if failures > 0 else 0)
