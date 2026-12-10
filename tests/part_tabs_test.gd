extends SceneTree
## Aba Peças com sub-abas por tipo de peça (sem janela): no Estúdio e na Galeria, um botão por lugar do
## carro (da frente para a traseira), a grade só com as peças do lugar aberto, a sub-aba lembrada e
## igual nos dois painéis, e a câmera da garagem indo até a peça. Usa um perfil de teste.
##   godot --headless --path . -s res://tests/part_tabs_test.gd

var failures := 0


func _check(ok: bool, msg: String) -> void:
	print(("  OK   " if ok else "  FALHA ") + msg)
	if not ok:
		failures += 1


func _initialize() -> void:
	_run.call_deferred()


func _frames(n: int) -> void:
	for k in n:
		await process_frame


func _subtabs(node: Node) -> Array:
	var out := []
	for c in node.find_children("*", "Button", true, false):
		if c is StudioPanel.SubTab and not c.is_queued_for_deletion() and (c as Control).is_visible_in_tree():
			out.append(c)
	return out


func _parts(node: Node) -> Array:
	var out := []
	for c in node.find_children("*", "Button", true, false):
		if c is StudioPanel.OptionTile and not c.is_queued_for_deletion() and (c as StudioPanel.OptionTile).art_kind == "part":
			out.append(c)
	return out


func _run() -> void:
	await process_frame
	var profile := root.get_node("Profile") as PlayerProfile
	PlayerProfile.save_path = "user://test_part_tabs.cfg"
	profile.reset_profile()
	for id: String in ShopCatalog.ITEMS:
		if str(ShopCatalog.ITEMS[id]["type"]) == "part":
			profile.owned[id] = true
	StudioPanel.part_slot = ""
	root.size = Vector2i(1600, 900)
	var scene := (load("res://scenes/menu/main_menu.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	current_scene = scene
	await _frames(60)
	var focus_points: Dictionary = scene.get("FOCUS")
	var focused := []
	var studio := StudioPanel.new()
	studio.category = "parts"
	root.add_child(studio)
	studio.setup(scene.car)
	studio.focus_request.connect(func(key: String) -> void: focused.append(key))
	await _frames(3)
	var tabs := _subtabs(studio)
	var names := tabs.map(func(t: StudioPanel.SubTab) -> String: return t.slot)
	_check(names.size() >= 9 and names[0] == "front_wing" and names[1] == "nose" and names.find("rear_wing") > names.find("sidepods")
		and names.find("fender_front") < names.find("fender_rear"), "Estúdio: uma sub-aba por tipo de peça, da frente para trás %s" % [names])
	_check(tabs.filter(func(t: StudioPanel.SubTab) -> bool: return t.selected).size() == 1 and (tabs[0] as StudioPanel.SubTab).selected,
		"a primeira (Asa dianteira) abre marcada")
	var tiles := _parts(studio)
	_check(not tiles.is_empty() and tiles.all(func(t: StudioPanel.OptionTile) -> bool: return t.part_slot == "front_wing")
		and tiles.size() == profile.owned_variants("front_wing", true).size(), "a grade mostra só as asas dianteiras (%d)" % tiles.size())
	_check("Asa dianteira" in studio._note.text and "de" in studio._note.text, "a nota diz o tipo e quantas a conta tem: " + studio._note.text)
	var nose_tab: StudioPanel.SubTab = tabs[names.find("nose")]
	nose_tab.pressed.emit()
	await _frames(3)
	tiles = _parts(studio)
	_check(StudioPanel.part_slot == "nose" and not tiles.is_empty() and tiles.all(func(t: StudioPanel.OptionTile) -> bool: return t.part_slot == "nose"),
		"clicar em Bico mostra os bicos (%d)" % tiles.size())
	_check(focused.size() > 0 and focused[-1] == "nose", "a câmera da garagem vai até o bico")
	var fender_tab: StudioPanel.SubTab = _subtabs(studio)[names.find("fender_rear")]
	fender_tab.pressed.emit()
	await _frames(3)
	_check(focused[-1] == "fender_rear" and focus_points.has("fender_rear") and focus_points.has("fender_front"),
		"coberturas também têm ponto da câmera")
	var ok_focus := true
	for tab: Array in StudioPanel.PART_TABS:
		ok_focus = ok_focus and focus_points.has(tab[0])
	_check(ok_focus, "toda sub-aba tem ponto da câmera da garagem")
	# Equipar continua funcionando dentro da sub-aba
	var cover := _parts(studio)
	var last: StudioPanel.OptionTile = cover[cover.size() - 1]
	var wanted := last.part_variant
	last.pressed.emit()
	await _frames(3)
	_check(str(profile.equipped["parts"].get("fender_rear", "")) == wanted, "clicar numa peça da sub-aba equipa")
	_check(StudioPanel.part_slot == "fender_rear" and (_subtabs(studio)[names.find("fender_rear")] as StudioPanel.SubTab).selected,
		"depois de equipar a sub-aba continua a mesma")
	# Outra aba e voltar: as sub-abas somem e voltam na mesma
	studio.category = "livery"
	studio._build()
	await _frames(3)
	_check(_subtabs(studio).is_empty(), "fora da aba Peças não há sub-abas")
	studio.category = "parts"
	studio._build()
	await _frames(3)
	_check(StudioPanel.part_slot == "fender_rear" and _parts(studio).all(func(t: StudioPanel.OptionTile) -> bool: return t.part_slot == "fender_rear"),
		"voltando à aba Peças abre a mesma sub-aba")
	studio.queue_free()
	# Galeria: as mesmas sub-abas, a mesma aberta
	var gallery := GalleryPanel.new()
	gallery.type = "part"
	root.add_child(gallery)
	gallery.setup(null)
	await _frames(3)
	var gtabs := _subtabs(gallery)
	var gnames := gtabs.map(func(t: StudioPanel.SubTab) -> String: return t.slot)
	var gtiles := _parts(gallery)
	_check(gnames.size() >= 9 and gnames[0] == "front_wing" and (gtabs[gnames.find("fender_rear")] as StudioPanel.SubTab).selected
		and not gtiles.is_empty() and gtiles.all(func(t: StudioPanel.OptionTile) -> bool: return t.part_slot == "fender_rear"),
		"Galeria: as mesmas sub-abas, com a do Estúdio aberta (%d coberturas traseiras)" % gtiles.size())
	var n_items := ShopCatalog.items_of_type("part").filter(func(id: String) -> bool: return ShopCatalog.item(id)["slot"] == "rear_wing").size()
	(gtabs[gnames.find("rear_wing")] as StudioPanel.SubTab).pressed.emit()
	await _frames(3)
	gtiles = _parts(gallery)
	_check(gtiles.size() == n_items and gtiles.all(func(t: StudioPanel.OptionTile) -> bool: return t.part_slot == "rear_wing")
		and gallery.selected_id == "" and "Asa traseira" in gallery._note.text, "Galeria: clicar em Asa traseira mostra todas as asas traseiras (%d)" % gtiles.size())
	gallery.type = "decal"
	gallery._rebuild()
	await _frames(3)
	_check(_subtabs(gallery).is_empty(), "Galeria: fora da aba Peças não há sub-abas")
	gallery.queue_free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://test_part_tabs.cfg"))
	print("Falhas: %d" % failures)
	quit(1 if failures > 0 else 0)
