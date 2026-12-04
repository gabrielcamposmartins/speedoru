extends SceneTree
## godot --path . -s res://tests/capture_podium.gd -- <pasta> [estudio|pista] [poses] [piloto] [instantes] --offline
## Fotos das poses do piloto em pé (scripts/car/driver_look.gd).
##   estudio  cada pose em vários instantes do laço, lado a lado (uma "folha de contato"), vista de
##            frente, de 3/4, de lado e de costas. `poses`: nomes separados por vírgula (ou "todas");
##            `piloto`: racer_guy ou racer_girl; `instantes`: segundos separados por vírgula.
##   pista    o pódio de verdade (Monza) em vários instantes: a câmera do pódio e cada piloto de
##            perto, de frente, de lado e de cima (para ver se alguém atravessa o carro ou o chão).

const LOOK := preload("res://scripts/car/driver_look.gd")
## Instantes de cada pose que mostram o laço inteiro.
const TIMES := {
	"idle": [0.0, 2.0, 4.0, 6.0, 8.0, 10.0],
	"hips": [0.0, 2.0, 4.0, 6.5, 8.5, 10.5],
	"winner": [0.2, 0.75, 1.1, 2.35, 3.1, 4.0, 5.1],
	"wave": [0.0, 0.25, 0.5, 0.7, 6.3, 6.55, 6.8],
	"yes": [0.5, 2.0, 4.8, 5.1, 5.3, 5.75],
}

var out_dir := "user://captures"
var mode := "estudio"
var poses: Array = []
var driver := "racer_guy"
var times: Array = []
var cam: Camera3D


func _initialize() -> void:
	var rest: Array[String] = []
	for arg in OS.get_cmdline_user_args():
		if not arg.begins_with("--"):
			rest.append(arg)
	if rest.size() > 0:
		out_dir = rest[0]
	if rest.size() > 1:
		mode = rest[1]
	if rest.size() > 2 and rest[2] != "todas":
		poses = Array(rest[2].split(","))
	if rest.size() > 3:
		driver = rest[3]
	if rest.size() > 4:
		for s in rest[4].split(","):
			times.append(float(s))
	if poses.is_empty():
		poses = LOOK.POSES.duplicate()
	DirAccess.make_dir_recursive_absolute(out_dir)
	if mode == "pista":
		_track.call_deferred()
	else:
		_studio.call_deferred()


func _shot(name: String) -> void:
	for k in 5:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out_dir.path_join(name))
	print("salvo ", name)


## Para o laço do piloto e o deixa num instante.
func _freeze(pilot: Node3D, t: float) -> void:
	if pilot.has_meta("pose_tween"):
		(pilot.get_meta("pose_tween") as Tween).kill()
		pilot.remove_meta("pose_tween")
	LOOK.animate(pilot, t)


func _config(who: String, shape: String, k: int) -> CarConfig:
	var cfg := CarConfig.new()
	cfg.set_part("driver", who)
	cfg.set_part("helmet_shape", shape)
	cfg.helmet_color = Color.from_hsv(fposmod(0.08 + k * 0.17, 1.0), 0.8, 0.95)
	cfg.suit_color = Color.from_hsv(fposmod(0.55 + k * 0.23, 1.0), 0.75, 0.9)
	cfg.secondary_color = Color(0.95, 0.95, 0.95)
	cfg.accent_color = Color.from_hsv(fposmod(0.9 + k * 0.13, 1.0), 0.85, 0.95)
	return cfg


## Janela sem borda no canto da tela, do tamanho pedido (pelo SSH a tela da sessão é pequena e a
## janela comum fica menor que isso).
func _window(size: Vector2i) -> void:
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, true)
	DisplayServer.window_set_position(Vector2i(0, 0))
	DisplayServer.window_set_size(size)
	for k in 2:
		await process_frame


func _studio() -> void:
	await _window(Vector2i(1680, 720))
	var world := Node3D.new()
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
	cam.fov = 24.0
	world.add_child(cam)
	cam.current = true
	var shapes := ["standard", "cat_ears", "horns", "bunny_ears", "gladiator", "viking", "halo"]
	for pose: String in poses:
		var at: Array = times if not times.is_empty() else TIMES.get(pose, [0.0, 1.0, 2.0, 3.0, 4.0, 5.0])
		var row := Node3D.new()
		world.add_child(row)
		var figures: Array[Node3D] = []
		for k in at.size():
			var fig := LOOK.figure(_config(driver, shapes[k % shapes.size()], k), pose)
			row.add_child(fig)
			fig.position = Vector3((k - (at.size() - 1) * 0.5) * 1.15, 0, 0)
			_freeze(fig, float(at[k]))
			figures.append(fig)
		var width := at.size() * 1.15
		var dist := width * 0.5 / tan(deg_to_rad(cam.fov * 0.5)) / (1680.0 / 720.0) * 1.04
		dist = maxf(dist, 1.2 / tan(deg_to_rad(cam.fov * 0.5)))
		for view: Array in [["frente", 0.0], ["34", -40.0], ["34b", 40.0], ["lado", -90.0], ["costas", 180.0]]:
			for fig in figures:
				fig.rotation.y = deg_to_rad(float(view[1]))
			cam.look_at_from_position(Vector3(0, 1.25, dist), Vector3(0, 1.02, 0))
			await _shot("%s_%s_%s.png" % [driver.trim_prefix("racer_"), pose, view[0]])
		row.queue_free()
		await process_frame
	quit(0)


func _track() -> void:
	RaceSettings.track = "monza"
	RaceSettings.mode = RaceSettings.Mode.RACE
	RaceSettings.laps = 1
	RaceSettings.opponents = 3
	RaceSettings.quali_laps = 0
	RaceSettings.skip_menu = true
	await _window(Vector2i(1600, 900))
	var scene := (load("res://scenes/tracks/monza.tscn") as PackedScene).instantiate()
	scene.set("start_light_sequence", false)
	root.add_child(scene)
	var manager := scene.get_node("RaceManager") as RaceManager
	while not manager.track.is_built:
		await process_frame
	for k in 20:
		await physics_frame
	# Os dois modelos de piloto e formatos de capacete diferentes
	var looks := [["racer_girl", "cat_ears"], ["racer_guy", "horns"], ["racer_girl", "viking"]]
	for k in mini(3, manager.entries.size()):
		var cfg: CarConfig = manager.entries[k].car.config
		if driver != "padrao":
			cfg.set_part("driver", looks[k][0] if driver == "racer_guy" else looks[(k + 1) % 3][0])
			cfg.set_part("helmet_shape", looks[k][1])
	var podium := PodiumScreen.new()
	podium.manager = manager
	for e in manager.entries.slice(0, 3):
		podium.entries.append(e)
	root.add_child(podium)
	# (a tela de carregamento ainda está saindo)
	await create_timer(3.5).timeout
	var pilots: Array[Node3D] = []
	for k in 3:
		pilots.append(podium._root3d.get_node("Pilot%d" % (k + 1)) as Node3D)
	var cars := podium._root3d.find_children("*", "F1Car", true, false)
	for c in cars:
		var car := c as F1Car
		var box := AABB()
		for w in car.get_wheels():
			var p: Vector3 = car.global_transform.affine_inverse() * w.global_position
			box = AABB(p, Vector3.ZERO) if box.size == Vector3.ZERO and box.position == Vector3.ZERO else box.expand(p)
		print("carro: centro das rodas (local) ", box)
	for k in 3:
		print("piloto %d no espaço do carro: " % (k + 1), (cars[k] as F1Car).global_transform.affine_inverse() * pilots[k].global_position)
	cam = Camera3D.new()
	cam.fov = 30.0
	podium._root3d.add_child(cam)
	var at: Array = times if not times.is_empty() else [0.3, 0.62, 2.6, 3.4, 5.2, 5.75]
	for i in at.size():
		var t := float(at[i])
		for pilot in pilots:
			_freeze(pilot, t)
		podium.set_process(false)
		podium._t = t
		podium._place_camera()
		podium._camera.current = true
		podium.visible = true
		await _shot("pista_%d_camera.png" % i)
		podium.visible = false
		cam.current = true
		for k in 3:
			var xf := pilots[k].global_transform
			var mid := xf.origin + Vector3.UP * 1.0
			cam.fov = 30.0
			cam.look_at_from_position(mid + xf.basis.z * 5.2 + Vector3.UP * 0.35, mid + Vector3.UP * 0.05)
			await _shot("pista_%d_p%d_frente.png" % [i, k + 1])
			if i % 2 == 0:
				cam.look_at_from_position(mid + xf.basis.z * 3.4 + xf.basis.x * 3.4 + Vector3.UP * 0.5, mid)
				await _shot("pista_%d_p%d_34.png" % [i, k + 1])
				cam.look_at_from_position(mid + xf.basis.z * 3.4 - xf.basis.x * 3.4 + Vector3.UP * 0.5, mid)
				await _shot("pista_%d_p%d_34b.png" % [i, k + 1])
				cam.look_at_from_position(xf.origin + Vector3.UP * 6.0 + xf.basis.z * 0.01, xf.origin)
				await _shot("pista_%d_p%d_cima.png" % [i, k + 1])
	quit(0)
