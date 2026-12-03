extends SceneTree
## Prévia de um modelo de piloto no carro, sem trocar o asset (precisa de janela):
##   godot --path . -s res://tests/capture_driver.gd -- <piloto.glb> <pasta>
## Carrega o .glb em tempo de execução no lugar da peça "driver", remonta o IK dos braços e tira
## fotos de fora (vários ângulos) e da câmera do piloto (volante reto e esterçado).

var out_dir := ""
var car: F1Car
var cam: RaceCamera


func _initialize() -> void:
	DriverRig.capture_poses = true
	var args := OS.get_cmdline_user_args()
	out_dir = args[1] if args.size() > 1 else OS.get_user_data_dir()
	var scene := (load("res://scenes/test/test_track.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	car = scene.get_node("F1Car")
	cam = scene.get_node("RaceCamera")
	car.player_controlled = false
	_run.call_deferred(args[0] if args.size() > 0 else "")


func _swap_driver(path: String) -> void:
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	if doc.append_from_file(path, state) != OK:
		push_error("não carregou " + path)
		return
	var node := doc.generate_scene(state) as Node3D
	var id := path.get_file().get_basename()
	if CarPartCatalog.has_variant("driver", id):
		car.config.parts["driver"] = id
	var asm := car.assembly
	asm._discard(asm._nodes.get("driver"))
	node.name = "driver"
	asm.livery.apply_to(node)
	asm.add_child(node)
	CarAssembly._tag_car_layer(node)
	for pattern in ["DriverHelmet*", "DriverHead*"]:
		for head in node.find_children(pattern, "VisualInstance3D", true, false):
			(head as VisualInstance3D).layers = CarAssembly.HEAD_LAYER
	CarAssembly._tag_interior("driver", node)
	asm._nodes["driver"] = node
	(car.get_node("DriverRig") as DriverRig)._setup()


func _shot(name: String) -> void:
	for k in 6:
		await process_frame
	root.get_texture().get_image().save_png(out_dir.path_join(name + ".png"))
	print("captura: ", name)


func _outside(eye: Vector3, target: Vector3, fov: float) -> void:
	cam.set_mode(RaceCamera.Mode.ORBIT)
	cam.set_process(false)
	var xf := car.global_transform
	cam.global_position = xf * eye
	cam.look_at(xf * target)
	cam.fov = fov


func _run(path: String) -> void:
	for k in 30:
		await process_frame
	if not path.is_empty():
		_swap_driver(path)
	for k in 10:
		await physics_frame
	_outside(Vector3(0.9, 1.35, 0.9), Vector3(0.0, 0.6, -0.05), 40.0)
	await _shot("jogo_frente34")
	_outside(Vector3(-0.8, 1.3, -1.2), Vector3(0.0, 0.62, -0.1), 40.0)
	await _shot("jogo_tras34")
	_outside(Vector3(1.9, 0.85, -0.1), Vector3(0.0, 0.6, -0.05), 35.0)
	await _shot("jogo_lado")
	_outside(Vector3(0.0, 1.05, 2.2), Vector3(0.0, 0.65, 0.0), 30.0)
	await _shot("jogo_frente")
	cam.set_process(true)
	cam.set_mode(RaceCamera.Mode.DRIVER)
	await _shot("jogo_camera_piloto")
	car.steer_input = 1.0
	for k in 40:
		await physics_frame
	await _shot("jogo_camera_piloto_esterco")
	_outside(Vector3(0.9, 1.35, 0.9), Vector3(0.0, 0.6, -0.05), 40.0)
	await _shot("jogo_frente34_esterco")
	var rig := car.get_node("DriverRig") as DriverRig
	print("erro das mãos (m): ", rig.get_hand_errors())
	# Mãos de perto, sem a carroceria na frente (volante reto e esterçado)
	for slot in ["chassis", "halo", "nose", "sidepods", "engine_cover", "mirrors", "floor"]:
		var part := car.assembly.get_part_node(slot)
		if part:
			part.visible = false
	for steer: float in [0.0, 1.0, -1.0]:
		car.steer_input = steer
		for k in 40:
			await physics_frame
		var tag := "" if steer == 0.0 else ("_esterco" if steer > 0.0 else "_esterco_dir")
		_outside(Vector3(0.42, 1.0, 0.05), Vector3(0.0, 0.57, 0.36), 34.0)
		await _shot("maos_cima" + tag)
		_outside(Vector3(0.5, 0.72, 0.95), Vector3(0.0, 0.56, 0.3), 34.0)
		await _shot("maos_frente" + tag)
		_outside(Vector3(0.9, 0.62, 0.3), Vector3(0.0, 0.56, 0.3), 30.0)
		await _shot("maos_lado" + tag)
		# Polegar de perto (mão esquerda): de cima, de trás (lado do piloto) e de dentro do carro
		_outside(Vector3(0.13, 0.98, 0.3), Vector3(0.13, 0.6, 0.34), 20.0)
		await _shot("polegar_cima" + tag)
		_outside(Vector3(0.17, 0.76, 0.1), Vector3(0.13, 0.6, 0.34), 26.0)
		await _shot("polegar_piloto" + tag)
		_outside(Vector3(-0.12, 0.68, 0.2), Vector3(0.13, 0.6, 0.34), 26.0)
		await _shot("polegar_dentro" + tag)
		# Braço inteiro (ombro, cotovelo, pulso): de lado, de cima e por trás
		_outside(Vector3(1.1, 0.55, 0.05), Vector3(0.2, 0.48, 0.08), 28.0)
		await _shot("braco_lado" + tag)
		_outside(Vector3(0.55, 1.15, -0.35), Vector3(0.2, 0.48, 0.1), 30.0)
		await _shot("braco_cima" + tag)
		_outside(Vector3(0.75, 0.6, -0.75), Vector3(0.2, 0.48, 0.1), 30.0)
		await _shot("braco_tras" + tag)
	quit()
