extends SceneTree
## Captura a navegação dos menus com o controle (com janela): início com a seção do multiplayer
## aberta e o SAIR pequeno, a garagem paginada (Estúdio, Galeria, Piloto, Loja), o slider em foco e
## em edição nas Configurações e o cartão do servidor oficial (engrenagem fechada e aberta).
##   godot --path . -s res://tests/capture_menu_nav.gd -- --offline <pasta de saída>

var out_dir := "user://captures"


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if not a.begins_with("--"):
			out_dir = a
	DirAccess.make_dir_recursive_absolute(out_dir)
	_run.call_deferred()


func _snap(name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out_dir, name])
	print("salvo ", name)


## Espera n quadros de um jogo a 60 fps (em tempo de verdade: a janela escondida corre solta).
func _frames(n: int) -> void:
	await create_timer(n / 60.0).timeout
	await process_frame
	await process_frame


func _pad(button: JoyButton) -> void:
	for pressed in [true, false]:
		var ev := InputEventJoypadButton.new()
		ev.button_index = button
		ev.pressed = pressed
		Input.parse_input_event(ev)
		await process_frame
	await _frames(3)


func _trigger(axis: JoyAxis) -> void:
	for value in [1.0, 0.0]:
		var ev := InputEventJoypadMotion.new()
		ev.axis = axis
		ev.axis_value = value
		Input.parse_input_event(ev)
		await process_frame
	await _frames(3)


func _find(node: Node, cls: String) -> Node:
	for c in node.get_children():
		if c.is_queued_for_deletion():
			continue
		if c.is_class(cls) or (c.get_script() != null and (c.get_script() as Script).get_global_name() == cls):
			return c
		var deeper := _find(c, cls)
		if deeper:
			return deeper
	return null


func _run() -> void:
	var profile := root.get_node("Profile") as PlayerProfile
	PlayerProfile.save_path = "user://test_capture_profile.cfg"
	profile.reset_profile()
	profile.credits = 48750
	for id in ["part_rear_wing_lowdf", "part_nose_pointed", "decal_cometa", "decal_raio", "decal_chamas", "neon_cyan", "boost_ruby"]:
		profile.owned[id] = true
	var scene := (load("res://scenes/menu/main_menu.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	current_scene = scene
	await _frames(90)
	var ui: MenuUI = scene.ui
	# Início: desce até MULTIPLAYER e abre a seção ao lado
	await _pad(JOY_BUTTON_DPAD_DOWN)
	await _pad(JOY_BUTTON_DPAD_DOWN)
	await _frames(20)
	await _snap("nav_1_home")
	await _pad(JOY_BUTTON_A)
	await _frames(30)
	await _snap("nav_2_home_multiplayer")
	await _pad(JOY_BUTTON_B)
	for i in 3:
		await _pad(JOY_BUTTON_DPAD_DOWN)
	await _frames(20)
	await _snap("nav_3_home_sair")
	# Garagem paginada
	ui.garage_tab = 0
	ui.show_screen("garage")
	await _frames(40)
	var studio := _find(scene, "StudioPanel") as StudioPanel
	if studio:
		studio.category = "primary"
		studio._build()
		await _frames(40)
		await _snap("nav_4_studio_p1")
		await _trigger(JOY_AXIS_TRIGGER_RIGHT)
		await _frames(20)
		await _snap("nav_5_studio_p2")
		studio.category = "engineering"
		studio._build()
		await _frames(30)
		await _snap("nav_6_studio_engineering")
		studio.category = "decals"
		studio._build()
		await _frames(30)
		await _snap("nav_7_studio_decals")
	ui.garage_tab = 1
	ui.show_screen("garage")
	await _frames(40)
	await _snap("nav_8_gallery_p1")
	await _trigger(JOY_AXIS_TRIGGER_RIGHT)
	await _frames(20)
	await _snap("nav_9_gallery_p2")
	ui.garage_tab = 3
	ui.show_screen("garage")
	await _frames(40)
	await _snap("nav_10_pilot_p1")
	await _trigger(JOY_AXIS_TRIGGER_RIGHT)
	await _frames(20)
	await _snap("nav_11_pilot_p2")
	ui.garage_tab = 2
	ui.show_screen("garage")
	await _frames(40)
	await _snap("nav_12_shop")
	ui.show_screen("home")
	await _frames(10)
	# Configurações: slider em foco (dica "A editar") e em edição
	var settings := root.get_node("Settings") as GameSettings
	settings.open_menu()
	await _frames(10)
	var menu: SettingsMenu = settings._menu
	menu._show_tab(SettingsMenu.TABS.find("ÁUDIO"))
	await _frames(10)
	var slider := _find(menu, "HSlider") as HSlider
	if slider:
		await _pad(JOY_BUTTON_DPAD_DOWN)
		slider.grab_focus()
		await _pad(JOY_BUTTON_DPAD_DOWN)
		await _pad(JOY_BUTTON_DPAD_UP)
		await _frames(30)
		await _snap("nav_13_slider_foco")
		await _pad(JOY_BUTTON_A)
		await _pad(JOY_BUTTON_DPAD_RIGHT)
		await _frames(30)
		await _snap("nav_14_slider_editando")
		await _pad(JOY_BUTTON_B)
	if settings.is_menu_open():
		menu.close()
	await _frames(10)
	# Online: o cartão do servidor oficial, com a engrenagem fechada e aberta
	MultiplayerPanel.server_advanced = false
	ui.show_screen("multiplayer")
	await _frames(40)
	await _snap("nav_15_online_oficial")
	MultiplayerPanel.server_advanced = true
	ui.show_screen("multiplayer")
	await _frames(40)
	await _snap("nav_16_online_engrenagem")
	MultiplayerPanel.server_advanced = false
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PlayerProfile.save_path))
	quit()
