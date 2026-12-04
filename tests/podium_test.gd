extends SceneTree
## Pódio (sem janela):
##   godot --headless --path . -s res://tests/podium_test.gd -- --offline
## Abre a tela de pódio com os três primeiros e confere que as cópias dos carros ficam com as quatro
## rodas no lugar (o VehicleBody3D as regravava na origem do mundo), que os pilotos em pé se mexem
## (as poses são laços animados) sem tirar os pés do chão nem atravessar o chão ou o carro, e que
## fechar devolve os carros.

const LOOK := preload("res://scripts/car/driver_look.gd")

var scene: Node3D
var manager: RaceManager
var failures := 0


func _initialize() -> void:
	var profile := root.get_node_or_null("Profile") as PlayerProfile
	if profile:
		PlayerProfile.save_path = "user://test_podium_profile.cfg"
		profile.reset_profile()
	RaceSettings.track = "monza"
	RaceSettings.mode = RaceSettings.Mode.RACE
	RaceSettings.laps = 1
	RaceSettings.opponents = 3
	RaceSettings.quali_laps = 0
	RaceSettings.skip_menu = true
	# Tempo seco: sem isto a corrida tem 10% de chance de chuva e o teste muda de uma rodada para outra
	RaceSettings.force_rain = 0
	scene = (load("res://scenes/tracks/monza.tscn") as PackedScene).instantiate()
	scene.set("start_light_sequence", false)
	root.add_child(scene)
	manager = scene.get_node("RaceManager")
	_run.call_deferred()


func _check(ok: bool, msg: String) -> void:
	print(("  OK   " if ok else "  FALHA ") + msg)
	if not ok:
		failures += 1


func _physics(n: int) -> void:
	for i in n:
		await physics_frame


func _run() -> void:
	while not manager.track.is_built:
		await process_frame
	await _physics(20)
	var podium := PodiumScreen.new()
	podium.manager = manager
	for e in manager.entries.slice(0, 3):
		podium.entries.append(e)
	root.add_child(podium)
	await _physics(30)
	var cars := podium._root3d.find_children("*", "F1Car", true, false)
	_check(cars.size() == 3, "três carros no pódio (%d)" % cars.size())
	for c in cars:
		var car := c as F1Car
		var wheels := car.get_wheels()
		var ok := wheels.size() == 4
		var worst := 0.0
		for w in wheels:
			var local := car.global_transform.affine_inverse() * w.global_position
			worst = maxf(worst, local.length())
			ok = ok and local.length() < 3.0 and w.is_visible_in_tree()
		_check(ok, "%s: quatro rodas presas ao carro (mais longe %.2f m do centro)" % [car.name, worst])
	# Os pilotos em pé ao lado dos carros, com o banco vazio
	var pilots := podium._root3d.find_children("Pilot*", "Node3D", false, false)
	_check(pilots.size() == 3, "três pilotos em pé no pódio (%d)" % pilots.size())
	for c in cars:
		var car := c as F1Car
		var seated := car.assembly.get_part_node("driver")
		_check(seated == null or not seated.is_visible_in_tree(), "%s: banco vazio" % car.name)
		var near := 99.0
		for pilot in pilots:
			near = minf(near, ((pilot as Node3D).global_position - car.global_position).length())
		_check(near > 1.2 and near < 2.6, "%s: piloto ao lado do carro (%.2f m do centro)" % [car.name, near])
	# Um laço inteiro de cada pose, de quarto em quarto de segundo
	for p in pilots:
		var pilot := p as Node3D
		var skel := pilot.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
		var car: F1Car = cars[0]
		for c in cars:
			if (c as F1Car).global_position.distance_to(pilot.global_position) < car.global_position.distance_to(pilot.global_position):
				car = c
		var to_car := car.global_transform.affine_inverse() * skel.global_transform
		var hands := [skel.find_bone("LeftHand"), skel.find_bone("RightHand")]
		var balls := [skel.find_bone("LeftToes"), skel.find_bone("RightToes")]
		var start: Array[Vector3] = []
		var moved := 0.0
		var slid := 0.0
		var lowest := 9.0
		var closest := 9.0
		for step in 80:
			LOOK.animate(pilot, step * 0.25)
			for b in skel.get_bone_count():
				var at := skel.get_bone_global_pose(b).origin
				lowest = minf(lowest, at.y)
				var by_car := to_car * at
				if by_car.y < 0.8:
					closest = minf(closest, absf(by_car.x))
			for i in 2:
				var hand := skel.get_bone_global_pose(hands[i]).origin
				var ball := skel.get_bone_global_pose(balls[i]).origin
				if step == 0:
					start.append_array([hand, ball])
				moved = maxf(moved, hand.distance_to(start[i * 2]))
				slid = maxf(slid, ball.distance_to(start[i * 2 + 1]))
		_check(moved > 0.08, "%s (%s): a pose tem movimento (a mão anda %.2f m)" % [pilot.name, pilot.get_meta("pose"), moved])
		_check(slid < 0.005 and lowest > 0.005, "%s: pés plantados e nada abaixo do chão (pé desliza %.3f m, osso mais baixo a %.3f m)"
			% [pilot.name, slid, lowest])
		_check(closest > 1.1, "%s: não atravessa o carro (osso baixo mais perto a %.2f m do meio do carro)" % [pilot.name, closest])
	var shot_dir := ""
	for arg in OS.get_cmdline_user_args():
		if not arg.begins_with("--"):
			shot_dir = arg
	if shot_dir != "" and DisplayServer.get_name() != "headless":
		# (a tela de carregamento ainda está saindo)
		await create_timer(3.5).timeout
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(shot_dir.path_join("podio.png"))
		print("salvo podio.png")
	podium._close()
	await _physics(5)
	print("podium_test: %d falhas" % failures)
	quit(1 if failures > 0 else 0)
