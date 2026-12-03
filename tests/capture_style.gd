extends SceneTree
## godot --path . -s res://tests/capture_style.gd -- <pasta> [pista] --offline
## Estilo visual (Configurações > Gráficos): a mesma cena no estilo anime, no realista e de volta
## ao anime. Confere que o realista troca os shaders toon por variantes físicas, tira o contorno
## e liga os reflexos, e que voltar ao anime devolve tudo. Não grava as configurações do jogador.

var out_dir := "user://captures"
var track_name := "monza"
var scene: Node3D
var manager: RaceManager
var fails := 0


func _initialize() -> void:
	var rest: Array[String] = []
	for arg in OS.get_cmdline_user_args():
		if not arg.begins_with("--"):
			rest.append(arg)
	if rest.size() > 0:
		out_dir = rest[0]
	if rest.size() > 1:
		track_name = rest[1]
	DirAccess.make_dir_recursive_absolute(out_dir)
	RaceSettings.mode = RaceSettings.Mode.RACE
	RaceSettings.laps = 3
	RaceSettings.opponents = 3
	RaceSettings.skip_menu = true
	scene = (load("res://scenes/tracks/%s.tscn" % track_name) as PackedScene).instantiate()
	root.add_child(scene)
	manager = scene.get_node("RaceManager")
	_run.call_deferred()


func _check(ok: bool, text: String) -> void:
	print("  %s %s" % ["OK  " if ok else "FALHA", text])
	if not ok:
		fails += 1


func _shot(name: String) -> void:
	for k in 12:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out_dir.path_join(name))
	print("salvo ", name)


## [materiais com shader toon, materiais com a variante física, alfa da linha do contorno]
func _census() -> Array:
	var toon := 0
	var real := 0
	var seen := {}
	for n in root.find_children("*", "GeometryInstance3D", true, false):
		var mats: Array = [(n as GeometryInstance3D).material_override]
		if n is MeshInstance3D and (n as MeshInstance3D).mesh:
			for i in (n as MeshInstance3D).mesh.get_surface_count():
				mats.append((n as MeshInstance3D).get_active_material(i))
		for m: Variant in mats:
			if m is ShaderMaterial and m.shader and not seen.has(m):
				seen[m] = true
				if m.shader.code.contains("diffuse_toon"):
					toon += 1
				elif m.has_meta("anime") and (m.get_meta("anime") as Shader).code.contains("diffuse_toon"):
					real += 1
	var line := -1.0
	for n in root.find_children("Outline*", "MeshInstance3D", true, false):
		var mat := (n as MeshInstance3D).get_active_material(0) as ShaderMaterial
		if mat:
			var cur: Variant = mat.get_shader_parameter("line_color")
			line = (cur as Color).a if cur is Color else 1.0
	return [toon, real, line]


func _run() -> void:
	var settings := root.get_node("Settings") as GameSettings
	# (o padrão do jogo é o realista: começa pelo anime para conferir a ida e a volta)
	settings.set_value("graphics", "style", 0, false)
	while manager.state != RaceManager.State.RACING:
		await process_frame
	await create_timer(3.0).timeout
	var env := root.find_world_3d().environment
	var before := _census()
	_check(before[0] > 0 and before[1] == 0 and before[2] > 0.5 and not env.ssr_enabled,
		"anime: %d materiais toon, contorno %.1f, reflexos %s" % [before[0], before[2], env.ssr_enabled])
	await _shot("%s_1_anime.png" % track_name)
	settings.set_value("graphics", "style", 1, false)
	await create_timer(1.0).timeout
	var real := _census()
	_check(real[0] == 0 and real[1] >= before[0] and is_zero_approx(real[2]) and env.ssr_enabled,
		"realista: %d toon restantes, %d trocados, contorno %.1f, reflexos %s" % [real[0], real[1], real[2], env.ssr_enabled])
	await _shot("%s_2_realista.png" % track_name)
	# As rodas de perto, em cada acabamento (o metal reflete o céu e a cena)
	var car := manager.player_entry.car
	var cam := Camera3D.new()
	cam.fov = 32.0
	scene.add_child(cam)
	cam.current = true
	cam.look_at_from_position(car.global_transform * Vector3(2.6, 0.55, 2.5), car.global_transform * Vector3(0.75, 0.33, 1.62))
	for finish in CarConfig.RIM_FINISHES.size():
		car.config.rim_finish = finish
		car.config.rim_color = Color("1b1c22") if finish < 2 else Color("c8a23a")
		await _shot("%s_roda_%d_%s.png" % [track_name, finish, CarConfig.RIM_FINISHES[finish].to_lower()])
	cam.queue_free()
	await process_frame
	settings.set_value("graphics", "style", 0, false)
	await create_timer(1.0).timeout
	var after := _census()
	_check(after[0] >= before[0] and after[1] == 0 and after[2] > 0.5 and not env.ssr_enabled,
		"de volta ao anime: %d toon, %d físicos, contorno %.1f, reflexos %s" % [after[0], after[1], after[2], env.ssr_enabled])
	await _shot("%s_3_anime_de_novo.png" % track_name)
	print("capture_style: %d falhas" % fails)
	quit(1 if fails > 0 else 0)
