extends SceneTree
## godot --path . -s res://tests/capture_pilot_look.gd -- <pasta> --offline
## Fotos da aparência do piloto: os dois pilotos em pé com todos os formatos de capacete, todos os
## desenhos de capacete e de macacão e as poses do pódio, e o piloto sentado no carro com enfeite.
## Também confere que cada formato monta um enfeite e que cada desenho tem a sua máscara.

const LOOK := preload("res://scripts/car/driver_look.gd")
const CAR_SCENE := preload("res://scenes/car/f1_car.tscn")

var out_dir := "user://captures"
var world: Node3D
var cam: Camera3D
var fails := 0


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0 and not args[0].begins_with("--"):
		out_dir = args[0]
	DirAccess.make_dir_recursive_absolute(out_dir)
	root.size = Vector2i(1600, 900)
	world = Node3D.new()
	root.add_child(world)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.62, 0.68, 0.78)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.75, 0.78, 0.85)
	env.environment.ambient_light_energy = 0.7
	world.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48, 150, 0)
	sun.shadow_enabled = true
	world.add_child(sun)
	var floor_mesh := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(60, 60)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.45, 0.46, 0.5)
	plane.material = mat
	floor_mesh.mesh = plane
	world.add_child(floor_mesh)
	cam = Camera3D.new()
	cam.fov = 40.0
	world.add_child(cam)
	cam.current = true
	_run.call_deferred()


func _check(ok: bool, text: String) -> void:
	if not ok:
		fails += 1
		print("  FALHA ", text)


func _config(driver: String, shape: String, helmet_skin: String, suit_skin: String, k: int) -> CarConfig:
	var cfg := CarConfig.new()
	cfg.set_part("driver", driver)
	cfg.set_part("helmet_shape", shape)
	cfg.set_part("helmet_skin", helmet_skin)
	cfg.set_part("suit_skin", suit_skin)
	cfg.helmet_color = Color.from_hsv(fposmod(0.08 + k * 0.17, 1.0), 0.8, 0.95)
	cfg.suit_color = Color.from_hsv(fposmod(0.55 + k * 0.23, 1.0), 0.75, 0.9)
	cfg.secondary_color = Color(0.95, 0.95, 0.95)
	cfg.accent_color = Color.from_hsv(fposmod(0.9 + k * 0.13, 1.0), 0.85, 0.95)
	return cfg


func _shot(name: String, from: Vector3, to: Vector3) -> void:
	cam.look_at_from_position(from, to)
	for k in 6:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out_dir.path_join(name))
	print("salvo ", name)


func _run() -> void:
	var shapes := CarPartCatalog.variants("helmet_shape")
	var helmets := CarPartCatalog.variants("helmet_skin")
	var suits := CarPartCatalog.variants("suit_skin")
	var poses := ["idle", "winner", "wave", "hips", "yes"]
	for v: String in helmets:
		_check(v == "standard" or LOOK.design_texture("helmet", v) != null, "máscara do capacete %s" % v)
	for v: String in suits:
		_check(v == "standard" or LOOK.design_texture("suit", v) != null, "máscara do macacão %s" % v)
	# Uma fila por vez (as outras ficam escondidas): racer-guy com cada formato de capacete,
	# racer-girl e racer-guy com cada desenho de macacão
	var rows: Array[Node3D] = []
	for r in 3:
		var row := Node3D.new()
		world.add_child(row)
		rows.append(row)
	for k in shapes.size():
		var cfg := _config("racer_guy", shapes[k], helmets[k % helmets.size()], "standard", k)
		var fig := LOOK.figure(cfg, "idle")
		rows[0].add_child(fig)
		fig.position = Vector3((k - (shapes.size() - 1) * 0.5) * 1.05, 0, 0)
		var has := fig.find_child("HelmetShape", true, false) != null
		_check(has == (shapes[k] != "standard"), "enfeite do formato %s" % shapes[k])
	for k in suits.size():
		var cfg := _config("racer_girl", shapes[(k + 3) % shapes.size()], helmets[(k + 2) % helmets.size()], suits[k], k + 4)
		var fig := LOOK.figure(cfg, poses[k % poses.size()])
		rows[1].add_child(fig)
		fig.position = Vector3((k - (suits.size() - 1) * 0.5) * 1.05, 0, 0)
	for k in suits.size():
		var cfg := _config("racer_guy", "standard", helmets[k % helmets.size()], suits[k], k + 1)
		var fig := LOOK.figure(cfg, poses[(k + 1) % poses.size()])
		rows[2].add_child(fig)
		fig.position = Vector3((k - (suits.size() - 1) * 0.5) * 1.05, 0, 0)
	var show := func(which: int) -> void:
		for r in rows.size():
			rows[r].visible = r == which
	show.call(0)
	await _shot("formatos_guy.png", Vector3(0, 1.75, 9.5), Vector3(0, 1.2, 0))
	await _shot("formatos_guy_perto_a.png", Vector3(-2.7, 1.95, 3.6), Vector3(-2.7, 1.75, 0))
	await _shot("formatos_guy_perto_b.png", Vector3(2.7, 1.95, 3.6), Vector3(2.7, 1.75, 0))
	await _shot("formatos_guy_lado.png", Vector3(-9.5, 2.3, 2.2), Vector3(0, 1.7, 0))
	await _shot("formatos_guy_costas.png", Vector3(2.0, 2.2, -4.2), Vector3(2.0, 1.7, 0))
	show.call(1)
	await _shot("macacoes_girl.png", Vector3(0, 1.6, 9.2), Vector3(0, 1.0, 0))
	await _shot("macacoes_girl_costas.png", Vector3(0, 1.6, -9.2), Vector3(0, 1.0, 0))
	show.call(2)
	await _shot("macacoes_guy.png", Vector3(0, 1.6, 9.2), Vector3(0, 1.0, 0))
	await _shot("macacoes_guy_perto.png", Vector3(-2.2, 1.5, 4.6), Vector3(-2.2, 1.15, 0))
	show.call(-1)
	# Sentado no carro, com enfeite e desenhos
	var car := CAR_SCENE.instantiate() as F1Car
	car.player_controlled = false
	car.hold = true
	car.config = _config("racer_guy", "cat_ears", "flames", "lightning", 2)
	car.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
	car.freeze = true
	car.position = Vector3(0, 0.05, 14.0)
	world.add_child(car)
	for k in 20:
		await physics_frame
	var seated := car.assembly.get_part_node("driver")
	_check(seated != null and seated.find_child("HelmetShape", true, false) != null, "enfeite no piloto sentado")
	await _shot("sentado_gatinho.png", Vector3(1.7, 1.5, 16.2), Vector3(0, 0.75, 14.2))
	car.config.set_part("helmet_shape", "gladiator")
	car.config.set_part("driver", "racer_girl")
	for k in 10:
		await physics_frame
	await _shot("sentado_gladiador.png", Vector3(-1.9, 1.3, 15.2), Vector3(0, 0.8, 14.1))
	print("capture_pilot_look: %d falhas" % fails)
	quit(1 if fails > 0 else 0)
