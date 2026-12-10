class_name MultiplayerPanel
extends VBoxContainer
## Tela de multiplayer do menu principal (regras do documento do Pokeru, adaptadas para corridas):
##
## * SALAS: corrida rápida (fila), criar sala Custom (nome, senha), lista de salas abertas (e das que
##   estão correndo, para assistir); dentro da sala: pilotos (pronto, anfitrião, nível, título,
##   "+ amigo"), observadores (só assistem, sem carro), ajustes do anfitrião, convidar amigo online,
##   largar.
## * AMIGOS: seu código (ABC-234), adicionar por código, pedidos recebidos/enviados, lista com
##   presença (online / em corrida), perfil, chamar para o grupo ou para a sala, desfazer amizade.
## * GRUPO: até 4; só o líder convida e escolhe a partida (contra bots, fila ou Custom).
## * RANKING: Geral, Vitórias, Ganhos, Volta mais rápida (50 linhas + a sua).
## * PERFIL: nome, título, nível, "como você pilota", últimas corridas e conquistas.
## * SERVIDOR: endereço (IPv4, IPv6 ou nome), servidores salvos com nome, últimas conexões e
##   HOSPEDAR: abrir um servidor neste computador (LocalHost), ver quem está nele, tirar jogadores,
##   endereços para os amigos, UPnP e o log.
## Sem conexão: mostra só a parte do servidor (o solo continua offline).

const TABS := [["rooms", "SALAS"], ["friends", "AMIGOS"], ["party", "GRUPO"], ["missions", "MISSÕES"], ["ranking", "RANKING"],
	["profile", "PERFIL"], ["server", "SERVIDOR"]]
const DIFFICULTIES := ["Fácil", "Médio", "Difícil", "Mista"]
const PAD := preload("res://scripts/ui/pad_hints.gd")
const SERVER_PROBE := preload("res://scripts/net/server_probe.gd")
const PLAYER_CARD := preload("res://scripts/ui/player_card.gd")
const CardArt := preload("res://scripts/ui/card_art.gd")
const Behavior := preload("res://scripts/net/behavior.gd")
const Tournament := preload("res://scripts/net/tournament.gd")
const Weather := preload("res://scripts/race/weather.gd")
const TyreStock := preload("res://scripts/net/tyre_stock.gd")

static var tab := "rooms"
## Sala: "stage" = a vitrine (os carros dos pilotos na garagem) ou "settings" = os ajustes da sala
## (pista, voltas, classificatória, senha), na tela de duas colunas.
static var room_view := "stage"
## Sala em lista (mais de quatro pilotos): o piloto escolhido, cujo cartão e carro aparecem.
static var stage_pick := ""
## Até quantos pilotos a sala mostra os carros lado a lado; acima disso, a lista.
const STAGE_ROW_MAX := 4
## Aba Servidor: a engrenagem está aberta (outro endereço, salvos, histórico e hospedar)?
static var server_advanced := false
## Última sonda do servidor oficial ("", "checking", "up", "down") e quando foi (ms).
static var _probe_state := ""
static var _probe_at := -1000000

var ui: MenuUI
var net: Node
var _header: VBoxContainer
var _tabs: HBoxContainer
var _content: VBoxContainer
var _scroll: ScrollContainer
## Rodapé fixo (fora da rolagem): as ações da sala (pronto, assistir, largar, sair).
var _footer: HBoxContainer
var _missions_asked := false
var _friends := {}
var _rank_tab := "geral"
## Pista mostrada na aba "Volta mais rápida" do ranking.
var _rank_track := "monza"
var _ranking := {}
var _profile_view := {}
var _confirm_remove := ""
var _rebuild_queued := false
## Sala em que o jogador está (para saber quando ele entra/sai, e não a cada atualização dela).
var _room_id := ""
## A vitrine da sala (fora do painel, sobre a garagem) e o modo dela: "row" ou "list".
var _stage: Control
var stage_mode := ""
## Carrossel de pistas da sala (o novo, ao refazer a tela, continua o giro deste).
var _carousel: TrackCarousel
## Torneio: a pista que o carrossel mostra agora (a que o botão ADICIONAR põe na lista).
var _tour_pick := ""
var _host_box: VBoxContainer
var _host_log: Label
var _host_uptime: Label
var _address_edit: LineEdit
var _name_edit: LineEdit
## Cartão do servidor oficial: a bolinha e o texto do estado (atualizados sem refazer a tela).
var _official_dot: Label
var _official_status: Label
var _probe: Node
var _status_clock := 0.0


func setup(p_ui: MenuUI) -> void:
	ui = p_ui
	net = get_node_or_null("/root/Net")
	add_theme_constant_override("separation", 10)
	_header = VBoxContainer.new()
	_header.add_theme_constant_override("separation", 4)
	add_child(_header)
	_tabs = HBoxContainer.new()
	_tabs.add_theme_constant_override("separation", 6)
	add_child(_tabs)
	_scroll = ScrollContainer.new()
	_scroll.follow_focus = true
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(_scroll)
	_content = VBoxContainer.new()
	_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content.add_theme_constant_override("separation", 8)
	_scroll.add_child(_content)
	_footer = HBoxContainer.new()
	_footer.add_theme_constant_override("separation", 10)
	_footer.visible = false
	add_child(_footer)
	if net:
		_room_id = str((net.room as Dictionary).get("id", ""))
		net.message.connect(_on_message)
		net.connection_changed.connect(func(_o: bool) -> void: _queue_rebuild())
		net.account_changed.connect(_build_header)
		net.servers_changed.connect(func() -> void:
			if tab == "server" or not net.online:
				_queue_rebuild())
		if net.local_host:
			net.local_host.changed.connect(_build_host)
			net.local_host.log_added.connect(func(_l: String) -> void: _update_host_log())
	_rebuild()


## Reconstrução pedida por uma mensagem do servidor (não pelo jogador): a tela continua na mesma
## rolagem e com o foco no mesmo lugar.
func _queue_rebuild() -> void:
	if _rebuild_queued:
		return
	_rebuild_queued = true
	(func() -> void:
		_rebuild_queued = false
		if not is_inside_tree():
			return
		var scroll := _scroll.scroll_vertical
		var owner := get_viewport().gui_get_focus_owner()
		var focus_index := _focusables().find(owner) if owner != null and is_ancestor_of(owner) else -1
		_rebuild()
		await get_tree().process_frame
		if not is_inside_tree():
			return
		_scroll.scroll_vertical = scroll
		if focus_index >= 0:
			var list := _focusables()
			if not list.is_empty():
				list[mini(focus_index, list.size() - 1)].grab_focus()).call_deferred()


func _focusables() -> Array[Control]:
	var out: Array[Control] = []
	if is_instance_valid(_stage) and not _stage.is_queued_for_deletion():
		# (na vitrine o painel está escondido: os controles são os dela)
		_collect_focusable(_stage, out)
		return out
	_collect_focusable(self, out)
	return out


## Liga os quatro lados (CIMA, BAIXO, ESQUERDA, DIREITA) de cada controle ao vizinho daquele lado
## pela posição na tela: dos que estão inteiros para aquele lado, o mais próximo — de preferência
## na mesma linha (para os lados) ou na mesma coluna (para cima e para baixo). O foco anda sempre
## na direção apertada: BAIXO na coluna da corrida desce por ela, sem passar para a dos pilotos, e
## DIREITA leva à coluna ao lado. A busca padrão do motor mede a distância entre retângulos, e um
## controle largo logo acima (o carrossel de pistas sobre a grade de opções) ganhava do vizinho da
## mesma linha.
## `groups`: os contêineres da tela, de cima para baixo (as abas, o conteúdo que rola, o rodapé
## fixo). Cada grupo conta como inteiro abaixo do anterior, mesmo quando o conteúdo é mais alto que
## a rolagem e o fim dele cai, na tela, abaixo do rodapé.
## Sem vizinho de um lado: para os lados e para baixo o foco fica onde está; para cima vale a busca
## do motor. Chamar depois que a tela assentar (as posições precisam valer).
static func link_spatial(groups: Array) -> void:
	var list: Array[Control] = []
	var rects: Array[Rect2] = []
	var floor_y := -INF
	for group: Variant in groups:
		if not is_instance_valid(group) or not (group as Node).is_inside_tree():
			continue
		if group is Control and not (group as Control).is_visible_in_tree():
			continue
		var part: Array[Control] = []
		_collect_focusable(group as Node, part)
		if part.is_empty():
			continue
		var top := INF
		for c in part:
			top = minf(top, c.get_global_rect().position.y)
		var shift := maxf(floor_y + 1.0 - top, 0.0) if floor_y > -INF else 0.0
		for c in part:
			var r := c.get_global_rect()
			r.position.y += shift
			list.append(c)
			rects.append(r)
		for k in range(rects.size() - part.size(), rects.size()):
			floor_y = maxf(floor_y, rects[k].end.y)
	for i in list.size():
		var c := list[i]
		var me := rects[i]
		for side: int in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
			var sideways := side == SIDE_LEFT or side == SIDE_RIGHT
			var best := -1
			var best_score := INF
			for k in list.size():
				if k == i:
					continue
				var r := rects[k]
				# Distância na direção apertada (só vale quem está inteiro para aquele lado)
				var gap := 0.0
				match side:
					SIDE_LEFT:
						gap = me.position.x - r.end.x
					SIDE_RIGHT:
						gap = r.position.x - me.end.x
					SIDE_TOP:
						gap = me.position.y - r.end.y
					_:
						gap = r.position.y - me.end.y
				if gap < -2.0:
					continue
				# Distância entre as duas faixas na outra direção (0 = mesma linha ou mesma coluna)
				var apart := maxf(maxf(r.position.y - me.end.y, me.position.y - r.end.y), 0.0) if sideways \
					else maxf(maxf(r.position.x - me.end.x, me.position.x - r.end.x), 0.0)
				# (no empate, o que tem o centro mais alinhado)
				var off := absf(r.get_center().y - me.get_center().y) if sideways else absf(r.get_center().x - me.get_center().x)
				var score := apart * 3.0 + maxf(gap, 0.0) + off * 0.001
				if score < best_score:
					best_score = score
					best = k
			var path := c.get_path_to(list[best] if best >= 0 else c)
			match side:
				SIDE_LEFT:
					c.focus_neighbor_left = path
				SIDE_RIGHT:
					c.focus_neighbor_right = path
				SIDE_TOP:
					c.focus_neighbor_top = path if best >= 0 else NodePath("")
				_:
					c.focus_neighbor_bottom = path


static func _collect_focusable(node: Node, out: Array[Control]) -> void:
	for child in node.get_children():
		if child.is_queued_for_deletion():
			continue
		if child is Control and not (child as Control).visible:
			continue
		if child is Control and (child as Control).focus_mode == Control.FOCUS_ALL:
			out.append(child)
		_collect_focusable(child, out)


func _on_message(type: String, data: Dictionary) -> void:
	match type:
		"room":
			# Atualização da sala (ajustes, alguém pronto): só a aba da sala muda; nas outras, só
			# quando o jogador entra ou sai de uma sala (botões de chamar para a sala etc.)
			var id := str((data.get("room", {}) as Dictionary).get("id", ""))
			var moved := id != _room_id
			_room_id = id
			if moved:
				# (sala nova: abre na vitrine)
				room_view = "stage"
				stage_pick = ""
			if tab == "rooms" or (moved and tab in ["party", "friends"]):
				_queue_rebuild()
		"party":
			if tab in ["rooms", "party", "friends"]:
				_queue_rebuild()
		"friends":
			_friends = data
			if tab in ["friends", "rooms", "party"]:
				_queue_rebuild()


func _rebuild() -> void:
	_build_header()
	for c in _tabs.get_children():
		c.queue_free()
	for c in _content.get_children():
		c.queue_free()
	for c in _footer.get_children():
		c.queue_free()
	_footer.visible = false
	_clear_stage()
	# A sala ocupa a tela quase toda (cards dos pilotos ao lado dos ajustes); as outras abas, o
	# painel normal. As dicas do controle e o que os botões fazem recomeçam a cada montagem.
	var in_room: bool = net != null and net.online and tab == "rooms" and not (net.room as Dictionary).is_empty()
	ui.set_wide(in_room, 0.62, true)
	# Na vitrine da sala o painel some e a garagem mostra os carros dos pilotos
	var stage: bool = in_room and room_view == "stage"
	ui.set_stage(stage)
	if not stage and ui.menu and ui.menu.has_method("hide_lobby"):
		ui.menu.call("hide_lobby")
	ui.pad_actions = {}
	ui.set_hints([[JOY_BUTTON_A, "Selecionar"], [JOY_BUTTON_B, "Voltar"]])
	if net == null or not net.online:
		_build_offline()
		return
	ui.set_hints([[JOY_BUTTON_A, "Selecionar"], [JOY_BUTTON_B, "Voltar"], [[JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER], "Abas"]])
	# Controle: L1/R1 trocam de aba (o desenho dos botões fica nas pontas da barra)
	var lb := PAD.chip(JOY_BUTTON_LEFT_SHOULDER, 24.0)
	lb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_tabs.add_child(lb)
	var ids := TABS.map(func(t: Array) -> String: return t[0])
	for step: int in [-1, 1]:
		ui.pad_actions[JOY_BUTTON_LEFT_SHOULDER if step < 0 else JOY_BUTTON_RIGHT_SHOULDER] = func() -> void:
			tab = ids[posmod(ids.find(tab) + step, ids.size())]
			_profile_view = {}
			_missions_asked = false
			_rebuild()
			ui._focus_screen.call_deferred()
	for t in TABS:
		var b := Button.new()
		b.text = t[1]
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(0, 36)
		b.add_theme_font_override("font", Retro.display(700))
		b.add_theme_font_size_override("font_size", 12)
		if t[0] == "party" and not net.party.is_empty():
			b.text += " (%d)" % (net.party.get("members", []) as Array).size()
		if t[0] == "friends" and not (_friends.get("incoming", []) as Array).is_empty():
			b.text += " •"
		if t[0] == "missions" and int(net.account.get("race_spins", 0)) > 0:
			b.text += " •"
		if t[0] == tab:
			b.theme_type_variation = "PrimaryButton"
		b.pressed.connect(func() -> void:
			tab = t[0]
			_profile_view = {}
			_missions_asked = false
			_rebuild())
		_tabs.add_child(b)
	var rb := PAD.chip(JOY_BUTTON_RIGHT_SHOULDER, 24.0)
	rb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_tabs.add_child(rb)
	var back := Button.new()
	back.text = "Voltar (Esc)"
	back.custom_minimum_size = Vector2(0, 36)
	back.pressed.connect(ui.show_screen.bind("home"))
	_tabs.add_child(back)
	match tab:
		"rooms":
			if net.room.is_empty():
				room_view = "stage"
				_build_lobby()
			elif room_view == "stage":
				_build_room_stage()
			else:
				_build_room()
		"friends":
			_build_friends()
		"party":
			_build_party()
		"missions":
			_build_missions()
		"ranking":
			_build_ranking()
		"profile":
			_build_profile()
		"server":
			_build_server()


# ---------------------------------------------------------------------------
# Peças
# ---------------------------------------------------------------------------
## Título de jogador (os especiais com fonte e animação próprias: TitleLabel).
func _title_label(title: String, size := 13) -> TitleLabel:
	var t := TitleLabel.new()
	t.font_size = size
	t.grade = maxi(Progression.title_grade(title), 1)
	t.text = title
	t.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return t


# ---------------------------------------------------------------------------
# Missões (servidor): as 3 do dia, a semana e as roletas do vencedor que faltam girar
# ---------------------------------------------------------------------------
func _build_missions() -> void:
	var ms: Dictionary = net.account.get("missions", {})
	_section("MISSÕES DE HOJE")
	var list: Array = ms.get("missions", [])
	if list.is_empty():
		_content.add_child(_label("Carregando missões…", "RetroMuted"))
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
	if left > 0:
		_content.add_child(_label("Novas missões em %dh%02d (horário de Brasília). Contam as corridas online e as solo com a conta conectada." % [
			left / 3600, (left % 3600) / 60], "RetroMuted", 12))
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
	var spins := int(net.account.get("race_spins", 0))
	var tickets := int((net.account.get("profile", {}) as Dictionary).get("tickets", 0))
	if spins > 0 or tickets > 0:
		_section("PRÊMIOS")
	if spins > 0:
		var row := _row(_content)
		row.add_child(_label("Roleta do vencedor para girar: %d" % spins, "", 15, ShopCatalog.RARITY_COLORS[4]))
		var b := _button("GIRAR", func() -> void:
			var wheel := PrizeWheel.new()
			get_tree().root.add_child(wheel)
			wheel.closed.connect(_queue_rebuild))
		b.theme_type_variation = "PrimaryButton"
		row.add_child(b)
	if tickets > 0:
		_content.add_child(_label("Tickets da roleta da loja: %d (use na Loja)" % tickets, "", 14))
	# O dia pode ter virado com o menu aberto: pede as missões de novo
	if not _missions_asked:
		_missions_asked = true
		var r := await _ask("missions", {})
		if r.has("missions") and is_inside_tree():
			net.account["missions"] = r
			if tab == "missions":
				_queue_rebuild()


func _label(text: String, variation := "", size := 0, color := Color(0, 0, 0, 0)) -> Label:
	var l := Label.new()
	l.text = text
	if variation != "":
		l.theme_type_variation = variation
	if size > 0:
		l.add_theme_font_size_override("font_size", size)
	if color.a > 0.0:
		l.add_theme_color_override("font_color", color)
	# Frases longas quebram linha (e ocupam a largura); rótulos curtos ficam numa linha só
	if text.length() > 48:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return l


func _button(text: String, action: Callable, primary := false, min_w := 0.0) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(min_w, 34)
	if primary:
		b.theme_type_variation = "PrimaryButton"
	b.pressed.connect(action)
	return b


func _row(parent: Container, sep := 10) -> HBoxContainer:
	var r := HBoxContainer.new()
	r.add_theme_constant_override("separation", sep)
	parent.add_child(r)
	return r


func _section(text: String) -> void:
	var l := _label(text, "RetroKicker")
	_content.add_child(l)


func _card() -> VBoxContainer:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", Retro.panel_style(10.0, 0.5))
	_content.add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	panel.add_child(v)
	return v


func _spacer(parent: Container) -> void:
	var s := Control.new()
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(s)


## Pedido ao servidor; erro vira aviso na tela.
func _ask(type: String, data := {}) -> Dictionary:
	var r: Dictionary = await net.request(type, data)
	if not r.get("ok", true) and r.has("error"):
		ui.toast(str(r["error"]))
	return r


func _status_dot(online: bool, racing: bool) -> Label:
	var l := Label.new()
	l.text = "●"
	l.add_theme_color_override("font_color", Retro.c("warn") if racing else (Retro.c("good") if online else Retro.c("muted")))
	l.tooltip_text = "Em corrida" if racing else ("Online" if online else "Offline")
	return l


func _level_badge(level: int) -> Label:
	var l := Label.new()
	l.text = "NV %d" % level
	l.add_theme_font_override("font", Retro.display(800))
	l.add_theme_font_size_override("font_size", 13)
	l.add_theme_color_override("font_color", Progression.level_color(level))
	return l


# ---------------------------------------------------------------------------
# Cabeçalho e offline
# ---------------------------------------------------------------------------
func _build_header() -> void:
	if _header == null:
		return
	for c in _header.get_children():
		c.queue_free()
	var top := _row(_header)
	var title := _label("MULTIPLAYER", "RetroTitle")
	title.autowrap_mode = TextServer.AUTOWRAP_OFF
	top.add_child(title)
	_spacer(top)
	if net and net.online and not net.account.is_empty():
		var acc: Dictionary = net.account
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", -2)
		top.add_child(v)
		var name_row := _row(v, 8)
		name_row.alignment = BoxContainer.ALIGNMENT_END
		name_row.add_child(_level_badge(int(acc.get("level", 1))))
		var n := _label(str(acc.get("name", "")), "", 18)
		n.autowrap_mode = TextServer.AUTOWRAP_OFF
		n.add_theme_font_override("font", Retro.display(800))
		name_row.add_child(n)
		var code := _label("%s · %s" % [acc.get("code", ""), acc.get("title", "") if acc.get("title", "") != "" else "sem título"], "RetroMuted", 12)
		code.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		code.autowrap_mode = TextServer.AUTOWRAP_OFF
		v.add_child(code)
		var bar := ProgressBar.new()
		bar.show_percentage = false
		bar.custom_minimum_size = Vector2(220, 6)
		bar.max_value = maxi(int(acc.get("xp_next", 1)), 1)
		bar.value = int(acc.get("xp", 0))
		bar.tooltip_text = "%d / %d xp para o próximo nível" % [int(acc.get("xp", 0)), int(acc.get("xp_next", 1))]
		v.add_child(bar)
	else:
		top.add_child(_status_dot(false, false))
		top.add_child(_label("offline", "RetroMuted"))


func _build_offline() -> void:
	if net == null:
		_content.add_child(_label("Sem rede neste modo.", "RetroMuted"))
	else:
		_build_server()
	var back := _button("Voltar (Esc)", ui.show_screen.bind("home"))
	_content.add_child(back)


# ---------------------------------------------------------------------------
# Servidor: conexão, salvos, histórico e hospedar
# ---------------------------------------------------------------------------
static func _is_official(host_name: String, port: int) -> bool:
	return host_name == NetProtocol.DEFAULT_HOST and port == NetProtocol.DEFAULT_PORT


## A sonda só roda no jogo de verdade (os testes sem janela e o modo --offline não tocam no
## servidor oficial).
static func _probe_allowed() -> bool:
	return DisplayServer.get_name() != "headless" and not "--offline" in OS.get_cmdline_user_args() + OS.get_cmdline_args()


## Pergunta ao servidor oficial se ele responde (quando o jogo não está ligado nele). No máximo
## uma sonda a cada 20 s; o resultado vale para as próximas vezes que a tela abrir.
func _probe_official() -> void:
	if not _probe_allowed() or _probe_state == "checking" and is_instance_valid(_probe):
		return
	if Time.get_ticks_msec() - _probe_at < 20000 and _probe_state in ["up", "down"]:
		return
	if not is_instance_valid(_probe):
		_probe = SERVER_PROBE.new()
		_probe.name = "ServerProbe"
		add_child(_probe)
		_probe.connect("finished", func(up: bool) -> void:
			_probe_state = "up" if up else "down"
			_probe_at = Time.get_ticks_msec()
			_sync_official_status())
	_probe_state = "checking"
	_probe.call("start", NetProtocol.DEFAULT_HOST, NetProtocol.DEFAULT_PORT)


## Estado do servidor oficial agora: [texto, cor]. Ligado nele, vem da própria conexão (com o
## ping); senão, da sonda.
func official_status() -> Array:
	var official := _is_official(net.server_host, net.server_port)
	if official and net.online:
		var ping: int = net.ping_ms()
		return ["online · %d ms" % ping if ping >= 0 else "online", Retro.c("good")]
	if official and net._connecting:
		return ["conectando…", Retro.c("warn")]
	if official and net._retry > 0.0:
		return ["sem resposta · nova tentativa em %d s" % ceili(net._retry), Retro.c("bad")]
	match _probe_state:
		"checking":
			return ["verificando…", Retro.c("warn")]
		"up":
			return ["online", Retro.c("good")]
		"down":
			return ["sem resposta", Retro.c("bad")]
	return ["desconectado", Retro.c("muted")]


func _sync_official_status() -> void:
	if not is_instance_valid(_official_status) or not is_instance_valid(_official_dot) or net == null:
		return
	var st := official_status()
	_official_status.text = "%s  ·  %s" % [NetProtocol.format_address(NetProtocol.DEFAULT_HOST, NetProtocol.DEFAULT_PORT), st[0]]
	_official_status.add_theme_color_override("font_color", (st[1] as Color).lerp(Retro.c("text_2"), 0.35))
	_official_dot.add_theme_color_override("font_color", st[1])


func _process(delta: float) -> void:
	_status_clock += delta
	if _status_clock > 0.5:
		_status_clock = 0.0
		_sync_official_status()


## Aba Servidor (e a tela inteira quando offline). O servidor oficial (NetProtocol.DEFAULT_HOST) é
## o padrão: um cartão com o endereço, o estado dele (online e o ping, conectando, sem resposta) e
## CONECTAR. Digitar outro endereço, os servidores salvos, as últimas conexões e hospedar ficam
## atrás da engrenagem (server_advanced); hospedando um servidor, ela já vem aberta.
func _build_server() -> void:
	var online: bool = net.online
	var official := _is_official(net.server_host, net.server_port)
	var official_address := NetProtocol.format_address(NetProtocol.DEFAULT_HOST, NetProtocol.DEFAULT_PORT)
	var advanced: bool = server_advanced or (net.local_host != null and net.local_host.is_active())
	var card := _card()
	var top := _row(card)
	_official_dot = _label("●", "", 18)
	_official_dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(_official_dot)
	var names := VBoxContainer.new()
	names.add_theme_constant_override("separation", 0)
	names.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(names)
	names.add_child(_label("SERVIDOR OFICIAL", "", 18))
	_official_status = _label("", "", 13)
	_official_status.name = "OfficialStatus"
	names.add_child(_official_status)
	if online and official:
		top.add_child(_button("Desconectar", func() -> void:
			net.disconnect_from_server()
			_queue_rebuild()))
	else:
		var trying: bool = official and net._connecting
		var connect_button := _button("CONECTANDO…" if trying else "CONECTAR", func() -> void: _connect_to(official_address), true, 150)
		connect_button.name = "ConnectOfficial"
		connect_button.disabled = trying
		top.add_child(connect_button)
	var gear := _button("⚙", func() -> void:
		server_advanced = not advanced
		_queue_rebuild())
	gear.name = "ServerGear"
	gear.custom_minimum_size = Vector2(42, 36)
	gear.add_theme_font_size_override("font_size", 19)
	gear.tooltip_text = "Outro servidor: digitar o endereço, servidores salvos, últimas conexões e hospedar o seu"
	if advanced:
		gear.theme_type_variation = "PrimaryButton"
	top.add_child(gear)
	if not (official and (online or net._connecting or net._retry > 0.0)):
		_probe_official()
	_sync_official_status()
	var addr: String = net.server_address()
	var saved_name: String = net.server_name(net.server_host, net.server_port)
	# Ligado (ou tentando) em outro servidor: ele aparece embaixo do oficial
	if not official:
		var label := saved_name
		if label == "" and net.local_host and net.local_host.is_active() and net.server_port == net.local_host.port \
				and net.server_host in ["127.0.0.1", "::1", "localhost"]:
			label = "Este computador"
		var where := "%s · %s" % [label, addr] if label != "" else addr
		var state := "Conectado a %s" if online else ("Conectando a %s…" if net._connecting else "Sem conexão com %s")
		var other := _row(card)
		other.add_child(_status_dot(online, false))
		var title := _label(state % where, "", 15)
		title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		other.add_child(title)
		if online:
			var ping: int = net.ping_ms()
			if ping >= 0:
				other.add_child(_label("%d ms" % ping, "RetroMuted"))
			other.add_child(_button("Desconectar", func() -> void:
				net.disconnect_from_server()
				_queue_rebuild()))
	if not online:
		if net.last_error != "":
			card.add_child(_label(net.last_error, "", 14, Retro.c("bad")))
		card.add_child(_label("Salas, amigos, grupo, ranking e perfil precisam de um servidor. A corrida solo funciona offline (com o perfil deste aparelho).", "RetroMuted", 13))
	if not advanced:
		return
	# Engrenagem: outro endereço, salvos, histórico e hospedar
	_section("OUTRO SERVIDOR")
	card = _card()
	var row := _row(card)
	row.add_child(_label("ENDEREÇO", "RetroKicker"))
	_address_edit = LineEdit.new()
	_address_edit.placeholder_text = "endereço:porta — IPv4, IPv6 ([2001:db8::1]:7350) ou nome"
	_address_edit.text = addr
	_address_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(_address_edit)
	row.add_child(_button("CONECTAR", func() -> void: _connect_to(_address_edit.text), true, 150))
	var srow := _row(card)
	srow.add_child(_label("NOME", "RetroKicker"))
	_name_edit = LineEdit.new()
	_name_edit.placeholder_text = "Nome para guardar este endereço (ex.: Casa do Léo)"
	_name_edit.max_length = 32
	_name_edit.text = saved_name
	_name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	srow.add_child(_name_edit)
	srow.add_child(_button("Salvar endereço", func() -> void:
		var a := NetProtocol.parse_address(_address_edit.text)
		if a["host"] == "":
			ui.toast("Endereço inválido")
			return
		net.save_server(_name_edit.text, a["host"], a["port"])
		ui.toast("Servidor salvo"), false, 150))

	# Servidores salvos
	_section("SERVIDORES SALVOS")
	var saved: Array = net.saved_servers()
	if saved.is_empty():
		_content.add_child(_label("Nenhum ainda: escreva o endereço e um nome acima e toque em Salvar endereço.", "RetroMuted", 13))
	for e: Dictionary in saved:
		var r := _row(_content)
		var address := NetProtocol.format_address(e["host"], int(e["port"]))
		var current: bool = e["host"] == net.server_host and int(e["port"]) == net.server_port
		var n := _label(("● " if current and online else "") + str(e["name"]), "", 16)
		n.add_theme_font_override("font", Retro.display(700))
		r.add_child(n)
		var a := _label(address, "RetroMuted", 13)
		a.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		r.add_child(a)
		r.add_child(_button("Conectar", _connect_to.bind(address), false, 110))
		r.add_child(_button("Editar", func() -> void:
			_address_edit.text = address
			_name_edit.text = str(e["name"])
			_name_edit.grab_focus()))
		r.add_child(_button("Remover", func() -> void: net.forget_server(e["host"], int(e["port"]))))

	# Últimas conexões
	var hist: Array = net.server_history()
	var head := _row(_content)
	head.add_child(_label("ÚLTIMAS CONEXÕES", "RetroKicker"))
	_spacer(head)
	if hist.is_empty():
		_content.add_child(_label("Os servidores em que você entrar aparecem aqui.", "RetroMuted", 13))
	else:
		head.add_child(_button("Limpar", net.clear_history))
	for e: Dictionary in hist:
		var r := _row(_content)
		var address := NetProtocol.format_address(e["host"], int(e["port"]))
		var saved_as: String = net.server_name(e["host"], int(e["port"]))
		var nm := saved_as
		if nm == "" and e["host"] in ["127.0.0.1", "::1", "localhost"]:
			nm = "Este computador"
		r.add_child(_label(nm if nm != "" else address, "", 15))
		var info := _label(("%s · " % address if nm != "" else "") + _ago(int(e.get("t", 0))), "RetroMuted", 12)
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		r.add_child(info)
		r.add_child(_button("Conectar", _connect_to.bind(address), false, 110))
		if saved_as == "":
			r.add_child(_button("Salvar…", func() -> void:
				_address_edit.text = address
				_name_edit.text = ""
				_name_edit.grab_focus()
				ui.toast("Dê um nome e toque em Salvar endereço")))

	# Hospedar
	_host_box = VBoxContainer.new()
	_host_box.add_theme_constant_override("separation", 8)
	_content.add_child(_host_box)
	_build_host()


func _connect_to(text: String) -> void:
	var a := NetProtocol.parse_address(text)
	if a["host"] == "":
		ui.toast("Endereço inválido")
		return
	net.switch_server(a["host"], a["port"])
	_queue_rebuild()


static func _ago(t: int) -> String:
	if t <= 0:
		return ""
	var d := int(Time.get_unix_time_from_system()) - t
	if d < 60:
		return "agora"
	if d < 3600:
		return "há %d min" % (d / 60)
	if d < 86400:
		return "há %d h" % (d / 3600)
	return "ontem" if d < 172800 else "há %d dias" % (d / 86400)


static func _duration(s: int) -> String:
	if s < 60:
		return "%d s" % s
	if s < 3600:
		return "%d min" % (s / 60)
	return "%d h %02d min" % [s / 3600, (s % 3600) / 60]


## Cartão HOSPEDAR (refeito quando o servidor local muda de estado ou de jogadores).
func _build_host() -> void:
	if _host_box == null or not is_instance_valid(_host_box):
		return
	for c in _host_box.get_children():
		c.queue_free()
	_host_log = null
	_host_uptime = null
	var lh: LocalHost = net.local_host if net else null
	if lh == null:
		return
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", Retro.panel_style(10.0, 0.5))
	_host_box.add_child(card)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	card.add_child(v)
	var top := _row(v)
	var t := _label("HOSPEDAR · SEU SERVIDOR", "", 18)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(t)
	var color := Retro.c("good") if lh.is_running() else (Retro.c("warn") if lh.is_active() else Retro.c("muted"))
	top.add_child(_label("● " + lh.state_name(), "", 14, color))
	v.add_child(_label("Abre um servidor neste computador para correr com os amigos. Ele tem salas, amigos e ranking próprios; as contas e os créditos dele ficam guardados aqui, em %s." % lh.host_dir_abs(), "RetroMuted", 13))
	if lh.last_error != "":
		v.add_child(_label(lh.last_error, "", 14, Retro.c("bad")))
	if not lh.is_active():
		var r := _row(v)
		r.add_child(_label("PORTA", "RetroKicker"))
		var port := SpinBox.new()
		port.min_value = 1024
		port.max_value = 65535
		port.value = lh.port
		port.custom_minimum_size = Vector2(120, 0)
		r.add_child(port)
		var upnp := CheckBox.new()
		upnp.text = "Abrir porta no roteador (UPnP)"
		r.add_child(upnp)
		var join := CheckBox.new()
		join.text = "Entrar nele"
		join.button_pressed = lh.auto_join
		r.add_child(join)
		_spacer(r)
		r.add_child(_button("ABRIR SERVIDOR", func() -> void:
			lh.auto_join = join.button_pressed
			if not lh.start(int(port.value), upnp.button_pressed):
				ui.toast(lh.last_error if lh.last_error != "" else "Não deu para abrir o servidor"), true, 190))
	else:
		var r := _row(v)
		_host_uptime = _label("", "", 15)
		_host_uptime.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		r.add_child(_host_uptime)
		_update_host_uptime()
		var mine: bool = net.server_port == lh.port and net.server_host in ["127.0.0.1", "::1", "localhost"]
		if lh.is_running() and not (mine and (net.online or net._connecting)):
			r.add_child(_button("Entrar nele", func() -> void: net.switch_server("127.0.0.1", lh.port, false)))
		if lh.state != LocalHost.State.STOPPING:
			r.add_child(_button("FECHAR SERVIDOR", lh.stop, true, 170))
		if lh.is_running():
			_build_host_running(v, lh, mine)
	# Log
	if not lh.log_lines.is_empty():
		var lr := _row(v)
		lr.add_child(_label("LOG", "RetroKicker"))
		_spacer(lr)
		lr.add_child(_button("Abrir pasta", func() -> void: OS.shell_open(lh.host_dir_abs())))
		_host_log = Label.new()
		_host_log.add_theme_font_size_override("font_size", 12)
		_host_log.add_theme_color_override("font_color", Retro.c("muted"))
		_host_log.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_host_log.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		v.add_child(_host_log)
		_update_host_log()
	# Tempo no ar contado aqui (o servidor só manda o início)
	if lh.is_active():
		var timer := Timer.new()
		timer.wait_time = 1.0
		timer.autostart = true
		timer.timeout.connect(_update_host_uptime)
		v.add_child(timer)


## Servidor no ar: endereços para os amigos, UPnP e quem está conectado.
func _build_host_running(v: VBoxContainer, lh: LocalHost, mine: bool) -> void:
	v.add_child(_label("PASSE PARA OS AMIGOS", "RetroKicker"))
	var addrs := lh.addresses()
	if addrs.is_empty():
		v.add_child(_label("Sem rede: só este computador alcança o servidor (127.0.0.1:%d)." % lh.port, "RetroMuted", 13))
	for a: Dictionary in addrs:
		var ar := _row(v)
		var l := _label(str(a["label"]), "RetroMuted", 13)
		l.custom_minimum_size = Vector2(200, 0)
		ar.add_child(l)
		var al := _label(str(a["address"]), "", 15)
		al.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		ar.add_child(al)
		ar.add_child(_button("Copiar", func() -> void:
			DisplayServer.clipboard_set(str(a["address"]))
			ui.toast("Endereço copiado")))
	var ur := _row(v)
	if lh.upnp_state == "" or lh.upnp_state == "falhou":
		var ut := _label(lh.upnp_text, "RetroMuted", 13)
		ut.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		ur.add_child(ut)
		ur.add_child(_button("Abrir porta no roteador (UPnP)", lh.open_upnp))
	else:
		ur.add_child(_label(lh.upnp_text, "", 13, Retro.c("good") if lh.upnp_state == "aberta" else Retro.c("muted")))
	v.add_child(_label("Pela internet: aceite o aviso do firewall do Windows na primeira vez. Sem UPnP, abra a porta UDP %d no roteador, ou passe um endereço IPv6 (não precisa de roteador, só do firewall liberar)." % lh.port, "RetroMuted", 12))
	var players: Array = lh.status.get("players", [])
	v.add_child(_label("NO SERVIDOR (%d)" % players.size(), "RetroKicker"))
	if players.is_empty():
		v.add_child(_label("Ninguém conectado ainda.", "RetroMuted", 13))
	var me: String = str(net.account.get("id", "")) if mine and net.online else ""
	for p: Dictionary in players:
		var pr := _row(v)
		pr.add_child(_status_dot(true, bool(p.get("racing", false))))
		pr.add_child(_label(str(p["name"]) + ("  (você)" if p["id"] == me else ""), "", 15))
		var room := _label(("na sala " + str(p["room"])) if str(p.get("room", "")) != "" else "no lobby", "RetroMuted", 12)
		room.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pr.add_child(room)
		if p["id"] != me:
			pr.add_child(_button("Tirar", func() -> void:
				lh.kick(str(p["id"]))
				ui.toast("%s foi tirado do servidor" % p["name"])))


func _update_host_uptime() -> void:
	if _host_uptime == null or not is_instance_valid(_host_uptime) or net.local_host == null:
		return
	var lh: LocalHost = net.local_host
	var st: Dictionary = lh.status
	if not lh.is_running() or st.is_empty():
		_host_uptime.text = lh.state_name()
		return
	var up := int(Time.get_unix_time_from_system()) - int(st.get("started", 0))
	var players: int = (st.get("players", []) as Array).size()
	var rooms := int(st.get("rooms", 0))
	var racing := int(st.get("racing", 0))
	var accounts := int(st.get("accounts", 0))
	_host_uptime.text = "No ar há %s · porta %d · %d %s · %d %s%s · %d %s" % [_duration(up), lh.port,
		players, "jogador" if players == 1 else "jogadores", rooms, "sala" if rooms == 1 else "salas",
		(" (%d em corrida)" % racing) if racing > 0 else "", accounts, "conta" if accounts == 1 else "contas"]


func _update_host_log() -> void:
	if _host_log == null or not is_instance_valid(_host_log):
		# Primeira linha do log: o cartão ainda não tem a caixa do log
		if _host_box and is_instance_valid(_host_box) and _host_box.is_inside_tree() and net.local_host.log_lines.size() == 1:
			_build_host()
		return
	var lines: Array[String] = net.local_host.log_lines
	_host_log.text = "\n".join(lines.slice(maxi(lines.size() - 12, 0)))


# ---------------------------------------------------------------------------
# Salas
# ---------------------------------------------------------------------------
func _build_lobby() -> void:
	var quick := _card()
	var qr := _row(quick)
	var qv := VBoxContainer.new()
	qv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	qr.add_child(qv)
	qv.add_child(_label("CORRIDA RÁPIDA", "", 18))
	qv.add_child(_label("Entra numa sala aberta (ou abre uma). Larga quando todos marcam pronto.", "RetroMuted", 13))
	qr.add_child(_button("ENTRAR NA FILA", func() -> void: _ask("room_quick"), true, 180))
	var create := _card()
	create.add_child(_label("CRIAR SALA CUSTOM", "", 18))
	var cr := _row(create)
	var name_edit := LineEdit.new()
	name_edit.placeholder_text = "Nome da sala"
	name_edit.max_length = 24
	name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cr.add_child(name_edit)
	var pass_edit := LineEdit.new()
	pass_edit.placeholder_text = "Senha (opcional)"
	pass_edit.secret = true
	pass_edit.max_length = 24
	pass_edit.custom_minimum_size = Vector2(170, 0)
	cr.add_child(pass_edit)
	cr.add_child(_button("CRIAR", func() -> void:
		var d := {"kind": "custom", "password": pass_edit.text}
		if name_edit.text.strip_edges() != "":
			d["name"] = name_edit.text
		_ask("room_create", d), true, 110))
	var head := _row(_content)
	head.add_child(_label("SALAS ABERTAS", "RetroKicker"))
	_spacer(head)
	head.add_child(_button("Atualizar", _queue_rebuild))
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 6)
	_content.add_child(list)
	var r: Dictionary = await net.request("rooms")
	if not is_instance_valid(list):
		return
	var rooms: Array = r.get("rooms", [])
	if rooms.is_empty():
		list.add_child(_label("Nenhuma sala aberta. Crie uma ou entre na fila.", "RetroMuted"))
	for room: Dictionary in rooms:
		var row := _row(list)
		var st: Dictionary = room["settings"]
		var racing: bool = room.get("state", "lobby") == "racing"
		var members: Array = room["members"]
		var racers := members.filter(func(m: Dictionary) -> bool: return not m.get("spectator", false)).size()
		var tracks: Array = st.get("tournament", []) if st.get("tournament") is Array else []
		var what := ("torneio de %d pistas" % tracks.size()) if not tracks.is_empty() else RaceSettings.track_name(str(st.get("track", "monza")))
		var info := _label("%s%s  ·  %d/%d  ·  %s  ·  %d voltas  ·  %s%s" % ["🔒 " if room["locked"] else "", room["name"],
			racers, int(st["max"]), what, int(st["laps"]),
			("bots " + DIFFICULTIES[int(st["difficulty"])].to_lower()) if st["bots"] else "sem bots",
			"  ·  EM CORRIDA" if racing else ""])
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(info)
		var pw := LineEdit.new()
		if room["locked"]:
			pw.placeholder_text = "senha"
			pw.secret = true
			pw.custom_minimum_size = Vector2(110, 0)
			row.add_child(pw)
		# Assistir: entra só como observador (na corrida em andamento, ou sem lugar no grid)
		var watch := _button("ASSISTIR", func() -> void:
			_ask("room_join", {"id": room["id"], "password": pw.text, "spectate": true}), racing, 100)
		watch.tooltip_text = "Entrar só como observador: sem carro, com as câmeras de TV"
		row.add_child(watch)
		if not racing:
			row.add_child(_button("ENTRAR", func() -> void: _ask("room_join", {"id": room["id"], "password": pw.text}), false, 100))


func _build_room() -> void:
	var room: Dictionary = net.room
	var me: String = net.account.get("id", "")
	var host: bool = room.get("host", "") == me
	var st: Dictionary = room.get("settings", {})
	var lobby: bool = room.get("state", "lobby") == "lobby"
	var custom: bool = room.get("kind", "") == "custom"
	# Ajustes: anfitrião muda (menos na fila); os outros só veem
	var editable: bool = host and lobby and room.get("kind", "") != "queue"
	var tour: Array = (st.get("tournament", []) as Array).duplicate() if st.get("tournament") is Array else []
	var running: Dictionary = room.get("tour", {}) if room.get("tour") is Dictionary else {}
	# Cabeçalho da sala
	var head := _card()
	var top := _row(head)
	var kind_name: String = {"custom": "CUSTOM", "queue": "FILA", "bots": "CONTRA BOTS"}.get(room.get("kind", "custom"), "SALA")
	var tag := Retro.tag_label(kind_name, 11)
	tag.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(tag)
	if not tour.is_empty():
		var ttag := Retro.tag_label("TORNEIO · %d PISTAS" % tour.size(), 11)
		ttag.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		top.add_child(ttag)
	var title := _label(("🔒 " if room.get("locked", false) else "") + str(room.get("name", "")), "", 20)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(title)
	var state_text := "Aguardando"
	if not running.is_empty():
		state_text = "Torneio em andamento · corrida %d de %d" % [mini(int(running.get("round", 0)) + 1, int(running.get("total", 1))), int(running.get("total", 1))]
	elif not lobby:
		state_text = "Em corrida"
	top.add_child(_label(state_text, "RetroMuted"))
	# Duas colunas: a corrida (pista, torneio, ajustes) | os pilotos (cards) e as ações
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 10)
	cols.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content.add_child(cols)
	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.size_flags_stretch_ratio = 1.1
	left.add_theme_constant_override("separation", 8)
	cols.add_child(left)
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 8)
	cols.add_child(right)
	_build_room_race(left, room, st, tour, editable, custom)
	_build_room_players(right, room, st, me, host, lobby, custom, tour)
	# Controle: os quatro lados levam ao item que está daquele lado na tela (link_spatial)
	_link_room()
	if _friends.is_empty():
		net.send_to_server("friends")


## Sala: os quatro lados pela posição na tela (link_spatial), assim que os contêineres a arrumarem
## — as abas em cima, a sala no meio (rola) e as ações no rodapé.
func _link_room() -> void:
	for i in 2:
		await get_tree().process_frame
		if not is_inside_tree():
			return
	if net == null or (net.room as Dictionary).is_empty() or tab != "rooms":
		return
	link_spatial([_tabs, _content, _footer])


# ---------------------------------------------------------------------------
# Sala em vitrine
# ---------------------------------------------------------------------------
func _clear_stage() -> void:
	if is_instance_valid(_stage):
		_stage.queue_free()
	_stage = null


func _exit_tree() -> void:
	_clear_stage()


## O visual do carro de um membro da sala: o próprio vem do perfil deste aparelho (muda na hora); o
## dos outros, do que o servidor manda ("car"; servidor antigo não manda: carro padrão).
func _member_look(m: Dictionary, me: String) -> Dictionary:
	if str(m.get("id", "")) == me:
		var profile := get_node_or_null("/root/Profile") as PlayerProfile
		if profile:
			return PlayerProfile.look_of(profile.equipped)
	var look: Variant = m.get("car")
	return (look as Dictionary) if look is Dictionary else {}


## Estado do piloto na sala: PRONTO (verde) ou AGUARDANDO...
func _stage_chip(m: Dictionary) -> PanelContainer:
	var ready: bool = m.get("ready", false)
	var chip := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Retro.c("good") if ready else Color(Retro.c("bg"), 0.85)
	sb.border_color = Retro.c("good") if ready else Retro.c("muted")
	sb.set_border_width_all(1)
	sb.content_margin_left = 18.0
	sb.content_margin_right = 18.0
	sb.content_margin_top = 5.0
	sb.content_margin_bottom = 5.0
	chip.add_theme_stylebox_override("panel", sb)
	chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var l := _label("✓ PRONTO" if ready else "AGUARDANDO...", "", 12, Retro.c("bg") if ready else Retro.c("text_2"))
	l.add_theme_font_override("font", Retro.display(800))
	chip.add_child(l)
	return chip


## Linha de um piloto na lista (sala com mais de quatro): coroa do anfitrião, ícone, nome, nível,
## comportamento e pronto. Clicar escolhe o piloto, cujo carro aparece na garagem.
func _stage_row(m: Dictionary, me: String, selected: bool) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(0, 46)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.set_meta("member", str(m["id"]))
	if selected:
		b.theme_type_variation = "PrimaryButton"
	b.pressed.connect(func() -> void:
		stage_pick = str(m["id"])
		_queue_rebuild())
	var h := HBoxContainer.new()
	h.set_anchors_preset(Control.PRESET_FULL_RECT)
	h.offset_left = 10.0
	h.offset_right = -12.0
	h.add_theme_constant_override("separation", 10)
	b.add_child(h)
	var crown := _label("♛" if m.get("host", false) else "", "", 18, Retro.c("warn"))
	crown.custom_minimum_size = Vector2(22, 0)
	crown.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	h.add_child(crown)
	var icon := StageIcon.new()
	icon.art = ShopCatalog.card_art(str(m.get("icon", "")), "icon")
	h.add_child(icon)
	var name_l := _label(str(m.get("name", "")), "", 15)
	name_l.add_theme_font_override("font", Retro.body(700))
	name_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_l.clip_text = true
	if str(m["id"]) == me and not selected:
		name_l.add_theme_color_override("font_color", Retro.c("accent_2"))
	h.add_child(name_l)
	if m.get("spectator", false):
		h.add_child(_label("OBSERVADOR", "RetroMuted", 11))
	else:
		h.add_child(_label("NV %d" % int(m.get("level", 1)), "" if selected else "RetroMuted", 12))
		var score := int(m.get("behavior", Behavior.START))
		var bl := _label(str(score), "", 14, Retro.c("text") if selected else Retro.c(Behavior.band_color_token(score)))
		bl.custom_minimum_size = Vector2(30, 0)
		bl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		bl.tooltip_text = "Comportamento %d (%s)" % [score, Behavior.band_name(score)]
		h.add_child(bl)
		var ready: bool = m.get("ready", false)
		var rl := _label("✓" if ready else "…", "", 16, Retro.c("text") if selected else (Retro.c("good") if ready else Retro.c("muted")))
		rl.custom_minimum_size = Vector2(20, 0)
		rl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		h.add_child(rl)
	for c in h.get_children():
		(c as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
		(c as Control).size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return b


## Sala em vitrine. Até quatro pilotos: os carros lado a lado na garagem, com o cartão de cada um
## por cima e o estado embaixo. Mais de quatro: a lista dos pilotos à esquerda e, à direita, o
## cartão e o carro do escolhido. Em cima, o nome da sala e o resumo da corrida; embaixo, as ações.
## Os ajustes da sala ficam em CONFIGURAÇÕES DA SALA (a tela de duas colunas).
func _build_room_stage() -> void:
	var room: Dictionary = net.room
	var me: String = net.account.get("id", "")
	var host: bool = room.get("host", "") == me
	var st: Dictionary = room.get("settings", {})
	var lobby: bool = room.get("state", "lobby") == "lobby"
	var custom: bool = room.get("kind", "") == "custom"
	var tour: Array = (st.get("tournament", []) as Array) if st.get("tournament") is Array else []
	var members: Array = room.get("members", [])
	var racers: Array = members.filter(func(m: Dictionary) -> bool: return not m.get("spectator", false))
	var watchers: Array = members.filter(func(m: Dictionary) -> bool: return m.get("spectator", false))
	var seats := int(st.get("max", NetProtocol.MAX_ROOM_PLAYERS))
	stage_mode = "row" if racers.size() <= STAGE_ROW_MAX else "list"
	_stage = Control.new()
	_stage.name = "RoomStage"
	_stage.set_anchors_preset(Control.PRESET_FULL_RECT)
	_stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui._body.add_child(_stage)
	# Cabeçalho: a sala e o resumo da corrida
	var top := PanelContainer.new()
	top.name = "StageTop"
	top.add_theme_stylebox_override("panel", Retro.panel_style(10.0, 0.86))
	top.anchor_right = 1.0
	top.offset_left = 24.0
	top.offset_right = -24.0
	top.offset_top = 14.0
	top.offset_bottom = 62.0
	_stage.add_child(top)
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 10)
	top.add_child(bar)
	var title := _label("SALA: " + ("🔒 " if room.get("locked", false) else "") + str(room.get("name", "")), "", 20)
	title.name = "StageTitle"
	title.add_theme_font_override("font", Retro.display(800))
	bar.add_child(title)
	var track_id := str(st.get("track", "monza"))
	var chips: Array[String] = []
	chips.append(("TORNEIO · %d PISTAS" % tour.size()) if not tour.is_empty() else "CORRIDA ÚNICA")
	if tour.is_empty():
		chips.append(RaceSettings.track_name(track_id).to_upper())
		for cat: Array in RaceSettings.CATEGORIES:
			if cat[0] == RaceSettings.category_of(track_id):
				chips.append(str(cat[1]).to_upper())
	chips.append("%d VOLTAS" % int(st.get("laps", 5)))
	for text in chips:
		var tag := Retro.tag_label(text, 11)
		tag.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		bar.add_child(tag)
	_spacer(bar)
	if not lobby:
		bar.add_child(_label("Em corrida", "RetroMuted"))
	var count := _label("%d/%d JOGADORES%s" % [racers.size(), seats,
		("  ·  %d OBSERVADOR%s" % [watchers.size(), "ES" if watchers.size() > 1 else ""]) if not watchers.is_empty() else ""], "", 14)
	count.name = "StageCount"
	count.add_theme_font_override("font", Retro.display(700))
	bar.add_child(count)
	if stage_mode == "row":
		# Os carros lado a lado: cartão por cima, estado embaixo (as posições vêm da câmera da garagem)
		var looks: Array = []
		for i in STAGE_ROW_MAX:
			if i < racers.size():
				var m: Dictionary = racers[i]
				looks.append(_member_look(m, me))
				var card := PLAYER_CARD.new()
				card.name = "StageCard%d" % i
				card.compact = true
				var d := m.duplicate()
				d["me"] = m["id"] == me
				d["host"] = false
				card.data = d
				if m.get("host", false):
					var crown := _label("♛", "", 22, Retro.c("warn"))
					crown.name = "StageCrown%d" % i
					crown.tooltip_text = "Anfitrião da sala"
					crown.mouse_filter = Control.MOUSE_FILTER_PASS
					_stage.add_child(crown)
				card.tooltip_text = "Comportamento %d (%s): decide a posição de largada." % [int(m.get("behavior", Behavior.START)),
					Behavior.band_name(int(m.get("behavior", Behavior.START)))]
				_stage.add_child(card)
				var chip := _stage_chip(m)
				chip.name = "StageStatus%d" % i
				_stage.add_child(chip)
			else:
				looks.append(null)
				if i < seats:
					var free := _label("Vaga livre", "RetroMuted", 13)
					free.name = "StageFree%d" % i
					_stage.add_child(free)
		if ui.menu and ui.menu.has_method("show_lobby"):
			ui.menu.call("show_lobby", "row", looks)
	else:
		# A lista dos pilotos e, ao lado, o cartão e o carro do escolhido
		var pick := stage_pick
		if not members.any(func(m: Dictionary) -> bool: return str(m["id"]) == pick):
			pick = me if members.any(func(m: Dictionary) -> bool: return str(m["id"]) == me) else str(members[0]["id"])
		stage_pick = pick
		var list_panel := PanelContainer.new()
		list_panel.name = "StageList"
		list_panel.add_theme_stylebox_override("panel", Retro.panel_style(12.0, 0.86))
		list_panel.anchor_right = 0.44
		list_panel.anchor_bottom = 1.0
		list_panel.offset_left = 24.0
		list_panel.offset_top = 76.0
		list_panel.offset_bottom = -96.0
		_stage.add_child(list_panel)
		var scroll := ScrollContainer.new()
		scroll.follow_focus = true
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		list_panel.add_child(scroll)
		var rows := VBoxContainer.new()
		rows.name = "Rows"
		rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		rows.add_theme_constant_override("separation", 4)
		scroll.add_child(rows)
		var chosen := {}
		for m: Dictionary in racers + watchers:
			rows.add_child(_stage_row(m, me, str(m["id"]) == pick))
			if str(m["id"]) == pick:
				chosen = m
		for k in clampi(seats - racers.size(), 0, 2):
			var free := _label("      Vaga livre", "RetroMuted", 13)
			free.custom_minimum_size = Vector2(0, 40)
			free.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			rows.add_child(free)
		var card := PLAYER_CARD.new()
		card.name = "StageCard"
		var d := chosen.duplicate()
		d["me"] = str(chosen.get("id", "")) == me
		card.data = d
		card.anchor_left = 0.47
		card.anchor_right = 0.47
		card.offset_top = 84.0
		card.offset_right = 320.0
		card.offset_bottom = 176.0
		_stage.add_child(card)
		if not chosen.get("spectator", false):
			var chip := _stage_chip(chosen)
			chip.name = "StageStatus"
			chip.anchor_left = 0.47
			chip.anchor_right = 0.47
			chip.offset_left = 332.0
			chip.offset_top = 112.0
			_stage.add_child(chip)
		if ui.menu and ui.menu.has_method("show_lobby"):
			ui.menu.call("show_lobby", "single", [_member_look(chosen, me)])
			ui.menu.set("car_shift", 0.24)
	# Ações
	var actions := HBoxContainer.new()
	actions.name = "StageActions"
	actions.anchor_top = 1.0
	actions.anchor_bottom = 1.0
	actions.anchor_right = 1.0
	actions.offset_left = 24.0
	actions.offset_right = -24.0
	actions.offset_top = -84.0
	actions.offset_bottom = -42.0
	actions.add_theme_constant_override("separation", 10)
	_stage.add_child(actions)
	var cfg := _button("⚙  CONFIGURAÇÕES DA SALA", func() -> void:
		room_view = "settings"
		_rebuild()
		ui._focus_screen.call_deferred(), false, 270)
	cfg.name = "SettingsButton"
	cfg.tooltip_text = "Pista, voltas, classificatória, senha e as outras abas (amigos, grupo, missões, ranking)"
	actions.add_child(cfg)
	var leave := _button("Sair da sala", func() -> void: _ask("room_leave"), false, 130)
	leave.name = "LeaveButton"
	actions.add_child(leave)
	_spacer(actions)
	var my_ready := false
	var watching := false
	for m: Dictionary in members:
		if str(m["id"]) == me:
			my_ready = m.get("ready", false)
			watching = m.get("spectator", false)
	var hints := [[JOY_BUTTON_A, "Selecionar"], [JOY_BUTTON_B, "Voltar"], [[JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER], "Abas"]]
	if lobby:
		var starter: bool = host and room.get("kind", "") != "queue"
		if room.get("kind", "") != "queue":
			var wb := _button("CORRER" if watching else "SÓ ASSISTIR", func() -> void: _ask("room_spectate", {"on": not watching}), false, 140)
			wb.name = "WatchButton"
			wb.tooltip_text = "Voltar a correr na próxima largada" if watching else "Entrar na corrida só como observador (sem carro)"
			actions.add_child(wb)
		if custom:
			var inv := _button("CONVIDAR", func() -> void: _stage_invite(), false, 150)
			inv.name = "InviteButton"
			inv.tooltip_text = "Chamar um amigo que está online para esta sala"
			actions.add_child(inv)
		if not watching:
			var rb := _button("✔ PRONTO" if my_ready else "MARCAR PRONTO", func() -> void: _ask("room_ready", {"ready": not my_ready}), not my_ready and not starter, 190)
			rb.name = "ReadyButton"
			actions.add_child(rb)
			# Controle: quem não larga a sala marca pronto com Start; o anfitrião, com Triângulo/Y
			if not starter:
				ui._pad_primary(rb)
				hints.append([JOY_BUTTON_START, "Pronto"])
			elif not ui.pad_actions.has(JOY_BUTTON_Y):
				ui._pad_primary(rb, JOY_BUTTON_Y)
		if starter:
			var go := _button("INICIAR TORNEIO" if not tour.is_empty() else "INICIAR CORRIDA", func() -> void: _ask("room_start"), true, 230)
			go.name = "StartButton"
			actions.add_child(go)
			ui._pad_primary(go)
			hints.append([JOY_BUTTON_START, "Iniciar"])
	else:
		actions.add_child(_label("A corrida desta sala está acontecendo.", "RetroMuted"))
	for c in actions.get_children():
		if c is Button:
			(c as Button).custom_minimum_size.y = 42.0
	ui.set_hints(hints)
	_stage.resized.connect(_place_stage)
	_link_stage()
	if _friends.is_empty():
		net.send_to_server("friends")


## Põe os cartões e os estados sobre os carros (modo de até quatro pilotos): as posições vêm da
## câmera da garagem (MainMenu.lobby_anchor).
func _place_stage() -> void:
	if not is_instance_valid(_stage) or stage_mode != "row" or ui.menu == null or not ui.menu.has_method("lobby_anchor"):
		return
	for i in STAGE_ROW_MAX:
		var top: Vector2 = ui.menu.call("lobby_anchor", i, "top")
		var bottom: Vector2 = ui.menu.call("lobby_anchor", i, "bottom")
		var card := _stage.get_node_or_null("StageCard%d" % i) as Control
		if card:
			var cs := card.get_combined_minimum_size()
			card.size = cs
			card.position = Vector2(top.x - cs.x * 0.5, top.y - cs.y)
			var crown := _stage.get_node_or_null("StageCrown%d" % i) as Control
			if crown:
				crown.position = card.position + Vector2(14.0, -26.0)
		var chip := _stage.get_node_or_null("StageStatus%d" % i) as Control
		if chip:
			var hs := chip.get_combined_minimum_size()
			chip.size = hs
			chip.position = Vector2(bottom.x - hs.x * 0.5, bottom.y)
		var free := _stage.get_node_or_null("StageFree%d" % i) as Control
		if free:
			var fs := free.get_combined_minimum_size()
			free.position = Vector2(top.x - fs.x * 0.5, top.y + 40.0)


## Controle na vitrine: os quatro lados pela posição na tela, assim que ela assentar.
func _link_stage() -> void:
	for i in 2:
		await get_tree().process_frame
		if not is_inside_tree():
			return
	if is_instance_valid(_stage) and _stage.is_inside_tree():
		_place_stage()
		link_spatial([_stage])


## CONVIDAR (vitrine): a lista dos amigos online que não estão correndo nem nesta sala.
func _stage_invite() -> void:
	var room: Dictionary = net.room
	var online_friends := (_friends.get("friends", []) as Array).filter(func(f: Dictionary) -> bool:
		return f["online"] and not f["in_race"] and not (room.get("members", []) as Array).any(func(m: Dictionary) -> bool: return m["id"] == f["id"]))
	if online_friends.is_empty():
		ui.toast("Nenhum amigo online para convidar agora.")
		return
	if not is_instance_valid(_stage):
		return
	var pm := PopupMenu.new()
	for f: Dictionary in online_friends:
		pm.add_item(str(f["name"]))
	pm.id_pressed.connect(func(i: int) -> void:
		var r := await _ask("room_invite", {"id": online_friends[i]["id"]})
		if r.get("ok", false):
			ui.toast("Convite enviado"))
	pm.popup_hide.connect(pm.queue_free)
	_stage.add_child(pm)
	var anchor := _stage.get_node_or_null("StageActions/InviteButton") as Control
	var at := Vector2i(anchor.get_screen_position()) if anchor else Vector2i(200, 200)
	pm.popup(Rect2i(at - Vector2i(0, 28 * online_friends.size() + 16), Vector2i(220, 0)))


## Ícone do card de um piloto (linha da lista).
class StageIcon extends Control:
	var art := ""

	func _init() -> void:
		custom_minimum_size = Vector2(34, 34)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		preload("res://scripts/ui/card_art.gd").icon(self, art, Rect2(Vector2.ZERO, size))


## Coluna da corrida: modo (corrida única ou torneio), pista(s) e ajustes.
func _build_room_race(box: VBoxContainer, room: Dictionary, st: Dictionary, tour: Array, editable: bool, custom: bool) -> void:
	var track_id := str(st.get("track", "monza"))
	# Modo: corrida única ou torneio (só sala Custom)
	if custom:
		var mode := _row(box, 6)
		mode.add_child(_label("MODO", "RetroKicker"))
		if editable:
			var single := _button("CORRIDA ÚNICA", func() -> void: _ask("room_settings", {"tournament": []}), tour.is_empty(), 150)
			var many := _button("TORNEIO", func() -> void:
				if tour.is_empty():
					# Começa com a pista da sala e a seguinte da lista (o mínimo são duas)
					var next: String = RaceSettings.TRACKS[(RaceSettings.track_index(track_id) + 1) % RaceSettings.TRACKS.size()]["id"]
					_ask("room_settings", {"tournament": [track_id, next]}), not tour.is_empty(), 150)
			single.add_theme_font_size_override("font_size", 12)
			many.add_theme_font_size_override("font_size", 12)
			mode.add_child(single)
			mode.add_child(many)
		else:
			mode.add_child(_label("Torneio" if not tour.is_empty() else "Corrida única"))
		if not tour.is_empty():
			box.add_child(_label("As pistas são corridas em sequência com os mesmos pilotos; entre uma e outra, o placar de pontos.", "RetroMuted", 12))
	# Pista: carrossel (só o anfitrião gira). A sala se refaz a cada mudança: o novo continua o giro
	# de onde o anterior estava. No torneio, o carrossel escolhe a pista que entra na lista.
	var touring := not tour.is_empty()
	var pick := _tour_pick if touring and RaceSettings.valid_track(_tour_pick) == _tour_pick and _tour_pick != "" else track_id
	var carousel := TrackCarousel.new()
	carousel.name = "TrackCarousel"
	carousel.editable = editable
	carousel.selected = RaceSettings.track_index(pick)
	carousel.category = RaceSettings.category_of(pick)
	carousel.start_pos = _carousel.pos if is_instance_valid(_carousel) and _carousel.category == carousel.category else -1.0
	carousel.custom_minimum_size = Vector2(0, 150)
	if touring:
		carousel.track_changed.connect(func(i: int) -> void: _tour_pick = RaceSettings.TRACKS[i]["id"])
	else:
		carousel.track_changed.connect(func(i: int) -> void: _ask("room_settings", {"track": RaceSettings.TRACKS[i]["id"]}))
	# Abas Reais/Fantasia (só o anfitrião troca; a categoria segue a pista da sala)
	if editable:
		box.add_child(TrackCarousel.category_tabs(carousel))
	box.add_child(carousel)
	_carousel = carousel
	if editable:
		# Controle: L2/R2 giram as pistas (L1/R1 são as abas do multiplayer)
		ui._pad_carousel(carousel, PAD.LT, PAD.RT)
	if touring:
		_build_tour_list(box, tour, editable, st, room)
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 6)
	box.add_child(grid)
	_setting(grid, "Voltas", NetProtocol.ROOM_LAPS.map(func(x: int) -> String: return str(x)), NetProtocol.ROOM_LAPS.find(int(st.get("laps", 5))), editable,
		func(i: int) -> void: _ask("room_settings", {"laps": NetProtocol.ROOM_LAPS[i]}))
	_setting(grid, "Bots", ["Com bots", "Sem bots"], 0 if st.get("bots", true) else 1, editable and custom,
		func(i: int) -> void: _ask("room_settings", {"bots": i == 0}))
	_setting(grid, "Corredores", NetProtocol.ROOM_CARS.map(func(x: int) -> String: return "%d no grid" % x),
		maxi(NetProtocol.ROOM_CARS.find(int(st.get("cars", NetProtocol.MAX_ROOM_PLAYERS))), 0), editable and custom,
		func(i: int) -> void: _ask("room_settings", {"cars": NetProtocol.ROOM_CARS[i]}))
	_setting(grid, "Dificuldade", DIFFICULTIES, int(st.get("difficulty", 1)), editable,
		func(i: int) -> void: _ask("room_settings", {"difficulty": i}))
	_setting(grid, "DRS", ["Livre", "Até 1 s do carro da frente"], int(st.get("drs", 0)), editable,
		func(i: int) -> void: _ask("room_settings", {"drs": i}))
	_check(grid, "Colisões no box", bool(st.get("pit_collisions", false)), editable,
		func(on: bool) -> void: _ask("room_settings", {"pit_collisions": on}))
	_check(grid, "Volta de aquecimento", bool(st.get("formation", false)), editable,
		func(on: bool) -> void: _ask("room_settings", {"formation": on}))
	# Guia de linha ideal: desligada, não aparece para nenhum jogador da sala (vale no torneio todo)
	_check(grid, "Guia de linha ideal", bool(st.get("line_guide", true)), editable,
		func(on: bool) -> void: _ask("room_settings", {"line_guide": on}))
	# Horário, ambiente e clima: da sala na corrida única; no torneio cada pista tem os seus (na
	# lista de pistas, acima)
	if not touring:
		_setting(grid, "Horário", Array(DaylightPresets.TIME_NAMES), int(st.get("time_of_day", 0)), editable,
			func(i: int) -> void: _ask("room_settings", {"time_of_day": i}))
		_setting(grid, "Ambiente", Array(DaylightPresets.BIOME_NAMES), int(st.get("biome", 0)), editable,
			func(i: int) -> void: _ask("room_settings", {"biome": i}))
		if Weather.allows(track_id):
			_setting(grid, "Clima", Array(Weather.NAMES), int(st.get("weather", 0)), editable,
				func(i: int) -> void: _ask("room_settings", {"weather": i}))
		else:
			grid.add_child(_label("CLIMA", "RetroKicker"))
			grid.add_child(_label("Sem chuva nesta pista"))
	box.add_child(_label("Largada: sem classificatória, os pilotos largam pela faixa de comportamento (as melhores na frente; sorteio dentro da faixa). Com classificatória, comportamento baixo perde posições no grid.",
		"RetroMuted", 12))


## Torneio: as pistas na ordem (o anfitrião tira com ✕ e põe a do carrossel com ADICIONAR).
func _build_tour_list(box: VBoxContainer, tour: Array, editable: bool, st: Dictionary = {}, room: Dictionary = {}) -> void:
	var head := _row(box, 8)
	head.add_child(_label("PISTAS DO TORNEIO (%d/%d)" % [tour.size(), Tournament.MAX_TRACKS], "RetroKicker"))
	_spacer(head)
	if editable:
		var add := _button("+ ADICIONAR A PISTA DO CARROSSEL", func() -> void:
			var id: String = RaceSettings.TRACKS[_carousel.selected]["id"] if is_instance_valid(_carousel) else ""
			if id != "":
				_ask("room_settings", {"tournament": tour + [id]}), true)
		add.add_theme_font_size_override("font_size", 12)
		add.disabled = tour.size() >= Tournament.MAX_TRACKS
		head.add_child(add)
		# Controle: Triângulo/Y adiciona
		ui._pad_primary(add, JOY_BUTTON_Y)
	# Uma linha por pista: a pista e o horário, o ambiente e o clima dela (o anfitrião escolhe; os
	# outros veem). Sala de servidor antigo, sem esses campos, mostra o padrão.
	var moods := Tournament.clean_moods(st.get("tournament_moods", []), tour)
	var list_box := VBoxContainer.new()
	list_box.name = "TourList"
	list_box.add_theme_constant_override("separation", 4)
	box.add_child(list_box)
	for k in tour.size():
		var track := str(tour[k])
		var mood: Dictionary = moods[k]
		var row := _row(list_box, 6)
		var chip := TrackChip.new()
		chip.index = k + 1
		chip.track = track
		chip.removable = editable and tour.size() > Tournament.MIN_TRACKS
		chip.disabled = not chip.removable
		chip.tooltip_text = "Tirar do torneio" if chip.removable else ("O torneio precisa de pelo menos %d pistas" % Tournament.MIN_TRACKS if editable else "")
		chip.pressed.connect(func() -> void:
			var list := tour.duplicate()
			var kept := moods.duplicate(true)
			list.remove_at(k)
			kept.remove_at(k)
			_ask("room_settings", {"tournament": list, "tournament_moods": kept}))
		row.add_child(chip)
		if editable:
			row.add_child(_mood_option(Array(DaylightPresets.TIME_NAMES), int(mood["time_of_day"]), "Horário desta pista", 118,
				func(i: int) -> void: _ask("room_settings", {"tournament_mood": {"index": k, "time_of_day": i}})))
			row.add_child(_mood_option(Array(DaylightPresets.BIOME_NAMES), int(mood["biome"]), "Ambiente desta pista", 108,
				func(i: int) -> void: _ask("room_settings", {"tournament_mood": {"index": k, "biome": i}})))
			if Weather.allows(track):
				row.add_child(_mood_option(Array(Weather.SHORT_NAMES), int(mood["weather"]),
					"Clima desta pista. Padrão: 10% de chance de chuva. Chuva: chove sempre.", 100,
					func(i: int) -> void: _ask("room_settings", {"tournament_mood": {"index": k, "weather": i}})))
			else:
				var dry := _label("Sem chuva", "RetroMuted", 12)
				dry.custom_minimum_size = Vector2(100, 0)
				dry.tooltip_text = "Nesta pista não chove"
				dry.mouse_filter = Control.MOUSE_FILTER_PASS
				row.add_child(dry)
		else:
			var summary := _label("%s · %s · %s" % [DaylightPresets.TIME_NAMES[int(mood["time_of_day"])], DaylightPresets.BIOME_NAMES[int(mood["biome"])],
				"clima padrão" if Weather.allows(track) and int(mood["weather"]) == 0 else Weather.label(int(mood["weather"]), track).to_lower()], "", 13)
			summary.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row.add_child(summary)
	box.add_child(_label("Pontos por corrida: %s · +%d pela volta mais rápida. Os bots também pontuam." % [
		" ".join(Tournament.POINTS.map(func(p: int) -> String: return str(p))), Tournament.FASTEST_BONUS], "RetroMuted", 12))
	# Pneus limitados: a regra e, com o torneio em andamento, o que resta a este jogador
	var running: Dictionary = room.get("tour", {}) if room.get("tour") is Dictionary else {}
	var stocks: Dictionary = running.get("tyres", {}) if running.get("tyres") is Dictionary else {}
	var mine := TyreStock.clean(stocks.get(str(net.account.get("id", ""))))
	if TyreStock.limited(mine):
		var left := _label("SEUS PNEUS PARA O RESTO DO TORNEIO: %s · chuva sem limite" % TyreStock.text(mine), "", 13, Retro.c("accent_2"))
		left.name = "TyresLeft"
		box.add_child(left)
	else:
		var rule := _label("Pneus do torneio: %d jogos de macio, %d de médio e %d de duro por piloto para as %d pistas; o que sobra de uma pista vale nas outras. Um jogo é gasto na largada e a cada troca no box. O pneu de chuva não tem limite." % [
			tour.size(), tour.size(), tour.size(), tour.size()], "RetroMuted", 12)
		rule.name = "TyresRule"
		rule.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		box.add_child(rule)


## Seletor compacto de uma linha da lista de pistas do torneio.
func _mood_option(items: Array, selected: int, tip: String, width: float, action: Callable) -> OptionButton:
	var o := OptionButton.new()
	for it in items:
		o.add_item(str(it))
	o.selected = clampi(selected, 0, items.size() - 1)
	o.tooltip_text = tip
	o.custom_minimum_size = Vector2(width, 0)
	o.add_theme_font_size_override("font_size", 12)
	o.item_selected.connect(action)
	return o


## Coluna dos pilotos: os cards de quem está na sala, convite e as ações.
func _build_room_players(box: VBoxContainer, room: Dictionary, st: Dictionary, me: String, host: bool, lobby: bool, custom: bool, tour: Array) -> void:
	var friend_ids := (_friends.get("friends", []) as Array).map(func(f: Dictionary) -> String: return f["id"])
	var outgoing := (_friends.get("outgoing", []) as Array).map(func(f: Dictionary) -> String: return f["id"])
	var all_members: Array = room.get("members", [])
	var watchers := all_members.filter(func(m: Dictionary) -> bool: return m.get("spectator", false))
	box.add_child(_label("PILOTOS (%d/%d)%s" % [all_members.size() - watchers.size(), int(st.get("max", NetProtocol.MAX_ROOM_PLAYERS)),
		("  ·  %d OBSERVADOR%s" % [watchers.size(), "ES" if watchers.size() > 1 else ""]) if not watchers.is_empty() else ""], "RetroKicker"))
	var grid := GridContainer.new()
	grid.name = "PlayerCards"
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_child(grid)
	for m: Dictionary in all_members:
		var cell := HBoxContainer.new()
		cell.add_theme_constant_override("separation", 4)
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(cell)
		var card := PLAYER_CARD.new()
		# (versão baixa: os cartões grandes ficam na vitrine da sala, e as duas colunas cabem na tela)
		card.compact = true
		var d := m.duplicate()
		d["me"] = m["id"] == me
		card.data = d
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.tooltip_text = "Comportamento %d (%s): decide a posição de largada." % [int(m.get("behavior", Behavior.START)),
			Behavior.band_name(int(m.get("behavior", Behavior.START)))]
		cell.add_child(card)
		# Pedir amizade na mesa
		if m["id"] != me and not m["id"] in friend_ids:
			if m["id"] in outgoing:
				var sent := _label("✉", "RetroMuted", 16)
				sent.tooltip_text = "Pedido de amizade enviado"
				sent.mouse_filter = Control.MOUSE_FILTER_PASS
				cell.add_child(sent)
			else:
				var fb := _button("+", func() -> void:
					var r := await _ask("friend_add_player", {"id": m["id"]})
					if r.get("ok", false):
						ui.toast("Vocês agora são amigos!" if r.get("friends_now", false) else "Pedido de amizade enviado")
						net.send_to_server("friends"))
				fb.tooltip_text = "Pedir amizade"
				fb.custom_minimum_size = Vector2(34, 34)
				fb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
				cell.add_child(fb)
		else:
			# (o mesmo espaço do botão, para os cards ficarem todos da mesma largura)
			var gap := Control.new()
			gap.custom_minimum_size = Vector2(34, 0)
			cell.add_child(gap)
	# Lugares vagos do grid (para a sala não parecer vazia e mostrar quantos cabem)
	var free := int(st.get("max", NetProtocol.MAX_ROOM_PLAYERS)) - (all_members.size() - watchers.size())
	for k in mini(free, maxi(4 - all_members.size(), 0) + (all_members.size() % 2)):
		var slot := PanelContainer.new()
		slot.add_theme_stylebox_override("panel", Retro.panel_style(6.0, 0.25))
		slot.custom_minimum_size = Vector2(0, 62)
		slot.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var l := _label("lugar vago", "RetroMuted", 12)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		slot.add_child(l)
		grid.add_child(slot)
	# Convidar amigo online (Custom)
	if custom and lobby:
		var online_friends := (_friends.get("friends", []) as Array).filter(func(f: Dictionary) -> bool:
			return f["online"] and not f["in_race"] and not (room.get("members", []) as Array).any(func(m: Dictionary) -> bool: return m["id"] == f["id"]))
		if not online_friends.is_empty():
			var inv := _row(box)
			inv.add_child(_label("CONVIDAR", "RetroKicker"))
			var o := OptionButton.new()
			o.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			for f: Dictionary in online_friends:
				o.add_item(str(f["name"]))
			inv.add_child(o)
			inv.add_child(_button("Chamar", func() -> void:
				var r := await _ask("room_invite", {"id": online_friends[o.selected]["id"]})
				if r.get("ok", false):
					ui.toast("Convite enviado")))
	# Classificatória e senha (ao lado dos pilotos: a coluna da corrida fica com a pista e a prova)
	var editable: bool = host and lobby and room.get("kind", "") != "queue"
	box.add_child(_label("CLASSIFICATÓRIA", "RetroKicker"))
	var qgrid := GridContainer.new()
	qgrid.columns = 4
	qgrid.add_theme_constant_override("h_separation", 8)
	qgrid.add_theme_constant_override("v_separation", 6)
	box.add_child(qgrid)
	_setting(qgrid, "Voltas", RaceSettings.QUALI_LAP_NAMES, int(st.get("quali_laps", 0)), editable,
		func(i: int) -> void: _ask("room_settings", {"quali_laps": i}))
	_setting(qgrid, "Tempo", RaceSettings.QUALI_TIME_NAMES, int(st.get("quali_time", 0)), editable,
		func(i: int) -> void: _ask("room_settings", {"quali_time": i}))
	_check(qgrid, "Colisão entre carros", bool(st.get("quali_collisions", true)), editable,
		func(on: bool) -> void: _ask("room_settings", {"quali_collisions": on}))
	_check(qgrid, "Infração anula volta", bool(st.get("quali_strict", true)), editable,
		func(on: bool) -> void: _ask("room_settings", {"quali_strict": on}))
	if editable and custom:
		var prow := _row(box)
		prow.add_child(_label("SENHA", "RetroKicker"))
		var pw := LineEdit.new()
		pw.placeholder_text = "nova senha (vazio = aberta)"
		pw.secret = true
		pw.max_length = 24
		pw.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		prow.add_child(pw)
		prow.add_child(_button("Salvar senha", func() -> void: _ask("room_settings", {"password": pw.text})))
	# Ações: no rodapé do painel, sempre à vista
	var actions := _footer
	_footer.visible = true
	var back_stage := _button("◄ VER A SALA", func() -> void:
		room_view = "stage"
		_rebuild()
		ui._focus_screen.call_deferred(), false, 150)
	back_stage.name = "StageButton"
	back_stage.tooltip_text = "Voltar à vitrine da sala (os carros dos pilotos)"
	actions.add_child(back_stage)
	var my_ready := false
	var watching := false
	for m: Dictionary in room.get("members", []):
		if m["id"] == me:
			my_ready = m["ready"]
			watching = m.get("spectator", false)
	var hints := [[JOY_BUTTON_A, "Selecionar"], [JOY_BUTTON_B, "Voltar"], [[JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER], "Abas"]]
	if lobby:
		var starter: bool = host and room.get("kind", "") != "queue"
		if not watching:
			var rb := _button("✔ PRONTO" if my_ready else "MARCAR PRONTO", func() -> void: _ask("room_ready", {"ready": not my_ready}), not my_ready and not starter, 190)
			actions.add_child(rb)
			# Controle: quem não larga a sala marca pronto com Start; o anfitrião, com Triângulo/Y
			if not starter:
				ui._pad_primary(rb)
				hints.append([JOY_BUTTON_START, "Pronto"])
			elif not ui.pad_actions.has(JOY_BUTTON_Y):
				ui._pad_primary(rb, JOY_BUTTON_Y)
		if room.get("kind", "") != "queue":
			# Observador: assiste a corrida (câmeras de TV), sem carro e sem ocupar lugar no grid
			var wb := _button("CORRER" if watching else "SÓ ASSISTIR", func() -> void: _ask("room_spectate", {"on": not watching}), false, 140)
			wb.tooltip_text = "Voltar a correr na próxima largada" if watching else "Entrar na corrida só como observador (sem carro)"
			actions.add_child(wb)
		if starter:
			var go := _button("LARGAR O TORNEIO" if not tour.is_empty() else "LARGAR", func() -> void: _ask("room_start"), true, 220 if not tour.is_empty() else 190)
			go.name = "StartButton"
			actions.add_child(go)
			ui._pad_primary(go)
			hints.append([JOY_BUTTON_START, "Largar"])
			hints.append([[PAD.LT, PAD.RT], "Pista"])
	else:
		actions.add_child(_label("A corrida desta sala está acontecendo.", "RetroMuted"))
	_spacer(actions)
	actions.add_child(_button("Sair da sala", func() -> void: _ask("room_leave")))
	ui.set_hints(hints)


## Pista do torneio na lista: número, traçado e nome; o anfitrião tira com um clique.
class TrackChip extends Button:
	var index := 1
	var track := "monza"
	var removable := false

	func _ready() -> void:
		custom_minimum_size = Vector2(196, 40)
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		focus_mode = Control.FOCUS_ALL if removable else Control.FOCUS_NONE
		flat = true

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		draw_rect(r, Color(Retro.c("surface_2"), 0.6))
		draw_rect(r, Retro.c("accent") if is_hovered() and removable else Retro.line(2), false, 1.0)
		if has_focus():
			draw_rect(r.grow(2.0), Retro.c("accent_2"), false, 2.0)
		var f := Retro.display(800)
		draw_string(f, Vector2(8, 26), str(index), HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Retro.c("accent_2"))
		# Traçado da pista
		var pts := TrackCarousel.outline(track)
		if pts.size() > 2:
			var box := Rect2(26, 6, 34, size.y - 12)
			var lo := pts[0]
			var hi := pts[0]
			for p in pts:
				lo = lo.min(p)
				hi = hi.max(p)
			var span := hi - lo
			var s := minf(box.size.x / maxf(span.x, 0.001), box.size.y / maxf(span.y, 0.001))
			var line := PackedVector2Array()
			for p in pts:
				line.append(box.get_center() + (p - (lo + hi) * 0.5) * s)
			line.append(line[0])
			draw_polyline(line, Retro.c("text"), 1.5, true)
		draw_string(Retro.body(600), Vector2(68, 25), RaceSettings.track_name(track), HORIZONTAL_ALIGNMENT_LEFT,
			size.x - 68 - (22 if removable else 6), 13, Retro.c("text"))
		if removable:
			draw_string(f, Vector2(size.x - 18, 25), "✕", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Retro.c("bad") if is_hovered() else Retro.c("muted"))


## Ajuste liga/desliga da sala: caixa de marcar para o anfitrião, texto para os outros.
func _check(grid: GridContainer, label: String, value: bool, editable: bool, action: Callable) -> void:
	grid.add_child(_label(label.to_upper(), "RetroKicker"))
	if editable:
		var cb := CheckBox.new()
		cb.text = "Sim" if value else "Não"
		cb.button_pressed = value
		cb.toggled.connect(action)
		grid.add_child(cb)
	else:
		grid.add_child(_label("Sim" if value else "Não"))


func _setting(grid: GridContainer, label: String, items: Array, selected: int, editable: bool, action: Callable) -> void:
	grid.add_child(_label(label.to_upper(), "RetroKicker"))
	if editable:
		var o := OptionButton.new()
		for it in items:
			o.add_item(str(it))
		o.selected = maxi(selected, 0)
		o.item_selected.connect(action)
		o.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(o)
	else:
		grid.add_child(_label(str(items[clampi(selected, 0, items.size() - 1)]) if not items.is_empty() else "-"))


# ---------------------------------------------------------------------------
# Amigos
# ---------------------------------------------------------------------------
func _build_friends() -> void:
	var mine := _card()
	var r1 := _row(mine)
	r1.add_child(_label("SEU CÓDIGO", "RetroKicker"))
	var code := _label(str(net.account.get("code", "")), "", 26)
	code.add_theme_font_override("font", Retro.display(900))
	code.add_theme_color_override("font_color", Retro.c("accent_2"))
	r1.add_child(code)
	_spacer(r1)
	r1.add_child(_button("Copiar", func() -> void:
		DisplayServer.clipboard_set(str(net.account.get("code", "")))
		ui.toast("Código copiado")))
	var r2 := _row(mine)
	var edit := LineEdit.new()
	edit.placeholder_text = "Código do amigo (ABC-234)"
	edit.max_length = 9
	edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	r2.add_child(edit)
	r2.add_child(_button("ADICIONAR", func() -> void:
		var r := await _ask("friend_add", {"code": edit.text})
		if r.get("ok", false):
			ui.toast("Vocês agora são amigos!" if r.get("friends_now", false) else "Pedido enviado")
			edit.text = "", true, 140))
	mine.add_child(_label("Até %d amigos. Pedido cruzado vira amizade na hora." % NetProtocol.MAX_FRIENDS, "RetroMuted", 12))
	if _friends.is_empty():
		var r: Dictionary = await net.request("friends")
		if not is_inside_tree():
			return
		_friends = r
	var incoming: Array = _friends.get("incoming", [])
	if not incoming.is_empty():
		_section("PEDIDOS RECEBIDOS")
		for f: Dictionary in incoming:
			var row := _row(_content)
			row.add_child(_level_badge(int(f["level"])))
			var n := _label(str(f["name"]), "", 16)
			n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row.add_child(n)
			row.add_child(_button("Aceitar", func() -> void: _ask("friend_accept", {"id": f["id"]}), true))
			row.add_child(_button("Recusar", func() -> void: _ask("friend_decline", {"id": f["id"]})))
	var outgoing: Array = _friends.get("outgoing", [])
	if not outgoing.is_empty():
		_section("PEDIDOS ENVIADOS")
		for f: Dictionary in outgoing:
			var row := _row(_content)
			var n := _label("%s  ·  %s" % [f["name"], f["code"]], "RetroMuted")
			n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row.add_child(n)
			row.add_child(_button("Cancelar", func() -> void: _ask("friend_decline", {"id": f["id"]})))
	var friends: Array = _friends.get("friends", []).duplicate()
	# Online primeiro, depois por nome
	friends.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if a["online"] != b["online"]:
			return a["online"]
		return str(a["name"]) < str(b["name"]))
	_section("AMIGOS (%d/%d)" % [friends.size(), NetProtocol.MAX_FRIENDS])
	if friends.is_empty():
		_content.add_child(_label("Passe seu código para os amigos ou adicione alguém que correu com você na sala.", "RetroMuted"))
	var me: String = net.account.get("id", "")
	var party: Dictionary = net.party
	var leader: bool = party.is_empty() or party.get("leader", "") == me
	var in_custom: bool = not net.room.is_empty() and net.room.get("kind", "") == "custom" and net.room.get("state", "") == "lobby"
	for f: Dictionary in friends:
		var row := _row(_content)
		row.add_child(_status_dot(f["online"], f["in_race"]))
		row.add_child(_level_badge(int(f["level"])))
		var n := _label(str(f["name"]), "", 15)
		row.add_child(n)
		if str(f.get("title", "")) != "":
			row.add_child(_title_label(str(f["title"]), 12))
		var gap := Control.new()
		gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(gap)
		row.add_child(_button("Perfil", func() -> void: _open_profile(f["id"])))
		var in_party: bool = (party.get("members", []) as Array).any(func(m: Dictionary) -> bool: return m["id"] == f["id"])
		if f["online"] and leader and not in_party:
			row.add_child(_button("Grupo", func() -> void:
				var r := await _ask("party_invite", {"id": f["id"]})
				if r.get("ok", false):
					ui.toast("Convite para o grupo enviado")))
		if f["online"] and in_custom:
			row.add_child(_button("Sala", func() -> void:
				var r := await _ask("room_invite", {"id": f["id"]})
				if r.get("ok", false):
					ui.toast("Convite para a sala enviado")))
		var rm := _button("Confirmar?" if _confirm_remove == f["id"] else "✕", func() -> void:
			if _confirm_remove == f["id"]:
				_confirm_remove = ""
				_ask("friend_remove", {"id": f["id"]})
			else:
				_confirm_remove = f["id"]
				_queue_rebuild())
		rm.tooltip_text = "Desfazer amizade"
		row.add_child(rm)


# ---------------------------------------------------------------------------
# Grupo
# ---------------------------------------------------------------------------
func _build_party() -> void:
	var party: Dictionary = net.party
	var me: String = net.account.get("id", "")
	if party.is_empty():
		var card := _card()
		card.add_child(_label("Sem grupo", "", 18))
		card.add_child(_label("Chame amigos online pela aba AMIGOS (botão Grupo). Até %d pessoas; quem chama é o líder e escolhe a partida." % NetProtocol.MAX_PARTY, "RetroMuted"))
		return
	var leader: bool = party.get("leader", "") == me
	_section("GRUPO (%d/%d)" % [(party.get("members", []) as Array).size(), NetProtocol.MAX_PARTY])
	for m: Dictionary in party.get("members", []):
		var row := _row(_content)
		row.add_child(_level_badge(int(m["level"])))
		var n := _label(("★ " if m["leader"] else "") + str(m["name"]) + ("  (você)" if m["id"] == me else ""), "", 16)
		n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(n)
	if leader:
		_section("JOGAR COM O GRUPO")
		var modes := [
			["bots", "CONTRA BOTS", "Uma sala só do grupo, com bots completando o grid."],
			["queue", "FILA", "O grupo entra junto numa corrida rápida."],
			["custom", "CUSTOM", "O grupo vai para a sua sala Custom (ou uma nova)."],
		]
		for md in modes:
			var row := _row(_content)
			var v := VBoxContainer.new()
			v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row.add_child(v)
			v.add_child(_label(md[1], "", 16))
			v.add_child(_label(md[2], "RetroMuted", 12))
			row.add_child(_button("Ir", func() -> void:
				var r := await _ask("party_start", {"kind": md[0]})
				if r.get("ok", false):
					tab = "rooms"
					_queue_rebuild(), true, 90))
	else:
		_content.add_child(_label("O líder escolhe a partida; você entra junto.", "RetroMuted"))
	var leave := _row(_content)
	_spacer(leave)
	leave.add_child(_button("Sair do grupo", func() -> void: _ask("party_leave")))


# ---------------------------------------------------------------------------
# Ranking
# ---------------------------------------------------------------------------
func _build_ranking() -> void:
	var sub := _row(_content, 6)
	for t in Ranking.TABS:
		var b := _button(t[1], func() -> void:
			_rank_tab = t[0]
			_queue_rebuild())
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if t[0] == _rank_tab:
			b.theme_type_variation = "PrimaryButton"
		sub.add_child(b)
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
		var r: Dictionary = await net.request("ranking")
		if not is_instance_valid(list):
			return
		_ranking = r
		# O servidor guarda por 15 s; pede de novo da próxima vez que abrir a aba
		get_tree().create_timer(NetProtocol.RANKING_CACHE_S).timeout.connect(func() -> void: _ranking = {})
	var view: Dictionary = _ranking.get("tabs", {}).get(Ranking.lap_tab(_rank_track) if _rank_tab == "best_lap" else _rank_tab, {})
	var rows: Array = view.get("rows", [])
	var me: String = net.account.get("id", "")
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
# Perfil
# ---------------------------------------------------------------------------
func _open_profile(id: String) -> void:
	var r := await _ask("profile_of", {"id": id})
	if r.get("ok", true) == false:
		return
	_profile_view = r
	tab = "profile"
	_rebuild()


func _build_profile() -> void:
	var p := _profile_view
	if p.is_empty():
		var r: Dictionary = await net.request("profile_of")
		if not is_inside_tree():
			return
		if r.get("ok", true) == false:
			_content.add_child(_label(str(r.get("error", "")), "", 14, Retro.c("bad")))
			return
		p = r
	var own: bool = p.get("own", false)
	if not own:
		_content.add_child(_button("← Meu perfil", func() -> void:
			_profile_view = {}
			_rebuild()))
	# Card do jogador (o cartão que aparece nas salas): ícone e banner ganhos nas roletas
	var eq: Dictionary = (get_node("/root/Profile") as PlayerProfile).equipped if own else {}
	var pc := PLAYER_CARD.new()
	pc.name = "PlayerCard"
	pc.data = {"name": str(p.get("name", "")), "title": str(p.get("title", "")), "level": int(p.get("level", 1)),
		"behavior": int(p.get("behavior", Behavior.START)), "wins": int(p.get("wins", 0)), "me": own,
		"icon": str(eq.get("card_icon", "")) if own else str(p.get("icon", "")),
		"banner": str(eq.get("card_banner", "")) if own else str(p.get("banner", ""))}
	pc.custom_minimum_size = Vector2(0, 104)
	_content.add_child(pc)
	var score := int(p.get("behavior", Behavior.START))
	_content.add_child(_label("Comportamento %d de %d (%s). Cai com as colisões em que %s o culpado nas corridas online; sobe a cada corrida completada sem causar nenhuma. Decide a posição de largada." % [
		score, Behavior.MAX, Behavior.band_name(score), "você é" if own else "o piloto é"], "RetroMuted", 12))
	if own:
		_build_card_editor()
	var card := _card()
	var top := _row(card)
	top.add_child(_level_badge(int(p.get("level", 1))))
	var n := _label(str(p.get("name", "")), "", 22)
	n.add_theme_font_override("font", Retro.display(800))
	top.add_child(n)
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
	if own:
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
			_ask("set_title", {"title": "" if i == 0 else str(titles[i - 1])}))
		title_row.add_child(o)
		title_row.add_child(preview)
	elif str(p.get("title", "")) != "":
		card.add_child(_title_label(str(p["title"]), 15))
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


## Editor do card: os ícones e os banners da coleção (os que faltam aparecem apagados, com a
## roleta onde saem).
func _build_card_editor() -> void:
	var profile := get_node("/root/Profile") as PlayerProfile
	for kind: String in ["icon", "banner"]:
		var count := profile.collection_count(kind)
		_section("%s (%d de %d na coleção)" % ["ÍCONE DO CARD" if kind == "icon" else "BANNER DO CARD", count.x, count.y])
		var flow := HFlowContainer.new()
		flow.name = "CardIcons" if kind == "icon" else "CardBanners"
		flow.add_theme_constant_override("h_separation", 6)
		flow.add_theme_constant_override("v_separation", 6)
		_content.add_child(flow)
		var current := str(profile.equipped.get("card_" + kind, ""))
		for id in ShopCatalog.items_of_type(kind):
			var it := ShopCatalog.item(id)
			var owned := profile.owns(id)
			var free := ShopCatalog.is_free(id)
			var t := StudioPanel.OptionTile.new()
			t.item_id = id
			t.title = it["name"]
			t.art_kind = kind
			t.selected = current == ("" if free else id)
			t.dim = not owned
			if free:
				t.badge = "GRÁTIS"
				t.badge_color = Retro.c("muted")
			elif not owned:
				t.badge = "FALTA"
				t.badge_color = ShopCatalog.RARITY_COLORS[it["rarity"]]
			t.tip_text = "Usar no seu card." if owned else "Sai na %s (%s)." % [ShopCatalog.ROULETTES[it["roulette"]]["name"], ShopCatalog.RARITY_NAMES[it["rarity"]]]
			t.pressed.connect(func() -> void:
				if owned:
					profile.equip_card(kind, id)
					_queue_rebuild()
				else:
					ui.toast("%s: sai na %s" % [it["name"], ShopCatalog.ROULETTES[it["roulette"]]["name"]]))
			flow.add_child(t)


static func _short(n: int) -> String:
	if n >= 1000:
		return "%.1fk" % (n / 1000.0)
	return str(n)
