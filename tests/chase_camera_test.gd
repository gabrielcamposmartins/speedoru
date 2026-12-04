extends SceneTree
## Câmera de perseguição com vida (sem janela):
##   godot --headless --path . -s res://tests/chase_camera_test.gd
## Acelerando a câmera se afasta, freando se aproxima (sobe um pouco e olha para baixo); em
## velocidade ela baixa e recua; o boost dá um tranco para trás; numa lombada ela segue a altura
## do carro com atraso; numa curva para a esquerda desliza para fora (direita) e olha para
## dentro; numa batida treme.

var failures := 0
var car: F1Car
var cam: RaceCamera


func _check(ok: bool, msg: String) -> void:
	print(("  OK   " if ok else "  FALHA ") + msg)
	if not ok:
		failures += 1


func _initialize() -> void:
	_run.call_deferred()


func _setup() -> void:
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
	cam = RaceCamera.new()
	cam.target_path = car.get_path()
	root3d.add_child(cam)
	cam.current = true


## Espera n/60 s de jogo (passos de física; sem janela os quadros não seguem o relógio).
func _frames(n: int) -> void:
	for i in n * 2:
		await physics_frame


## Distância horizontal câmera→carro e deslocamento lateral (positivo = à esquerda do carro).
func _offset() -> Vector2:
	var xf := car.get_global_transform_interpolated()
	var rel := cam.global_position - xf.origin
	var fwd := xf.basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	var left := Vector3.UP.cross(fwd).normalized()
	return Vector2(-rel.dot(fwd), rel.dot(left))


func _run() -> void:
	_setup()
	await _frames(60)
	var rest := cam._chase_pull
	var rest_height := cam.global_position.y - car.global_position.y
	car.throttle_input = 1.0
	await _frames(70)
	_check(cam._chase_pull > rest + 0.15, "acelerando a câmera se afasta (+%.2f m)" % cam._chase_pull)
	while car.speed_kmh < 200.0:
		await physics_frame
	var fast_height := cam.global_position.y - car.global_position.y
	_check(fast_height < rest_height - 0.04 and cam._speed_frame > 0.2,
		"em velocidade a câmera baixa e recua (%.2f m mais baixa a 200 km/h)" % (rest_height - fast_height))
	# Boost: tranco para trás (a câmera fica e depois alcança)
	car.battery = 1.0
	var before_boost := cam._chase_pull
	car.boost_input = true
	var kicked := before_boost
	for i in 40:
		await physics_frame
		kicked = maxf(kicked, cam._chase_pull)
	_check(car.boost_active and kicked > before_boost + 0.08, "o boost dá um tranco para trás (+%.2f m)" % (kicked - before_boost))
	car.boost_input = false
	# Lombada: o carro sobe de uma vez e a câmera segue a altura com atraso
	var p0 := car.global_position
	car.global_position = p0 + Vector3(0, 0.3, 0)
	await physics_frame
	await physics_frame
	_check(cam._follow_y < car.global_position.y - 0.08, "numa lombada a câmera segue a altura do carro com atraso (%.2f m atrás)" % (car.global_position.y - cam._follow_y))
	await _frames(40)
	_check(absf(cam._follow_y - car.global_position.y) < 0.05, "e alcança em seguida")
	var level_look := (-cam.global_basis.z).y
	car.throttle_input = 0.0
	car.brake_input = 1.0
	await _frames(45)
	_check(cam._chase_pull < -0.4, "freando a câmera se aproxima (%.2f m, %.1f G)" % [cam._chase_pull, cam._head_g.z])
	_check(cam._pitch < -1.0 and (-cam.global_basis.z).y < level_look - 0.01, "e mergulha: olha mais para baixo (%.1f G)" % cam._pitch)
	# (com o boost o carro chegou mais rápido à freada: segue freando até a velocidade do próximo passo)
	while car.speed_kmh > 115.0:
		await physics_frame
	car.brake_input = 0.0
	car.throttle_input = 0.5
	while car.speed_kmh > 130.0:
		await physics_frame
	# Toque curto no volante (0,15 s): a câmera quase não deve se mexer
	var cam_fwd := -cam.global_basis.z
	var car_fwd := car.global_basis.z
	var early := 0.0
	car.steer_input = 0.35
	for i in 120:
		if i == 18:
			car.steer_input = 0.0
		await physics_frame
		if i < 42:
			early = maxf(early, rad_to_deg((-cam.global_basis.z).angle_to(cam_fwd)))
	var car_turn := rad_to_deg(car.global_basis.z.angle_to(car_fwd))
	print("    toque no volante: carro virou %.2f°, câmera %.2f° nos primeiros 0,35 s" % [car_turn, early])
	# (o limite subiu de 1,2° para 1,8° em 2026-12-02: o jogador pediu que a câmera se mexesse
	# mais para os lados ao virar; o toque curto continua bem abaixo de uma curva de verdade)
	_check(early < 1.8, "toque curto no volante: a câmera quase não reage na hora (%.2f°)" % early)
	car.throttle_input = 0.0
	while car.speed_kmh > 130.0:
		await physics_frame
	car.throttle_input = 0.5
	car.steer_input = 0.6
	await _frames(90)
	var xf := car.get_global_transform_interpolated()
	_check(cam._head_g.x > 1.0, "curva para a esquerda: G lateral para dentro (%.1f G) desliza a câmera para fora" % cam._head_g.x)
	_check(cam.global_basis.y.dot(xf.basis.x) > 0.02, "curva: a câmera inclina para dentro da curva")
	_check(cam.global_basis.z.dot(-xf.basis.x) < 0.0, "curva: olha para dentro da curva")
	car.steer_input = 0.0
	await _frames(30)
	cam._trauma = 0.0
	# Batida: desaceleração brusca (~200 km/h → 80 km/h num passo)
	car.linear_velocity = car.linear_velocity * 0.4
	await _frames(2)
	_check(cam._trauma > 0.3, "batida faz a câmera tremer (trauma %.2f)" % cam._trauma)
	cam._trauma = 0.0
	var p := car.global_position
	car.global_position = p + Vector3(0, 0, 200)
	car.linear_velocity = Vector3.ZERO
	await _frames(2)
	_check(cam._trauma < 0.05, "teletransporte não conta como batida")
	print("Falhas: %d" % failures)
	quit(1 if failures > 0 else 0)
