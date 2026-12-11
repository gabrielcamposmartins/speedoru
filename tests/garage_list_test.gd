extends SceneTree
## Garagem em lista (sem janela): as abas principais são as categorias do Estúdio e o Piloto (botões com
## ícone no topo da tela; a Loja virou TICKETS no menu principal), as opções são linhas (nome na cor da raridade) e o que a conta não tem
## aparece desativado (clicar mostra no carro e onde ganhar, sem equipar); equipar toca a parafusadeira;
## a lista nova entra em cascata e a linha com o mouse/foco ganha o destaque; capacete e macacão só na
## aba Piloto (também em lista); o logo some e os créditos vão para baixo à direita; os saves de carro
## (Carro 1, 2 e 3, com nome) na barra do topo. Usa um perfil de teste.
##   godot --headless --path . -s res://tests/garage_list_test.gd

var failures := 0


func _check(ok: bool, msg: String) -> void:
	print(("  OK   " if ok else "  FALHA ") + msg)
	if not ok:
		failures += 1


func _initialize() -> void:
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _find(node: Node, cls: String) -> Node:
	for c in node.find_children("*", cls, true, false):
		if not c.is_queued_for_deletion():
			return c
	return null


func _run() -> void:
	await process_frame
	var profile := root.get_node("Profile") as PlayerProfile
	PlayerProfile.save_path = "user://test_garage_list.cfg"
	profile.reset_profile()
	# Uma aura sim, outra não
	var trails := ShopCatalog.items_of_type("trail").filter(func(id: String) -> bool: return not ShopCatalog.is_free(id))
	var mine: String = trails[0]
	var missing: String = trails[1]
	profile.grant_item(mine)
	root.size = Vector2i(1600, 900)
	var scene := (load("res://scenes/menu/main_menu.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	current_scene = scene
	await _frames(10)
	var ui: MenuUI = scene.ui
	_check(MenuUI.GARAGE_TABS == ["ESTÚDIO", "PILOTO"], "a garagem tem Estúdio e Piloto (a Loja virou TICKETS no menu)")
	ui.garage_tab = 0
	ui.show_screen("garage")
	await _frames(4)
	_check(not ui._logo_node.visible, "na garagem o logo some")
	_check(ui._wallet_node.visible and ui._wallet_node.anchor_top == 1.0 and ui._wallet_node.anchor_left == 1.0,
		"os créditos ficam no canto de baixo à direita")
	var tabs := ui.find_child("GarageMainTabs", true, false) as Control
	var subs := ui.find_child("GarageSubTabs", true, false) as Control
	var studio := _find(ui, "StudioPanel") as StudioPanel
	_check(tabs != null and tabs.global_position.y < studio.global_position.y, "abas principais em cima e a lista abaixo")
	var mains := tabs.get_children().filter(func(c: Node) -> bool: return c is StudioPanel.IconTab)
	_check(mains.size() == StudioPanel.LIST_CATEGORIES.size() + 1 and str((mains[-1] as Node).name) == "CatTab_pilot",
		"as abas principais são as categorias do Estúdio e o Piloto (%d)" % mains.size())
	_check((mains[0] as StudioPanel.IconTab).big and not (mains[0] as Button).flat, "as abas principais têm o visual dos botões principais")
	var cat0 := studio.category
	ui._step_main_tab(1)
	await _frames(2)
	_check(studio.category != cat0, "LB/RB passam pelas abas principais (%s → %s)" % [cat0, studio.category])
	ui._step_main_tab(-1)
	await _frames(2)
	var cats: Array = StudioPanel.LIST_CATEGORIES.map(func(c: Array) -> String: return c[0])
	_check(not "helmet" in cats and not "suit" in cats, "capacete e macacão saíram do Estúdio")
	_check(StudioPanel.CATEGORIES.all(func(c: Array) -> bool: return not c[0] in ["helmet", "suit"]), "nem no painel da corrida")
	_check(studio._scroll.is_ancestor_of(studio._grid) and studio._grid.columns == 1, "as opções ficam numa lista com rolagem vertical")
	_check(not subs.visible, "no Estúdio não há sub-abas")
	_check(not "primary" in cats and not "secondary" in cats and not "accent" in cats, "as três cores saíram das sub-abas")
	studio._select_category("livery")
	await _frames(2)
	var squares := studio._squares.get_children().filter(func(c: Node) -> bool: return c is ColorPickerButton and not c.is_queued_for_deletion())
	_check(squares.size() == 3, "Pinturas: as três cores em quadradinhos no canto do painel (%d)" % squares.size())
	await _frames(3)
	var items := studio.focusables(studio._grid)
	_check(not items.is_empty() and not squares.is_empty() and items[0].get_node_or_null(items[0].focus_neighbor_top) == squares[0],
		"controle: ↑ do primeiro item vai para as cores")
	_check(not squares.is_empty() and (squares[0] as Control).get_node_or_null((squares[0] as Control).focus_neighbor_bottom) == items[0],
		"controle: ↓ das cores volta para a lista")
	(items[0] as Control).grab_focus()
	await process_frame
	(ui.pad_actions[JOY_BUTTON_X] as Callable).call()
	await process_frame
	_check(is_instance_valid(ui._pad_tip), "controle: X abre a informação do item em foco")
	(ui.pad_actions[JOY_BUTTON_X] as Callable).call()
	_check(ui._pad_tip == null, "X de novo fecha a informação")
	_check(ui.find_child("PadCluster", true, false) != null, "os botões do controle em cruz no canto")
	# Escolher um item lá embaixo (controle) não volta a lista para o topo
	var pick: StudioPanel.OptionTile = null
	for t in studio._tiles():
		if not t.disabled and t.art_kind == "livery":
			pick = t
	if pick:
		var pick_title := pick.title
		pick.grab_focus()
		await _frames(4)
		var sv := studio._scroll.scroll_vertical
		studio._pressed_at = Time.get_ticks_msec()
		pick.pressed.emit()
		await _frames(8)
		var now_focus := root.get_viewport().gui_get_focus_owner()
		_check(sv > 0 and absi(studio._scroll.scroll_vertical - sv) <= 2, "escolher um item não volta a lista para o topo (%d → %d)" % [sv, studio._scroll.scroll_vertical])
		_check(now_focus is StudioPanel.OptionTile and (now_focus as StudioPanel.OptionTile).title == pick_title, "o foco fica no item escolhido")
	_check(studio._scroll.vertical_scroll_mode == ScrollContainer.SCROLL_MODE_SHOW_NEVER, "lista sem barra de rolagem")
	studio._select_category("rim")
	await _frames(2)
	_check(studio._squares.find_child("Square_rim", false, false) != null, "Cor das rodas: a cor no quadradinho")
	var fx_id := ""
	for id: String in ShopCatalog.items_of_type("fx"):
		if not ShopCatalog.fx_colors(ShopCatalog.effect_of(id)).is_empty():
			fx_id = id
			break
	profile.grant_item(fx_id)
	profile.equip_fx(fx_id)
	studio._select_category("fx")
	await _frames(3)
	var fx_sq := studio._squares.find_child("Square_fx", false, false) as Button
	_check(fx_sq != null and not studio._swatches.visible, "Efeitos extras: a cor do efeito no quadradinho")
	if fx_sq:
		var opts := fx_sq.find_children("FxColor_*", "", true, false)
		var other := ""
		for o in opts:
			if not (o as StudioPanel.ColorSwatch).selected:
				other = (o as StudioPanel.ColorSwatch).color.to_html(false)
				(o as BaseButton).pressed.emit()
				break
		await _frames(3)
		_check(other != "" and profile.fx_color(ShopCatalog.effect_of(fx_id)).to_html(false) == other, "escolher uma cor na janelinha muda a cor do efeito")
	studio._select_category("parts")
	await _frames(3)
	var filter := studio.find_child("PartFilter", true, false) as OptionButton
	_check(filter != null and filter.item_count >= 9 and studio._subtabs.get_children().filter(func(c: Node) -> bool: return c is StudioPanel.SubTab and not c.is_queued_for_deletion()).is_empty(),
		"Peças: o tipo de peça num seletor, sem as sub-abas")
	if filter:
		filter.select(1)
		filter.item_selected.emit(1)
		await _frames(2)
		var slots := StudioPanel.part_tab_slots(CarPartCatalog.all_slots().filter(func(sl: String) -> bool: return CarPartCatalog.variants(sl).size() >= 2))
		_check(StudioPanel.part_slot == slots[1], "o seletor troca o tipo de peça (%s)" % StudioPanel.part_slot)
	_check(not studio._note.visible and not studio._legend.visible, "sem as legendas de instrução no topo")
	studio._select_category("skin")
	await _frames(2)
	var help_q := studio._squares.find_child("SkinHelp", false, false) as BaseButton
	_check(help_q != null and not studio._note.visible, "Skin: as instruções no ?")
	if help_q:
		help_q.pressed.emit()
		await process_frame
		_check(ui.find_child("InfoText", true, false) != null, "o ? abre a janela de como importar skins")
		ui.close_confirm()
		await process_frame
	studio._select_category("livery")
	await _frames(2)
	_check(studio._grid.find_child("PaintName", true, false) == null, "Pinturas: o nome só aparece depois de Salvar a atual")
	(studio._grid.find_child("SavePaint", true, false) as BaseButton).pressed.emit()
	await _frames(2)
	_check(studio._grid.find_child("PaintName", true, false) != null, "Salvar a atual abre o campo do nome")
	studio._select_category("engineering")
	await _frames(2)
	var groups := studio._grid.get_children().filter(func(c: Node) -> bool: return c is StudioPanel.OptionTile and str(c.name).begins_with("Group_") and not c.is_queued_for_deletion())
	_check(groups.size() == CarSetup.GROUPS.size(), "engenharia: um item por grupo (%d)" % groups.size())
	var rows_before := studio._grid.find_children("*", "", true, false).filter(func(c: Node) -> bool: return c is StudioPanel.SetupRow and not c.is_queued_for_deletion()).size()
	var closed: StudioPanel.OptionTile = null
	for g: StudioPanel.OptionTile in groups:
		if g.fold == 0:
			closed = g
			break
	var closed_title := str(closed.title) if closed else ""
	if closed:
		closed.pressed.emit()
		await _frames(3)
	var setup_rows := studio._grid.find_children("*", "", true, false).filter(func(c: Node) -> bool: return c is StudioPanel.SetupRow and not c.is_queued_for_deletion())
	_check(closed_title != "" and setup_rows.size() > rows_before, "abrir um grupo mostra os ajustes dele (%d → %d)" % [rows_before, setup_rows.size()])
	if not setup_rows.is_empty():
		var panel := (setup_rows[0] as Control).get_parent() as Control
		_check(absf(panel.global_position.x - studio._grid.global_position.x - StudioPanel.GROUP_INDENT) < 1.0,
			"os ajustes ficam recuados em relação ao grupo")
		_check(absf(panel.size.x + StudioPanel.GROUP_INDENT - studio._grid.size.x) < 1.0, "e vão até a borda da lista")
	StudioPanel.open_groups.erase(closed_title)
	studio._select_category("livery")
	await _frames(2)
	_check((ui.find_child("GaragePanel", true, false) as PanelContainer).get_theme_stylebox("panel") is StyleBoxEmpty, "a lista flutua, sem o fundo do painel")
	_check(ui.find_child("CarName", true, false) != null and not (ui.find_child("CarName", true, false) as Control).visible, "o nome do carro só abre pelo lápis")
	# Aura: a da conta ativa, a que falta desativada
	studio._select_category("trail")
	await _frames(2)
	var have_t: StudioPanel.OptionTile = null
	var miss_t: StudioPanel.OptionTile = null
	for t in studio._tiles():
		if t.item_id == mine:
			have_t = t
		if t.item_id == missing:
			miss_t = t
	_check(have_t != null and have_t.row and not have_t.locked and not have_t.dim, "a aura da conta aparece ativa, em linha")
	_check(miss_t != null and miss_t.locked and miss_t.dim and miss_t.badge == "FALTA", "a aura que falta aparece desativada")
	_check(have_t != null and have_t.intro > 0.0, "a lista nova entra em cascata")
	await create_timer(0.8).timeout
	_check(have_t != null and is_zero_approx(have_t.intro) and is_equal_approx(have_t.modulate.a, 1.0), "e assenta no lugar")
	# Destaque deslizante com o foco
	if have_t:
		have_t.grab_focus()
		await create_timer(0.4).timeout
		_check(have_t.hl > 0.95 and have_t.z_index == 1, "a linha em foco ganha o destaque, cresce e fica por cima (%.2f)" % have_t.hl)
		miss_t.grab_focus()
		await create_timer(0.5).timeout
		_check(have_t.hl < 0.05 and miss_t.hl > 0.95, "o destaque passa para a linha seguinte")
	# Clicar na que falta: mostra no carro, não equipa, e embaixo o botão da roleta
	if miss_t:
		miss_t.pressed.emit()
		await _frames(2)
		_check(str(profile.equipped.get("trail", "")) == "" and scene.car.config.trail == ShopCatalog.effect_of(missing),
			"a que falta aparece no carro sem ser equipada")
		_check(studio._footer.visible and studio._footer.find_child("LockedAction", true, false) != null, "embaixo da lista: onde ganhar")
	# Equipar a da conta: parafusadeira e a prévia sai
	for t in studio._tiles():
		if t.item_id == mine:
			have_t = t
	studio._pressed_at = Time.get_ticks_msec()
	have_t.pressed.emit()
	var drill := studio.get_children().filter(func(c: Node) -> bool: return c is AudioStreamPlayer and (c as AudioStreamPlayer).stream == UiSounds.drill())
	_check(str(profile.equipped.get("trail", "")) == mine and not drill.is_empty(), "equipar toca a parafusadeira do pit stop")
	_check(studio._locked_pick == "" and not studio._footer.visible, "equipar tira a prévia do que falta")
	await _frames(3)
	# Mudar a engenharia não é trocar peça: sem parafusadeira
	studio._pressed_at = Time.get_ticks_msec()
	var before := studio.get_children().filter(func(c: Node) -> bool: return c is AudioStreamPlayer).size()
	profile.reset_setup()
	profile.changed.emit()
	var after := studio.get_children().filter(func(c: Node) -> bool: return c is AudioStreamPlayer).size()
	_check(after == before, "mexer só na engenharia não toca a parafusadeira")
	# Nome na cor da raridade
	_check(ShopCatalog.ITEMS.has(mine), "itens da loja levam a cor da raridade no nome")
	# Piloto: em lista, com as cores do capacete e do macacão
	(ui.find_child("CatTab_pilot", true, false) as BaseButton).pressed.emit()
	await _frames(4)
	_check(ui.garage_tab == 1, "a aba Piloto abre o piloto")
	var sections := ui.find_children("Section_*", "", true, false)
	_check(sections.size() == 3, "Piloto: as seções viram sub-abas no topo (%d)" % sections.size())
	var pilot_tiles := ui.find_children("*", "Button", true, false).filter(func(c: Node) -> bool:
		return c is StudioPanel.OptionTile and not c.is_queued_for_deletion())
	_check(not pilot_tiles.is_empty() and (pilot_tiles[0] as StudioPanel.OptionTile).row, "Piloto: opções em linha")
	var pickers := ui.find_children("*", "ColorPickerButton", true, false).filter(func(c: Node) -> bool: return not c.is_queued_for_deletion())
	_check(not pickers.is_empty(), "a cor do capacete fica na aba Piloto")
	ui.show_screen("tickets")
	await _frames(4)
	var shop := ui.find_child("Tickets", true, false)
	_check(shop is ShopPanel, "TICKETS: as roletas numa tela do menu principal")
	var locked_spin := ui.find_children("*", "Button", true, false).filter(func(c: Node) -> bool:
		return (c as Button).text == "CONECTE AO SERVIDOR PARA GIRAR" and (c as Button).disabled)
	_check(locked_spin.size() == 2, "offline as roletas não giram (%d)" % locked_spin.size())
	# Saves de carro: Carro 1, 2 e 3, com nome; trocar guarda o atual e equipa o outro
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PlayerProfile.car_saves_path()))
	ui.garage_tab = 0
	ui.show_screen("garage")
	await _frames(4)
	var slot0 := ui.find_child("CarSlot0", true, false) as Button
	var slot1 := ui.find_child("CarSlot1", true, false) as Button
	_check(slot0 != null and slot0.text == "Carro 1" and slot1.text == "Carro 2" and slot0.theme_type_variation == "PrimaryButton",
		"barra dos carros no topo da garagem: Carro 1 equipado")
	profile.equip_livery("livery_aurora")
	var first_livery := str(profile.equipped["livery"])
	slot1.pressed.emit()
	await _frames(2)
	_check(profile.active_car() == 1 and str(profile.equipped["livery"]) == first_livery and slot1.theme_type_variation == "PrimaryButton",
		"Carro 2 novo começa como cópia do atual e vira o equipado")
	var other := ""
	for id: String in ShopCatalog.PAINTS:
		if id != first_livery:
			other = id
			break
	profile.equip_livery(other)
	profile.equip_part("front_wing", CarPartCatalog.variants("front_wing")[1])
	var name_edit := ui.find_child("CarName", true, false) as LineEdit
	name_edit.text = "Meu foguete"
	name_edit.text_submitted.emit(name_edit.text)
	await _frames(2)
	_check(profile.car_name(1) == "Meu foguete" and slot1.text == "Meu foguete", "o carro ganha nome")
	slot0.pressed.emit()
	await _frames(2)
	_check(profile.active_car() == 0 and str(profile.equipped["livery"]) == first_livery
		and str((profile.equipped["parts"] as Dictionary).get("front_wing", CarPartCatalog.default_variant("front_wing"))) != CarPartCatalog.variants("front_wing")[1],
		"voltar ao Carro 1 traz a pintura e as peças dele")
	_check(scene.car.config.primary_color == Color(str(profile.equipped["primary"])), "o carro da garagem muda junto")
	(ui.find_child("CarSlot1", true, false) as Button).pressed.emit()
	await _frames(2)
	_check(str(profile.equipped["livery"]) == other and profile.car_name(1) == "Meu foguete", "e o Carro 2 guardou o dele")
	_check(profile.car_name(2) == "Carro 3", "carro sem nome: Carro 3")
	ui.show_screen("home")
	await _frames(2)
	_check(ui._logo_node.visible and ui._wallet_node.anchor_top == 1.0 and ui._card_node.visible and ui._card_node.anchor_top == 0.0,
		"fora da garagem o logo volta; os créditos continuam embaixo e o card do jogador fica em cima")
	# Menu principal: o Tutorial é o último da lista e ele e o Sair pedem confirmação
	var bigs := ui.find_children("*", "Button", true, false).filter(func(c: Node) -> bool:
		return c is MenuUI.BigButton and not c.is_queued_for_deletion() and (c as MenuUI.BigButton).title != "SAIR" and c.get_parent().name != "MultiplayerMenu")
	_check(not bigs.is_empty() and (bigs[-1] as MenuUI.BigButton).title == "TUTORIAL", "o Tutorial é o último item do menu")
	if not bigs.is_empty():
		(bigs[-1] as BaseButton).pressed.emit()
		await process_frame
		var q := ui.find_child("Question", true, false) as Label
		_check(q != null and q.text == "Quer mesmo entrar no tutorial?" and ui.screen == "home", "Tutorial: pede confirmação antes de entrar")
		(ui.find_child("ConfirmNo", true, false) as BaseButton).pressed.emit()
		await process_frame
		_check(ui._modal == null and ui.screen == "home", "Não: fica no menu")
	var quit := ui.find_child("QuitButton", true, false) as BaseButton
	quit.pressed.emit()
	await _frames(2)
	var q2 := ui.find_child("Question", true, false) as Label
	_check(q2 != null and q2.text == "Quer mesmo sair do jogo?", "Sair: pede confirmação")
	_check(root.get_viewport().gui_get_focus_owner() == ui.find_child("ConfirmNo", true, false), "Sair: o foco começa no Não")
	ui.close_confirm()
	await process_frame
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PlayerProfile.car_saves_path()))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PlayerProfile.save_path))
	print("Falhas: %d" % failures)
	quit(1 if failures > 0 else 0)
