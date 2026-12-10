extends SceneTree
## Captura a aba Body kits da Galeria (com janela) e a garagem com a interface recolhida para
## inspecionar o carro. Usa um perfil de teste que tem dois kits.
##   godot --path . -s res://tests/capture_body_kits.gd -- <pasta de saída>

var out_dir := "user://captures"


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out_dir = args[0]
	DirAccess.make_dir_recursive_absolute(out_dir)
	_run.call_deferred()


func _snap(name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out_dir, name])
	print("salvo ", name)


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _find_gallery(node: Node) -> GalleryPanel:
	if node is GalleryPanel and not node.is_queued_for_deletion():
		return node
	for c in node.get_children():
		var found := _find_gallery(c)
		if found:
			return found
	return null


func _run() -> void:
	var profile := root.get_node("Profile") as PlayerProfile
	PlayerProfile.save_path = "user://test_capture_kits.cfg"
	profile.reset_profile()
	profile.grant_item("kit_sirius")
	profile.grant_item("kit_antares")
	profile.equip_livery("livery_aurora")
	var scene := (load("res://scenes/menu/main_menu.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	current_scene = scene
	await _frames(60)
	var ui: MenuUI = scene.ui
	ui.garage_tab = 1
	ui.show_screen("garage")
	await _frames(30)
	var gallery := _find_gallery(ui)
	gallery.type = "kit"
	gallery._rebuild()
	await _frames(30)
	await _snap("kits_aba")
	gallery._select("kit_sirius")
	await _frames(90)
	await _snap("kits_sirius_selecionado")
	gallery._equip("kit_sirius")
	gallery._select("kit_rigel")
	await _frames(90)
	await _snap("kits_rigel_falta")
	ui.set_inspect(true)
	await _frames(120)
	await _snap("inspecao_rigel")
	ui.set_inspect(false)
	await _frames(60)
	await _snap("inspecao_de_volta")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PlayerProfile.save_path))
	quit()
