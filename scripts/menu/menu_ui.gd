class_name MenuUI
extends CanvasLayer
## Interface do menu principal (visual retrofuturista): logo, saldo de créditos, botões grandes à
## esquerda e as telas Jogar solo (configurar a corrida) e Garagem (Estúdio, Loja, Piloto).
## Nas telas de criação de partida (Jogar solo, tela dividida e a sala online) o logo e o saldo
## saem e o painel sobe até o topo da tela (set_tall).
## Na garagem as abas ficam no topo da tela (as principais grandes, as sub-abas menores embaixo), a
## lista à esquerda e o carro à direita; o logo sai e os créditos vão para o canto de baixo à direita.
## Esc volta ao início.
## Multiplayer (MultiplayerPanel): salas, amigos e grupo; convites e avisos do servidor aparecem em
## qualquer tela. O card do jogador fica no canto de cima à direita e leva ao menu de perfil
## (ProfilePanel: perfil, card, ranking e missões); os créditos ficam no canto de baixo à direita.

const LEFT := 56.0
const PAD := preload("res://scripts/ui/pad_hints.gd")
const MANUAL_PANEL := preload("res://scripts/menu/manual_panel.gd")
const WEATHER := preload("res://scripts/race/weather.gd")
const PAGED_BOX := preload("res://scripts/ui/paged_box.gd")
const PROFILE_PANEL := preload("res://scripts/menu/profile_panel.gd")
const PLAYER_CARD := preload("res://scripts/ui/player_card.gd")
## Tamanho do card do jogador no canto de cima à direita (e o lado do quadrado dele minimizado, na
## garagem, só com o ícone).
const CARD_SIZE := Vector2(300, 92)
const CARD_MINI := 64.0
## Garagem: de quantas em quantas abas principais a lista troca de lado (espelha).
const GARAGE_SIDE_EVERY := 3
## Troca de lado da lista: quanto dura a viagem de cada item e o intervalo entre um item e o próximo.
const SIDE_SLIDE_TIME := 0.36
const SIDE_SLIDE_STEP := 0.035
## Topo do painel principal (px): o normal (abaixo do logo), o largo (sem o logo) e o das telas de
## criação de partida (sem o logo nem o saldo de créditos).
const PANEL_TOP := 196.0
const PANEL_TOP_WIDE := 124.0
const PANEL_TOP_TALL := 48.0

var menu: Node3D
var screen := "home"
var garage_tab := 0

var _root: Control
var _body: Control
var _shade: TextureRect
var _wallet: Label
var _logo_node: Control
var _wallet_node: Control
## Card do jogador no canto de cima à direita (botão que leva ao menu de perfil) e o desenho dele.
var _card_node: Button
var _card_view: Control
## Menu de perfil: a tela para onde o Voltar leva (a de onde ele foi aberto).
var _profile_back := "home"
var _toast: Label
var _profile: PlayerProfile
var _net: Node
var _invites: VBoxContainer
## Sala em que o jogador está ("" = nenhuma): só entrar numa sala nova abre a tela dela.
var _room_id := ""
## Informação do item em foco aberta pelo X do controle (o tooltip dele), ou null.
var _pad_tip: Control
## Janela de confirmação aberta (confirm), ou null.
var _modal: Control
var _modal_back: Control
## Barra dos saves de carro no topo da garagem (Carro 1, 2 e 3).
var _car_bar_node: HBoxContainer
## Quem estava na sala na última atualização (id -> nome): o aviso de quem entrou ou saiu.
var _room_members := {}
## Nomes sobre os carros da sala fora da vitrine dela (show_room_cars): um rótulo por vaga.
var _room_tags: Control
## Cartão das missões na tela inicial (só conectado ao servidor).
var _missions_card: Control
## Controle: o que cada botão faz na tela atual ({botão (JOY_BUTTON_* ou PAD.LT/RT): Callable}).
## Cada tela preenche ao ser montada; a barra de dicas do rodapé mostra o resumo (set_hints).
var pad_actions := {}
## Garagem: a interface recolhida, para inspecionar o carro (dois cliques fora dos painéis, ou
## Y/Triângulo no controle; os mesmos, ou B/Esc, trazem de volta).
var inspecting := false
var _inspect_tip: Label
## O item em foco antes de recolher a interface (volta para ele ao sair da inspeção).
var _inspect_focus: Control
## Garagem: a linha da lista (painel e o resto da largura) e a cruz dos botões do controle.
var _garage_row: HBoxContainer
var _garage_cluster: Control
## Lado da lista na garagem (0 = esquerda, 1 = direita, -1 = recém-montada): a troca anima.
var _garage_side := -1
## Cruz dos botões do controle (A, B, X e Y com o que fazem na tela), em todas as telas do menu: vem das
## dicas da tela (set_hints); só aparece com o controle em uso.
var _cluster: PadCluster
## Deslocamento do carro na tela atual (volta a ele ao sair da inspeção, que centra o carro).
var _car_shift := 0.26
var _hints: Control
var _trigger_down := {}
## Painel grande da tela atual (o criado por _panel) e a etiqueta dele: set_wide() os alarga.
var _main_panel: PanelContainer
var _main_tag: Control
## Início: o botão MULTIPLAYER e a seção que ele abre ao lado (LOCAL e ONLINE).
var _mp_button: BigButton
var _mp_menu: VBoxContainer
## Garagem: o paginador da Loja (L2/R2 passam as páginas) e o painel da aba aberta (Estúdio ou
## Piloto, em lista: L2/R2 chamam o step_tab dele).
var _garage_pager: PAGED_BOX
var _garage_owner: Node


func _ready() -> void:
	layer = 4
	_profile = get_node("/root/Profile") as PlayerProfile
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.theme = Retro.theme()
	add_child(_root)
	# Sombra à esquerda para o menu ler bem sobre a garagem
	_shade = TextureRect.new()
	var shade := _shade
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
	g.colors = PackedColorArray([Color(Retro.c("bg"), 0.92), Color(Retro.c("bg"), 0.7), Color(Retro.c("bg"), 0.0)])
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.width = 128
	gt.height = 4
	shade.texture = gt
	shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shade.stretch_mode = TextureRect.STRETCH_SCALE
	shade.anchor_bottom = 1.0
	shade.anchor_right = 0.62
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(shade)
	_logo_node = _logo()
	_root.add_child(_logo_node)
	_wallet_node = _wallet_panel()
	_root.add_child(_wallet_node)
	_body = Control.new()
	_body.set_anchors_preset(Control.PRESET_FULL_RECT)
	_body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_body)
	# (depois do _body: sem nada focado, o primeiro toque no D-pad vai para o primeiro botão da tela)
	_card_node = _profile_card()
	_root.add_child(_card_node)
	_toast = Label.new()
	_toast.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_toast.position = Vector2(-300, -110)
	_toast.size = Vector2(600, 40)
	_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast.add_theme_font_override("font", Retro.display(800))
	_toast.add_theme_font_size_override("font_size", 18)
	_toast.add_theme_color_override("font_color", Retro.c("warn"))
	_toast.modulate.a = 0.0
	_root.add_child(_toast)
	# Rodapé: dicas de botão do controle (só aparecem com o controle em uso)
	_hints = PAD.bar([])
	_hints.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_hints.position = Vector2(LEFT, -28)
	_root.add_child(_hints)
	_cluster = PadCluster.new()
	_cluster.name = "PadCluster"
	_root.add_child(_cluster)
	# Garagem: como recolher a interface (fora do _root, para continuar à vista com ela recolhida)
	_inspect_tip = Label.new()
	_inspect_tip.theme = Retro.theme()
	_inspect_tip.theme_type_variation = "RetroMuted"
	_inspect_tip.add_theme_font_size_override("font_size", 12)
	_inspect_tip.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_inspect_tip.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_inspect_tip.offset_left = -900.0
	_inspect_tip.offset_top = -30.0
	_inspect_tip.offset_right = -18.0
	_inspect_tip.offset_bottom = -8.0
	_inspect_tip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_inspect_tip.visible = false
	add_child(_inspect_tip)
	_room_tags = Control.new()
	_room_tags.name = "RoomTags"
	_room_tags.set_anchors_preset(Control.PRESET_FULL_RECT)
	_room_tags.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_room_tags)
	_root.move_child(_room_tags, _body.get_index())
	_invites = VBoxContainer.new()
	_invites.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_invites.position = Vector2(-390, 120)
	_invites.custom_minimum_size = Vector2(350, 0)
	_invites.add_theme_constant_override("separation", 8)
	_root.add_child(_invites)
	_profile.changed.connect(_update_wallet)
	_update_wallet()
	_profile.changed.connect(_update_card)
	_net = get_node_or_null("/root/Net")
	if _net:
		_room_id = str((_net.room as Dictionary).get("id", ""))
		_room_members = _member_names(_net.room)
		_net.message.connect(_on_net_message)
		_net.connection_changed.connect(func(_o: bool) -> void:
			_update_card()
			if screen == "home":
				show_screen("home"))
		# A conta mudou (corrida terminada, missão completa, giro): atualiza o cartão das missões
		_net.account_changed.connect(func() -> void:
			_update_card()
			if screen == "home" and is_instance_valid(_missions_card):
				_build_missions_card())
	_update_card()
	var back_to := RaceSettings.return_to
	RaceSettings.return_to = ""
	show_screen("multiplayer" if back_to == "multiplayer" and _net and _net.online else "home")
	Retro.events.changed.connect(_restyle)


## Estilo ou paleta da interface trocados (nas configurações): refaz o que guardou cores e
## fontes do estilo anterior e remonta a tela atual.
func _restyle() -> void:
	var g := (_shade.texture as GradientTexture2D).gradient
	g.colors = PackedColorArray([Color(Retro.c("bg"), 0.92), Color(Retro.c("bg"), 0.7), Color(Retro.c("bg"), 0.0)])
	for old in [_logo_node, _wallet_node, _card_node]:
		old.queue_free()
	_logo_node = _logo()
	_root.add_child(_logo_node)
	_root.move_child(_logo_node, _shade.get_index() + 1)
	_wallet_node = _wallet_panel()
	_root.add_child(_wallet_node)
	_root.move_child(_wallet_node, _logo_node.get_index() + 1)
	_update_wallet()
	_card_node = _profile_card()
	_root.add_child(_card_node)
	_root.move_child(_card_node, _body.get_index() + 1)
	_update_card()
	_toast.add_theme_font_override("font", Retro.display(800))
	_toast.add_theme_color_override("font_color", Retro.c("warn"))
	show_screen(screen)


func _unhandled_input(event: InputEvent) -> void:
	# Informação do X aberta: B/Esc fecha só ela
	if is_instance_valid(_pad_tip) and (event.is_action_pressed("ui_cancel") or event.is_action_pressed("pause")):
		_hide_pad_tip()
		get_viewport().set_input_as_handled()
		return
	# Confirmação aberta: só ela responde (B/Esc fecha)
	if is_instance_valid(_modal):
		if event.is_action_pressed("ui_cancel") or event.is_action_pressed("pause"):
			close_confirm()
			get_viewport().set_input_as_handled()
		return
	# Garagem: dois cliques fora dos painéis (ou Y no controle) recolhem a interface para ver o carro
	var click := event as InputEventMouseButton
	var double: bool = click != null and click.pressed and click.double_click and click.button_index == MOUSE_BUTTON_LEFT
	if inspecting:
		if double or event.is_action_pressed("ui_cancel") or event.is_action_pressed("pause") \
				or (event is InputEventJoypadButton and (event as InputEventJoypadButton).pressed \
				and (event as InputEventJoypadButton).button_index == JOY_BUTTON_Y):
			set_inspect(false)
			get_viewport().set_input_as_handled()
		# (com a interface recolhida nenhum outro botão age; o mouse continua girando a câmera)
		return
	if double and screen == "garage":
		set_inspect(true)
		get_viewport().set_input_as_handled()
		return
	# F1: o manual do jogo, de qualquer tela do menu
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F1 and screen != "manual":
		show_screen("manual")
		get_viewport().set_input_as_handled()
		return
	# Controle: os botões com função na tela atual (Start larga, L1/R1 trocam de aba ou de pista…)
	if event is InputEventJoypadButton and event.pressed and pad_actions.has(event.button_index):
		get_viewport().set_input_as_handled()
		(pad_actions[event.button_index] as Callable).call()
		return
	if event is InputEventJoypadMotion and event.axis in [JOY_AXIS_TRIGGER_LEFT, JOY_AXIS_TRIGGER_RIGHT]:
		# Gatilhos como botões (L2/R2): vale a borda de subida
		var down: bool = event.axis_value > 0.6
		var was: bool = _trigger_down.get(event.axis, false)
		if absf(event.axis_value) < 0.3 or down:
			_trigger_down[event.axis] = down
		var code: int = PAD.LT if event.axis == JOY_AXIS_TRIGGER_LEFT else PAD.RT
		if down and not was and pad_actions.has(code):
			get_viewport().set_input_as_handled()
			(pad_actions[code] as Callable).call()
		return
	if screen == "home" and event.is_action_pressed("ui_cancel") and multiplayer_menu_open():
		# Início: B fecha a seção do multiplayer
		_set_multiplayer_menu(false)
		get_viewport().set_input_as_handled()
		return
	if (event.is_action_pressed("pause") or event.is_action_pressed("ui_cancel")) and screen != "home":
		if screen == "profile":
			close_profile()
		else:
			show_screen("home")
		get_viewport().set_input_as_handled()
	elif screen == "garage" and event is InputEventJoypadButton and event.pressed \
			and event.button_index in [JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER]:
		# LB/RB: aba principal anterior/seguinte (as categorias do Estúdio e o Piloto)
		_step_main_tab(1 if event.button_index == JOY_BUTTON_RIGHT_SHOULDER else -1)
		get_viewport().set_input_as_handled()


## O nó (ou um ancestral) está marcado para ser apagado (tela que acabou de ser trocada).
func _dying(node: Node) -> bool:
	while node:
		if node.is_queued_for_deletion():
			return true
		node = node.get_parent()
	return false


## Com controle (ou navegando pelo teclado), a tela nova já abre com o primeiro item em foco.
func _focus_screen() -> void:
	# Espera a tela assentar (painéis como o Estúdio se reconstroem no quadro seguinte)
	for i in 2:
		await get_tree().process_frame
	if not Retro.using_pad or not is_inside_tree():
		return
	var owner := get_viewport().gui_get_focus_owner()
	if owner != null and owner.is_visible_in_tree() and not _dying(owner):
		return
	var first := Retro.first_focusable(_body)
	if first:
		first.grab_focus()


# ---------------------------------------------------------------------------
func _logo() -> Control:
	var logo := LogoText.new()
	logo.position = Vector2(LEFT, 34)
	logo.size = Vector2(620, 120)
	return logo


func _wallet_panel() -> Control:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", Retro.panel_style(14.0, 0.85))
	panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	panel.position = Vector2(-330, 32)
	panel.custom_minimum_size = Vector2(290, 0)
	Retro.add_corners(panel)
	var box := HBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	panel.add_child(box)
	var icon := Label.new()
	icon.text = "◆"
	icon.add_theme_font_size_override("font_size", 24)
	icon.add_theme_color_override("font_color", Retro.c("warn"))
	box.add_child(icon)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", -4)
	box.add_child(v)
	_wallet = Label.new()
	_wallet.add_theme_font_override("font", Retro.display(800))
	_wallet.add_theme_font_size_override("font_size", 24)
	v.add_child(_wallet)
	var unit := Label.new()
	unit.text = ShopCatalog.CURRENCY.to_upper()
	unit.theme_type_variation = "RetroKicker"
	v.add_child(unit)
	return panel


func _update_wallet() -> void:
	_wallet.text = PlayerProfile.format_credits(_profile.credits)


## O card do jogador no canto de cima à direita (ícone, banner, nome, título e nível): leva ao menu de
## perfil. Conectado mostra a conta; offline, a cópia da última conexão (Net.cached).
func _profile_card() -> Button:
	var b := Button.new()
	b.name = "ProfileCard"
	b.tooltip_text = "Seu perfil: card, ranking e missões"
	b.flat = true
	b.focus_mode = Control.FOCUS_NONE
	b.anchor_left = 1.0
	b.anchor_right = 1.0
	b.offset_left = -GARAGE_MARGIN - CARD_SIZE.x
	b.offset_right = -GARAGE_MARGIN
	b.offset_top = 28.0
	b.offset_bottom = 28.0 + CARD_SIZE.y
	var view: Control = PLAYER_CARD.new()
	view.name = "CardView"
	view.set("icon_right", true)
	view.set_anchors_preset(Control.PRESET_FULL_RECT)
	# (o card se põe como PASS ao entrar na árvore: o clique e o mouse por cima são do botão)
	view.ready.connect(func() -> void: view.mouse_filter = Control.MOUSE_FILTER_IGNORE)
	b.add_child(view)
	_card_view = view
	b.mouse_entered.connect(func() -> void: view.modulate = Color(1.18, 1.18, 1.18))
	b.mouse_exited.connect(func() -> void: view.modulate = Color.WHITE)
	b.focus_entered.connect(func() -> void: view.modulate = Color(1.18, 1.18, 1.18))
	b.focus_exited.connect(func() -> void: view.modulate = Color.WHITE)
	b.pressed.connect(func() -> void: open_profile())
	return b


## Os dados do card do jogador (o do canto e a prévia do Card): a conta (offline, a cópia dela) e o
## ícone e o banner equipados neste aparelho.
func card_data() -> Dictionary:
	var acc: Dictionary = {}
	var name := "Jogador"
	if _net:
		acc = _net.account if _net.online and not (_net.account as Dictionary).is_empty() else _net.cached("account")
		name = str(acc.get("name", _net.local_name()))
	var counters: Dictionary = acc.get("counters", {})
	var eq := _profile.equipped
	return {"name": name, "title": str(acc.get("title", "")), "level": int(acc.get("level", 1)),
		"behavior": int(acc.get("behavior", -1)), "wins": int(acc.get("wins", counters.get("wins", 0))),
		"icon": str(eq.get("card_icon", "")), "banner": str(eq.get("card_banner", "")), "me": true}


func _update_card() -> void:
	if is_instance_valid(_card_view):
		_card_view.set("data", card_data())


## Card do canto minimizado (na garagem): um quadrado só com o ícone, no mesmo canto.
func _set_card_mini(on: bool) -> void:
	if not is_instance_valid(_card_node) or not is_instance_valid(_card_view):
		return
	_card_view.set("icon_only", on)
	_card_node.offset_left = -GARAGE_MARGIN - (CARD_MINI if on else CARD_SIZE.x)
	_card_node.offset_bottom = 28.0 + (CARD_MINI if on else CARD_SIZE.y)


## Abre o menu de perfil (friend_id: o perfil de um amigo, da lista de amigos). O Voltar leva de volta à
## tela de onde ele foi aberto.
func open_profile(friend_id := "") -> void:
	if screen != "profile":
		_profile_back = screen if screen in ["home", "multiplayer", "garage", "tickets"] else "home"
	PROFILE_PANEL.friend = friend_id
	if friend_id != "":
		PROFILE_PANEL.page = "profile"
	show_screen("profile")


func close_profile() -> void:
	show_screen(_profile_back if _profile_back != "profile" else "home")


func _build_profile_screen() -> void:
	var box := _panel("PERFIL", 0.62)
	var pp: VBoxContainer = PROFILE_PANEL.new()
	pp.name = "ProfilePanel"
	pp.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(pp)
	pp.setup(self)


func toast(text: String) -> void:
	_toast.text = text
	var tw := create_tween()
	tw.tween_property(_toast, "modulate:a", 1.0, 0.15)
	tw.tween_interval(1.8)
	tw.tween_property(_toast, "modulate:a", 0.0, 0.5)


# ---------------------------------------------------------------------------
# Telas
# ---------------------------------------------------------------------------
func show_screen(name: String) -> void:
	close_confirm()
	_hide_pad_tip()
	if inspecting:
		set_inspect(false)
	# (a sala do multiplayer em vitrine esconde o degradê e põe os carros dos jogadores na garagem)
	if _shade:
		_shade.visible = true
	screen = name
	# Numa sala online os carros dela ficam na garagem em todas as telas, menos na própria garagem
	clear_room_tags()
	if name != "multiplayer":
		refresh_room_cars()
	pad_actions = {}
	_main_panel = null
	_main_tag = null
	_garage_pager = null
	_garage_owner = null
	_mp_button = null
	_mp_menu = null
	if _logo_node:
		_logo_node.visible = true
	if _wallet_node:
		_wallet_node.visible = true
	# (os créditos ficam sempre embaixo à direita; o card do jogador em cima, menos no próprio perfil)
	_place_wallet(true)
	if _card_node:
		_card_node.visible = name != "profile"
		_card_node.focus_mode = Control.FOCUS_ALL if name == "home" else Control.FOCUS_NONE
	_set_card_mini(name == "garage")
	# (só a garagem espelha a lista; as outras listas, como o Card do perfil, ficam do jeito normal)
	StudioPanel.list_mirror = false
	_garage_side = -1
	_garage_row = null
	_garage_cluster = null
	# Saindo da Galeria: o carro volta para o que está equipado e a câmera para a órbita normal
	if menu and menu.has_method("clear_preview"):
		menu.clear_preview()
	for c in _body.get_children():
		c.queue_free()
	match name:
		"home":
			_build_home()
		"solo":
			_build_solo()
		"split":
			_build_split()
		"garage":
			_build_garage()
		"tickets":
			_build_tickets()
		"multiplayer":
			_build_multiplayer()
		"manual":
			_build_manual()
		"profile":
			_build_profile_screen()
	var listed := name == "garage"
	# Tela do piloto: ele aparece em pé ao lado do carro, com a câmera nele
	if menu and menu.has_method("show_pilot"):
		menu.show_pilot(name == "garage" and garage_tab == 1)
	# Degradê de leitura do lado do painel (mais estreito e leve nas abas em lista, para o carro aparecer)
	_shade.flip_h = false
	_shade.anchor_left = 0.0
	_shade.anchor_right = 0.42 if listed else 0.62
	_shade.modulate.a = 0.75 if listed else 1.0
	_car_shift = 0.17 if listed else (0.0 if name == "tickets" else 0.26)
	if name == "tickets":
		_shade.visible = false
	if menu:
		menu.set("car_shift", _car_shift)
	if name == "garage":
		_apply_garage_side()
	# Dicas do rodapé (a tela de multiplayer põe as dela: set_hints)
	match name:
		"home":
			set_hints([[PAD.DPAD, "Navegar"], [JOY_BUTTON_A, "Selecionar"], [JOY_BUTTON_Y, "Manual"], [JOY_BUTTON_BACK, "Perfil"]])
			pad_actions[JOY_BUTTON_BACK] = func() -> void: open_profile()
		"solo", "split":
			set_hints([[JOY_BUTTON_A, "Selecionar"], [JOY_BUTTON_B, "Voltar"], [[JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER], "Pista"],
				[JOY_BUTTON_START, "Correr"]])
		"garage":
			# (A, B, X e Y vão para a cruz do canto: PadCluster)
			set_hints([[JOY_BUTTON_Y, "Ver o carro"], [JOY_BUTTON_X, "Abrir info"], [JOY_BUTTON_B, "Voltar"], [JOY_BUTTON_A, "Selecionar"],
				[[JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER], "Trocar de aba"], [[PAD.LT, PAD.RT], "Sub-aba"]])
			pad_actions[JOY_BUTTON_Y] = func() -> void: set_inspect(true)
		"tickets":
			set_hints([[JOY_BUTTON_A, "Girar"], [JOY_BUTTON_B, "Voltar"]])
		"manual":
			set_hints([[JOY_BUTTON_B, "Voltar"], [[JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER], "Capítulo"], [[PAD.LT, PAD.RT], "Rolar o texto"]])
	_inspect_tip.visible = name == "garage"
	_inspect_tip.text = "Dois cliques fora dos painéis: ver só o carro"
	_place_cluster()
	_focus_screen.call_deferred()


## Garagem: recolhe (ou traz de volta) a interface inteira, para inspecionar o visual do carro. Com ela
## recolhida o carro vem para o meio da tela e o mouse continua girando e aproximando a câmera.
func set_inspect(on: bool) -> void:
	if on == inspecting or (on and screen != "garage"):
		return
	inspecting = on
	if on:
		_inspect_focus = get_viewport().gui_get_focus_owner()
	_root.visible = not on
	if menu:
		menu.set("car_shift", 0.0 if on else _car_shift)
		if menu.has_method("on_inspect"):
			menu.call("on_inspect", on)
	_inspect_tip.text = "Arraste ou use os analógicos para girar, rodinha ou gatilhos para aproximar · dois cliques, Esc, %s ou %s: voltar" \
		% [PAD.label(JOY_BUTTON_Y), PAD.label(JOY_BUTTON_B)] if on else "Dois cliques fora dos painéis: ver só o carro"
	if not on:
		var back := _inspect_focus
		_inspect_focus = null
		_restore_focus.call_deferred(back)


## Depois da inspeção: o foco volta ao item de antes (ou ao primeiro da tela, se ele sumiu).
func _restore_focus(back: Control) -> void:
	if is_instance_valid(back) and back.is_visible_in_tree() and not _dying(back):
		back.grab_focus()
	else:
		_focus_screen()


## Dicas de botão no rodapé: [[botão ou [botões], texto], ...].
## A, B, X e Y vão para a cruz do canto (PadCluster); o resto (gatilhos, ombros, Start, D-pad…) fica
## na linha do rodapé.
func set_hints(items: Array) -> void:
	var face := []
	var rest := []
	for it: Array in items:
		if it[0] is int and int(it[0]) in [JOY_BUTTON_A, JOY_BUTTON_B, JOY_BUTTON_X, JOY_BUTTON_Y]:
			face.append(it)
		else:
			rest.append(it)
	if _hints:
		_hints.call("set_items", rest)
	if is_instance_valid(_cluster):
		_cluster.set_items(face)
		_place_cluster()


## A cruz do controle: embaixo à direita, acima dos créditos (na garagem espelhada, à esquerda); nas
## telas largas (a sala, o manual) baixa, no canto, abaixo do painel.
func _place_cluster() -> void:
	if not is_instance_valid(_cluster):
		return
	var wide: bool = is_instance_valid(_main_panel) and _main_panel.visible and _main_panel.anchor_right >= 0.99
	var left := screen == "garage" and garage_mirrored()
	_cluster.compact = wide
	_cluster.mirror = left
	var sz: Vector2 = PadCluster.SIZE_COMPACT if wide else PadCluster.SIZE
	var margin := WIDE_MARGIN if wide else GARAGE_MARGIN
	_cluster.anchor_left = 0.0 if left else 1.0
	_cluster.anchor_right = _cluster.anchor_left
	_cluster.anchor_top = 1.0
	_cluster.anchor_bottom = 1.0
	# (baixa com os créditos à vista, como no manual: à esquerda deles)
	if wide and not left and _wallet_node and _wallet_node.visible:
		margin = GARAGE_MARGIN + maxf(_wallet_node.size.x, _wallet_node.custom_minimum_size.x) + 16.0
	_cluster.offset_left = margin if left else -margin - sz.x
	_cluster.offset_right = _cluster.offset_left + sz.x
	var bottom := -6.0 if wide else -44.0
	if not wide and _wallet_node and _wallet_node.visible:
		bottom = -44.0 - maxf(_wallet_node.size.y, _wallet_node.get_combined_minimum_size().y) - 12.0
	_cluster.offset_bottom = bottom
	_cluster.offset_top = bottom - sz.y


## Painel principal mais largo (a sala de multiplayer, o manual): ocupa a tela quase toda e sobe
## até perto do topo (o logo sai). Com `on` falso volta ao tamanho normal. `tall` (a sala, que é
## uma tela de criação de partida): largo e até o topo, sem o saldo de créditos (como set_tall).
## Margem lateral do painel da sala do multiplayer (o painel largo e alto).
const WIDE_MARGIN := 20.0


func set_wide(on: bool, normal_ratio := 0.62, tall := false) -> void:
	if _main_panel == null or not is_instance_valid(_main_panel):
		return
	_main_panel.anchor_right = 1.0 if on else normal_ratio
	# (a sala, alta e larga, usa a tela quase toda: as duas colunas de ajustes não cabem com a margem normal)
	var room := on and tall
	_main_panel.offset_left = WIDE_MARGIN if room else LEFT
	_main_panel.offset_right = (-WIDE_MARGIN if room else -LEFT) if on else 0.0
	# (a cruz do controle, baixa, fica no canto de baixo, abaixo do painel)
	_main_panel.offset_bottom = -6.0 - PadCluster.SIZE_COMPACT.y - 4.0 if on else -34.0
	_shade.anchor_right = 1.0 if on else 0.62
	_set_panel_top(PANEL_TOP_TALL if on and tall else (PANEL_TOP_WIDE if on else PANEL_TOP), not on, not (on and tall))
	_place_cluster()


## Sala do multiplayer em vitrine (MultiplayerPanel): o painel grande, a etiqueta dele, o degradê, o
## logo e o contador de créditos somem, e a garagem aparece inteira.
func set_stage(on: bool) -> void:
	if _main_panel and is_instance_valid(_main_panel):
		_main_panel.visible = not on
	if _main_tag and is_instance_valid(_main_tag):
		_main_tag.visible = not on
	if _shade:
		_shade.visible = not on
	if on:
		if _logo_node:
			_logo_node.visible = false
		if _wallet_node:
			_wallet_node.visible = false
		if _card_node:
			_card_node.visible = false
	_place_cluster()


## Telas de criação de partida (Jogar solo, tela dividida e a sala online): o painel ocupa a altura
## da tela quase toda — o logo e o contador de créditos saem — e mais opções cabem sem rolar.
func set_tall() -> void:
	_set_panel_top(PANEL_TOP_TALL, false, false)


func _set_panel_top(top: float, logo: bool, wallet: bool) -> void:
	if _main_panel and is_instance_valid(_main_panel):
		_main_panel.offset_top = top
	if _main_tag and is_instance_valid(_main_tag):
		_main_tag.position.y = top - 12.0
	if _logo_node:
		_logo_node.visible = logo
	if _wallet_node:
		_wallet_node.visible = wallet
	if _card_node:
		_card_node.visible = wallet and screen != "profile"
	_place_cluster()


## Controle nas telas de criação de partida: os quatro lados levam ao item que está daquele lado
## na tela (MultiplayerPanel.link_spatial), assim que os contêineres arrumarem as posições.
## `groups`: os contêineres da tela, de cima para baixo (as opções que rolam, os botões fixos).
func _link_spatial(groups: Array) -> void:
	for i in 2:
		await get_tree().process_frame
		if not is_inside_tree():
			return
	for g: Variant in groups:
		if not is_instance_valid(g) or (g as Node).is_queued_for_deletion() or not (g as Node).is_inside_tree():
			return
	MultiplayerPanel.link_spatial(groups)


## Controle no carrossel de pistas: L1/R1 giram (com o desenho dos botões nas pontas).
func _pad_carousel(carousel: TrackCarousel, prev := JOY_BUTTON_LEFT_SHOULDER, next := JOY_BUTTON_RIGHT_SHOULDER) -> void:
	if not carousel.editable:
		return
	pad_actions[prev] = func() -> void:
		if is_instance_valid(carousel):
			carousel.step(-1)
	pad_actions[next] = func() -> void:
		if is_instance_valid(carousel):
			carousel.step(1)
	PAD.attach(carousel, prev, "in_left", 26.0)
	PAD.attach(carousel, next, "in_right", 26.0)


## Controle no botão principal da tela (CORRER, LARGAR): Start aperta, e o botão mostra o desenho.
func _pad_primary(button: BaseButton, pad_button := JOY_BUTTON_START) -> void:
	pad_actions[pad_button] = func() -> void:
		if is_instance_valid(button) and not button.disabled and button.is_visible_in_tree():
			button.pressed.emit()
	PAD.attach(button, pad_button, "badge", 22.0)


func _build_home() -> void:
	# (voltando do tutorial: a próxima sessão é normal)
	RaceSettings.tutorial = false
	var box := VBoxContainer.new()
	box.position = Vector2(LEFT, 210)
	box.add_theme_constant_override("separation", 14)
	_body.add_child(box)
	# (o Tutorial é o último da lista, antes do Sair; os dois pedem confirmação)
	var entries := [
		["JOGAR SOLO", "Corrida contra bots em pistas reais, no céu ou no fundo do mar · pit obrigatório", func() -> void: show_screen("solo")],
		["MULTIPLAYER", "Local (tela dividida) ou online", _toggle_multiplayer_menu],
		["GARAGEM", "Estúdio e piloto: cores, peças, efeitos, engenharia", func() -> void: show_screen("garage")],
		["TICKETS", "As roletas: peças, body kits, auras, efeitos e mais · conectado ao servidor", func() -> void: show_screen("tickets")],
		["CONFIGURAÇÕES", "Controles, tela, gráficos, desempenho e áudio", func() -> void: menu.open_settings()],
		["TUTORIAL", "Aprenda cada comando com o Gerald no rádio, sozinho em Monza", func() -> void: confirm("Quer mesmo entrar no tutorial?", "Entrar", _start_tutorial)],
	]
	var buttons: Array[BigButton] = []
	for k in entries.size():
		var e: Array = entries[k]
		var b := BigButton.new()
		b.title = e[0]
		b.subtitle = e[1]
		b.primary = k == 0
		b.pressed.connect(e[2])
		box.add_child(b)
		buttons.append(b)
		b.gold = e[0] == "TICKETS"
		if e[0] == "MULTIPLAYER":
			_mp_button = b
	if is_instance_valid(_card_node) and not buttons.is_empty():
		buttons[0].focus_neighbor_right = buttons[0].get_path_to(_card_node)
		_card_node.focus_neighbor_left = _card_node.get_path_to(buttons[0])
		_card_node.focus_neighbor_bottom = _card_node.get_path_to(buttons[0])
		_card_node.focus_neighbor_top = _card_node.get_path_to(_card_node)
		_card_node.focus_neighbor_right = _card_node.get_path_to(_card_node)
	# Sair: metade do tamanho dos outros, em vermelho escuro
	var quit := BigButton.new()
	quit.name = "QuitButton"
	quit.title = "SAIR"
	quit.tooltip_text = "Fechar o jogo"
	quit.compact = true
	quit.danger = true
	quit.pressed.connect(func() -> void: confirm("Quer mesmo sair do jogo?", "Sair", func() -> void: get_tree().quit(), true))
	box.add_child(quit)
	buttons.append(quit)
	# Entrada escalonada
	for k in buttons.size():
		buttons[k].modulate.a = 0.0
		var tw := create_tween()
		tw.tween_interval(0.05 * k)
		tw.tween_property(buttons[k], "modulate:a", 1.0, 0.25)
	# Multiplayer: a seção de botões que abre ao lado dele — LOCAL (tela dividida) e ONLINE
	_mp_menu = VBoxContainer.new()
	_mp_menu.name = "MultiplayerMenu"
	_mp_menu.position = Vector2(LEFT + 488, 210 + 82 + 14)
	_mp_menu.add_theme_constant_override("separation", 14)
	_mp_menu.visible = false
	_body.add_child(_mp_menu)
	for e: Array in [["LOCAL", "Tela dividida: dois jogadores neste computador", "split"],
			["ONLINE", _multiplayer_subtitle(), "multiplayer"]]:
		var b := BigButton.new()
		b.title = e[0]
		b.subtitle = e[1]
		b.width = 440.0
		b.pressed.connect(show_screen.bind(e[2]))
		_mp_menu.add_child(b)
	if _net and _net.online:
		_build_missions_card()
		_refresh_missions()
	# Manual do jogo: o botão "?" no canto de baixo (F1; no controle, Triângulo/Y)
	var help := HelpButton.new()
	help.name = "ManualButton"
	help.tooltip_text = "Manual do jogo (F1)"
	help.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	# (à esquerda dos créditos, no canto de baixo)
	var wallet_w := maxf(_wallet_node.size.x, _wallet_node.custom_minimum_size.x) if _wallet_node else 290.0
	help.position = Vector2(-GARAGE_MARGIN - wallet_w - 16.0 - 58.0, -44.0 - 58.0)
	help.pressed.connect(show_screen.bind("manual"))
	_body.add_child(help)
	_pad_primary(help, JOY_BUTTON_Y)


## Tutorial: treino livre em Monza, de dia e sem chuva, sem bots, com as etapas do Gerald
## (scripts/race/tutorial.gd).
func _start_tutorial() -> void:
	RaceSettings.tutorial = true
	RaceSettings.mode = RaceSettings.Mode.PRACTICE
	RaceSettings.track = "monza"
	RaceSettings.time_of_day = 0
	RaceSettings.biome = 0
	RaceSettings.local_players = 1
	menu.start_race()


## A seção do multiplayer (LOCAL e ONLINE) está aberta no início?
func multiplayer_menu_open() -> bool:
	return is_instance_valid(_mp_menu) and _mp_menu.visible


func _toggle_multiplayer_menu() -> void:
	_set_multiplayer_menu(not multiplayer_menu_open())


## Abre ou fecha a seção ao lado do botão MULTIPLAYER. Aberta, → do botão entra nela e ← volta;
## com controle o foco já vai para LOCAL; B fecha e devolve o foco ao botão.
func _set_multiplayer_menu(open: bool) -> void:
	if not is_instance_valid(_mp_menu) or not is_instance_valid(_mp_button) or _mp_menu.visible == open:
		return
	var owner := get_viewport().gui_get_focus_owner()
	var inside := owner != null and _mp_menu.is_ancestor_of(owner)
	_mp_menu.visible = open
	_mp_button.open = open
	if open:
		var items := _mp_menu.get_children()
		for k in items.size():
			var b := items[k] as Control
			b.focus_neighbor_left = b.get_path_to(_mp_button)
			if k == 0:
				b.focus_neighbor_top = b.get_path_to(b)
			if k == items.size() - 1:
				b.focus_neighbor_bottom = b.get_path_to(b)
			b.modulate.a = 0.0
			var tw := create_tween()
			tw.tween_interval(0.05 * k)
			tw.tween_property(b, "modulate:a", 1.0, 0.18)
		_mp_button.focus_neighbor_right = _mp_button.get_path_to(items[0])
		if Retro.using_pad:
			(items[0] as Control).grab_focus()
		set_hints([[PAD.DPAD, "Navegar"], [JOY_BUTTON_A, "Selecionar"], [JOY_BUTTON_B, "Fechar"]])
	else:
		_mp_button.focus_neighbor_right = NodePath("")
		if inside or Retro.using_pad:
			_mp_button.grab_focus()
		set_hints([[PAD.DPAD, "Navegar"], [JOY_BUTTON_A, "Selecionar"], [JOY_BUTTON_Y, "Manual"], [JOY_BUTTON_BACK, "Perfil"]])


## Manual do jogo (botão "?" da página inicial): capítulos à esquerda, texto à direita.
func _build_manual() -> void:
	var box := _panel("MANUAL", 0.62)
	set_wide(true)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	box.add_child(head)
	var title := Label.new()
	title.text = "MANUAL DO JOGO"
	title.theme_type_variation = "RetroKicker"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	var back := Button.new()
	back.text = "Voltar (Esc)"
	back.custom_minimum_size = Vector2(150, 36)
	back.pressed.connect(show_screen.bind("home"))
	head.add_child(back)
	var manual := MANUAL_PANEL.new()
	manual.name = "Manual"
	manual.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(manual)
	pad_actions[JOY_BUTTON_LEFT_SHOULDER] = func() -> void: manual.step(-1)
	pad_actions[JOY_BUTTON_RIGHT_SHOULDER] = func() -> void: manual.step(1)
	pad_actions[PAD.LT] = func() -> void: manual.scroll_by(-220.0)
	pad_actions[PAD.RT] = func() -> void: manual.scroll_by(220.0)


## Pede as missões de novo (o dia pode ter virado com o jogo aberto).
func _refresh_missions() -> void:
	var r: Dictionary = await _net.request("missions", {})
	if r.has("missions") and _net.online:
		_net.account["missions"] = r
		if screen == "home" and is_instance_valid(_missions_card):
			_build_missions_card()


## Cartão à direita da tela inicial, logo abaixo do card do jogador e da mesma largura (o carro continua
## à vista): as três missões do dia com o progresso e o prêmio, a semana, a roleta do vencedor para
## girar e os tickets. A aba MISSÕES do menu de perfil tem os detalhes.
func _build_missions_card() -> void:
	if is_instance_valid(_missions_card):
		_missions_card.queue_free()
	var acc: Dictionary = _net.account
	var ms: Dictionary = acc.get("missions", {})
	var panel := PanelContainer.new()
	panel.name = "MissionsCard"
	panel.add_theme_stylebox_override("panel", Retro.panel_style(16.0, 0.88))
	panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	panel.custom_minimum_size = Vector2(CARD_SIZE.x, 0)
	panel.position = Vector2(_card_node.position.x, _card_node.position.y + CARD_SIZE.y + 10)
	Retro.add_corners(panel)
	_body.add_child(panel)
	_missions_card = panel
	# Encosta embaixo do card do jogador (a posição dele só vale depois do layout)
	(func() -> void:
		if is_instance_valid(panel) and is_instance_valid(_card_node):
			panel.custom_minimum_size.x = _card_node.size.x
			# Altura volta ao mínimo (os textos com quebra de linha medem errado no primeiro layout)
			panel.size = Vector2(_card_node.size.x, 0)
			panel.position = Vector2(_card_node.position.x, _card_node.position.y + _card_node.size.y + 10)).call_deferred()
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	panel.add_child(box)
	var head := HBoxContainer.new()
	box.add_child(head)
	var title := Label.new()
	title.text = "MISSÕES DE HOJE"
	title.theme_type_variation = "RetroKicker"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	var left := int(ms.get("reset_in", 0))
	if left > 0:
		var reset := Label.new()
		reset.text = "renova em %dh%02d" % [left / 3600, (left % 3600) / 60]
		reset.theme_type_variation = "RetroMuted"
		reset.add_theme_font_size_override("font_size", 11)
		head.add_child(reset)
	var list: Array = ms.get("missions", [])
	if list.is_empty():
		var wait := Label.new()
		wait.text = "Carregando missões…"
		wait.theme_type_variation = "RetroMuted"
		box.add_child(wait)
	for m: Dictionary in list:
		var done: bool = m.get("done", false)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		box.add_child(row)
		var name_l := Label.new()
		name_l.text = ("✓ " if done else "") + str(m.get("text", ""))
		name_l.tooltip_text = str(m.get("text", ""))
		name_l.mouse_filter = Control.MOUSE_FILTER_PASS
		name_l.clip_text = true
		name_l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		name_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_l.add_theme_font_size_override("font_size", 14)
		name_l.add_theme_color_override("font_color", Retro.c("good") if done else Retro.c("text"))
		row.add_child(name_l)
		var prize := Label.new()
		prize.text = "+%s" % PlayerProfile.format_credits(int(m.get("credits", 0)))
		prize.add_theme_font_override("font", Retro.display(800))
		prize.add_theme_font_size_override("font_size", 13)
		prize.add_theme_color_override("font_color", Retro.c("muted") if done else Retro.c("warn"))
		row.add_child(prize)
		if not done:
			var bar_row := HBoxContainer.new()
			bar_row.add_theme_constant_override("separation", 8)
			box.add_child(bar_row)
			var bar := ProgressBar.new()
			bar.show_percentage = false
			bar.custom_minimum_size = Vector2(0, 6)
			bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			bar.max_value = maxi(int(m.get("goal", 1)), 1)
			bar.value = int(m.get("progress", 0))
			bar_row.add_child(bar)
			var count := Label.new()
			count.text = "%d/%d" % [int(m.get("progress", 0)), int(m.get("goal", 1))]
			count.theme_type_variation = "RetroMuted"
			count.add_theme_font_size_override("font_size", 11)
			bar_row.add_child(count)
	box.add_child(HSeparator.new())
	var week_done := int(ms.get("week_done", 0))
	var week_goal := maxi(int(ms.get("week_goal", Missions.WEEK_GOAL)), 1)
	var week := Label.new()
	week.add_theme_font_size_override("font_size", 12)
	if ms.get("week_paid", false):
		week.text = "Semana completa: prêmio recebido ✓"
		week.add_theme_color_override("font_color", Retro.c("good"))
	else:
		week.text = "SEMANA %d/%d" % [week_done, week_goal]
		week.add_theme_color_override("font_color", Retro.c("text_2"))
	box.add_child(week)
	var wbar := ProgressBar.new()
	wbar.show_percentage = false
	wbar.custom_minimum_size = Vector2(0, 6)
	wbar.max_value = week_goal
	wbar.value = week_done
	box.add_child(wbar)
	var spins := int(acc.get("race_spins", 0))
	if spins > 0:
		var spin := Button.new()
		spin.text = "ROLETA DO VENCEDOR (%d)" % spins
		spin.theme_type_variation = "PrimaryButton"
		spin.custom_minimum_size = Vector2(0, 36)
		spin.add_theme_font_size_override("font_size", 13)
		spin.clip_text = true
		spin.pressed.connect(func() -> void:
			var wheel := PrizeWheel.new()
			get_tree().root.add_child(wheel))
		box.add_child(spin)
	var tickets := int((acc.get("profile", {}) as Dictionary).get("tickets", 0))
	if tickets > 0:
		var tk := Label.new()
		tk.text = "Tickets da loja: %d" % tickets
		tk.theme_type_variation = "RetroMuted"
		tk.add_theme_font_size_override("font_size", 12)
		box.add_child(tk)


func _multiplayer_subtitle() -> String:
	if _net == null or not _net.online:
		return "Offline · conectar ao servidor"
	var room: Dictionary = _net.room
	if not room.is_empty():
		return "Na sala %s" % room.get("name", "")
	return "Salas, amigos e grupo"


func _build_multiplayer() -> void:
	var box := _panel("MULTIPLAYER", 0.62)
	var mp := MultiplayerPanel.new()
	mp.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(mp)
	mp.setup(self)


## Avisos do servidor em qualquer tela do menu.
func _on_net_message(type: String, data: Dictionary) -> void:
	match type:
		"friend_online":
			toast("%s está online" % data.get("name", ""))
		"friend_request":
			toast("%s quer ser seu amigo" % data.get("name", ""))
		"notice":
			toast(str(data.get("text", "")))
		"level_up":
			var unlocked: Array = data.get("unlocked", [])
			toast("Nível %d!%s" % [int(data.get("level", 1)), (" Bots liberados: " + ", ".join(unlocked)) if not unlocked.is_empty() else ""])
		"rewards":
			# Conquistas pagas ao entrar (feitas antes de as conquistas pagarem)
			var total := 0
			for a: Dictionary in data.get("achievements", []):
				total += int(a.get("credits", 0))
			var n := (data.get("achievements", []) as Array).size()
			if n > 0:
				toast("Recompensas de %d conquista%s: +%s %s" % [n, "s" if n > 1 else "", PlayerProfile.format_credits(total), ShopCatalog.CURRENCY])
		"party_ask":
			_invite("%s chamou você para o grupo" % data.get("name", ""),
				func() -> void: _net.request("party_accept", {"party": data["party"]}),
				func() -> void: _net.request("party_decline", {"party": data["party"]}))
		"room_ask":
			_invite("%s chamou você para a sala %s" % [data.get("name", ""), data.get("room_name", "")],
				func() -> void:
					var r: Dictionary = await _net.request("room_join", {"id": data["room"]})
					if not r.get("ok", false):
						toast(str(r.get("error", ""))),
				Callable())
		"room":
			# Puxado para uma sala (grupo, convite, fila): abre a tela da sala. Só ao entrar nela: as
			# atualizações da sala em que já está (ajustes do anfitrião, alguém pronto) não tiram o
			# jogador do que está fazendo (garagem, loja…)
			var room: Dictionary = data.get("room", {})
			var id := str(room.get("id", ""))
			var members := _member_names(room)
			if id != "" and id == _room_id:
				_announce_members(members)
			_room_members = members
			if id != "" and id != _room_id and screen != "multiplayer":
				MultiplayerPanel.tab = "rooms"
				_room_id = id
				show_screen("multiplayer")
			_room_id = id
			# Os carros da sala na garagem acompanham quem entra e sai (a tela do multiplayer cuida dos dela)
			if screen != "multiplayer":
				refresh_room_cars()


# ---------------------------------------------------------------------------
# Confirmação
# ---------------------------------------------------------------------------
## Janela de confirmação no meio da tela, sobre um véu escuro: a pergunta, "Não" e o botão da ação.
## `safe_default`: o foco começa no "Não" (sair do jogo); senão, na ação. B/Esc ou clicar fora fecham.
func confirm(question: String, yes_text: String, on_yes: Callable, safe_default := false) -> void:
	close_confirm()
	_modal_back = get_viewport().gui_get_focus_owner()
	var veil := Control.new()
	veil.name = "ConfirmModal"
	veil.theme = Retro.theme()
	veil.set_anchors_preset(Control.PRESET_FULL_RECT)
	veil.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(veil)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.62)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	dim.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and (ev as InputEventMouseButton).pressed:
			close_confirm())
	veil.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	veil.add_child(center)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", Retro.panel_style(26.0, 0.97))
	Retro.add_corners(panel)
	center.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 20)
	panel.add_child(box)
	var l := Label.new()
	l.name = "Question"
	l.text = question
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_override("font", Retro.display(800))
	l.add_theme_font_size_override("font_size", 20)
	box.add_child(l)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 12)
	box.add_child(row)
	var no := Button.new()
	no.name = "ConfirmNo"
	no.text = "Não"
	no.custom_minimum_size = Vector2(150, 42)
	no.pressed.connect(close_confirm)
	row.add_child(no)
	var yes := Button.new()
	yes.name = "ConfirmYes"
	yes.text = yes_text
	yes.custom_minimum_size = Vector2(150, 42)
	yes.theme_type_variation = "PrimaryButton"
	yes.pressed.connect(func() -> void:
		close_confirm()
		on_yes.call())
	row.add_child(yes)
	var hints := PAD.bar([[JOY_BUTTON_A, "Escolher"], [JOY_BUTTON_B, "Cancelar"], [PAD.DPAD, "Navegar"]])
	hints.name = "ModalHints"
	hints.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	box.add_child(hints)
	# (o foco do controle não sai da janela)
	for b: Button in [no, yes]:
		b.focus_neighbor_left = b.get_path_to(no)
		b.focus_neighbor_right = b.get_path_to(yes)
		b.focus_neighbor_top = b.get_path_to(b)
		b.focus_neighbor_bottom = b.get_path_to(b)
		b.focus_next = b.get_path_to(yes if b == no else no)
		b.focus_previous = b.focus_next
	_modal = veil
	(no if safe_default else yes).grab_focus.call_deferred()
	veil.modulate.a = 0.0
	create_tween().tween_property(veil, "modulate:a", 1.0, 0.15)
	UiSounds.play(self, UiSounds.tick(), -16.0)


## Controle: X mostra (ou esconde) a informação do item em foco, o mesmo cartão do tooltip do mouse,
## ao lado dele; some ao trocar de item, com B ou com outro X.
func _toggle_pad_tip() -> void:
	if is_instance_valid(_pad_tip):
		_hide_pad_tip()
		return
	var f := get_viewport().gui_get_focus_owner()
	if f == null or not f.is_visible_in_tree():
		return
	var tip: Variant = null
	if f.has_method("_make_custom_tooltip"):
		tip = f.call("_make_custom_tooltip", f.tooltip_text)
	if not (tip is Control) and f.tooltip_text != "":
		tip = Retro.make_tooltip(f.tooltip_text, "", [])
	if not (tip is Control):
		return
	_pad_tip = Control.new()
	_pad_tip.name = "PadTip"
	_pad_tip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pad_tip.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_pad_tip)
	var card := tip as Control
	_pad_tip.add_child(card)
	var r: Rect2 = f.call("focus_rect") if f.has_method("focus_rect") else f.get_global_rect()
	card.position = Vector2(r.end.x + 14.0, r.position.y)
	(func() -> void:
		if not is_instance_valid(card):
			return
		var vp := get_viewport().get_visible_rect().size
		var s := card.get_combined_minimum_size()
		card.size = s
		if card.position.x + s.x > vp.x - 8.0:
			card.position.x = maxf(r.position.x - s.x - 14.0, 8.0)
		card.position.y = clampf(card.position.y, 8.0, vp.y - s.y - 8.0)).call_deferred()
	get_viewport().gui_focus_changed.connect(func(_c: Control) -> void: _hide_pad_tip(), CONNECT_ONE_SHOT)


func _hide_pad_tip() -> void:
	if is_instance_valid(_pad_tip):
		_pad_tip.queue_free()
	_pad_tip = null


## Janela de informação (o ? da Skin): título, o texto e "Entendi". B/Esc ou clicar fora fecham.
func show_info(title: String, body: String) -> void:
	close_confirm()
	_modal_back = get_viewport().gui_get_focus_owner()
	var veil := Control.new()
	veil.name = "InfoModal"
	veil.theme = Retro.theme()
	veil.set_anchors_preset(Control.PRESET_FULL_RECT)
	veil.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(veil)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.62)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and (ev as InputEventMouseButton).pressed:
			close_confirm())
	veil.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	veil.add_child(center)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", Retro.panel_style(26.0, 0.97))
	Retro.add_corners(panel)
	center.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 16)
	panel.add_child(box)
	var head := Label.new()
	head.name = "Question"
	head.text = title
	head.add_theme_font_override("font", Retro.display(800))
	head.add_theme_font_size_override("font_size", 20)
	box.add_child(head)
	var text := Label.new()
	text.name = "InfoText"
	text.text = body
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.custom_minimum_size = Vector2(540, 0)
	text.add_theme_font_size_override("font_size", 15)
	text.add_theme_color_override("font_color", Retro.c("text_2"))
	box.add_child(text)
	var ok := Button.new()
	ok.name = "InfoOk"
	ok.text = "Entendi"
	ok.theme_type_variation = "PrimaryButton"
	ok.custom_minimum_size = Vector2(160, 42)
	ok.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	ok.pressed.connect(close_confirm)
	for n in ["left", "right", "top", "bottom"]:
		ok.set("focus_neighbor_" + n, NodePath("."))
	box.add_child(ok)
	var hints := PAD.bar([[JOY_BUTTON_A, "Entendi"], [JOY_BUTTON_B, "Fechar"]])
	hints.name = "ModalHints"
	hints.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	box.add_child(hints)
	_modal = veil
	ok.grab_focus.call_deferred()
	veil.modulate.a = 0.0
	create_tween().tween_property(veil, "modulate:a", 1.0, 0.15)


func close_confirm() -> void:
	if is_instance_valid(_modal):
		_modal.queue_free()
		if is_instance_valid(_modal_back) and _modal_back.is_inside_tree() and not _dying(_modal_back):
			_modal_back.grab_focus.call_deferred()
	_modal = null
	_modal_back = null


# ---------------------------------------------------------------------------
# A sala online fora da tela dela
# ---------------------------------------------------------------------------
## O jogador está numa sala online?
func in_room() -> bool:
	return _net != null and _net.online and not (_net.room as Dictionary).is_empty()


static func _member_names(room: Dictionary) -> Dictionary:
	var out := {}
	for m: Variant in room.get("members", []):
		if m is Dictionary:
			out[str((m as Dictionary).get("id", ""))] = str((m as Dictionary).get("name", ""))
	return out


## Aviso de quem entrou ou saiu da sala (o próprio jogador não conta).
func _announce_members(members: Dictionary) -> void:
	var me := str(_net.account.get("id", "")) if _net else ""
	var came := PackedStringArray()
	var went := PackedStringArray()
	for id: String in members:
		if id != me and not _room_members.has(id):
			came.append(members[id])
	for id: String in _room_members:
		if id != me and not members.has(id):
			went.append(_room_members[id])
	var parts := PackedStringArray()
	if not came.is_empty():
		parts.append("%s %s na sala" % [", ".join(came), "entrou" if came.size() == 1 else "entraram"])
	if not went.is_empty():
		parts.append("%s %s da sala" % [", ".join(went), "saiu" if went.size() == 1 else "saíram"])
	if not parts.is_empty():
		toast(" · ".join(parts))


## Carros da sala na garagem (numa sala online e fora da garagem) ou o carro do jogador (fora de sala,
## ou na garagem). A tela do multiplayer decide por conta própria (vitrine, ajustes, outras abas).
func refresh_room_cars() -> void:
	if menu == null or not menu.has_method("show_lobby"):
		return
	if screen == "garage" or not in_room():
		clear_room_tags()
		menu.call("hide_lobby")
		return
	show_room_cars()


## Até quatro carros da sala lado a lado, à direita da tela, com o nome de cada piloto em cima (o do
## jogador sempre entra). Quem fica na sala não muda de vaga; quem entra ou sai ganha o feixe de luz.
func show_room_cars() -> void:
	var room: Dictionary = _net.room
	var me := str(_net.account.get("id", ""))
	var racers: Array = (room.get("members", []) as Array).filter(func(m: Variant) -> bool:
		return m is Dictionary and not (m as Dictionary).get("spectator", false))
	if racers.size() > MainMenuSlots.MAX:
		var mine: Array = racers.filter(func(m: Dictionary) -> bool: return str(m.get("id", "")) == me)
		var others: Array = racers.filter(func(m: Dictionary) -> bool: return str(m.get("id", "")) != me)
		racers = mine + others.slice(0, MainMenuSlots.MAX - mine.size())
	var looks: Array = []
	var ids: Array = []
	for m: Dictionary in racers:
		var mid := str(m.get("id", ""))
		ids.append(mid)
		var look: Variant = PlayerProfile.look_of(_profile.equipped) if mid == me else m.get("car")
		looks.append(look if look is Dictionary else {})
	menu.set("lobby_shift", MainMenuSlots.SIDE_SHIFT)
	var slots: Array = menu.call("show_lobby", "row", looks, ids)
	# (o nome de uma vaga que já estava à vista não pisca de novo a cada atualização da sala)
	var had := {}
	for c in _room_tags.get_children():
		if not c.is_queued_for_deletion():
			had[int(c.get_meta("slot", -1))] = true
	clear_room_tags()
	for i in racers.size():
		var m: Dictionary = racers[i]
		var tag := Label.new()
		tag.name = "RoomTag%d" % int(slots[i])
		tag.text = ("♛ " if m.get("host", false) else "") + str(m.get("name", "")) + ("  ✔" if m.get("ready", false) else "")
		tag.add_theme_font_override("font", Retro.display(700))
		tag.add_theme_font_size_override("font_size", 16)
		tag.add_theme_color_override("font_color", Retro.c("accent") if str(m.get("id", "")) == me else Retro.c("text"))
		tag.add_theme_color_override("font_outline_color", Color(Retro.c("bg"), 0.9))
		tag.add_theme_constant_override("outline_size", 6)
		tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		tag.set_meta("slot", int(slots[i]))
		_room_tags.add_child(tag)
		if not had.has(int(slots[i])):
			tag.modulate.a = 0.0
			create_tween().tween_property(tag, "modulate:a", 1.0, 0.3).set_delay(MainMenuSlots.BEAM_PEAK)


func clear_room_tags() -> void:
	if _room_tags == null:
		return
	for c in _room_tags.get_children():
		c.queue_free()


## Os nomes acompanham os carros da sala (a fileira desliza ao trocar de tela).
func _process(_delta: float) -> void:
	if _room_tags == null or _room_tags.get_child_count() == 0 or menu == null:
		return
	var row: bool = menu.get("lobby_mode") == "row"
	for tag in _room_tags.get_children():
		var l := tag as Label
		if l == null or l.is_queued_for_deletion():
			continue
		l.visible = row
		if not row:
			continue
		var p: Vector2 = menu.call("lobby_screen_point", int(l.get_meta("slot", 0)), "top")
		var s := l.get_combined_minimum_size()
		l.size = s
		l.position = Vector2(p.x - s.x * 0.5, p.y - s.y - 6.0)


## Cartão de convite (Aceitar / Recusar), some sozinho em 20 s.
func _invite(text: String, accept: Callable, decline: Callable) -> void:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", Retro.panel_style(12.0, 0.92))
	Retro.add_corners(panel)
	_invites.add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	panel.add_child(v)
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(l)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	v.add_child(row)
	var yes := Button.new()
	yes.text = "Aceitar"
	yes.theme_type_variation = "PrimaryButton"
	yes.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	yes.pressed.connect(func() -> void:
		accept.call()
		panel.queue_free())
	row.add_child(yes)
	var no := Button.new()
	no.text = "Recusar"
	no.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	no.pressed.connect(func() -> void:
		if decline.is_valid():
			decline.call()
		panel.queue_free())
	row.add_child(no)
	get_tree().create_timer(20.0).timeout.connect(func() -> void:
		if is_instance_valid(panel):
			if decline.is_valid():
				decline.call()
			panel.queue_free())


func _panel(kicker: String, width_ratio: float) -> VBoxContainer:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", Retro.panel_style(22.0, 0.9))
	panel.anchor_left = 0.0
	panel.anchor_right = width_ratio
	panel.anchor_top = 0.0
	panel.anchor_bottom = 1.0
	panel.offset_left = LEFT
	panel.offset_top = 196
	panel.offset_bottom = -34
	Retro.add_corners(panel)
	_body.add_child(panel)
	var tag := Retro.tag_label(kicker, 13)
	tag.position = Vector2(LEFT + 18, 184)
	_body.add_child(tag)
	_main_panel = panel
	_main_tag = tag
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	panel.add_child(box)
	return box


## Jogar solo: a pista num carrossel em cima e duas colunas (corrida | classificatória e
## ambiente), cada opção com o nome em cima; a área das opções rola se a janela for baixa e os
## botões ficam sempre embaixo.
## Tela dividida: como o Jogar solo, sempre em corrida e sem classificatória, com o controle de
## cada jogador (LocalInput.SCHEMES) e o resumo das teclas.
func _build_split() -> void:
	const LocalInput := preload("res://scripts/race/local_input.gd")
	var box := _panel("TELA DIVIDIDA", 0.64)
	set_tall()
	RaceSettings.mode = RaceSettings.Mode.RACE
	var schemes := Array(LocalInput.SCHEMES)
	var help := Label.new()
	var refresh_help := func() -> void:
		var lines := PackedStringArray()
		for k in 2:
			var sc: int = RaceSettings.local_devices[k]
			lines.append("Jogador %d — %s: %s" % [k + 1, schemes[sc], LocalInput.HELP[mini(sc, 2)]])
		if RaceSettings.local_devices[0] == RaceSettings.local_devices[1]:
			lines.append("Os dois jogadores estão com o mesmo controle: escolha um diferente para cada um.")
		lines.append("Pneu do pit stop: jogador 1 nas teclas 1/2/3, jogador 2 nas teclas 8/9/0. Esc pausa. O prêmio vai para o perfil deste computador pela posição do jogador 1.")
		help.text = "\n".join(lines)
	var race_rows := [
		["Voltas", ["3", "5", "10", "15", "20"], [3, 5, 10, 15, 20].find(RaceSettings.laps), func(i: int) -> void: RaceSettings.laps = [3, 5, 10, 15, 20][i]],
		["Adversários (bots)", ["0", "3", "5", "9", "12"], maxi([0, 3, 5, 9, 12].find(RaceSettings.opponents), 1), func(i: int) -> void: RaceSettings.opponents = [0, 3, 5, 9, 12][i]],
		["Dificuldade dos bots", ["Fácil", "Médio", "Difícil", "Mista"], RaceSettings.difficulty, func(i: int) -> void: RaceSettings.difficulty = i],
		["Largada", ["Primeira fila", "Meio do grid", "Última fila"], RaceSettings.grid, func(i: int) -> void: RaceSettings.grid = i as RaceSettings.Grid],
		["DRS", ["Livre", "Só a até 1 s do carro da frente"], RaceSettings.drs_rule, func(i: int) -> void: RaceSettings.drs_rule = i,
			["Colisões no box", RaceSettings.pit_collisions, func(on: bool) -> void: RaceSettings.pit_collisions = on]],
	]
	if not RaceSettings.opponents in [0, 3, 5, 9, 12]:
		RaceSettings.opponents = 3
	var more_rows := [
		["Jogador 1 (metade de cima)", schemes, RaceSettings.local_devices[0], func(i: int) -> void:
			RaceSettings.local_devices[0] = i
			refresh_help.call()],
		["Jogador 2 (metade de baixo)", schemes, RaceSettings.local_devices[1], func(i: int) -> void:
			RaceSettings.local_devices[1] = i
			refresh_help.call()],
		# Volta de aquecimento: a fila anda devagar até o grid para aquecer os pneus (formation_lap.gd)
		["Volta de aquecimento", ["Não", "Sim"], int(RaceSettings.formation_lap), func(i: int) -> void: RaceSettings.formation_lap = i == 1],
		["Horário", Array(DaylightPresets.TIME_NAMES), RaceSettings.time_of_day, func(i: int) -> void: RaceSettings.time_of_day = i],
		["Ambiente", Array(DaylightPresets.BIOME_NAMES), RaceSettings.biome, func(i: int) -> void: RaceSettings.biome = i],
		# Clima: no padrão qualquer corrida tem 10% de chance de chuva (pistas debaixo d'água ou
		# acima das nuvens nunca têm)
		["Clima", Array(WEATHER.NAMES), RaceSettings.weather, func(i: int) -> void: RaceSettings.weather = i],
	]
	var scroll := ScrollContainer.new()
	scroll.follow_focus = true
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(scroll)
	var inner := VBoxContainer.new()
	inner.add_theme_constant_override("separation", 14)
	inner.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(inner)
	var carousel := TrackCarousel.new()
	carousel.name = "TrackCarousel"
	carousel.selected = RaceSettings.track_index(RaceSettings.track)
	carousel.category = RaceSettings.category_of(RaceSettings.track)
	carousel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	carousel.track_changed.connect(func(i: int) -> void: RaceSettings.track = RaceSettings.TRACKS[i]["id"])
	inner.add_child(TrackCarousel.category_tabs(carousel))
	inner.add_child(carousel)
	_pad_carousel(carousel)
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 28)
	cols.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	inner.add_child(cols)
	var left := _solo_column(cols, "CORRIDA")
	var right := _solo_column(cols, "JOGADORES E AMBIENTE")
	for r in race_rows:
		_solo_option(left, r)
	for r in more_rows:
		_solo_option(right, r)
	help.theme_type_variation = "RetroMuted"
	help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	help.add_theme_font_size_override("font_size", 13)
	help.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	inner.add_child(help)
	refresh_help.call()
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 12)
	box.add_child(buttons)
	var go := Button.new()
	go.text = "CORRER"
	go.theme_type_variation = "PrimaryButton"
	go.custom_minimum_size = Vector2(0, 52)
	go.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_pad_primary(go)
	go.pressed.connect(func() -> void:
		RaceSettings.local_players = 2
		RaceSettings.mode = RaceSettings.Mode.RACE
		menu.start_race())
	buttons.add_child(go)
	var back := Button.new()
	back.text = "Voltar"
	back.custom_minimum_size = Vector2(150, 52)
	back.pressed.connect(show_screen.bind("home"))
	buttons.add_child(back)
	_link_spatial([inner, buttons])


func _build_solo() -> void:
	RaceSettings.local_players = 1
	# (a tela dividida aceita outras quantidades de bots)
	if not RaceSettings.opponents in [3, 5, 9, 13]:
		RaceSettings.opponents = 9
	var box := _panel("JOGAR SOLO", 0.64)
	set_tall()
	var race_rows := [
		["Modo", ["Corrida (pit obrigatório)", "Treino livre"], RaceSettings.mode, func(i: int) -> void: RaceSettings.mode = i as RaceSettings.Mode],
		["Voltas", ["3", "5", "10", "15", "20"], [3, 5, 10, 15, 20].find(RaceSettings.laps), func(i: int) -> void: RaceSettings.laps = [3, 5, 10, 15, 20][i]],
		["Adversários", ["3", "5", "9", "13"], maxi([3, 5, 9, 13].find(RaceSettings.opponents), 0), func(i: int) -> void: RaceSettings.opponents = [3, 5, 9, 13][i]],
		["Dificuldade dos bots", ["Fácil", "Médio", "Difícil", "Mista"], RaceSettings.difficulty, func(i: int) -> void: RaceSettings.difficulty = i],
		["Largada", ["Pole position", "Meio do grid", "Última fila"], RaceSettings.grid, func(i: int) -> void: RaceSettings.grid = i as RaceSettings.Grid],
		["DRS", ["Livre", "Só a até 1 s do carro da frente"], RaceSettings.drs_rule, func(i: int) -> void: RaceSettings.drs_rule = i,
			["Colisões no box", RaceSettings.pit_collisions, func(on: bool) -> void: RaceSettings.pit_collisions = on]],
	]
	var more_rows := [
		["Classificatória", RaceSettings.QUALI_LAP_NAMES, RaceSettings.quali_laps,
			func(i: int) -> void: RaceSettings.quali_laps = i,
			["Colisão entre os carros", RaceSettings.quali_collisions, func(on: bool) -> void: RaceSettings.quali_collisions = on]],
		["Tempo da classificatória", RaceSettings.QUALI_TIME_NAMES, RaceSettings.quali_time,
			func(i: int) -> void: RaceSettings.quali_time = i,
			["Infração anula a volta", RaceSettings.quali_strict, func(on: bool) -> void: RaceSettings.quali_strict = on]],
		# Volta de aquecimento: a fila anda devagar até o grid para aquecer os pneus (formation_lap.gd)
		["Volta de aquecimento", ["Não", "Sim"], int(RaceSettings.formation_lap), func(i: int) -> void: RaceSettings.formation_lap = i == 1],
		["Horário", Array(DaylightPresets.TIME_NAMES), RaceSettings.time_of_day, func(i: int) -> void: RaceSettings.time_of_day = i],
		["Ambiente", Array(DaylightPresets.BIOME_NAMES), RaceSettings.biome, func(i: int) -> void: RaceSettings.biome = i],
		# Clima: no padrão qualquer corrida tem 10% de chance de chuva (pistas debaixo d'água ou
		# acima das nuvens nunca têm)
		["Clima", Array(WEATHER.NAMES), RaceSettings.weather, func(i: int) -> void: RaceSettings.weather = i],
	]
	var scroll := ScrollContainer.new()
	scroll.follow_focus = true
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(scroll)
	var inner := VBoxContainer.new()
	inner.add_theme_constant_override("separation", 14)
	inner.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(inner)
	# Pista: abas Reais/Fantasia e o carrossel com as pistas da categoria
	var carousel := TrackCarousel.new()
	carousel.name = "TrackCarousel"
	carousel.selected = RaceSettings.track_index(RaceSettings.track)
	carousel.category = RaceSettings.category_of(RaceSettings.track)
	carousel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	carousel.track_changed.connect(func(i: int) -> void: RaceSettings.track = RaceSettings.TRACKS[i]["id"])
	inner.add_child(TrackCarousel.category_tabs(carousel))
	inner.add_child(carousel)
	_pad_carousel(carousel)
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 28)
	cols.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	inner.add_child(cols)
	var left := _solo_column(cols, "CORRIDA")
	var right := _solo_column(cols, "CLASSIFICATÓRIA E AMBIENTE")
	for r in race_rows:
		_solo_option(left, r)
	for r in more_rows:
		_solo_option(right, r)
	var per_lap: int = ShopCatalog.REWARD_PER_LAP[clampi(RaceSettings.difficulty, 0, 3)]
	for text in ["Prêmio: %d %s por volta completada (fácil %d · médio %d · difícil %d · mista %d). Treino livre não paga." % (
				[per_lap, ShopCatalog.CURRENCY] + ShopCatalog.REWARD_PER_LAP),
			"Regras: limites de pista (3 avisos, depois +5 s), cortar a pista +5 s, colisão +5/+10 s, largada queimada +10 s, mais de 80 km/h nos boxes +5 s, sem pit stop = desclassificado."]:
		var note := Label.new()
		note.text = text
		note.theme_type_variation = "RetroMuted"
		note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		note.add_theme_font_size_override("font_size", 13)
		right.add_child(note)
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 12)
	box.add_child(buttons)
	var go := Button.new()
	go.text = "CORRER"
	go.theme_type_variation = "PrimaryButton"
	go.custom_minimum_size = Vector2(0, 52)
	go.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_pad_primary(go)
	go.pressed.connect(menu.start_race)
	buttons.add_child(go)
	var back := Button.new()
	back.text = "Voltar"
	back.custom_minimum_size = Vector2(150, 52)
	back.pressed.connect(show_screen.bind("home"))
	buttons.add_child(back)
	_link_spatial([inner, buttons])


func _solo_column(parent: Container, heading: String) -> VBoxContainer:
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.size_flags_stretch_ratio = 1.0
	parent.add_child(col)
	var h := Label.new()
	h.text = heading
	h.theme_type_variation = "RetroKicker"
	h.add_theme_color_override("font_color", Retro.c("accent_2"))
	col.add_child(h)
	return col


## Uma opção: nome em cima, a lista embaixo e, se houver, a caixa de marcar logo abaixo.
## r = [nome, itens, selecionado, ao escolher, (caixa: [texto, marcada, ao mudar])]
func _solo_option(col: VBoxContainer, r: Array) -> void:
	var item := VBoxContainer.new()
	item.add_theme_constant_override("separation", 4)
	col.add_child(item)
	var l := Label.new()
	l.text = str(r[0]).to_upper()
	l.theme_type_variation = "RetroKicker"
	l.add_theme_font_size_override("font_size", 12)
	item.add_child(l)
	var o := OptionButton.new()
	o.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	o.clip_text = true
	for text in r[1]:
		o.add_item(text)
	# Online: a dificuldade dos bots é liberada por nível (o servidor confere)
	if r[0] == "Dificuldade dos bots" and _net and _net.online:
		var level := int(_net.account.get("level", 1))
		for k in o.item_count:
			if not Progression.tier_unlocked(k, level):
				o.set_item_disabled(k, true)
				o.set_item_text(k, "%s (nível %d)" % [o.get_item_text(k), Progression.TIER_LEVEL[k]])
		if not Progression.tier_unlocked(RaceSettings.difficulty, level):
			RaceSettings.difficulty = 0
			r[2] = 0
	o.selected = maxi(int(r[2]), 0)
	o.item_selected.connect(r[3])
	item.add_child(o)
	if r.size() > 4:
		var chk: Array = r[4]
		var cb := CheckBox.new()
		cb.text = chk[0]
		cb.button_pressed = chk[1]
		cb.toggled.connect(chk[2])
		item.add_child(cb)


## Abas da garagem: Estúdio (o que era Estúdio e Galeria: o que falta aparece desativado), Loja e Piloto.
## Partes da garagem: Estúdio (garage_tab 0) e Piloto (1), escolhidas pelas abas principais (as
## categorias do Estúdio e o Piloto). A Loja virou a tela TICKETS do menu principal.
const GARAGE_TABS := ["ESTÚDIO", "PILOTO"]
## A barra das abas principais da garagem.
var _main_bar: HBoxContainer
const PILOT_PANEL := preload("res://scripts/economy/pilot_panel.gd")
## Garagem: margem das bordas, largura da lista (Estúdio e Piloto) e parte da largura da tela que a
## Loja ocupa.
const GARAGE_MARGIN := 40.0
const GARAGE_LIST_W := 460.0
const GARAGE_SHOP_RATIO := 0.56


## Abas principais da garagem, no topo da tela e centralizadas: as categorias do Estúdio e o Piloto,
## cada uma um botão do tema com o ícone (LB/RB no controle); o Voltar pequeno no canto de cima à
## esquerda.
func _garage_tabs(frame: Container) -> void:
	var head := HBoxContainer.new()
	head.name = "GarageTabs"
	head.add_theme_constant_override("separation", 8)
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.alignment = BoxContainer.ALIGNMENT_CENTER
	frame.add_child(head)
	var lb := PAD.chip(JOY_BUTTON_LEFT_SHOULDER, 26.0)
	lb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(lb)
	var bar := HBoxContainer.new()
	bar.name = "GarageMainTabs"
	bar.add_theme_constant_override("separation", 4)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.add_child(bar)
	_main_bar = bar
	for cat: Array in _main_tab_list():
		var t := StudioPanel.IconTab.new()
		t.big = true
		t.name = "CatTab_" + str(cat[0])
		t.set_meta("cat", cat[0])
		t.icon_kind = {"card": "icon", "pilot": "driver"}.get(cat[0], cat[0])
		t.tooltip_text = cat[1]
		t.tip_text = StudioPanel.CATEGORY_TIPS.get(cat[0], "Quem pilota, o capacete e o macacão." if cat[0] == "pilot" else "")
		t.selected = cat[0] == _main_tab_now()
		t.custom_minimum_size = Vector2(58, 46)
		t.pressed.connect(_pick_main_tab.bind(str(cat[0])))
		bar.add_child(t)
	var rb := PAD.chip(JOY_BUTTON_RIGHT_SHOULDER, 26.0)
	rb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(rb)
	_back_button()


## Voltar: pequeno, no canto de cima à esquerda da tela (garagem e Tickets).
func _back_button() -> void:
	var back := Button.new()
	back.name = "GarageBack"
	back.text = "← Voltar"
	back.tooltip_text = "Voltar ao início (Esc)"
	back.custom_minimum_size = Vector2(0, 28)
	back.add_theme_font_size_override("font_size", 11)
	back.position = Vector2(12.0, 12.0)
	back.pressed.connect(show_screen.bind("home"))
	_body.add_child(back)


## As abas principais da garagem: [id, nome] das categorias do Estúdio e o Piloto no fim.
static func _main_tab_list() -> Array:
	return StudioPanel.LIST_CATEGORIES + [["pilot", "Piloto"]]


## A aba principal aberta (a categoria do Estúdio, ou "pilot").
func _main_tab_now() -> String:
	if garage_tab == 1:
		return "pilot"
	if is_instance_valid(_garage_owner) and _garage_owner is StudioPanel:
		return (_garage_owner as StudioPanel).category
	return StudioPanel.last_category


func _pick_main_tab(cat: String) -> void:
	if cat == "pilot":
		if garage_tab != 1:
			garage_tab = 1
			show_screen("garage")
		return
	StudioPanel.last_category = cat
	if garage_tab == 0 and is_instance_valid(_garage_owner) and _garage_owner is StudioPanel:
		if (_garage_owner as StudioPanel).category != cat:
			(_garage_owner as StudioPanel)._select_category(cat)
			_apply_garage_side()
		return
	garage_tab = 0
	show_screen("garage")


## LB/RB: a aba principal anterior/seguinte (passa do Estúdio para o Piloto e volta).
func _step_main_tab(dir: int) -> void:
	var ids: Array = _main_tab_list().map(func(c: Array) -> String: return c[0])
	_pick_main_tab(ids[posmod(ids.find(_main_tab_now()) + dir, ids.size())])


## Saves de carro no meio da parte de baixo da tela: os três carros (o ativo marcado; clicar equipa
## outro) e o lápis, que abre o campo do nome do carro ativo (Enter ou sair do campo grava e fecha;
## vazio = "Carro N").
func _car_bar() -> void:
	var bar := HBoxContainer.new()
	bar.name = "CarBar"
	_car_bar_node = bar
	bar.add_theme_constant_override("separation", 4)
	bar.anchor_left = 0.5
	bar.anchor_right = 0.5
	bar.anchor_top = 1.0
	bar.anchor_bottom = 1.0
	bar.grow_horizontal = Control.GROW_DIRECTION_BOTH
	bar.grow_vertical = Control.GROW_DIRECTION_BEGIN
	bar.offset_top = -44.0 - 42.0
	bar.offset_bottom = -44.0
	_body.add_child(bar)
	for i in PlayerProfile.CAR_SLOTS:
		var b := Button.new()
		b.name = "CarSlot%d" % i
		b.custom_minimum_size = Vector2(124, 42)
		b.clip_text = true
		b.add_theme_font_override("font", Retro.display(700))
		b.add_theme_font_size_override("font_size", 12)
		b.tooltip_text = "Equipar este carro (o atual fica guardado)"
		b.pressed.connect(func() -> void:
			if _profile.active_car() != i:
				_profile.select_car(i)
				_refresh_car_bar()
				UiSounds.play(self, UiSounds.drill(), -9.0))
		bar.add_child(b)
	var pencil := PencilButton.new()
	pencil.name = "CarRename"
	pencil.tooltip_text = "Dar nome ao carro equipado"
	pencil.custom_minimum_size = Vector2(42, 42)
	bar.add_child(pencil)
	var edit := LineEdit.new()
	edit.name = "CarName"
	edit.visible = false
	edit.custom_minimum_size = Vector2(180, 42)
	edit.max_length = PlayerProfile.CAR_NAME_MAX
	edit.placeholder_text = "nome do carro"
	edit.tooltip_text = "Nome do carro equipado"
	# (fundo escuro: o campo fica sobre a cena 3D da garagem)
	for state in ["normal", "focus"]:
		var sb := Retro.panel_style(8.0, 0.88)
		sb.content_margin_left = 10.0
		sb.content_margin_right = 10.0
		edit.add_theme_stylebox_override(state, sb)
	var save_name := func() -> void:
		var i := _profile.active_car()
		if edit.text.strip_edges() != _profile.car_saves()[i]["name"]:
			_profile.set_car_name(i, edit.text)
		edit.hide.call_deferred()
		_refresh_car_bar()
	edit.text_submitted.connect(func(_t: String) -> void:
		save_name.call()
		pencil.grab_focus.call_deferred())
	edit.focus_exited.connect(save_name)
	pencil.pressed.connect(func() -> void:
		edit.text = str(_profile.car_saves()[_profile.active_car()]["name"])
		edit.placeholder_text = "Carro %d" % (_profile.active_car() + 1)
		edit.show()
		edit.grab_focus()
		edit.select_all())
	bar.add_child(edit)
	_refresh_car_bar.call_deferred()


## Atualiza a barra dos carros (nomes, o ativo marcado e o nome no campo).
func _refresh_car_bar() -> void:
	# (a da tela atual: a da garagem anterior pode ainda estar saindo da árvore)
	var bar := _car_bar_node
	if not is_instance_valid(bar) or _dying(bar):
		return
	var active := _profile.active_car()
	for i in PlayerProfile.CAR_SLOTS:
		var b := bar.get_node_or_null("CarSlot%d" % i) as Button
		if b:
			b.text = _profile.car_name(i)
			b.theme_type_variation = "PrimaryButton" if i == active else ""
	var edit := bar.get_node_or_null("CarName") as LineEdit
	if edit and not edit.visible:
		edit.text = str(_profile.car_saves()[active]["name"])
		edit.placeholder_text = "Carro %d" % (active + 1)


## TICKETS (do menu principal): as duas roletas, cada uma no meio da sua metade da tela e no meio da
## altura, com o título dourado em cima e o carro no meio. Os giros só valem conectado ao servidor.
func _build_tickets() -> void:
	if _logo_node:
		_logo_node.visible = false
	_back_button()
	var title := Label.new()
	title.name = "TicketsTitle"
	title.text = "TICKETS"
	title.add_theme_font_override("font", Retro.display(900))
	title.add_theme_font_size_override("font_size", 34)
	title.add_theme_color_override("font_color", BigButton.GOLD)
	title.add_theme_color_override("font_outline_color", Color(Retro.c("bg"), 0.9))
	title.add_theme_constant_override("outline_size", 8)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.anchor_right = 1.0
	title.offset_top = 22.0
	title.offset_bottom = 70.0
	_body.add_child(title)
	var col := VBoxContainer.new()
	col.name = "TicketsColumn"
	col.set_anchors_preset(Control.PRESET_FULL_RECT)
	col.offset_left = GARAGE_MARGIN
	col.offset_right = -GARAGE_MARGIN
	col.offset_top = 80.0
	col.offset_bottom = -110.0
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_body.add_child(col)
	for k in 2:
		if k == 1:
			var shop := ShopPanel.new()
			shop.name = "Tickets"
			shop.split = true
			shop.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			col.add_child(shop)
			shop.setup()
		var gap := Control.new()
		gap.size_flags_vertical = Control.SIZE_EXPAND_FILL
		gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
		col.add_child(gap)


## Paginador da Loja (no lugar da rolagem): L2/R2 no controle, as setas ou a roda no mouse.
func _garage_pager_box() -> PAGED_BOX:
	var pager := PAGED_BOX.new()
	pager.name = "Pager"
	pager.prev_button = PAD.LT
	pager.next_button = PAD.RT
	pager.size_flags_vertical = Control.SIZE_EXPAND_FILL
	return pager


## Garagem: as abas principais no topo, as sub-abas da aba aberta embaixo delas (menores) e, abaixo, o
## painel da aba à esquerda (Estúdio e Piloto: a lista; Loja: as roletas, mais largo); o carro fica
## à direita. Sem o logo; os créditos ficam no canto de baixo à direita (show_screen).
func _build_garage() -> void:
	garage_tab = clampi(garage_tab, 0, GARAGE_TABS.size() - 1)
	_garage_pager = null
	if _logo_node:
		_logo_node.visible = false
	var frame := VBoxContainer.new()
	frame.name = "GarageFrame"
	frame.set_anchors_preset(Control.PRESET_FULL_RECT)
	frame.offset_left = GARAGE_MARGIN
	frame.offset_top = 46.0
	frame.offset_right = -GARAGE_MARGIN
	frame.offset_bottom = -40.0
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_theme_constant_override("separation", 8)
	_body.add_child(frame)
	_garage_tabs(frame)
	# Sub-abas centralizadas, com a dica de L2/R2 nas pontas (como a de L1/R1 nas abas)
	var subrow := HBoxContainer.new()
	subrow.name = "GarageSubRow"
	subrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	subrow.alignment = BoxContainer.ALIGNMENT_CENTER
	subrow.add_theme_constant_override("separation", 8)
	frame.add_child(subrow)
	var lt := PAD.chip(PAD.LT, 24.0)
	lt.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	subrow.add_child(lt)
	var subs := HBoxContainer.new()
	subs.name = "GarageSubTabs"
	subs.mouse_filter = Control.MOUSE_FILTER_IGNORE
	subs.add_theme_constant_override("separation", 4)
	subrow.add_child(subs)
	var rt := PAD.chip(PAD.RT, 24.0)
	rt.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	subrow.add_child(rt)
	# (a lista começa um pouco abaixo das abas)
	var gap := Control.new()
	gap.name = "GarageListGap"
	gap.custom_minimum_size = Vector2(0, 22)
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(gap)
	var row := HBoxContainer.new()
	row.name = "GarageRow"
	_garage_row = row
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 0)
	frame.add_child(row)
	var panel := PanelContainer.new()
	panel.name = "GaragePanel"
	# Sem fundo: no Estúdio e no Piloto as linhas da lista flutuam; na Loja as roletas ficam soltas, uma
	# em cada metade da tela
	panel.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	row.add_child(panel)
	var rest := Control.new()
	rest.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rest.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(rest)
	match garage_tab:
		1:
			panel.custom_minimum_size = Vector2(GARAGE_LIST_W, 0)
			var pilot: VBoxContainer = PILOT_PANEL.new()
			pilot.set("list_mode", true)
			pilot.set("tab_bar", subs)
			pilot.size_flags_vertical = Control.SIZE_EXPAND_FILL
			panel.add_child(pilot)
			pilot.setup(menu)
			_garage_owner = pilot
		_:
			panel.custom_minimum_size = Vector2(GARAGE_LIST_W, 0)
			var studio := StudioPanel.new()
			studio.list_mode = true
			studio.tab_bar = _main_bar
			studio.menu = menu
			studio.on_go_shop = func(_roulette: String) -> void: show_screen("tickets")
			studio.size_flags_vertical = Control.SIZE_EXPAND_FILL
			panel.add_child(studio)
			studio.setup(menu.car)
			_garage_owner = studio
			if studio.category in StudioPanel.LIGHT_PREVIEW or studio.category in StudioPanel.CAMERA_TABS:
				menu.set_light_preview(studio.category if studio.category in StudioPanel.LIGHT_PREVIEW else "")
				menu.focus_on("mirrors" if studio.category == "signal" else studio.category)
			# Decalques e peças: a câmera vai até o lugar escolhido (e volta à órbita ao sair da categoria)
			studio.focus_request.connect(func(key: String) -> void:
				# Boost e som do pedir passagem: além do foco, a luz acende no carro parado (efeitos extras:
				# só o foco, na traseira)
				menu.set_light_preview(key if key in StudioPanel.LIGHT_PREVIEW else "")
				if key == "":
					menu.clear_focus()
				else:
					menu.focus_on("mirrors" if key == "signal" else key))
	subs.visible = subs.get_child_count() > 0
	subrow.visible = subs.visible
	_car_bar()
	# Controle: X mostra a informação (o tooltip) do item em foco (a cruz dos botões é a de todas as
	# telas, com as dicas da garagem)
	pad_actions[JOY_BUTTON_X] = _toggle_pad_tip
	_garage_cluster = _cluster
	# Controle: LT/RT trocam de sub-aba (as seções do Piloto; em Peças, o tipo de peça)
	for step: int in [-1, 1]:
		pad_actions[PAD.LT if step < 0 else PAD.RT] = func() -> void:
			if is_instance_valid(_garage_owner) and _garage_owner.has_method("step_sub"):
				_garage_owner.call("step_sub", step)


## Garagem: a aba principal aberta está num grupo ímpar de GARAGE_SIDE_EVERY abas (a lista fica à direita)?
func garage_mirrored() -> bool:
	var ids: Array = _main_tab_list().map(func(c: Array) -> String: return c[0])
	var i := ids.find(_main_tab_now())
	return i >= 0 and (i / GARAGE_SIDE_EVERY) % 2 == 1


## De GARAGE_SIDE_EVERY em GARAGE_SIDE_EVERY abas principais a garagem espelha: a lista troca de lado
## com os créditos e a cruz dos botões do controle, e o carro e o degradê de leitura vão junto.
func _apply_garage_side() -> void:
	if screen != "garage":
		return
	var m := garage_mirrored()
	StudioPanel.list_mirror = m
	if is_instance_valid(_garage_owner):
		for mc in _garage_owner.find_children("ListMargin", "MarginContainer", true, false):
			StudioPanel.set_list_side(mc as MarginContainer, m)
		for t in _garage_owner.find_children("*", "Button", true, false):
			if t is StudioPanel.OptionTile:
				(t as Control).queue_redraw()
	var side := 1 if m else 0
	var moved := _garage_side >= 0 and _garage_side != side
	_garage_side = side
	if is_instance_valid(_garage_row) and _garage_row.get_child_count() == 2:
		var panel := _garage_row.get_node_or_null("GaragePanel") as Control
		if panel:
			var from_x := panel.global_position.x
			_garage_row.move_child(panel, 1 if m else 0)
			if moved:
				_slide_list(panel, from_x)
	_place_wallet(true, m)
	_place_cluster()
	_shade.flip_h = m
	_shade.anchor_left = 0.58 if m else 0.0
	_shade.anchor_right = 1.0 if m else 0.42
	_car_shift = -0.17 if m else 0.17
	if menu and not inspecting:
		menu.set("car_shift", _car_shift)


## A lista trocou de lado: cada item sai de onde a lista estava e atravessa a tela até o lugar novo, do
## primeiro ao último (um depois do outro). O cabeçalho e o rodapé da lista vão com o primeiro.
func _slide_list(panel: Control, from_x: float) -> void:
	await get_tree().process_frame
	if not is_instance_valid(panel) or not panel.is_inside_tree() or _dying(panel):
		return
	var dx := from_x - panel.global_position.x
	if absf(dx) < 1.0:
		return
	var scroll: ScrollContainer = null
	for s in panel.find_children("*", "ScrollContainer", true, false):
		if (s as Control).is_visible_in_tree():
			scroll = s
			break
	var items: Array[Control] = []
	var view := Rect2()
	if scroll:
		view = scroll.get_global_rect()
		# Os itens que estão fora da rolagem nem aparecem na viagem (sem o recorte dela, apareceriam)
		for c in scroll.get_parent().get_children():
			if c != scroll and c is Control and (c as Control).visible:
				items.append(c)
		var margin := scroll.find_child("ListMargin", true, false)
		var grid: Node = margin.get_child(0) if margin and margin.get_child_count() > 0 else null
		if grid:
			for c in grid.get_children():
				if c is Control and (c as Control).visible and not c.is_queued_for_deletion():
					items.append(c)
		scroll.clip_contents = false
	var hidden: Array[Control] = []
	var tw := create_tween().set_parallel()
	var k := 0
	for c: Control in items:
		if scroll and scroll.is_ancestor_of(c) and not view.intersects(c.get_global_rect()):
			c.modulate.a = 0.0
			hidden.append(c)
			continue
		var x := c.position.x
		c.position.x = x + dx
		tw.tween_property(c, "position:x", x, SIDE_SLIDE_TIME).set_delay(SIDE_SLIDE_STEP * k) \
			.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
		if scroll and scroll.is_ancestor_of(c):
			k += 1
	tw.chain().tween_callback(_end_slide.bind(scroll, hidden))


func _end_slide(scroll: ScrollContainer, hidden: Array[Control]) -> void:
	for c in hidden:
		if is_instance_valid(c):
			c.modulate.a = 1.0
	if is_instance_valid(scroll):
		scroll.clip_contents = true
		scroll.queue_sort()


## Paginador da aba aberta da garagem (null fora dela e nas abas em lista).
func garage_pager() -> PAGED_BOX:
	if is_instance_valid(_garage_pager):
		return _garage_pager
	if is_instance_valid(_garage_owner):
		var pager: Variant = _garage_owner.get("pager")
		if pager is PAGED_BOX and is_instance_valid(pager):
			return pager
	return null


## Contador de créditos: no canto de baixo à direita (bottom; todas as telas) ou no de cima à direita.
func _place_wallet(bottom: bool, left := false) -> void:
	if _wallet_node == null:
		return
	var h := maxf(_wallet_node.size.y, _wallet_node.get_combined_minimum_size().y)
	var w := maxf(_wallet_node.size.x, _wallet_node.custom_minimum_size.x)
	_wallet_node.anchor_left = 0.0 if left else 1.0
	_wallet_node.anchor_right = _wallet_node.anchor_left
	_wallet_node.anchor_top = 1.0 if bottom else 0.0
	_wallet_node.anchor_bottom = 1.0 if bottom else 0.0
	_wallet_node.offset_left = GARAGE_MARGIN if left else (-330.0 if not bottom else -GARAGE_MARGIN - w)
	_wallet_node.offset_right = _wallet_node.offset_left + w
	_wallet_node.offset_top = (-44.0 - h) if bottom else 32.0
	_wallet_node.offset_bottom = _wallet_node.offset_top + h


# ---------------------------------------------------------------------------
## Os quatro botões do controle em cruz, como no controle (Y em cima, X à esquerda, B à direita, A
## embaixo), com o que cada um faz na garagem; só aparece com o controle em uso.
class PadCluster extends Control:
	const SIZE := Vector2(300, 150)
	## Versão baixa (telas largas: a sala, o manual): os textos de cima e de baixo vão para o lado.
	const SIZE_COMPACT := Vector2(250, 80)
	const GAP := 36.0
	const ORDER := [[JOY_BUTTON_Y, Vector2(0, -1)], [JOY_BUTTON_X, Vector2(-1, 0)], [JOY_BUTTON_B, Vector2(1, 0)], [JOY_BUTTON_A, Vector2(0, 1)]]
	## O que cada botão faz na tela ({botão: texto}); os sem função ficam apagados, sem texto.
	var items := {}
	var compact := false:
		set(value):
			if compact == value:
				return
			compact = value
			_restyle()
	var _parts: Array = []
	## A cruz de uma janela por cima das telas (as Configurações): enquanto alguma está aberta
	## (`overlays` > 0), só ela aparece.
	var overlay := false
	static var overlays := 0

	## Abre ou fecha uma janela com a cruz própria: as outras cruzes somem (ou voltam).
	static func push_overlay(tree: SceneTree, on: bool) -> void:
		overlays = maxi(overlays + (1 if on else -1), 0)
		tree.call_group("pad_cluster", "_sync")
	## No lado esquerdo da tela (garagem espelhada): a cruz encosta à esquerda.
	var mirror := false:
		set(value):
			mirror = value
			if is_inside_tree():
				_place.call_deferred()

	## As ações da tela: [[botão, texto], ...] (só A, B, X e Y contam).
	func set_items(list: Array) -> void:
		items = {}
		for it: Array in list:
			items[int(it[0])] = str(it[1])
		_apply()

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_to_group("pad_cluster")
		for it: Array in ORDER:
			var chip: Control = MenuUI.PAD.chip(it[0], 30.0)
			chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
			add_child(chip)
			var l := Label.new()
			l.add_theme_font_override("font", Retro.display(700))
			l.add_theme_font_size_override("font_size", 13)
			l.add_theme_color_override("font_outline_color", Color(Retro.c("bg"), 0.95))
			l.add_theme_constant_override("outline_size", 6)
			l.mouse_filter = Control.MOUSE_FILTER_IGNORE
			add_child(l)
			_parts.append([chip, l, it[1], it[0]])
		MenuUI.PAD.events().changed.connect(_sync)
		resized.connect(_place)
		_restyle()
		_apply()

	func _restyle() -> void:
		for p: Array in _parts:
			var chip: Control = p[0]
			chip.set("height", 22.0 if compact else 30.0)
			chip.call("_sync")
			(p[1] as Label).add_theme_font_size_override("font_size", 11 if compact else 13)
		_place.call_deferred()

	func _apply() -> void:
		for p: Array in _parts:
			var b: int = p[3]
			(p[1] as Label).text = str(items.get(b, ""))
			(p[0] as Control).modulate.a = 1.0 if items.has(b) else 0.3
		_sync()

	func _sync() -> void:
		# (a mesma marca dos desenhos dos botões: some e volta junto com eles; sem nenhuma ação, some)
		visible = MenuUI.PAD.active and not items.is_empty() and (overlay or overlays == 0)
		_place.call_deferred()

	func _place() -> void:
		var gap := 24.0 if compact else GAP
		var c := Vector2(size.x - 110.0, size.y * 0.5) if compact else Vector2(150.0 if mirror else size.x - 70.0, size.y * 0.5)
		for p: Array in _parts:
			var chip: Control = p[0]
			var l: Label = p[1]
			var d: Vector2 = p[2]
			var cs := chip.get_combined_minimum_size()
			chip.size = cs
			chip.position = c + d * gap - cs * 0.5
			var ls := l.get_combined_minimum_size()
			l.size = ls
			if compact and d.y != 0.0:
				# (baixa: os textos de cima e de baixo ficam à direita do botão)
				l.position = Vector2(chip.position.x + cs.x + 6.0, chip.position.y + cs.y * 0.5 - ls.y * 0.5)
			elif d.y < 0.0:
				l.position = Vector2(chip.position.x + cs.x * 0.5 - ls.x * 0.5, chip.position.y - ls.y - 2.0)
			elif d.y > 0.0:
				l.position = Vector2(chip.position.x + cs.x * 0.5 - ls.x * 0.5, chip.position.y + cs.y + 2.0)
			elif d.x < 0.0:
				l.position = Vector2(chip.position.x - ls.x - 6.0, chip.position.y + cs.y * 0.5 - ls.y * 0.5)
			else:
				l.position = Vector2(chip.position.x + cs.x + 6.0, chip.position.y + cs.y * 0.5 - ls.y * 0.5)


## Botão do lápis (dar nome ao carro): o lápis desenhado à mão, na diagonal.
class PencilButton extends Button:
	func _ready() -> void:
		mouse_entered.connect(queue_redraw)
		mouse_exited.connect(queue_redraw)
		focus_entered.connect(queue_redraw)
		focus_exited.connect(queue_redraw)

	func _draw() -> void:
		var c := size * 0.5
		var ink: Color = Retro.c("text") if is_hovered() or has_focus() else Retro.c("text_2")
		var d := Vector2(1, -1).normalized()
		var n := Vector2(d.y, -d.x)
		var tip := c - d * 10.0
		var back := c + d * 9.0
		draw_colored_polygon(PackedVector2Array([tip, tip + d * 5.0 + n * 3.5, back + n * 3.5, back - n * 3.5, tip + d * 5.0 - n * 3.5]), ink)
		draw_colored_polygon(PackedVector2Array([back + n * 3.5, back + n * 3.5 + d * 3.0, back - n * 3.5 + d * 3.0, back - n * 3.5]), Retro.c("accent"))
		draw_line(tip + d * 5.0 + n * 3.5, tip + d * 5.0 - n * 3.5, Retro.c("bg"), 1.5)


## Quantos carros da sala cabem lado a lado na garagem e o deslocamento da fileira fora da vitrine
## (os mesmos de MainMenu.LOBBY_SLOTS e LOBBY_SIDE_SHIFT; MainMenu não tem class_name).
class MainMenuSlots:
	const MAX := 4
	const SIDE_SHIFT := 0.26
	const BEAM_PEAK := 0.22


## Logo em texto. Retrô: SPEEDORU em Orbitron com halo + subtítulo. Speedoru: Exo 2 itálica com
## sombras magenta/ciano deslocadas, bandeira quadriculada e a faixa "AM I RIGHT? ///".
class LogoText extends Control:
	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		if Retro.is_pop():
			_draw_pop()
			return
		var f := Retro.display(900)
		Retro.draw_glow_text(self, f, Vector2(0, 70), "SPEEDORU", HORIZONTAL_ALIGNMENT_LEFT, -1, 72, Retro.c("text"),
			Retro.c("accent"), 1.4)
		draw_rect(Rect2(4, 86, 300, 3), Retro.c("accent"))
		draw_rect(Rect2(310, 86, 80, 3), Retro.c("accent_2"))
		draw_string(Retro.display(700), Vector2(4, 112), "FASTER  /  FURTHER  /  BEYOND", HORIZONTAL_ALIGNMENT_LEFT, -1, 14,
			Retro.c("accent_2"))

	func _draw_pop() -> void:
		var f := Retro.display(900)
		var ink := Retro.c("ink")
		var size_px := 82
		var base := Vector2(2, 76)
		var tw := f.get_string_size("SPEEDORU", HORIZONTAL_ALIGNMENT_LEFT, -1, size_px).x
		# Bandeira quadriculada atrás do fim da palavra, com rastro amarelo/magenta
		var flag := Rect2(tw + 8, 16, 110, 40)
		draw_colored_polygon(PackedVector2Array([flag.position + Vector2(30, 34), flag.end + Vector2(20, -10),
			flag.end + Vector2(10, 4), flag.position + Vector2(18, 48)]), Retro.c("warn"))
		Retro.draw_checker(self, flag, 7, Color.WHITE, Retro.c("accent"))
		# Palavra: sombra dura escura, magenta e ciano deslocados (aberração), branco por cima
		draw_string_outline(f, base + Vector2(6, 6), "SPEEDORU", HORIZONTAL_ALIGNMENT_LEFT, -1, size_px, 12, ink)
		draw_string(f, base + Vector2(5, 4), "SPEEDORU", HORIZONTAL_ALIGNMENT_LEFT, -1, size_px, Retro.c("accent"))
		draw_string(f, base + Vector2(-3, -2), "SPEEDORU", HORIZONTAL_ALIGNMENT_LEFT, -1, size_px, Retro.c("accent_2"))
		draw_string_outline(f, base, "SPEEDORU", HORIZONTAL_ALIGNMENT_LEFT, -1, size_px, 6, ink)
		draw_string(f, base, "SPEEDORU", HORIZONTAL_ALIGNMENT_LEFT, -1, size_px, Color.WHITE)
		# Faixa inclinada "AM I RIGHT? ///"
		var sub := Retro.display(800)
		var text := "AM I RIGHT?"
		var sw := sub.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x
		var x0 := 150.0
		var h := 28.0
		var w := sw + 92.0
		var band := PackedVector2Array([Vector2(x0 + 10, 88), Vector2(x0 + w + 10, 88), Vector2(x0 + w, 88 + h), Vector2(x0, 88 + h)])
		var shadow := PackedVector2Array()
		for v in band:
			shadow.append(v + Vector2(5, 4))
		draw_colored_polygon(shadow, Retro.c("accent"))
		draw_colored_polygon(band, ink)
		draw_string(sub, Vector2(x0 + 22, 108), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 17, Color.WHITE)
		Retro.draw_slashes(self, Vector2(x0 + 32 + sw, 94), 16.0, Retro.c("accent"))
		draw_rect(Rect2(4, 100, x0 - 14, 4), Retro.c("accent_2"))


## Botão grande do menu: painel chanfrado, título em Orbitron e uma linha de descrição; no hover
## acende (degradê do acento) e desliza para a direita.
## Botão redondo "?" (manual do jogo).
## Botão "?" redondo (manual do jogo; scripts/ui/help_button.gd).
const HelpButton := preload("res://scripts/ui/help_button.gd")


class BigButton extends Button:
	var title := ""
	var subtitle := ""
	var soon := false
	var primary := false
	## Meio tamanho (largura e altura), só com o título: o SAIR do início.
	var compact := false
	## Vermelho escuro (sair do jogo). Só no botão compacto.
	var danger := false
	## Aceso enquanto a seção que ele abre está à mostra (o MULTIPLAYER do início).
	var open := false:
		set(value):
			open = value
			queue_redraw()
	## Largura (px) do botão inteiro.
	var width := 500.0
	## Dourado (TICKETS): o título e a faixa na cor do ouro, e o fundo aceso em dourado.
	var gold := false
	const GOLD := Color("ffc94a")
	var _hover := 0.0

	func _ready() -> void:
		custom_minimum_size = Vector2(width * 0.5, 41) if compact else Vector2(width, 82)
		if compact:
			size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		flat = true
		mouse_entered.connect(queue_redraw)
		mouse_exited.connect(queue_redraw)

	func _process(delta: float) -> void:
		var target := 1.0 if is_hovered() or has_focus() or open else 0.0
		if not is_equal_approx(_hover, target):
			_hover = move_toward(_hover, target, delta * 6.0)
			queue_redraw()

	func _draw() -> void:
		if compact:
			_draw_compact()
			return
		if Retro.is_pop():
			_draw_pop()
			return
		var x := _hover * 14.0
		var w := size.x - 40.0
		var h := size.y
		var cut := 22.0
		var pts := PackedVector2Array([Vector2(x, 0), Vector2(x + w, 0), Vector2(x + w - cut, h), Vector2(x, h)])
		var accent := GOLD if gold else Retro.c("accent")
		var lit := primary or _hover > 0.0
		if lit:
			var a := accent if primary else accent.lerp(Retro.c("surface_3"), 1.0 - _hover)
			var b := Retro.c("accent_3") if primary else Retro.c("accent_3").lerp(Retro.c("surface_2"), 1.0 - _hover)
			draw_polygon(pts, PackedColorArray([a, b, b, a]))
			for g in 3:
				draw_polyline(PackedVector2Array([pts[0], pts[1], pts[2], pts[3], pts[0]]), Color(accent, 0.12 - g * 0.035), 4.0 + g * 4.0)
		else:
			var top := Color(Retro.c("surface_2"), 0.88)
			var bot := Color(Retro.c("surface"), 0.92)
			draw_polygon(pts, PackedColorArray([top, top, bot, bot]))
			draw_polyline(PackedVector2Array([pts[0], pts[1], pts[2], pts[3], pts[0]]), Retro.line(2), 1.0)
		draw_rect(Rect2(x, 0, 5, h), (GOLD if gold else Retro.c("accent_2")) if not lit else Color.WHITE)
		var dark := lit and (primary or _hover > 0.5)
		var title_col := Retro.c("on_accent") if dark else (GOLD if gold else Retro.c("text"))
		var sub_col := Color(Retro.c("on_accent"), 0.75) if dark else Retro.c("muted")
		if soon:
			title_col = Color(title_col, 0.6)
		draw_string(Retro.display(900), Vector2(x + 26, 42), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 28, title_col)
		draw_string(Retro.body(600), Vector2(x + 28, 66), subtitle, HORIZONTAL_ALIGNMENT_LEFT, w - 60, 14, sub_col)
		if soon:
			var f := Retro.display(800)
			var tw := f.get_string_size("EM BREVE", HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x + 16
			var chip := Rect2(x + w - cut - tw - 16, 14, tw, 22)
			draw_rect(chip, Color(Retro.c("warn"), 0.18))
			draw_rect(chip, Retro.c("warn"), false, 1.0)
			draw_string(f, chip.position + Vector2(8, 15), "EM BREVE", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Retro.c("warn"))

	## Botão de meio tamanho: paralelogramo só com o título. `danger`: vermelho escuro, que
	## clareia com o mouse ou o foco.
	func _draw_compact() -> void:
		var x := _hover * 7.0
		var w := size.x - 20.0
		var h := size.y
		var lean := 10.0
		var pts := PackedVector2Array([Vector2(x + lean, 0), Vector2(x + w, 0), Vector2(x + w - lean, h), Vector2(x, h)])
		var base := Color(0.33, 0.035, 0.06) if danger else Retro.c("surface_2")
		var lit := Color(0.6, 0.06, 0.1) if danger else Retro.c("accent")
		var edge := Color(0.86, 0.26, 0.3) if danger else Retro.c("accent_2")
		var fill := Color(base, 0.94).lerp(lit, _hover)
		if Retro.is_pop():
			var shadow := PackedVector2Array()
			for v in pts:
				shadow.append(v + Vector2(4, 4))
			draw_colored_polygon(shadow, Color(Retro.c("ink"), 0.6))
		draw_polygon(pts, PackedColorArray([fill, fill, fill.darkened(0.3), fill.darkened(0.3)]))
		draw_polyline(PackedVector2Array([pts[0], pts[1], pts[2], pts[3], pts[0]]), Color(edge, 0.55 + 0.45 * _hover), 1.5)
		draw_colored_polygon(PackedVector2Array([pts[0], pts[0] + Vector2(4, 0), pts[3] + Vector2(4, 0), pts[3]]),
			edge.lerp(Color.WHITE, _hover))
		var font := Retro.display(900)
		var at := Vector2(x + lean + 14.0, h * 0.5 + 6.0)
		if Retro.is_pop():
			draw_string_outline(font, at, title, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, 4, Color(Retro.c("ink"), 0.85))
		draw_string(font, at, title, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(1.0, 0.9, 0.9) if danger else Retro.c("text"))

	## Speedoru: paralelogramo com sombra dura; aceso (principal ou hover) fica magenta chapado
	## com sombra ciano (amarela no hover) e "///" no fim.
	func _draw_pop() -> void:
		var x := _hover * 14.0
		var w := size.x - 40.0
		var h := size.y
		var lean := 20.0
		var pts := PackedVector2Array([Vector2(x + lean, 0), Vector2(x + w, 0), Vector2(x + w - lean, h), Vector2(x, h)])
		var accent := GOLD if gold else Retro.c("accent")
		var lit := primary or _hover > 0.0
		var amount := 1.0 if primary else _hover
		var shadow_col := Retro.c("accent_2") if primary else Retro.c("warn")
		var off := Vector2(7, 6) * (amount if lit else 0.0) + Vector2(5, 5) * (1.0 - (amount if lit else 0.0))
		var shadow := PackedVector2Array()
		for v in pts:
			shadow.append(v + off)
		draw_colored_polygon(shadow, Color(Retro.c("ink"), 0.6).lerp(shadow_col, amount if lit else 0.0))
		var top := Color(Retro.c("surface_2"), 0.94).lerp(accent, amount if lit else 0.0)
		var bot := Color(Retro.c("surface"), 0.94).lerp(accent.darkened(0.12), amount if lit else 0.0)
		draw_polygon(pts, PackedColorArray([top, top, bot, bot]))
		var border := Color(Retro.c("accent_3"), 0.7).lerp(Color.WHITE, amount if lit else 0.0)
		draw_polyline(PackedVector2Array([pts[0], pts[1], pts[2], pts[3], pts[0]]), border, 2.0)
		# Faixa inclinada à esquerda (ciano; branca quando aceso)
		draw_colored_polygon(PackedVector2Array([pts[0], pts[0] + Vector2(8, 0), pts[3] + Vector2(8, 0), pts[3]]),
			(GOLD if gold else Retro.c("accent_2")).lerp(Color.WHITE, amount if lit else 0.0))
		var ink := Retro.c("ink")
		# (dourado: o título em ouro, e escuro sobre o fundo dourado aceso)
		var title_col := Color.WHITE if not gold else (GOLD if amount < 0.5 or not lit else Retro.c("ink"))
		if soon:
			title_col = Color(title_col, 0.6)
		var font := Retro.display(900)
		draw_string_outline(font, Vector2(x + 36, 46), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 31, 5, Color(ink, 0.85))
		draw_string(font, Vector2(x + 36, 46), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 31, title_col)
		var sub_col := Color(1, 1, 1, 0.88) if lit and amount > 0.5 else Retro.c("muted")
		draw_string(Retro.body(600), Vector2(x + 34, 68), subtitle, HORIZONTAL_ALIGNMENT_LEFT, w - 80, 14, sub_col)
		if lit:
			Retro.draw_slashes(self, Vector2(x + w - lean - 58, h * 0.3), h * 0.4, Color(1, 1, 1, amount), 3, 5.0)
		if soon:
			var f := Retro.display(800)
			var tw := f.get_string_size("EM BREVE", HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x + 16
			var chip := Rect2(x + w - lean - tw - 70, 14, tw, 22)
			draw_rect(chip, Retro.c("warn"))
			draw_string(f, chip.position + Vector2(8, 15), "EM BREVE", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, ink)
