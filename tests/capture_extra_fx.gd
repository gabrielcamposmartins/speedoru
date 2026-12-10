extends SceneTree
## Capturas dos efeitos extras (scripts/car/car_extra_fx.gd): o fogo de escapamento e os raios, no
## estouro de uma troca de marcha e acesos no limite da marcha, de dia e à noite, nas câmeras de
## perseguição, de lado e de perto por trás, e a amostra na vitrine da garagem (precisa de janela):
##   godot --path . -s res://tests/capture_extra_fx.gd -- <pasta> [efeito ...] --offline

const EXTRA_FX := preload("res://scripts/car/car_extra_fx.gd")

var out_dir := "user://captures"
var only: Array[String] = []
var scene: Node3D
var car: F1Car
var track: RaceTrack
var cam: RaceCamera
var fx: Node3D


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--"):
			continue
		if out_dir == "user://captures":
			out_dir = a
		else:
			only.append(a)
	DirAccess.make_dir_recursive_absolute(out_dir)
	var profile := root.get_node_or_null("Profile") as PlayerProfile
	if profile:
		PlayerProfile.save_path = "user://test_extra_fx_shots.cfg"
		profile.reset_profile()
	RaceSettings.mode = RaceSettings.Mode.PRACTICE
	RaceSettings.skip_menu = true
	scene = (load("res://scenes/tracks/monza.tscn") as PackedScene).instantiate()
	scene.set("start_light_sequence", false)
	root.add_child(scene)
	car = scene.get_node("F1Car")
	car.player_controlled = false
	_run.call_deferred()


func _shot(file: String) -> void:
	await process_frame
	root.get_viewport().get_texture().get_image().save_png(out_dir.path_join(file))
	var extra := ""
	var flames: Array = fx.get("_flames")
	if not flames.is_empty():
		var mat: ShaderMaterial = flames[0]["outer_mat"]
		extra = " | chama visível %s, %.2f m, força %.2f" % [(flames[0]["pivot"] as Node3D).visible,
			float(mat.get_shader_parameter("size_length")), float(mat.get_shader_parameter("power"))]
	print("salvo ", file, " | %.0f km/h | marcha %d | força %.2f%s" % [car.speed_kmh, car.gear, float(fx.call("level")), extra])


func _physics(n: int) -> void:
	for k in n:
		await physics_frame


func _place(speed: float) -> void:
	car.global_transform = track.get_grid_transform(0)
	car.reset_physics_interpolation()
	car.linear_velocity = car.global_basis.z * speed
	car.angular_velocity = Vector3.ZERO


func _use_camera(c: Camera3D) -> void:
	var outline := cam.get_node_or_null("Outline")
	if outline == null:
		for n in scene.find_children("Outline", "", true, false):
			outline = n
	if outline and outline.get_parent() != c:
		outline.reparent(c, false)
	c.current = true


## O fogo não emenda uma chama na outra (um estouro pedido com a chama acesa não sai): para a foto,
## apaga a que estiver acesa.
func _clear_flame() -> void:
	fx.set("_burst", 0.0)
	fx.set("_dark", 9.0)


## Um estouro cheio e a foto logo depois (no auge).
func _pop_shot(file: String) -> void:
	_clear_flame()
	fx.call("_pop", 1.0)
	await _physics(4)
	# (as partículas do estouro só aparecem um ou dois quadros desenhados depois do pedido)
	for k in 3:
		await process_frame
	await _shot(file)


## Como no limite da marcha: os raios acesos por alguns quadros; o fogo, que nunca fica aceso direto, no
## meio de um dos estouros dele ali (mais fraco que o de uma troca). E a foto.
func _limit_shot(file: String) -> void:
	if str(fx.get("effect")) == "exhaust_fire":
		for k in 60:
			await process_frame
		_clear_flame()
		fx.call("_pop", 0.85)
		await _physics(4)
		for k in 3:
			await process_frame
		await _shot(file)
		return
	for k in 20:
		fx.set("_sustain", 1.0)
		await process_frame
	fx.set("_sustain", 1.0)
	await _shot(file)


func _run() -> void:
	await _physics(30)
	track = scene.get_node("Track")
	cam = scene.get_node("RaceCamera")
	fx = car.get_node("Effects/ExtraFx")
	var free := Camera3D.new()
	scene.add_child(free)
	var daylight := scene.find_child("Daylight", true, false) as Daylight
	var effects: Array = EXTRA_FX.EFFECTS.keys() if only.is_empty() else only
	for id: String in effects:
		var options := ShopCatalog.fx_colors(id)
		car.config.extra_fx = id
		for pick in [0, 1]:
			var tone := Color(str(options[pick][1]))
			var tag := "%s_%s" % [id, "padrao" if pick == 0 else "cor2"]
			car.config.extra_fx_color = tone
			# Andando: câmera de perseguição
			_use_camera(cam)
			_place(55.0)
			car.throttle_input = 1.0
			car.brake_input = 0.0
			await _physics(120)
			await _pop_shot("fx_%s_chase_troca.png" % tag)
			await _physics(40)
			await _limit_shot("fx_%s_chase_limite.png" % tag)
			if pick == 1:
				# A segunda cor também de perto, por trás
				var near := Camera3D.new()
				car.add_child(near)
				near.transform = Transform3D(Basis(), Vector3(1.6, 1.5, -5.6)).looking_at(Vector3(0, 0.4, -2.6), Vector3.UP)
				_use_camera(near)
				await _physics(40)
				await _pop_shot("fx_%s_tras_troca.png" % tag)
				_use_camera(cam)
				near.queue_free()
				continue
			# De lado, câmera presa ao carro
			var side := Camera3D.new()
			car.add_child(side)
			side.transform = Transform3D(Basis(), Vector3(4.2, 1.3, -1.6)).looking_at(Vector3(0, 0.4, -3.0), Vector3.UP)
			_use_camera(side)
			await _physics(30)
			await _pop_shot("fx_%s_lado_troca.png" % tag)
			# De perto, por trás e de cima
			side.transform = Transform3D(Basis(), Vector3(1.6, 1.5, -5.6)).looking_at(Vector3(0, 0.4, -2.6), Vector3.UP)
			await _physics(40)
			await _pop_shot("fx_%s_tras_troca.png" % tag)
			await _physics(40)
			await _limit_shot("fx_%s_tras_limite.png" % tag)
			_use_camera(free)
			side.queue_free()
			# Parado: na pista nada; na vitrine da garagem a amostra que se repete
			car.throttle_input = 0.0
			car.brake_input = 1.0
			_place(0.0)
			await _physics(200)
			var c := car.global_position
			free.global_transform = Transform3D(Basis(), c - car.global_basis.z * 6.0 + car.global_basis.x * 2.6 + Vector3.UP * 1.5) \
				.looking_at(c + Vector3.UP * 0.45 - car.global_basis.z * 2.6, Vector3.UP)
			await _physics(2)
			await _shot("fx_%s_parado_pista.png" % tag)
			car.set_meta("showcase", true)
			# (espera o primeiro estouro da amostra)
			for k in 600:
				await process_frame
				if float(fx.call("level")) > 0.9:
					break
			await _shot("fx_%s_parado_vitrine.png" % tag)
			car.remove_meta("showcase")
			# À noite
			daylight.time_of_day = DaylightPresets.TimeOfDay.NIGHT
			_use_camera(cam)
			_place(55.0)
			car.throttle_input = 1.0
			car.brake_input = 0.0
			await _physics(120)
			await _pop_shot("fx_%s_noite_troca.png" % tag)
			daylight.time_of_day = DaylightPresets.TimeOfDay.DAY
	car.config.extra_fx = ""
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://test_extra_fx_shots.cfg"))
	quit()
