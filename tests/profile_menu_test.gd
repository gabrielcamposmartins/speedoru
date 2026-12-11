extends SceneTree
## Menu de perfil (sem janela, offline): o card do jogador no canto de cima à direita leva ao perfil e os
## créditos ficam no canto de baixo à direita; PERFIL, CARD, RANKING e MISSÕES saíram do multiplayer
## (e o Card da garagem); offline as abas mostram a cópia da última conexão (Net.cache_set) com o aviso,
## ou dizem para conectar; o Card equipa o ícone no aparelho e a prévia e o card do canto acompanham;
## o Voltar leva à tela de onde o perfil foi aberto; as abas da garagem desceram; TICKETS sem o texto
## em cima das roletas. Usa um perfil e um arquivo de conta de teste.
##   godot --headless --path . -s res://tests/profile_menu_test.gd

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


func _alive(list: Array) -> Array:
	return list.filter(func(c: Node) -> bool: return not c.is_queued_for_deletion() and c.is_inside_tree())


func _labels_with(node: Node, text: String) -> Array:
	return _alive(node.find_children("*", "Label", true, false)).filter(func(l: Label) -> bool: return text in l.text)


func _run() -> void:
	await process_frame
	var profile := root.get_node("Profile") as PlayerProfile
	PlayerProfile.save_path = "user://test_profile_menu.cfg"
	profile.reset_profile()
	var net := root.get_node("Net")
	net.account_file = "user://test_profile_menu_account.cfg"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(net.account_file))
	var icons := ShopCatalog.items_of_type("icon").filter(func(id: String) -> bool: return not ShopCatalog.is_free(id))
	var mine: String = icons[0]
	profile.grant_item(mine)
	root.size = Vector2i(1600, 900)
	var scene := (load("res://scenes/menu/main_menu.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	current_scene = scene
	await _frames(10)
	var ui: MenuUI = scene.ui
	_check(not net.online, "sem servidor (teste offline)")
	var card := ui._card_node
	var vp := ui._root.get_viewport_rect().size
	_check(card != null and card.visible and card.get_global_rect().position.x > vp.x * 0.6 and card.get_global_rect().position.y < 80.0,
		"o card do jogador fica no canto de cima à direita")
	_check(ui._wallet_node.visible and ui._wallet_node.anchor_top == 1.0 and ui._wallet_node.get_global_rect().end.y > vp.y * 0.8,
		"os créditos ficam no canto de baixo à direita")
	var help := ui.find_child("ManualButton", true, false) as Control
	_check(help != null and not help.get_global_rect().intersects(ui._wallet_node.get_global_rect()), "o botão do manual não fica embaixo dos créditos")
	_check(str(ui._card_view.get("data").get("name", "")) == "Jogador", "sem conexão nenhuma o card usa o nome do aparelho")
	var mp_tabs: Array = MultiplayerPanel.TABS.map(func(t: Array) -> String: return t[0])
	_check(not "profile" in mp_tabs and not "ranking" in mp_tabs and not "missions" in mp_tabs, "o multiplayer não tem mais Perfil, Ranking e Missões")
	var cats: Array = StudioPanel.LIST_CATEGORIES.map(func(c: Array) -> String: return c[0])
	_check(not "card" in cats, "a garagem não tem mais a aba Card")
	# Abrir pelo card
	card.pressed.emit()
	await _frames(3)
	_check(ui.screen == "profile" and not card.visible, "clicar no card abre o menu de perfil (e o card do canto some nele)")
	var pp := ui.find_child("ProfilePanel", true, false)
	_check(pp != null, "o painel do perfil está na tela")
	var pages := _alive(pp.find_children("Page_*", "Button", true, false)).map(func(b: Node) -> String: return str(b.name))
	_check(pages == ["Page_profile", "Page_card", "Page_ranking", "Page_missions"], "abas PERFIL, CARD, RANKING e MISSÕES (%s)" % [pages])
	pp.call("open_page", "profile")
	await _frames(2)
	_check(not _labels_with(pp, "Conecte ao servidor uma vez").is_empty(), "offline e sem cópia: o perfil pede para conectar uma vez")
	# Cópia da última conexão
	net.cache_set("account", {"id": "abc", "name": "Piloto Teste", "level": 7, "title": "", "wins": 4,
		"missions": {"missions": [{"text": "Complete 3 corridas", "goal": 3, "progress": 1, "credits": 500}], "week_done": 3, "week_goal": 21}})
	net.cache_set("profile", {"own": true, "name": "Piloto Teste", "level": 7, "code": "ABC-234", "xp": 10, "xp_next": 100,
		"records": {}, "history": [], "achievements": [], "traits": [], "behavior": 80})
	ui._update_card()
	var d: Dictionary = ui._card_view.get("data")
	_check(str(d.get("name", "")) == "Piloto Teste" and int(d.get("level", 0)) == 7 and int(d.get("wins", 0)) == 4,
		"offline o card do canto mostra a conta da última conexão")
	pp.call("open_page", "profile")
	await _frames(2)
	_check(not _labels_with(pp, "Offline: dados da última conexão").is_empty(), "o perfil mostra a cópia com o aviso de offline")
	var pc := pp.find_child("PlayerCard", true, false)
	_check(pc != null and str(pc.get("data").get("name", "")) == "Piloto Teste", "o card do perfil é o da conta guardada")
	_check(pc != null and bool(pc.get("icon_right")), "no perfil o card é a versão do menu (ícone à direita, banner espelhado)")
	_check(_labels_with(pp, "NOME").is_empty(), "offline o nome não é editável")
	# Card: equipar o ícone
	pp.call("step_page", 1)
	await _frames(3)
	_check(str(pp.get("page")) == "card", "RB passa para o Card")
	var list := pp.find_child("CardList", true, false) as StudioPanel
	_check(list != null and list.category == "card" and list.only_category == "card", "o Card é a lista da garagem só com a categoria Card")
	var tiles := _alive(list.find_children("*", "Button", true, false)).filter(func(c: Node) -> bool:
		return c is StudioPanel.OptionTile and (c as StudioPanel.OptionTile).item_id == mine)
	_check(not tiles.is_empty(), "o ícone da coleção está na lista")
	if not tiles.is_empty():
		(tiles[0] as BaseButton).pressed.emit()
		await _frames(2)
	_check(str(profile.equipped.get("card_icon", "")) == mine, "escolher o ícone equipa no aparelho")
	var preview := pp.find_child("CardPreview", true, false)
	_check(preview != null and str(preview.get("data").get("icon", "")) == mine, "a prévia ao lado mostra o ícone novo")
	var menu_preview := pp.find_child("CardPreviewMenu", true, false)
	_check(menu_preview != null and bool(menu_preview.get("icon_right")) and not bool(preview.get("icon_right"))
		and str(menu_preview.get("data").get("icon", "")) == mine, "as duas prévias: a do menu (espelhada) e a da sala (normal)")
	_check(str(ui._card_view.get("data").get("icon", "")) == mine, "o card do canto também")
	var before := StudioPanel.last_category
	list.step_tab(1)
	_check(list.category == "card" and StudioPanel.last_category == before, "a lista do Card não troca de categoria nem mexe na da garagem")
	# Ranking sem cópia; missões com cópia
	pp.call("open_page", "ranking")
	await _frames(2)
	_check(not _labels_with(pp, "o ranking").is_empty(), "offline e sem cópia: o ranking pede para conectar")
	net.cache_set("ranking", {"me": "abc", "tabs": {"geral": {"rows": [{"id": "abc", "pos": 1, "name": "Piloto Teste", "value": 900}]}}})
	pp.call("open_page", "ranking")
	await _frames(2)
	_check(not _labels_with(pp, "Piloto Teste  (você)").is_empty(), "com a cópia, o ranking aparece offline")
	pp.call("open_page", "missions")
	await _frames(2)
	_check(not _labels_with(pp, "Complete 3 corridas").is_empty() and not _labels_with(pp, "Offline: dados").is_empty(),
		"as missões da última conexão aparecem com o aviso")
	# Voltar leva à tela de origem
	ui.close_profile()
	await _frames(2)
	_check(ui.screen == "home" and card.visible, "Voltar: de volta ao início, com o card no canto")
	ui.garage_tab = 0
	ui.show_screen("garage")
	await _frames(3)
	var frame := ui.find_child("GarageFrame", true, false) as Control
	_check(frame != null and frame.offset_top >= 40.0, "as abas da garagem desceram (topo em %d)" % [int(frame.offset_top) if frame else -1])
	_check(card.visible and ui._wallet_node.anchor_top == 1.0, "na garagem: card em cima, créditos embaixo")
	ui.open_profile()
	await _frames(2)
	var ev := InputEventAction.new()
	ev.action = "ui_cancel"
	ev.pressed = true
	ui._unhandled_input(ev)
	await _frames(2)
	_check(ui.screen == "garage", "Esc no perfil volta para a garagem, de onde ele foi aberto")
	# TICKETS: só as roletas
	ui.show_screen("tickets")
	await _frames(3)
	_check(_labels_with(ui, "Cada ticket é um giro").is_empty(), "TICKETS sem o texto em cima das roletas")
	ui.show_screen("home")
	await _frames(2)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(net.account_file))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PlayerProfile.car_saves_path()))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PlayerProfile.save_path))
	print("Falhas: %d" % failures)
	quit(1 if failures > 0 else 0)
