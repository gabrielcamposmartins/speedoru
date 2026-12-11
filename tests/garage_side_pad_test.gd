extends SceneTree
## Garagem espelhada e dicas do controle (sem janela): o card do canto tem o ícone à direita e, na
## garagem, fica só com o ícone; a lista desce um pouco e, de 3 em 3 abas principais, troca de lado com os
## créditos e a cruz do controle (o carro vai junto); a cruz e as dicas somem e voltam juntas com mouse e
## controle; depois de ver o carro (Y) o foco volta ao mesmo item; as janelas e as configurações têm as
## dicas do controle; nas configurações o foco do controle não volta para o menu de trás.
##   godot --headless --path . -s res://tests/garage_side_pad_test.gd

const PAD := preload("res://scripts/ui/pad_hints.gd")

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


func _pad_button(settings: Node, button: int) -> void:
	var ev := InputEventJoypadButton.new()
	ev.button_index = button
	ev.pressed = true
	settings._input(ev)


func _mouse_move(settings: Node) -> void:
	var ev := InputEventMouseMotion.new()
	ev.relative = Vector2(30, 0)
	settings._input(ev)


func _run() -> void:
	await process_frame
	var profile := root.get_node("Profile") as PlayerProfile
	PlayerProfile.save_path = "user://test_garage_side.cfg"
	profile.reset_profile()
	var settings := root.get_node("Settings")
	root.size = Vector2i(1600, 900)
	var scene := (load("res://scenes/menu/main_menu.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	current_scene = scene
	await _frames(10)
	var ui: MenuUI = scene.ui
	_check(bool(ui._card_view.get("icon_right")) and not bool(ui._card_view.get("icon_only")), "no início o card tem o ícone à direita")
	StudioPanel.last_category = "engineering"
	ui.garage_tab = 0
	ui.show_screen("garage")
	await _frames(4)
	_check(bool(ui._card_view.get("icon_only")) and is_equal_approx(ui._card_node.get_global_rect().size.x, MenuUI.CARD_MINI),
		"na garagem o card fica só com o ícone (%d px)" % int(ui._card_node.get_global_rect().size.x))
	var gap := ui.find_child("GarageListGap", true, false) as Control
	_check(gap != null and gap.custom_minimum_size.y > 0.0, "a lista desceu um pouco")
	var row := ui._garage_row
	var panel := row.get_node("GaragePanel") as Control
	_check(not ui.garage_mirrored() and panel.get_index() == 0 and ui._wallet_node.anchor_left == 1.0 and ui._garage_cluster.anchor_left == 1.0,
		"Engenharia (1ª aba): lista à esquerda, créditos e cruz à direita")
	var ids: Array = MenuUI._main_tab_list().map(func(c: Array) -> String: return c[0])
	ui._pick_main_tab(ids[3])
	await _frames(3)
	_check(ui.garage_mirrored() and panel.get_index() == 1 and ui._wallet_node.anchor_left == 0.0 and ui._garage_cluster.anchor_left == 0.0,
		"4ª aba (%s): a lista vai para a direita, créditos e cruz para a esquerda" % ids[3])
	_check(float(scene.get("car_shift")) < 0.0 and ui._shade.flip_h, "o carro e o degradê espelham junto")
	var lm := ui._garage_owner.find_child("ListMargin", true, false) as MarginContainer
	_check(StudioPanel.list_mirror and lm != null and lm.get_theme_constant("margin_left") == StudioPanel.LIST_MARGIN,
		"lista à direita: a linha em seleção cresce para a esquerda (a margem fica desse lado)")
	_check(panel.get_global_rect().position.x > ui._root.get_viewport_rect().size.x * 0.5, "a lista está na metade direita da tela")
	var rows := ui._garage_owner.find_children("*", "Button", true, false).filter(func(c: Node) -> bool: return c is StudioPanel.OptionTile and (c as Control).visible)
	_check(not rows.is_empty(), "a lista espelhada tem linhas (o nome à direita e a prévia à esquerda: OptionTile com list_mirror)")
	# A troca de lado anima: logo depois de trocar, os itens ainda estão longe do lugar novo
	ui._pick_main_tab(ids[0])
	await _frames(2)
	var first_row: Control = null
	for c in ui._garage_owner.find_children("*", "Button", true, false):
		if c is StudioPanel.OptionTile and (c as Control).visible:
			first_row = c
			break
	var lm0 := ui._garage_owner.find_child("ListMargin", true, false) as Control
	_check(first_row != null and lm0 != null and absf(first_row.global_position.x - lm0.global_position.x) > 40.0,
		"trocar de lado: os itens saem do lado antigo e atravessam a tela")
	await create_timer(1.6).timeout
	_check(first_row != null and absf(first_row.global_position.x - lm0.global_position.x) < 40.0, "e chegam ao lugar novo")
	ui._pick_main_tab(ids[3])
	await _frames(3)
	ui._pick_main_tab(ids[6])
	await _frames(3)
	_check(not ui.garage_mirrored() and panel.get_index() == 0 and ui._wallet_node.anchor_left == 1.0, "7ª aba: volta para a esquerda")
	ui._step_main_tab(-1)
	await _frames(3)
	_check(ui.garage_mirrored() and panel.get_index() == 1, "LB para a 6ª aba: direita de novo")
	ui._pick_main_tab(ids[0])
	await _frames(3)
	# Cruz do controle e dicas: somem e voltam juntas
	_pad_button(settings, JOY_BUTTON_DPAD_DOWN)
	await _frames(1)
	_check(PAD.active and ui._garage_cluster.visible and ui._hints.visible, "com o controle a cruz e as dicas aparecem")
	_mouse_move(settings)
	await _frames(1)
	_check(not PAD.active and not ui._garage_cluster.visible and not ui._hints.visible, "mexer o mouse esconde a cruz inteira (botões e textos) e as dicas")
	_pad_button(settings, JOY_BUTTON_DPAD_DOWN)
	await _frames(1)
	_check(ui._garage_cluster.visible and ui._hints.visible, "voltar ao controle traz a cruz e as dicas na hora")
	# Ver o carro e voltar: o foco fica no mesmo item
	Retro.using_pad = true
	var studio := ui._garage_owner as StudioPanel
	var items := studio.focusables()
	var target: Control = items[mini(3, items.size() - 1)]
	target.grab_focus()
	await _frames(2)
	ui.set_inspect(true)
	await _frames(2)
	ui.set_inspect(false)
	await _frames(3)
	_check(root.get_viewport().gui_get_focus_owner() == target, "depois de ver o carro o foco volta ao mesmo item (%s)" % target.name)
	# Janelas com as dicas do controle
	ui.show_screen("home")
	await _frames(3)
	_check(not StudioPanel.list_mirror, "fora da garagem as listas voltam ao normal")
	ui.confirm("Quer mesmo?", "Sim", func() -> void: pass)
	await _frames(2)
	_check(ui._modal != null and ui._modal.find_child("ModalHints", true, false) != null, "a janela de confirmação tem as dicas do controle")
	ui.close_confirm()
	await _frames(2)
	ui.show_info("Título", "Texto")
	await _frames(2)
	_check(ui._modal != null and ui._modal.find_child("ModalHints", true, false) != null, "a janela de informação também")
	ui.close_confirm()
	await _frames(2)
	_check(ui._hints.get("items").size() > 0, "o início tem dicas do controle")
	# A cruz em todas as telas: as ações de cada uma
	for scr: String in ["home", "solo", "split", "tickets", "multiplayer", "profile", "manual"]:
		ui.show_screen(scr)
		await _frames(3)
		var it: Dictionary = ui._cluster.items
		_check(ui._cluster.visible and it.has(JOY_BUTTON_A) or (scr == "manual" and ui._cluster.visible and it.has(JOY_BUTTON_B)),
			"a cruz do controle aparece em %s (%s)" % [scr, ", ".join(it.values())])
		if ui._wallet_node.visible:
			_check(not ui._cluster.get_global_rect().intersects(ui._wallet_node.get_global_rect()), "em %s a cruz não fica em cima dos créditos" % scr)
	ui.show_screen("home")
	await _frames(3)
	# Configurações: o foco do controle entra nelas e não volta para o menu de trás
	var first := Retro.first_focusable(ui._body)
	first.grab_focus()
	await _frames(1)
	scene.open_settings()
	await _frames(3)
	var sm := settings.get("_menu") as Node
	var owner := root.get_viewport().gui_get_focus_owner()
	_check(sm != null and owner != null and sm.is_ancestor_of(owner), "abrir as configurações com o controle põe o foco dentro delas")
	_check(sm != null and sm.find_child("SettingsHints", true, false) != null, "as configurações têm as dicas do controle")
	var sc := sm.find_child("SettingsCluster", true, false) as Control if sm else null
	_check(sc != null and sc.visible, "e a cruz dos botões")
	_check(not ui._cluster.visible, "com as Configurações abertas a cruz da tela de trás some")
	first.grab_focus()
	await _frames(2)
	owner = root.get_viewport().gui_get_focus_owner()
	_check(owner != null and sm.is_ancestor_of(owner), "o foco que escapa para o menu de trás volta para as configurações")
	sm.call("close")
	await _frames(3)
	_check(root.get_viewport().gui_get_focus_owner() == first, "fechar as configurações devolve o foco ao menu")
	_check(ui._cluster.visible, "e a cruz do menu volta")
	get_root_paused_off()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PlayerProfile.car_saves_path()))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PlayerProfile.save_path))
	print("Falhas: %d" % failures)
	quit(1 if failures > 0 else 0)


func get_root_paused_off() -> void:
	paused = false
