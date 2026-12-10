extends SceneTree
## Garagem (sem janela): os Body kits na Galeria (aba própria, oito itens lendários, a prévia e o
## Equipar trocam o carro inteiro, quem ganha o kit ganha as oito peças) e a interface que se recolhe
## para inspecionar o carro (dois cliques fora dos painéis, ou Y no controle). Usa um perfil de teste.
##   godot --headless --path . -s res://tests/garage_inspect_test.gd

var failures := 0


func _check(ok: bool, msg: String) -> void:
	print(("  OK   " if ok else "  FALHA ") + msg)
	if not ok:
		failures += 1


func _initialize() -> void:
	_run.call_deferred()


func _pad(button: JoyButton) -> void:
	for pressed in [true, false]:
		var ev := InputEventJoypadButton.new()
		ev.button_index = button
		ev.pressed = pressed
		Input.parse_input_event(ev)
		await process_frame
	await process_frame


func _click(pos: Vector2, double: bool) -> void:
	for pressed: bool in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = pressed
		ev.double_click = double and pressed
		ev.position = pos
		ev.global_position = pos
		root.push_input(ev)
		await process_frame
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
	PlayerProfile.save_path = "user://test_inspect.cfg"
	profile.reset_profile()
	root.size = Vector2i(1600, 900)
	var scene := (load("res://scenes/menu/main_menu.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	current_scene = scene
	for i in 10:
		await process_frame
	var ui: MenuUI = scene.ui

	# --- Body kits na Galeria
	ui.garage_tab = 1
	ui.show_screen("garage")
	for i in 4:
		await process_frame
	var gallery := _find_gallery(ui)
	_check(gallery != null, "a aba Galeria da garagem abre")
	if gallery == null:
		quit(1)
		return
	_check(gallery._tabs.get_child_count() == ShopCatalog.TYPES.size() and ShopCatalog.TYPES[1][0] == "kit",
		"a Galeria tem uma aba por tipo, e Body kits vem logo depois de Peças")
	gallery.type = "kit"
	gallery._rebuild()
	for i in 3:
		await process_frame
	var tiles := 0
	for c in gallery._grid.get_children():
		if c is StudioPanel.OptionTile and not c.is_queued_for_deletion():
			tiles += 1
	_check(gallery._title.text == "BODY KITS" and tiles == 8, "aba Body kits: título e os oito kits (%s, %d)" % [gallery._title.text, tiles])
	var all_legendary := true
	for id in ShopCatalog.items_of_type("kit"):
		if ShopCatalog.item(id)["rarity"] != ShopCatalog.Rarity.LEGENDARY:
			all_legendary = false
	_check(all_legendary, "todos os Body kits são lendários")
	# Prévia: clicar no kit mostra o carro inteiro dele (sem equipar)
	var vega := ShopCatalog.kit_parts("kit_vega")
	var before: Dictionary = (profile.equipped["parts"] as Dictionary).duplicate()
	gallery._select("kit_vega")
	for i in 3:
		await process_frame
	var preview_ok := true
	for slot: String in vega:
		if scene.car.config.get_part(slot) != vega[slot]:
			preview_ok = false
	_check(preview_ok and profile.equipped["parts"] == before, "clicar num kit mostra as oito peças no carro, sem equipar")
	# Sem o kit, Equipar não faz nada
	gallery._equip("kit_vega")
	_check(profile.equipped["parts"] == before, "kit que falta não equipa")
	# Ganhar o kit entrega as oito peças
	var credits := profile.credits
	var res := profile.grant_item("kit_vega")
	var got_parts := true
	for slot: String in vega:
		if not profile.owned.has(PlayerProfile.part_item(slot, str(vega[slot]))):
			got_parts = false
	_check(res["ok"] and not res["dup"] and profile.owns("kit_vega") and got_parts and profile.credits == credits,
		"ganhar o kit entrega o kit e as oito peças dele")
	_check(profile.collection_count("kit") == Vector2i(1, 8) and profile.collection_count("part").x == 8, "a coleção conta o kit e as peças")
	var dup := profile.grant_item("kit_vega")
	_check(dup["dup"] and dup["refund"] == ShopCatalog.refund_of("kit_vega") and profile.credits == credits + dup["refund"],
		"kit repetido devolve créditos (%d)" % dup["refund"])
	gallery._equip("kit_vega")
	var equipped_ok := true
	for slot: String in vega:
		if profile.equipped["parts"].get(slot, "") != vega[slot]:
			equipped_ok = false
	_check(equipped_ok, "Equipar o kit equipa as oito peças")
	_check(CarPartCatalog.cockpit_shift(str(profile.equipped["parts"]["halo"])) > 0.0, "o kit Vega traz a cabine avançada")

	# --- Inspeção: a interface se recolhe
	_check(not ui.inspecting and ui._root.visible, "a garagem abre com a interface à vista")
	var shift: float = scene.car_shift
	await _pad(JOY_BUTTON_Y)
	_check(ui.inspecting and not ui._root.visible and is_zero_approx(scene.car_shift), "Y recolhe a interface e centra o carro")
	var tab: int = ui.garage_tab
	await _pad(JOY_BUTTON_RIGHT_SHOULDER)
	await _pad(JOY_BUTTON_A)
	_check(ui.inspecting and ui.garage_tab == tab and ui.screen == "garage", "com a interface recolhida os outros botões não agem")
	await _pad(JOY_BUTTON_B)
	_check(not ui.inspecting and ui._root.visible and ui.screen == "garage" and is_equal_approx(scene.car_shift, shift),
		"B traz a interface de volta (sem sair da garagem)")
	await _pad(JOY_BUTTON_Y)
	await _pad(JOY_BUTTON_Y)
	_check(not ui.inspecting, "Y de novo também traz de volta")
	# Mouse: dois cliques fora dos painéis
	var free := Vector2(520, 430)
	await _click(free, false)
	_check(not ui.inspecting, "um clique só não recolhe")
	await _click(free, true)
	_check(ui.inspecting and not ui._root.visible, "dois cliques fora dos painéis recolhem a interface")
	await _click(free, false)
	_check(ui.inspecting, "recolhida, um clique só (girar a câmera) não traz de volta")
	await _click(free, true)
	_check(not ui.inspecting and ui._root.visible, "dois cliques de novo trazem de volta")
	var panel_pos := Vector2(1400, 500)
	gallery = _find_gallery(ui)
	if gallery:
		panel_pos = gallery.get_global_rect().get_center()
	await _click(panel_pos, true)
	_check(not ui.inspecting, "dois cliques em cima de um painel não recolhem")
	# Esc na inspeção volta à garagem; fora dela, ao início
	ui.set_inspect(true)
	var esc := InputEventAction.new()
	esc.action = "ui_cancel"
	esc.pressed = true
	Input.parse_input_event(esc)
	for i in 3:
		await process_frame
	_check(not ui.inspecting and ui.screen == "garage", "Esc na inspeção volta à garagem")
	# Só na garagem
	ui.show_screen("home")
	for i in 3:
		await process_frame
	# (o evento vai direto ao menu: na tela inicial um clique de verdade acertaria um botão dela)
	var home_click := InputEventMouseButton.new()
	home_click.button_index = MOUSE_BUTTON_LEFT
	home_click.pressed = true
	home_click.double_click = true
	ui._unhandled_input(home_click)
	ui.set_inspect(true)
	_check(not ui.inspecting and ui._root.visible, "fora da garagem a interface não se recolhe")
	# Trocar de tela com a interface recolhida a traz de volta
	ui.show_screen("garage")
	for i in 3:
		await process_frame
	ui.set_inspect(true)
	ui.show_screen("home")
	_check(not ui.inspecting and ui._root.visible, "trocar de tela desfaz a inspeção")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PlayerProfile.save_path))
	print("Falhas: %d" % failures)
	quit(1 if failures > 0 else 0)
