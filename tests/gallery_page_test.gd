extends SceneTree
## Galeria paginada (sem janela):  godot --headless --path . -s res://tests/gallery_page_test.gd
## Clicar numa peça da Galeria não muda a paginação: a página aberta, o número de páginas e a página
## em que a peça clicada está continuam os mesmos (o cartão de detalhes tem altura reservada).

var _fails := 0
var _settings_backup := PackedByteArray()


func _ok(cond: bool, what: String) -> void:
	print(("ok    " if cond else "  FALHA ") + what)
	if not cond:
		_fails += 1


func _initialize() -> void:
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _find(node: Node, cls: String) -> Node:
	if node.get_script() and node.get_script().get_global_name() == cls:
		return node
	for c in node.get_children():
		var f := _find(c, cls)
		if f:
			return f
	return null


func _tile(gallery: GalleryPanel, id: String) -> Control:
	for t in gallery._grid.get_children():
		if t is StudioPanel.OptionTile and (t as StudioPanel.OptionTile).item_id == id and not t.is_queued_for_deletion():
			return t
	return null


func _run() -> void:
	if FileAccess.file_exists("user://settings.cfg"):
		_settings_backup = FileAccess.get_file_as_bytes("user://settings.cfg")
	root.size = Vector2i(1600, 900)
	var profile := root.get_node("Profile") as PlayerProfile
	PlayerProfile.save_path = "user://test_gallery_page_profile.cfg"
	profile.reset_profile()
	var scene := (load("res://scenes/menu/main_menu.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	current_scene = scene
	await _frames(40)
	var ui: MenuUI = scene.ui
	ui.garage_tab = 1
	ui.show_screen("garage")
	await _frames(20)
	var gallery := _find(scene, "GalleryPanel") as GalleryPanel
	_ok(gallery != null and gallery.pager != null, "galeria paginada aberta")
	if gallery == null or gallery.pager == null:
		print("Falhas: %d" % _fails)
		quit(1)
		return
	for type in ["part", "decal", "icon"]:
		gallery.type = type
		gallery.selected_id = ""
		gallery.pager.reset()
		gallery._rebuild()
		await _frames(12)
		var pages := gallery.pager.page_count()
		if pages < 2:
			print("      (%s: uma página só, nada a conferir)" % type)
			continue
		var open := mini(2, pages - 1)
		var ids := []
		# (a última página pode ter uma peça só: volta até uma com pelo menos duas)
		while true:
			gallery.pager.to_page(open)
			await _frames(6)
			ids = []
			for t in gallery._grid.get_children():
				if t is StudioPanel.OptionTile and gallery.pager.on_page(t):
					ids.append((t as StudioPanel.OptionTile).item_id)
			if ids.size() >= 2 or open == 0:
				break
			open -= 1
		_ok(ids.size() >= 2, "%s: página %d de %d com peças" % [type, open + 1, pages])
		# Clica em duas peças da página, uma depois da outra (a segunda com o cartão já aberto)
		for id: String in [ids[ids.size() - 1], ids[0]]:
			_tile(gallery, id).pressed.emit()
			await _frames(12)
			var tile := _tile(gallery, id)
			_ok(gallery.selected_id == id and tile != null, "%s: %s escolhida" % [type, id])
			_ok(gallery.pager.page == open and gallery.pager.page_count() == pages,
				"%s: clicar em %s não muda a paginação (página %d de %d)" % [type, id, gallery.pager.page + 1, gallery.pager.page_count()])
			_ok(tile != null and gallery.pager.on_page(tile), "%s: %s continua na página aberta" % [type, id])
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PlayerProfile.save_path))
	if not _settings_backup.is_empty():
		await _frames(3)
		var f := FileAccess.open("user://settings.cfg", FileAccess.WRITE)
		f.store_buffer(_settings_backup)
		f.close()
	print("Falhas: %d" % _fails)
	quit(1 if _fails > 0 else 0)
