extends SceneTree
## Dica de seleção dos menus e navegação por controle (sem janela):
##   godot --headless --path . -s res://tests/menu_focus_test.gd
## * existe um só marcador de seleção (Settings/FocusHint); passar de um item para outro toca o
##   toque de seleção uma vez por troca e o marcador vai para o item em foco;
## * numa grade de opções com duas colunas, como a da sala (rótulo, opção, rótulo, opção), os
##   quatro lados andam na direção apertada (MultiplayerPanel.link_spatial): BAIXO desce pela
##   coluna, DIREITA passa para a do lado e na ponta o foco fica onde está; um grupo fixo (o
##   rodapé) conta como abaixo do conteúdo, mesmo estando acima dele na tela;
## * ESQUERDA/DIREITA só movem o foco: não trocam o valor de um seletor nem de uma caixa de marcar;
## * controle deslizante: os lados passam por ele sem mexer no valor; A entra na edição (aí os
##   lados ajustam), B conclui sem sair do lugar; a dica acompanha ("A editar" / "ajustar");
## * com o mouse o marcador some e trocar de foco não toca;
## * paginador (scripts/ui/paged_box.gd): conteúdo mais alto que o espaço vira páginas sem cortar
##   item ao meio; o foco abre a página do item; flip() passa a página e leva o foco junto.

const PANEL := preload("res://scripts/menu/multiplayer_panel.gd")
const PAGED_BOX := preload("res://scripts/ui/paged_box.gd")

var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, msg: String) -> void:
	print(("  OK   " if ok else "  FALHA ") + msg)
	if not ok:
		failures += 1


func _press(action: String) -> void:
	var ev := InputEventAction.new()
	ev.action = action
	ev.pressed = true
	Input.parse_input_event(ev)
	await process_frame
	await process_frame
	var up := InputEventAction.new()
	up.action = action
	up.pressed = false
	Input.parse_input_event(up)
	# (o toque de seleção tem um intervalo mínimo: ninguém navega mais rápido que isto)
	await create_timer(0.07).timeout


func _focus() -> Control:
	return root.gui_get_focus_owner()


func _run() -> void:
	var hint := root.get_node_or_null("Settings/FocusHint")
	_check(hint != null, "o marcador de seleção dos menus existe (um só, no Settings)")
	if hint == null:
		print("Falhas: %d" % failures)
		quit(1)
		return
	# Uma grade como a da sala: rótulo, opção, rótulo, opção
	var holder := Control.new()
	holder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(holder)
	var grid := GridContainer.new()
	grid.columns = 4
	grid.position = Vector2(100, 100)
	holder.add_child(grid)
	var controls: Array[Control] = []
	var chosen := []
	for k in 6:
		var label := Label.new()
		label.text = "OPÇÃO %d" % k
		grid.add_child(label)
		var c: Control
		if k == 3 or k == 4:
			c = CheckBox.new()
			(c as CheckBox).text = "Sim"
			(c as CheckBox).button_pressed = true
		else:
			var o := OptionButton.new()
			for i in 3:
				o.add_item("valor %d" % i)
			o.item_selected.connect(func(i: int) -> void: chosen.append([k, i]))
			c = o
		c.custom_minimum_size = Vector2(160, 30)
		grid.add_child(c)
		controls.append(c)
	# Um rodapé fixo: na tela fica ACIMA da grade (como quando o conteúdo rola para baixo dele), mas
	# é o segundo grupo e conta como abaixo
	var footer := HBoxContainer.new()
	footer.position = Vector2(100, 40)
	holder.add_child(footer)
	var go := Button.new()
	go.text = "LARGAR"
	footer.add_child(go)
	await process_frame
	await process_frame
	PANEL.link_spatial([grid, footer])
	controls[0].grab_focus()
	await process_frame
	print("== Os quatro lados andam na direção apertada ==")
	var ticks0 := int(hint.get("ticks"))
	var order := [0]
	for action: String in ["ui_down", "ui_down", "ui_right", "ui_up", "ui_up"]:
		await _press(action)
		order.append(controls.find(_focus()))
	_check(order == [0, 2, 4, 5, 3, 1], "BAIXO desce pela coluna, DIREITA passa para a do lado e CIMA sobe por ela (%s)" % [order])
	_check(int(hint.get("ticks")) - ticks0 == 5, "um toque de seleção por troca (%d em 5)" % (int(hint.get("ticks")) - ticks0))
	await create_timer(0.3).timeout
	var marker: Rect2 = hint.call("marker_rect")
	_check(bool(hint.call("showing")) and marker.position.distance_to(controls[1].get_global_rect().position) < 2.0,
		"o marcador está no item em foco (%s)" % marker.position)
	await _press("ui_right")
	_check(_focus() == controls[1], "DIREITA na última coluna: o foco fica onde está")
	# Cada lado só leva a quem está daquele lado (o rodapé é o grupo de baixo)
	var wrong := 0
	for c in controls:
		for side: int in [SIDE_LEFT, SIDE_RIGHT, SIDE_BOTTOM]:
			var n := c.find_valid_focus_neighbor(side as Side)
			if n == null or n == c or n == go:
				continue
			var d := n.get_global_rect().get_center() - c.get_global_rect().get_center()
			if (side == SIDE_LEFT and d.x >= 0.0) or (side == SIDE_RIGHT and d.x <= 0.0) or (side == SIDE_BOTTOM and d.y <= 0.0):
				wrong += 1
	_check(wrong == 0, "nenhum lado leva a um item que está do outro lado (%d)" % wrong)
	controls[4].grab_focus()
	await process_frame
	await _press("ui_down")
	_check(_focus() == go, "BAIXO da última linha chega ao rodapé (o segundo grupo), mesmo com ele acima na tela")
	await _press("ui_down")
	_check(_focus() == go, "BAIXO no rodapé: o foco fica onde está")
	await _press("ui_up")
	_check(_focus() == controls[4], "CIMA do rodapé volta para a última linha")
	controls[3].grab_focus()
	await process_frame
	print("== Os lados só movem o foco ==")
	var box := controls[3] as CheckBox
	await _press("ui_left")
	_check(box.button_pressed and _focus() == controls[2], "caixa de marcar: ESQUERDA vai para a opção ao lado, sem desmarcar")
	var option := controls[2] as OptionButton
	await _press("ui_right")
	_check(option.selected == 0 and chosen.is_empty() and _focus() == box, "seletor: DIREITA vai para a opção ao lado, sem trocar o valor")
	print("== Controle deslizante: A edita, B conclui ==")
	var row := HBoxContainer.new()
	row.position = Vector2(100, 320)
	holder.add_child(row)
	var before := Button.new()
	before.text = "antes"
	row.add_child(before)
	var slider := HSlider.new()
	slider.custom_minimum_size = Vector2(220, 24)
	slider.min_value = 0.0
	slider.max_value = 10.0
	slider.step = 1.0
	slider.value = 5.0
	row.add_child(slider)
	var after := Button.new()
	after.text = "depois"
	row.add_child(after)
	await process_frame
	await process_frame
	before.grab_focus()
	await process_frame
	await _press("ui_right")
	_check(_focus() == slider and is_equal_approx(slider.value, 5.0), "DIREITA chega ao slider")
	_check(str(hint.call("hint_text")).contains("editar"), "em foco, a dica diz como editar (\"%s\")" % hint.call("hint_text"))
	await _press("ui_right")
	_check(_focus() == after and is_equal_approx(slider.value, 5.0), "DIREITA de novo passa pelo slider sem mexer no valor")
	await _press("ui_left")
	_check(_focus() == slider and is_equal_approx(slider.value, 5.0), "ESQUERDA volta ao slider, valor intacto")
	await _press("ui_accept")
	_check(hint.call("editing") == slider, "A entra na edição")
	_check(str(hint.call("hint_text")).contains("ajustar"), "editando, a dica muda (\"%s\")" % hint.call("hint_text"))
	await _press("ui_right")
	await _press("ui_right")
	_check(is_equal_approx(slider.value, 7.0) and _focus() == slider, "editando, DIREITA ajusta o valor e o foco fica (%.0f)" % slider.value)
	await _press("ui_left")
	_check(is_equal_approx(slider.value, 6.0), "ESQUERDA diminui")
	await _press("ui_cancel")
	_check(hint.call("editing") == null and _focus() == slider and is_equal_approx(slider.value, 6.0), "B conclui a edição: o foco continua no slider e o valor fica")
	await _press("ui_left")
	_check(_focus() == before and is_equal_approx(slider.value, 6.0), "depois de concluir, ESQUERDA sai do slider")
	print("== Com o mouse ==")
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = Vector2(5, 5)
	Input.parse_input_event(click)
	await process_frame
	await process_frame
	var ticks1 := int(hint.get("ticks"))
	controls[0].grab_focus()
	await process_frame
	await process_frame
	_check(not bool(hint.call("showing")) and int(hint.get("ticks")) == ticks1, "com o mouse o marcador some e a troca de foco não toca")
	holder.queue_free()
	await process_frame
	await _pager()
	print("Falhas: %d" % failures)
	quit(1 if failures > 0 else 0)


## Paginador: 30 botões de 40 px em duas colunas num espaço de 300 px.
func _pager() -> void:
	print("== Paginador ==")
	var frame := VBoxContainer.new()
	frame.position = Vector2(60, 60)
	frame.size = Vector2(340, 300)
	root.add_child(frame)
	var pager := PAGED_BOX.new()
	pager.size_flags_vertical = Control.SIZE_EXPAND_FILL
	frame.add_child(pager)
	var grid := GridContainer.new()
	grid.columns = 2
	var buttons: Array[Button] = []
	for k in 30:
		var b := Button.new()
		b.text = "item %d" % k
		b.custom_minimum_size = Vector2(150, 40)
		grid.add_child(b)
		buttons.append(b)
	pager.set_content(grid)
	for i in 8:
		await process_frame
	var pages: int = pager.page_count()
	_check(pages >= 3 and pager.page == 0, "conteúdo mais alto que o espaço vira páginas (%d)" % pages)
	var window: Control = pager.get_node("Window")
	var clip: Control = window.get_node("Page")
	# Nenhum item cortado: cada botão ou está inteiro dentro da página à mostra ou inteiro fora
	var whole := true
	var shown := 0
	for b in buttons:
		var r := b.get_global_rect()
		var page_rect := clip.get_global_rect()
		var inside := r.position.y >= page_rect.position.y - 0.5 and r.end.y <= page_rect.end.y + 0.5
		var outside := r.end.y <= page_rect.position.y + 0.5 or r.position.y >= page_rect.end.y - 0.5
		if inside:
			shown += 1
		if not inside and not outside:
			whole = false
	_check(whole and shown >= 8, "a página mostra linhas inteiras, sem cortar item ao meio (%d itens)" % shown)
	_check(clip.get_global_rect().end.y <= window.get_global_rect().end.y + 0.5, "a página cabe no espaço")
	_check((pager.get_node("PageBar") as Control).visible, "a barra de páginas aparece")
	# O foco num item de outra página abre a página dele
	buttons[29].grab_focus()
	for i in 6:
		await process_frame
	_check(pager.page == pages - 1 and pager.on_page(buttons[29]), "focar o último item abre a última página (%d)" % pager.page)
	# flip() volta uma página e leva o foco para o primeiro item dela
	pager.flip(-1)
	for i in 6:
		await process_frame
	var owner := _focus()
	_check(pager.page == pages - 2 and owner is Button and pager.on_page(owner), "flip(-1) volta uma página e o foco vai para um item dela")
	pager.reset()
	await process_frame
	_check(pager.page == 0, "reset() volta para a primeira página")
	# Conteúdo que cabe: uma página, sem barra
	for k in range(4, 30):
		buttons[k].queue_free()
	for i in 8:
		await process_frame
	_check(pager.page_count() == 1 and not (pager.get_node("PageBar") as Control).visible, "conteúdo que cabe inteiro: uma página só, sem barra")
	frame.queue_free()
	await process_frame
