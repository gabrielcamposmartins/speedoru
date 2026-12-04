extends SceneTree
## Navegação dos menus pelo controle (sem janela): foco inicial, D-pad, A confirma, LB/RB trocam
## abas da garagem e das configurações, B volta; MULTIPLAYER abre a seção LOCAL/ONLINE ao lado; a
## garagem é paginada (L2/R2); slider só é editado depois do A; nas telas de criação de partida
## (solo, tela dividida) o contador de créditos e o logo saem, o painel vai até o topo e os quatro
## lados andam na direção apertada. Usa um perfil de teste.
##   godot --headless --path . -s res://tests/ui_nav_test.gd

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


func _trigger(axis: JoyAxis) -> void:
	for value in [1.0, 0.0]:
		var ev := InputEventJoypadMotion.new()
		ev.axis = axis
		ev.axis_value = value
		Input.parse_input_event(ev)
		await process_frame
	await process_frame


func _focused() -> Control:
	return root.get_viewport().gui_get_focus_owner()


## Navegação da tela aberta: [ligações que levam a um item fora da direção, itens que não se
## alcança pelos quatro lados, quantos itens]. (Os botões fixos embaixo da rolagem contam como
## abaixo de tudo.)
func _spatial(ui: MenuUI) -> Array:
	var items: Array[Control] = []
	MultiplayerPanel._collect_focusable(ui._main_panel, items)
	var in_scroll := func(c: Control) -> bool:
		var p := c.get_parent()
		while p != null and p != ui._main_panel:
			if p is ScrollContainer:
				return true
			p = p.get_parent()
		return false
	var wrong := 0
	for c in items:
		for side: int in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
			var n := c.find_valid_focus_neighbor(side as Side)
			if n == null or n == c:
				continue
			var a := c.get_global_rect()
			var b := n.get_global_rect()
			var fixed: bool = in_scroll.call(c) != in_scroll.call(n)
			var ok := false
			match side:
				SIDE_LEFT:
					ok = b.end.x <= a.position.x + 2.0
				SIDE_RIGHT:
					ok = b.position.x >= a.end.x - 2.0
				SIDE_TOP:
					ok = b.end.y <= a.position.y + 2.0 or fixed
				_:
					ok = b.position.y >= a.end.y - 2.0 or fixed
			if not ok:
				print("    fora da direção: %s lado %d -> %s" % [c.name, side, n.name])
				wrong += 1
	var reached := {}
	var queue: Array[Control] = []
	if not items.is_empty():
		queue.append(items[0])
	while not queue.is_empty():
		var c: Control = queue.pop_back()
		if reached.has(c):
			continue
		reached[c] = true
		for side: int in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
			var n := c.find_valid_focus_neighbor(side as Side)
			if n != null and not reached.has(n) and n in items:
				queue.append(n)
	for c in items:
		if not reached.has(c):
			print("    inalcançável: %s (%s)" % [c.name, c.get_class()])
	return [wrong, items.size() - reached.size(), items.size()]


func _run() -> void:
	var profile := root.get_node("Profile") as PlayerProfile
	PlayerProfile.save_path = "user://test_nav.cfg"
	profile.reset_profile()
	# (sem janela a tela nasce com 64 px: a garagem paginada precisa de uma altura de verdade)
	root.size = Vector2i(1600, 900)
	var scene := (load("res://scenes/menu/main_menu.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	current_scene = scene
	for i in 10:
		await process_frame
	var ui: MenuUI = scene.ui
	# Sem nada focado, o primeiro toque no D-pad foca o primeiro botão
	await _pad(JOY_BUTTON_DPAD_DOWN)
	var f := _focused()
	_check(f is MenuUI.BigButton and f.title == "JOGAR SOLO", "D-pad foca o primeiro botão do menu")
	# Multiplayer: o segundo botão; A abre a seção ao lado (LOCAL e ONLINE) com o foco em LOCAL
	await _pad(JOY_BUTTON_DPAD_DOWN)
	f = _focused()
	_check(f is MenuUI.BigButton and f.title == "MULTIPLAYER", "D-pad ↓ desce até Multiplayer")
	var mp_button := f
	_check(not ui.multiplayer_menu_open(), "a seção do multiplayer começa fechada")
	await _pad(JOY_BUTTON_A)
	f = _focused()
	_check(ui.multiplayer_menu_open() and ui.screen == "home" and f is MenuUI.BigButton and f.title == "LOCAL",
		"A abre a seção ao lado, com o foco em LOCAL")
	await _pad(JOY_BUTTON_DPAD_DOWN)
	f = _focused()
	_check(f is MenuUI.BigButton and f.title == "ONLINE", "D-pad ↓ vai para ONLINE")
	await _pad(JOY_BUTTON_DPAD_LEFT)
	_check(_focused() == mp_button and ui.multiplayer_menu_open(), "D-pad ← volta para o botão Multiplayer")
	await _pad(JOY_BUTTON_DPAD_RIGHT)
	f = _focused()
	_check(f is MenuUI.BigButton and f.title == "LOCAL", "D-pad → entra de novo na seção")
	await _pad(JOY_BUTTON_B)
	_check(not ui.multiplayer_menu_open() and _focused() == mp_button and ui.screen == "home", "B fecha a seção e devolve o foco ao botão")
	# O SAIR: último, com metade do tamanho dos outros, em vermelho escuro
	var quit_button := scene.find_child("QuitButton", true, false) as MenuUI.BigButton
	_check(quit_button != null and quit_button.danger and is_equal_approx(quit_button.size.y, mp_button.size.y * 0.5)
		and quit_button.size.x <= mp_button.size.x * 0.5 + 1.0, "o SAIR tem metade do tamanho dos outros botões e é vermelho")
	# Tela dividida: Multiplayer > LOCAL; abre a tela com os controles de cada jogador e B volta
	await _pad(JOY_BUTTON_A)
	await _pad(JOY_BUTTON_A)
	for i in 5:
		await process_frame
	var split_options := scene.find_children("*", "OptionButton", true, false).filter(func(o: Node) -> bool: return (o as Control).is_visible_in_tree())
	_check(ui.screen == "split" and _focused() != null and _focused().is_visible_in_tree() and split_options.size() >= 9,
		"A abre a tela dividida com algo em foco (%d opções)" % split_options.size())
	_check(RaceSettings.mode == RaceSettings.Mode.RACE and RaceSettings.local_devices.size() == 2, "tela dividida é sempre corrida, com um controle por jogador")
	# Tela de criação de partida: sem o contador de créditos nem o logo, com o painel até o topo
	_check(not ui._wallet_node.visible and not ui._logo_node.visible and is_equal_approx(ui._main_panel.offset_top, MenuUI.PANEL_TOP_TALL),
		"tela dividida: sem o contador de créditos nem o logo, painel até o topo (%.0f px)" % ui._main_panel.offset_top)
	var nav := _spatial(ui)
	_check(nav[0] == 0 and nav[1] == 0 and nav[2] >= 14,
		"tela dividida: cada lado leva a um item daquele lado e todos são alcançáveis (%d itens, %d fora da direção, %d inalcançáveis)" % [nav[2], nav[0], nav[1]])
	await _pad(JOY_BUTTON_B)
	for i in 5:
		await process_frame
	_check(ui.screen == "home", "B volta da tela dividida para o menu")
	_check(ui._wallet_node.visible and ui._logo_node.visible, "no início o contador de créditos e o logo voltam")
	# Jogar solo: o mesmo, e o D-pad anda na direção apertada (↓ pela coluna, → para a coluna ao lado)
	ui.show_screen("solo")
	for i in 6:
		await process_frame
	_check(not ui._wallet_node.visible and not ui._logo_node.visible and is_equal_approx(ui._main_panel.offset_top, MenuUI.PANEL_TOP_TALL),
		"jogar solo: sem o contador de créditos nem o logo, painel até o topo (%.0f px)" % ui._main_panel.offset_top)
	nav = _spatial(ui)
	_check(nav[0] == 0 and nav[1] == 0 and nav[2] >= 14,
		"jogar solo: cada lado leva a um item daquele lado e todos são alcançáveis (%d itens, %d fora da direção, %d inalcançáveis)" % [nav[2], nav[0], nav[1]])
	var mode_option := ui._main_panel.find_children("*", "OptionButton", true, false).front() as Control
	mode_option.grab_focus()
	await _pad(JOY_BUTTON_DPAD_DOWN)
	f = _focused()
	_check(f is OptionButton and f != mode_option and absf(f.global_position.x - mode_option.global_position.x) < 2.0
		and f.global_position.y > mode_option.global_position.y, "jogar solo: ↓ desce pela coluna da corrida")
	mode_option.grab_focus()
	await _pad(JOY_BUTTON_DPAD_RIGHT)
	f = _focused()
	_check(f is OptionButton and f.global_position.x >= mode_option.global_position.x + mode_option.size.x - 2.0
		and absf(f.global_position.y - mode_option.global_position.y) < 2.0, "jogar solo: → vai para a opção da mesma linha, na coluna ao lado")
	await _pad(JOY_BUTTON_DPAD_DOWN)
	var below := _focused()
	_check(below != null and f != null and below != f and absf(below.global_position.x - f.global_position.x) < 2.0
		and below.global_position.y > f.global_position.y, "jogar solo: ↓ na coluna da direita desce por ela")
	ui.show_screen("home")
	for i in 6:
		await process_frame
	_check(ui.screen == "home" and ui._wallet_node.visible, "de volta ao início, o contador de créditos aparece")
	for i in 6:
		f = _focused()
		if f is MenuUI.BigButton and f.title == "GARAGEM":
			break
		await _pad(JOY_BUTTON_DPAD_DOWN)
	f = _focused()
	_check(f is MenuUI.BigButton and f.title == "GARAGEM", "D-pad ↓ desce até Garagem")
	await _pad(JOY_BUTTON_A)
	for i in 5:
		await process_frame
	_check(ui.screen == "garage" and ui.garage_tab == 0, "A abre a garagem (Estúdio)")
	_check(_focused() != null and _focused().is_visible_in_tree(), "a garagem já abre com algo em foco")
	# Engenharia (aba padrão do Estúdio): ↓/↑ andam pelos sliders, sem pular para a coluna de abas
	var studio: StudioPanel = scene.find_children("*", "StudioPanel", true, false).front() if not scene.find_children("*", "StudioPanel", true, false).is_empty() else null
	for i in 3:
		await process_frame
	var sliders: Array[Control] = []
	if studio:
		for c in studio.focusables(studio._grid):
			if c is Range:
				sliders.append(c)
	_check(sliders.size() >= 3, "engenharia: sliders focáveis (%d)" % sliders.size())
	if sliders.size() >= 3:
		sliders[0].grab_focus()
		await _pad(JOY_BUTTON_DPAD_DOWN)
		_check(_focused() == sliders[1], "engenharia: ↓ vai para o slider de baixo")
		await _pad(JOY_BUTTON_DPAD_DOWN)
		_check(_focused() == sliders[2], "engenharia: ↓ de novo, o seguinte")
		await _pad(JOY_BUTTON_DPAD_UP)
		_check(_focused() == sliders[1], "engenharia: ↑ volta")
		# Slider: só é editado depois do A; os lados não mexem nele e o B conclui sem sair da garagem
		var hint := root.get_node("Settings/FocusHint")
		var range_1 := sliders[1] as Range
		var value := range_1.value
		await _pad(JOY_BUTTON_DPAD_RIGHT)
		_check(is_equal_approx(range_1.value, value), "slider em foco: → não muda o valor")
		range_1.grab_focus()
		await _pad(JOY_BUTTON_A)
		_check(hint.call("editing") == range_1, "slider: A entra na edição")
		await _pad(JOY_BUTTON_DPAD_RIGHT)
		_check(range_1.value > value and _focused() == range_1, "slider em edição: → aumenta o valor")
		await _pad(JOY_BUTTON_B)
		_check(hint.call("editing") == null and ui.screen == "garage" and _focused() == range_1, "slider: B conclui a edição sem sair da garagem")
	# Garagem paginada: nada de rolagem; L2/R2 passam as páginas
	var scrolls := 0
	var up: Node = studio
	while up:
		if up is ScrollContainer:
			scrolls += 1
		up = up.get_parent()
	_check(studio != null and studio.pager != null and ui.garage_pager() == studio.pager and scrolls == 0,
		"Estúdio: paginador no lugar da rolagem")
	if studio and studio.pager:
		studio.category = "primary"
		studio._build()
		for i in 12:
			await process_frame
		var pages: int = studio.pager.page_count()
		_check(pages > 1 and studio.pager.page == 0, "Estúdio: as cores não cabem numa página (%d páginas)" % pages)
		await _trigger(JOY_AXIS_TRIGGER_RIGHT)
		_check(studio.pager.page == 1, "R2 passa para a página seguinte")
		await _trigger(JOY_AXIS_TRIGGER_LEFT)
		_check(studio.pager.page == 0, "L2 volta")
		_check(studio.tabs_pager != null and studio.tabs_pager.page_count() > 1, "Estúdio: a coluna de abas também é paginada (%d)" % studio.tabs_pager.page_count())
	await _pad(JOY_BUTTON_RIGHT_SHOULDER)
	_check(ui.garage_tab == 1, "RB vai para a Galeria")
	await _pad(JOY_BUTTON_RIGHT_SHOULDER)
	_check(ui.garage_tab == 2, "RB vai para a Loja")
	await _pad(JOY_BUTTON_LEFT_SHOULDER)
	_check(ui.garage_tab == 1, "LB volta para a Galeria")
	await _pad(JOY_BUTTON_B)
	_check(ui.screen == "home", "B volta para o início")
	# Configurações: LB/RB trocam abas, B fecha
	var settings := root.get_node("Settings") as GameSettings
	settings.open_menu()
	await process_frame
	var menu: SettingsMenu = settings._menu
	# Slider das configurações: B conclui a edição e a tela continua aberta
	var hint2 := root.get_node("Settings/FocusHint")
	menu._show_tab(SettingsMenu.TABS.find("ÁUDIO"))
	await process_frame
	var volume := menu.find_children("*", "HSlider", true, false).filter(func(n: Node) -> bool: return (n as Control).is_visible_in_tree())
	_check(not volume.is_empty(), "configurações: há sliders na aba de áudio")
	if not volume.is_empty():
		var vs := volume[0] as HSlider
		vs.grab_focus()
		await _pad(JOY_BUTTON_A)
		_check(hint2.call("editing") == vs, "configurações: A edita o slider")
		await _pad(JOY_BUTTON_B)
		await process_frame
		_check(settings.is_menu_open() and hint2.call("editing") == null, "configurações: B conclui a edição sem fechar a tela")
	menu._show_tab(0)
	await process_frame
	await _pad(JOY_BUTTON_RIGHT_SHOULDER)
	_check(menu.tab == 1, "configurações: RB vai para a próxima aba")
	await _pad(JOY_BUTTON_LEFT_SHOULDER)
	await _pad(JOY_BUTTON_LEFT_SHOULDER)
	_check(menu.tab == SettingsMenu.TABS.size() - 1, "configurações: LB dá a volta para a última aba")
	await _pad(JOY_BUTTON_B)
	await process_frame
	_check(not settings.is_menu_open(), "configurações: B fecha")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PlayerProfile.save_path))
	print("Falhas: %d" % failures)
	quit(1 if failures > 0 else 0)
