extends SceneTree
## Captura (com janela) dos ícones das sprite sheets no jogo: abas e ladrilhos do Estúdio, Galeria
## (ícones, banners, auras, boost, luz), Loja (emblemas, créditos, ticket), cards de jogador e a
## roleta do vencedor.
##   godot --path . -s res://tests/capture_icons.gd -- <pasta de saída>

const PlayerCard := preload("res://scripts/ui/player_card.gd")

var out_dir := "user://captures_icons"
var _settings_backup := PackedByteArray()


func _initialize() -> void:
	var args := Array(OS.get_cmdline_user_args()).filter(func(a: String) -> bool: return not a.begins_with("--"))
	if args.size() > 0:
		out_dir = args[0]
	DirAccess.make_dir_recursive_absolute(out_dir)
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, true)
	DisplayServer.window_set_size(Vector2i(1600, 900))
	DisplayServer.window_set_position(Vector2i(0, 0))
	_run.call_deferred()


func _snap(name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out_dir, name])
	print("salvo ", name)


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _run() -> void:
	if FileAccess.file_exists("user://settings.cfg"):
		_settings_backup = FileAccess.get_file_as_bytes("user://settings.cfg")
	var profile := root.get_node("Profile") as PlayerProfile
	PlayerProfile.save_path = "user://test_capture_icons_profile.cfg"
	profile.reset_profile()
	profile.credits = 48750
	profile.tickets = 2
	for id: String in ShopCatalog.ITEMS:
		if str(ShopCatalog.ITEMS[id]["type"]) in ["icon", "banner", "trail", "fx", "signal", "boost", "neon"]:
			profile.owned[id] = true
	profile.equip_trail("trail_sakura")
	profile.equip_fx("fx_exhaust_fire")
	var scene := (load("res://scenes/menu/main_menu.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	current_scene = scene
	await _frames(90)
	var ui: MenuUI = scene.ui
	ui.garage_tab = 0
	ui.show_screen("garage")
	await _frames(20)
	var studio := _find(scene, "StudioPanel") as StudioPanel
	for cat in ["trail", "fx", "boost", "signal"]:
		studio.category = cat
		studio._build()
		await _frames(40)
		await _snap("estudio_" + cat)
	ui.garage_tab = 1
	ui.show_screen("garage")
	await _frames(20)
	var gallery := _find(scene, "GalleryPanel") as GalleryPanel
	for t in ["icon", "banner", "trail", "fx", "boost", "neon", "signal"]:
		gallery.type = t
		gallery._rebuild()
		await _frames(30)
		await _snap("galeria_" + t)
	ui.garage_tab = 2
	ui.show_screen("garage")
	await _frames(30)
	await _snap("loja")
	# Cards de jogador sobre a tela
	var layer := CanvasLayer.new()
	layer.layer = 50
	root.add_child(layer)
	var bg := ColorRect.new()
	bg.color = Retro.c("bg")
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(bg)
	var grid := GridContainer.new()
	grid.columns = 3
	grid.position = Vector2(30, 30)
	grid.add_theme_constant_override("h_separation", 16)
	grid.add_theme_constant_override("v_separation", 16)
	layer.add_child(grid)
	var icons := []
	var banners := []
	for id: String in ShopCatalog.ITEMS:
		match str(ShopCatalog.ITEMS[id]["type"]):
			"icon":
				icons.append(id)
			"banner":
				banners.append(id)
	icons.push_front("icon_helmet")
	banners.push_front("banner_grid")
	for k in 15:
		var card: Control = PlayerCard.new()
		card.custom_minimum_size = Vector2(500, 92)
		card.data = {"name": "Piloto %d" % (k + 1), "title": "Rei da roleta" if k % 3 == 0 else "", "level": 3 + k,
			"behavior": k % 4, "icon": icons[k % icons.size()], "banner": banners[k % banners.size()], "wins": k * 3, "races": 20 + k}
		grid.add_child(card)
	await create_timer(1.0).timeout
	await _snap("cards")
	layer.queue_free()
	# Roleta do vencedor (parando no ticket)
	var wheel := PrizeWheel.new()
	wheel.preset = {"ok": true, "slice": 3, "kind": "ticket"}
	root.add_child(wheel)
	await create_timer(1.2).timeout
	await _snap("roleta_vencedor")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PlayerProfile.save_path))
	if not _settings_backup.is_empty():
		var f := FileAccess.open("user://settings.cfg", FileAccess.WRITE)
		f.store_buffer(_settings_backup)
		f.close()
	quit()


func _find(node: Node, cls: String) -> Node:
	if node.get_script() and node.get_script().get_global_name() == cls:
		return node
	for c in node.get_children():
		var f := _find(c, cls)
		if f:
			return f
	return null
