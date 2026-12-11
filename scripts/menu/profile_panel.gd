extends MultiplayerPanel
## Menu de perfil (o card do jogador no canto de cima à direita do menu leva até ele): PERFIL, CARD,
## RANKING e MISSÕES, que antes eram abas do multiplayer. Estende o MultiplayerPanel só para usar as
## mesmas peças (rótulos, seções, botões, o pedido ao servidor).
##
## Funciona como a garagem: vale o que a conta tem no servidor. Conectado, cada aba pede os dados e
## guarda uma cópia no arquivo da conta (Net.cache_set, por servidor); offline mostra a da última
## conexão, com o aviso e a hora. O ícone e o banner do card ficam no aparelho, como o carro, e o
## servidor confere a coleção ao conectar; nome e título são da conta e só mudam conectado.
##
## Sem class_name: o MenuUI carrega com preload.

const PAGES := [["profile", "PERFIL"], ["card", "CARD"], ["ranking", "RANKING"], ["missions", "MISSÕES"]]
## A aba aberta (lembrada entre as aberturas do menu).
static var page := "profile"
## Perfil de um amigo aberto pela lista de amigos ("" = o próprio).
static var friend := ""

var _missions_asked := false
var _rank_tab := "geral"
## Pista mostrada na aba "Volta mais rápida" do ranking.
var _rank_track := "monza"
var _ranking := {}
## Montagem atual (uma resposta do servidor que chega depois de outra montagem é descartada).
var _gen := 0
## Aba Card: a lista (StudioPanel só com a categoria Card) e o card de prévia ao lado.
var _card_row: HBoxContainer
var _studio: StudioPanel


func setup(p_ui: MenuUI) -> void:
	ui = p_ui
	net = get_node_or_null("/root/Net")
	add_theme_constant_override("separation", 10)
	_tabs = HBoxContainer.new()
	_tabs.name = "ProfileTabs"
	_tabs.add_theme_constant_override("separation", 6)
	add_child(_tabs)
	_scroll = ScrollContainer.new()
	_scroll.follow_focus = true
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(_scroll)
	_content = VBoxContainer.new()
	_content.name = "ProfileContent"
	_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content.add_theme_constant_override("separation", 8)
	_scroll.add_child(_content)
	_footer = HBoxContainer.new()
	_footer.visible = false
	add_child(_footer)
	if net:
		net.connection_changed.connect(func(_o: bool) -> void: _queue_rebuild())
		# (as missões acompanham a conta; o Card se refaz sozinho)
		net.account_changed.connect(func() -> void:
			if page == "missions":
				_queue_rebuild())
	_rebuild()


func _is_online() -> bool:
	return net != null and net.online


## LB/RB: a aba anterior/seguinte.
func step_page(dir: int) -> void:
	var ids: Array = PAGES.map(func(t: Array) -> String: return t[0])
	open_page(ids[posmod(ids.find(page) + dir, ids.size())])


func open_page(id: String) -> void:
	page = id
	friend = ""
	_missions_asked = false
	_rebuild()
	ui._focus_screen.call_deferred()


func _rebuild() -> void:
	_gen += 1
	for c in _tabs.get_children():
		c.queue_free()
	for c in _content.get_children():
		c.queue_free()
	if is_instance_valid(_card_row):
		_card_row.queue_free()
	_card_row = null
	_studio = null
	_scroll.visible = page != "card"
	ui.pad_actions = {}
	ui.set_hints([[JOY_BUTTON_A, "Selecionar"], [JOY_BUTTON_B, "Voltar"], [[JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER], "Abas"]])
	var lb := PAD.chip(JOY_BUTTON_LEFT_SHOULDER, 24.0)
	lb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_tabs.add_child(lb)
	for step: int in [-1, 1]:
		ui.pad_actions[JOY_BUTTON_LEFT_SHOULDER if step < 0 else JOY_BUTTON_RIGHT_SHOULDER] = step_page.bind(step)
	for t in PAGES:
		var b := Button.new()
		b.name = "Page_" + str(t[0])
		b.text = t[1]
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(0, 36)
		b.add_theme_font_override("font", Retro.display(700))
		b.add_theme_font_size_override("font_size", 12)
		if t[0] == "missions" and _is_online() and int(net.account.get("race_spins", 0)) > 0:
			b.text += " •"
		if t[0] == page:
			b.theme_type_variation = "PrimaryButton"
		b.pressed.connect(open_page.bind(str(t[0])))
		_tabs.add_child(b)
	var rb := PAD.chip(JOY_BUTTON_RIGHT_SHOULDER, 24.0)
	rb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_tabs.add_child(rb)
	var back := Button.new()
	back.name = "ProfileBack"
	back.text = "Voltar (Esc)"
	back.custom_minimum_size = Vector2(0, 36)
	back.pressed.connect(ui.close_profile)
	_tabs.add_child(back)
	match page:
		"card":
			_build_card_page()
		"ranking":
			_build_ranking()
		"missions":
			_build_missions()
		_:
			_build_profile()


## Offline: o aviso de que os dados são os da última conexão com o servidor (falso quando ainda não
## há cópia nenhuma: a aba diz o que fazer e para).
func _offline_note(key: String) -> bool:
	if _is_online():
		return true
	var at: int = net.cached_at(key) if net else 0
	if at <= 0:
		var what: String = {"profile": "o seu perfil", "ranking": "o ranking", "account": "as missões"}.get(key, "os dados")
		var none := _label("Offline. Conecte ao servidor uma vez para trazer %s; depois ele aparece aqui mesmo sem conexão." % what, "RetroMuted", 14)
		none.name = "OfflineNote"
		_content.add_child(none)
		return false
	var bias := int(Time.get_time_zone_from_system().get("bias", 0)) * 60
	var when := Time.get_datetime_string_from_unix_time(at + bias).replace("T", " ").substr(0, 16)
	var l := _label("Offline: dados da última conexão com o servidor (%s)." % when, "", 13, Retro.c("warn"))
	l.name = "OfflineNote"
	_content.add_child(l)
	return true


# ---------------------------------------------------------------------------
# Card: ícones, banners e títulos (a lista da garagem, só com esta categoria) e a prévia ao lado
# ---------------------------------------------------------------------------
func _build_card_page() -> void:
	_card_row = HBoxContainer.new()
	_card_row.name = "CardPage"
	_card_row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_card_row.add_theme_constant_override("separation", 24)
	add_child(_card_row)
	move_child(_card_row, _scroll.get_index())
	_studio = StudioPanel.new()
	_studio.name = "CardList"
	_studio.list_mode = true
	_studio.only_category = "card"
	_studio.menu = ui.menu
	_studio.on_go_shop = func(_roulette: String) -> void: ui.show_screen("tickets")
	_studio.custom_minimum_size = Vector2(MenuUI.GARAGE_LIST_W, 0)
	_studio.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_card_row.add_child(_studio)
	var car: F1Car = ui.menu.get("car") if ui.menu else null
	_studio.setup(car)
	var side := VBoxContainer.new()
	side.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	side.add_theme_constant_override("separation", 8)
	_card_row.add_child(side)
	# As duas versões: a do menu principal (ícone à direita, banner espelhado) e a da sala
	side.add_child(_label("NO MENU", "RetroKicker"))
	var menu_pc: Control = PLAYER_CARD.new()
	menu_pc.name = "CardPreviewMenu"
	menu_pc.set("icon_right", true)
	menu_pc.custom_minimum_size = Vector2(0, 104)
	side.add_child(menu_pc)
	side.add_child(_label("NA SALA (COMO OS OUTROS VEEM)", "RetroKicker"))
	var pc: Control = PLAYER_CARD.new()
	pc.name = "CardPreview"
	pc.custom_minimum_size = Vector2(0, 104)
	side.add_child(pc)
	var tip := _label("O ícone e o banner ficam neste aparelho, como o carro; ao conectar, o servidor confere se a sua conta tem cada um. O título é da conta e só muda conectado.", "RetroMuted", 12)
	side.add_child(tip)
	var refresh := func() -> void:
		if is_instance_valid(pc):
			pc.set("data", ui.card_data())
		if is_instance_valid(menu_pc):
			menu_pc.set("data", ui.card_data())
	refresh.call()
	var profile := get_node("/root/Profile") as PlayerProfile
	profile.changed.connect(refresh)
	pc.tree_exiting.connect(func() -> void: profile.changed.disconnect(refresh))
	if net:
		net.account_changed.connect(refresh)
		pc.tree_exiting.connect(func() -> void: net.account_changed.disconnect(refresh))


# ---------------------------------------------------------------------------
# Missões (servidor): as 3 do dia, a semana e as roletas do vencedor que faltam girar
# ---------------------------------------------------------------------------
func _build_missions() -> void:
	if not _offline_note("account"):
		return
	var online := _is_online()
	var acc: Dictionary = net.account if online else net.cached("account")
	var ms: Dictionary = acc.get("missions", {})
	_section("MISSÕES DE HOJE" if online else "MISSÕES (NA ÚLTIMA CONEXÃO)")
	var list: Array = ms.get("missions", [])
	if list.is_empty():
		_content.add_child(_label("Carregando missões…" if online else "Nenhuma missão guardada.", "RetroMuted"))
	for m: Dictionary in list:
		var panel := PanelContainer.new()
		panel.add_theme_stylebox_override("panel", Retro.panel_style(8.0, 0.7 if m.get("done", false) else 0.45))
		_content.add_child(panel)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		panel.add_child(row)
		var v := VBoxContainer.new()
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(v)
		v.add_child(_label(str(m.get("text", "")), "", 15, Retro.c("good") if m.get("done", false) else Retro.c("text")))
		var bar := ProgressBar.new()
		bar.show_percentage = false
		bar.custom_minimum_size = Vector2(0, 8)
		bar.max_value = maxi(int(m.get("goal", 1)), 1)
		bar.value = int(m.get("progress", 0))
		v.add_child(bar)
		var right := "✓ CONCLUÍDA" if m.get("done", false) else "%d / %d" % [int(m.get("progress", 0)), int(m.get("goal", 1))]
		row.add_child(_label(right, "RetroKicker", 12))
		row.add_child(_label("+%s" % PlayerProfile.format_credits(int(m.get("credits", 0))), "", 15, Retro.c("good")))
	var left := int(ms.get("reset_in", 0))
	if online and left > 0:
		_content.add_child(_label("Novas missões em %dh%02d (horário de Brasília). Contam as corridas online e as solo com a conta conectada." % [
			left / 3600, (left % 3600) / 60], "RetroMuted", 12))
	elif not online:
		_content.add_child(_label("As missões só andam com a conta conectada: as corridas offline não contam.", "RetroMuted", 12))
	_section("SEMANA")
	var done := int(ms.get("week_done", 0))
	var goal := maxi(int(ms.get("week_goal", 21)), 1)
	var wbar := ProgressBar.new()
	wbar.show_percentage = false
	wbar.custom_minimum_size = Vector2(0, 12)
	wbar.max_value = goal
	wbar.value = done
	_content.add_child(wbar)
	if ms.get("week_paid", false):
		_content.add_child(_label("Semana completa: prêmio recebido ✓", "", 14, Retro.c("good")))
	else:
		_content.add_child(_label("%d de %d missões da semana. Complete todas para ganhar %s %s e um prêmio exclusivo (título ou peça)." % [
			done, goal, PlayerProfile.format_credits(int(ms.get("week_credits", Missions.WEEK_CREDITS))), ShopCatalog.CURRENCY], "", 14))
	var spins := int(acc.get("race_spins", 0))
	var tickets := (get_node("/root/Profile") as PlayerProfile).tickets
	if spins > 0 or tickets > 0:
		_section("PRÊMIOS")
	if spins > 0:
		var row := _row(_content)
		row.add_child(_label("Roleta do vencedor para girar: %d" % spins, "", 15, ShopCatalog.RARITY_COLORS[4]))
		if online:
			var b := _button("GIRAR", func() -> void:
				var wheel := PrizeWheel.new()
				get_tree().root.add_child(wheel)
				wheel.closed.connect(_queue_rebuild))
			b.theme_type_variation = "PrimaryButton"
			row.add_child(b)
		else:
			row.add_child(_label("gire conectado", "RetroMuted", 12))
	if tickets > 0:
		_content.add_child(_label("Tickets das roletas: %d (use em TICKETS, no menu principal)" % tickets, "", 14))
	# O dia pode ter virado com o menu aberto: pede as missões de novo
	if online and not _missions_asked:
		_missions_asked = true
		var r := await _ask("missions", {})
		if r.has("missions") and is_inside_tree() and _is_online():
			net.account["missions"] = r
			if page == "missions":
				_queue_rebuild()


# ---------------------------------------------------------------------------
# Ranking
# ---------------------------------------------------------------------------
func _build_ranking() -> void:
	var gen := _gen
	var sub := _row(_content, 6)
	for t in Ranking.TABS:
		var b := _button(t[1], func() -> void:
			_rank_tab = t[0]
			_queue_rebuild())
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if t[0] == _rank_tab:
			b.theme_type_variation = "PrimaryButton"
		sub.add_child(b)
	if not _offline_note("ranking"):
		return
	var hint := {"geral": "Cada aba vale até 1.000 pontos: a fração do líder da aba (na volta mais rápida vale Monza).",
		"wins": "Vitórias em qualquer corrida.", "earned": "Créditos ganhos desde sempre.",
		"best_lap": "Recorde de cada jogador na pista escolhida (menor é melhor)."}
	_content.add_child(_label(hint.get(_rank_tab, ""), "RetroMuted", 12))
	if _rank_tab == "best_lap":
		# Uma lista por pista
		var pick := _row(_content, 8)
		pick.add_child(_label("PISTA", "RetroKicker"))
		var tracks := OptionButton.new()
		tracks.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		for t: Dictionary in RaceSettings.TRACKS:
			tracks.add_item(str(t["name"]))
			if t["id"] == _rank_track:
				tracks.selected = tracks.item_count - 1
		tracks.item_selected.connect(func(i: int) -> void:
			_rank_track = str(RaceSettings.TRACKS[i]["id"])
			_queue_rebuild())
		pick.add_child(tracks)
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 3)
	_content.add_child(list)
	if _ranking.is_empty():
		if _is_online():
			var r: Dictionary = await net.request("ranking")
			if not is_instance_valid(list) or gen != _gen:
				return
			if r.get("ok", true) == false:
				list.add_child(_label(str(r.get("error", "")), "", 14, Retro.c("bad")))
				return
			_ranking = r
			net.cache_set("ranking", r)
			# O servidor guarda por 15 s; pede de novo da próxima vez que abrir a aba
			get_tree().create_timer(NetProtocol.RANKING_CACHE_S).timeout.connect(func() -> void: _ranking = {})
		else:
			_ranking = net.cached("ranking")
	var view: Dictionary = _ranking.get("tabs", {}).get(Ranking.lap_tab(_rank_track) if _rank_tab == "best_lap" else _rank_tab, {})
	var rows: Array = view.get("rows", [])
	var me := str(_ranking.get("me", net.account.get("id", "")))
	if rows.is_empty():
		list.add_child(_label("Ninguém pontuou ainda nesta aba.", "RetroMuted"))
	for row: Dictionary in rows:
		_rank_row(list, row, row["id"] == me)
	if view.get("you") != null:
		list.add_child(_label("···", "RetroMuted"))
		_rank_row(list, view["you"], true)


func _rank_row(list: VBoxContainer, row: Dictionary, mine: bool) -> void:
	var r := _row(list)
	var pos := _label("%d" % int(row["pos"]), "", 16)
	pos.custom_minimum_size = Vector2(44, 0)
	pos.add_theme_font_override("font", Retro.display(800))
	if int(row["pos"]) <= 3:
		pos.add_theme_color_override("font_color", [Color("ffd319"), Color("d6dbe4"), Color("e08a4a")][int(row["pos"]) - 1])
	r.add_child(pos)
	var n := _label(str(row["name"]) + ("  (você)" if mine else ""), "", 15, Retro.c("accent_2") if mine else Color(0, 0, 0, 0))
	n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	r.add_child(n)
	var v := float(row["value"])
	var text := ""
	match _rank_tab:
		"best_lap":
			text = RaceManager.format_time(v)
		"earned":
			text = "%s %s" % [PlayerProfile.format_credits(int(v)), ShopCatalog.CURRENCY]
		"wins":
			text = "%d (%d corridas)" % [int(v), int(row.get("detail", {}).get("races", 0))]
		_:
			text = "%d pts" % int(v)
	var val := _label(text, "", 15)
	val.add_theme_font_override("font", Retro.display(700))
	r.add_child(val)


# ---------------------------------------------------------------------------
# Perfil: o próprio (conectado ou a cópia da última conexão) ou o de um amigo (só conectado)
# ---------------------------------------------------------------------------
func _build_profile() -> void:
	var gen := _gen
	if friend != "" and not _is_online():
		friend = ""
	var p := {}
	if _is_online():
		var r: Dictionary = await net.request("profile_of", {"id": friend} if friend != "" else {})
		if not is_inside_tree() or gen != _gen:
			return
		if r.get("ok", true) == false:
			_content.add_child(_label(str(r.get("error", "")), "", 14, Retro.c("bad")))
			if friend != "":
				_content.add_child(_button("← Meu perfil", func() -> void:
					friend = ""
					_rebuild()))
			return
		p = r
		if p.get("own", false):
			net.cache_set("profile", p)
	else:
		if not _offline_note("profile"):
			_content.add_child(_button("Escolher o card", open_page.bind("card"), true))
			return
		p = net.cached("profile")
	var own: bool = p.get("own", false)
	var online := _is_online()
	if not own:
		_content.add_child(_button("← Meu perfil", func() -> void:
			friend = ""
			_rebuild()))
	# Card do jogador (o cartão que aparece nas salas): ícone e banner ganhos nas roletas
	var pc := PLAYER_CARD.new()
	pc.name = "PlayerCard"
	if own:
		# (o ícone e o banner equipados neste aparelho; nome, título e nível da conta)
		var d := ui.card_data()
		d["name"] = str(p.get("name", d["name"]))
		d["title"] = str(p.get("title", d["title"]))
		d["level"] = int(p.get("level", d["level"]))
		pc.data = d
	else:
		pc.data = {"name": str(p.get("name", "")), "title": str(p.get("title", "")), "level": int(p.get("level", 1)),
			"behavior": int(p.get("behavior", Behavior.START)), "wins": int(p.get("wins", 0)), "me": false,
			"icon": str(p.get("icon", "")), "banner": str(p.get("banner", ""))}
	pc.custom_minimum_size = Vector2(0, 104)
	# (a versão do menu principal: ícone à direita e o banner espelhado)
	pc.icon_right = true
	_content.add_child(pc)
	if own:
		var edit_card := _row(_content)
		_spacer(edit_card)
		var eb := _button("Editar o card", open_page.bind("card"))
		eb.name = "EditCard"
		edit_card.add_child(eb)
	var score := int(p.get("behavior", Behavior.START))
	_content.add_child(_label("Comportamento %d de %d (%s). Cai com as colisões em que %s o culpado nas corridas online; sobe a cada corrida completada sem causar nenhuma. Decide a posição de largada." % [
		score, Behavior.MAX, Behavior.band_name(score), "você é" if own else "o piloto é"], "RetroMuted", 12))
	var card := _card()
	var top := _row(card)
	top.add_child(_level_badge(int(p.get("level", 1))))
	var n := _label(str(p.get("name", "")), "", 22)
	n.add_theme_font_override("font", Retro.display(800))
	top.add_child(n)
	if online:
		top.add_child(_status_dot(p.get("online", false), p.get("in_race", false)))
	_spacer(top)
	top.add_child(_label(str(p.get("code", "")), "RetroMuted"))
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(0, 8)
	bar.max_value = maxi(int(p.get("xp_next", 1)), 1)
	bar.value = int(p.get("xp", 0))
	card.add_child(bar)
	# Recordes por pista (servidor antigo só manda o de Monza, em best_lap)
	var records: Dictionary = p.get("records", {"monza": float(p.get("best_lap", 0.0))} if float(p.get("best_lap", 0.0)) > 0.0 else {})
	if p.has("earned"):
		card.add_child(_label("Ganhos: %s %s (só você vê)" % [PlayerProfile.format_credits(int(p["earned"])), ShopCatalog.CURRENCY],
			"RetroMuted", 13))
	if own and online:
		var edit_row := _row(card)
		edit_row.add_child(_label("NOME", "RetroKicker"))
		var name_edit := LineEdit.new()
		name_edit.text = str(p.get("name", ""))
		name_edit.max_length = NetProtocol.NAME_MAX
		name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		edit_row.add_child(name_edit)
		edit_row.add_child(_button("Salvar", func() -> void:
			var r := await _ask("set_name", {"name": name_edit.text})
			if r.get("ok", false):
				net.set_local_name(str(r["name"]))
				ui.toast("Nome salvo")
				_queue_rebuild()))
		var title_row := _row(card)
		title_row.add_child(_label("TÍTULO", "RetroKicker"))
		var o := OptionButton.new()
		o.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		o.add_item("(nenhum)")
		var titles: Array = Array(net.account.get("titles", PackedStringArray()))
		for t in titles:
			o.add_item(str(t))
			if str(t) == str(p.get("title", "")):
				o.selected = o.item_count - 1
		var preview := _title_label(str(p.get("title", "")), 15)
		o.item_selected.connect(func(i: int) -> void:
			preview.text = "" if i == 0 else str(titles[i - 1])
			preview.grade = maxi(Progression.title_grade(preview.text), 1)
			var chosen := "" if i == 0 else str(titles[i - 1])
			var r := await _ask("set_title", {"title": chosen})
			if r.get("ok", false) and _is_online():
				net.account["title"] = chosen
				net.account_changed.emit())
		title_row.add_child(o)
		title_row.add_child(preview)
	elif str(p.get("title", "")) != "":
		card.add_child(_title_label(str(p["title"]), 15))
	if own and not online:
		card.add_child(_label("Nome e título são da conta: mudam conectado ao servidor.", "RetroMuted", 12))
	# Recorde (melhor volta) em cada pista
	_section("RECORDES POR PISTA (%d/%d)" % [records.size(), RaceSettings.TRACKS.size()])
	var rg := GridContainer.new()
	rg.columns = 4
	rg.add_theme_constant_override("h_separation", 14)
	rg.add_theme_constant_override("v_separation", 2)
	_content.add_child(rg)
	for t: Dictionary in RaceSettings.TRACKS:
		var best := float(records.get(t["id"], 0.0))
		var tn := _label(str(t["name"]), "" if best > 0.0 else "RetroMuted", 13)
		tn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		rg.add_child(tn)
		var tv := _label(RaceManager.format_time(best) if best > 0.0 else "sem tempo", "" if best > 0.0 else "RetroMuted", 13)
		if best > 0.0:
			tv.add_theme_font_override("font", Retro.display(700))
		tv.custom_minimum_size = Vector2(84, 0)
		rg.add_child(tv)
	# Como você pilota (últimas 10 corridas; 0,5 sem histórico)
	_section("COMO %s PILOTA" % ("VOCÊ" if own else str(p.get("name", "")).to_upper()))
	var traits: Array = p.get("traits", [])
	var tg := GridContainer.new()
	tg.columns = 2
	tg.add_theme_constant_override("h_separation", 12)
	_content.add_child(tg)
	for k in mini(traits.size(), Progression.TRAITS.size()):
		tg.add_child(_label(Progression.TRAITS[k], "", 13))
		var tb := ProgressBar.new()
		tb.show_percentage = false
		tb.max_value = 1.0
		tb.step = 0.01
		tb.value = float(traits[k])
		tb.custom_minimum_size = Vector2(0, 10)
		tb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		tg.add_child(tb)
	# Últimas corridas
	_section("ÚLTIMAS CORRIDAS")
	var history: Array = p.get("history", [])
	if history.is_empty():
		_content.add_child(_label("Nenhuma corrida ainda.", "RetroMuted"))
	for h: Dictionary in history:
		var bias := int(Time.get_time_zone_from_system().get("bias", 0)) * 60
		var when := Time.get_datetime_string_from_unix_time(int(h.get("t", 0)) + bias).replace("T", " ").substr(0, 16)
		var result := "%dº de %d" % [int(h.get("pos", 0)), int(h.get("total", 0))] if h.get("finished", false) else "não terminou"
		var where := RaceSettings.track_name(str(h["track"])) if h.has("track") else "Monza"
		var line := "%s  ·  %s  ·  %s  ·  %s  ·  %d voltas  ·  melhor %s%s" % [when, where, "online" if h.get("kind", "") == "online" else "solo", result,
			int(h.get("laps", 0)), RaceManager.format_time(float(h.get("best_lap", 0.0))),
			("  ·  +%s" % PlayerProfile.format_credits(int(h["credits"]))) if own and h.has("credits") else ""]
		_content.add_child(_label(line, "", 13))
	# Conquistas
	var ach: Array = p.get("achievements", [])
	_section("CONQUISTAS (%d/%d)" % [ach.filter(func(a: Dictionary) -> bool: return a["done"]).size(), ach.size()])
	var ag := GridContainer.new()
	ag.columns = 3
	ag.add_theme_constant_override("h_separation", 8)
	ag.add_theme_constant_override("v_separation", 8)
	_content.add_child(ag)
	for a: Dictionary in ach:
		var panel := PanelContainer.new()
		panel.add_theme_stylebox_override("panel", Retro.panel_style(8.0, 0.35 if not a["done"] else 0.7))
		panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		ag.add_child(panel)
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 0)
		panel.add_child(v)
		var color: Color = Progression.GRADE_COLORS[clampi(int(a["grade"]) - 1, 0, 4)]
		v.add_child(_label(str(a["name"]), "", 13, color if a["done"] else Retro.c("muted")))
		v.add_child(_label("%s / %s" % [_short(int(a["value"])), _short(int(a["goal"]))] if not a["done"] else "Título: " + str(a["title"]), "RetroMuted", 11))
		var prize := "%s %s" % [PlayerProfile.format_credits(int(a.get("credits", 0))), ShopCatalog.CURRENCY]
		if str(a.get("item", "")) != "":
			prize += " e " + str(ShopCatalog.item(str(a["item"])).get("name", ""))
		panel.tooltip_text = "%s — meta %d. Libera o título \"%s\" e paga %s." % [a["name"], int(a["goal"]), a["title"], prize]
