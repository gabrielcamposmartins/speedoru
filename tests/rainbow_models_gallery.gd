extends SceneTree
## Galeria das peças da Rainbow Raceway (com janela, não entra na bateria de testes):
##   godot --path . -s res://tests/rainbow_models_gallery.gd -- <pasta de saída> [só,estas] --offline
## Monta cada peça sozinha, de perto, sobre um chão de nuvem, com os materiais do jogo e um céu
## parecido com o da pista, sem gerar a pista: as pelúcias (cada modelo de frente e de lado, com os
## pelos e os emblemas variando) e as peças de `PIECES` (o que cada classe constrói em `gallery`).

const ACCOUNT := "user://test_rainbow_gallery_account.cfg"
var out_dir := ""
var only: PackedStringArray = []
var cam: Camera3D
var stage: Node3D


func _initialize() -> void:
	var net := root.get_node_or_null("Net")
	if net:
		net.account_file = ACCOUNT
		net.server_host = "127.0.0.1"
		net.server_port = 9
	var args := Array(OS.get_cmdline_user_args()).filter(func(a: String) -> bool: return not a.begins_with("--"))
	out_dir = args[0] if args.size() > 0 else OS.get_user_data_dir()
	if args.size() > 1:
		only = args[1].split(",", false)
	_run.call_deferred()


func _shot(shot_name: String, eye: Vector3, at: Vector3, fov := 40.0) -> void:
	cam.global_transform = Transform3D(Basis.looking_at(at - eye), eye)
	cam.fov = fov
	for k in 12:
		await process_frame
	root.get_viewport().get_texture().get_image().save_png(out_dir.path_join("gal_%s.png" % shot_name))
	print("captura: ", shot_name)


func _clear() -> void:
	for c in stage.get_children():
		c.queue_free()
	await process_frame


func _run() -> void:
	var world := Node3D.new()
	root.add_child(world)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.56, 0.76, 1.0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(1.0, 0.9, 0.96)
	env.ambient_light_energy = 0.45
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = env
	world.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48.0, -150.0, 0.0)
	sun.light_energy = 1.0
	sun.light_color = Color(1.0, 0.97, 0.92)
	sun.shadow_enabled = true
	world.add_child(sun)
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(400.0, 400.0)
	ground.mesh = plane
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.8, 0.62, 0.74)
	ground.material_override = gm
	world.add_child(ground)
	cam = Camera3D.new()
	world.add_child(cam)
	cam.current = true
	stage = Node3D.new()
	world.add_child(stage)
	TrackMaterials.candy = true
	for k in 30:
		await process_frame
	# Pelúcias: cada modelo em três cores, de frente; depois de lado e de costas
	var meshes := {}
	for kind: String in PlushFriends.KINDS:
		meshes[kind] = PlushFriends.mesh(kind)
	if only.is_empty() or "plush" in only:
		var n := 0
		for kind: String in PlushFriends.KINDS:
			await _clear()
			for k in 3:
				var fur: Color = PlushFriends.FURS[(n + k * 3) % PlushFriends.FURS.size()]
				var xf := Transform3D(Basis(Vector3.UP, [0.0, 0.7, -2.4][k]).scaled(Vector3.ONE * 2.0), Vector3((k - 1) * 2.6, 0.0, 0.0))
				PlushFriends.single(stage, meshes, kind, xf, fur, [CloudLook.HOT_PINK, CloudLook.LILAC, CloudLook.BABY_BLUE][k], k * 1.7,
					"P%d" % k, 0.0, (n + k) % PlushFriends.EMBLEMS)
			await _shot("plush_" + kind, Vector3(0.0, 2.1, 9.5), Vector3(0.0, 1.05, 0.0), 36.0)
			n += 1
		await _clear()
		PlushFriends.single(stage, meshes, "bear_wave", Transform3D(Basis().scaled(Vector3.ONE * 2.0), Vector3.ZERO), PlushFriends.FURS[0],
			CloudLook.HOT_PINK, 0.0, "Close", 0.0, 0)
		await _shot("plush_perto", Vector3(0.6, 1.7, 4.2), Vector3(0.0, 1.15, 0.0), 36.0)
	for piece: String in PIECES:
		if not only.is_empty() and not piece in only:
			continue
		await _clear()
		var spec: Array = PIECES[piece]
		(spec[0] as Callable).call(stage)
		for k in 20:
			await process_frame
		await _shot(piece, spec[1], spec[2], spec[3])
	if FileAccess.file_exists(ACCOUNT):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(ACCOUNT))
	quit(0)


## Peça: [quem monta (recebe o nó), olho, alvo, abertura]
var PIECES := {}
