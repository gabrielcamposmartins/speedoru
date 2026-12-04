extends SceneTree
## godot --path . -s res://tests/pilot_color_test.gd -- [pasta das fotos] --offline    (precisa de janela:
## sem janela a caixa do seletor de cor não abre e o teste só avisa)
## Seletor de cor do capacete e do macacão na aba PILOTO da garagem: abrir o seletor, arrastar a cor
## e fechar não pode travar o jogo (cada passo tem de voltar em poucos quadros), a cor tem de
## chegar ao piloto em pé e ao perfil, e a tela é refeita só quando o seletor fecha.
## Usa um perfil de teste (não toca no do jogador).

const STEP_LIMIT_MS := 1500

var fails := 0
var out_dir := ""
var scene: Node
var ui: MenuUI
var profile: PlayerProfile


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if not arg.begins_with("--"):
			out_dir = arg
			DirAccess.make_dir_recursive_absolute(out_dir)
	_run.call_deferred()


func _check(ok: bool, text: String) -> void:
	print("  %s %s" % ["OK  " if ok else "FALHA", text])
	if not ok:
		fails += 1


func _snap(name: String) -> void:
	if DisplayServer.get_name() == "headless" or out_dir == "":
		return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out_dir.path_join(name + ".png"))


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _find_pickers(node: Node, out: Array) -> void:
	if node is ColorPickerButton:
		out.append(node)
	for c in node.get_children():
		_find_pickers(c, out)


## Clique de verdade (o caminho do mouse): aperta e solta no meio do controle.
func _click(c: Control) -> void:
	# (a garagem é paginada: abre a página em que o controle está)
	var parent := c.get_parent()
	while parent and not parent.has_method("show_control"):
		parent = parent.get_parent()
	if parent:
		for i in 4:
			await process_frame
		parent.call("show_control", c)
		await process_frame
		await process_frame
	# (a interface é esticada: do espaço da tela lógica para o da janela)
	var at := root.get_final_transform() * (c.get_global_transform_with_canvas() * (c.size * 0.5))
	for down in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = down
		ev.position = at
		ev.global_position = at
		root.push_input(ev)
		await process_frame


func _picker() -> ColorPickerButton:
	var out := []
	_find_pickers(scene, out)
	return out[0] if not out.is_empty() else null


func _run() -> void:
	if DisplayServer.get_name() == "headless":
		print("pilot_color_test: precisa de janela (rode sem --headless); nada conferido")
		quit(0)
		return
	profile = root.get_node("Profile") as PlayerProfile
	PlayerProfile.save_path = "user://test_pilot_color_profile.cfg"
	profile.reset_profile()
	scene = (load("res://scenes/menu/main_menu.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	current_scene = scene
	await _frames(60)
	ui = scene.ui
	var panel_script := load("res://scripts/economy/pilot_panel.gd") as Script
	for field: String in ["helmet", "suit"]:
		print(field)
		panel_script.set("section", field)
		ui.garage_tab = 3
		ui.show_screen("garage")
		await _frames(40)
		var picker := _picker()
		_check(picker != null, "há um seletor de cor na seção")
		if picker == null:
			continue
		# Abrir (o mesmo caminho do clique)
		var t := Time.get_ticks_msec()
		await _click(picker)
		await _frames(8)
		var dt := Time.get_ticks_msec() - t
		_check(dt < STEP_LIMIT_MS, "abrir o seletor: %d ms" % dt)
		_check(is_instance_valid(picker) and picker.get_popup().visible, "o seletor ficou aberto")
		await _snap("pilot_color_%s_aberto" % field)
		# Arrastar: várias cores seguidas (como o mouse no quadro de cores)
		var worst := 0
		var rebuilt := false
		for k in 24:
			var c := Color.from_hsv(k / 24.0, 0.85, 0.9)
			t = Time.get_ticks_msec()
			picker.get_picker().color = c
			picker.get_picker().color_changed.emit(c)
			await process_frame
			worst = maxi(worst, Time.get_ticks_msec() - t)
			rebuilt = rebuilt or not is_instance_valid(picker)
			if rebuilt:
				break
		_check(not rebuilt, "a tela não é refeita enquanto o seletor está aberto")
		_check(worst < 250, "arrastar a cor: pior quadro %d ms" % worst)
		var want := Color(Color.from_hsv(23 / 24.0, 0.85, 0.9).to_html(false))
		var pilot: Node3D = scene.get("_pilot")
		_check(is_instance_valid(pilot), "o piloto em pé continua na cena")
		var cfg_color: Color = scene.car.config.helmet_color if field == "helmet" else scene.car.config.suit_color
		_check(cfg_color.is_equal_approx(want), "a cor chegou ao carro/piloto")
		# Fechar
		t = Time.get_ticks_msec()
		if is_instance_valid(picker):
			picker.get_popup().hide()
		await _frames(8)
		dt = Time.get_ticks_msec() - t
		_check(dt < STEP_LIMIT_MS, "fechar o seletor: %d ms" % dt)
		_check(Color(str(profile.equipped[field])).is_equal_approx(want), "a cor ficou no perfil")
		await _frames(10)
		var again := _picker()
		_check(again != null and again.color.is_equal_approx(want), "a tela refeita mostra a cor nova")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PlayerProfile.save_path))
	print("pilot_color_test: %d falhas" % fails)
	quit(1 if fails > 0 else 0)
