class_name RaceModeHud
extends CanvasLayer
## HUD do modo de jogo (visual retrofuturista, ver Retro): menu inicial, classificação paginada
## (superior esquerdo), minimapa (superior direito), voltas/tempos (centro superior), avisos de
## infração (banner grande na lateral direita), informações dos boxes, pausa (Esc) e resultado.

const PAGE_SIZE := 5
const NAME_TAGS := preload("res://scripts/ui/name_tags.gd")
const RACE_ENGINEER := preload("res://scripts/race/race_engineer.gd")
const PAD := preload("res://scripts/ui/pad_hints.gd")
const TYRE_SELECTOR := preload("res://scripts/ui/tyre_selector.gd")
const OVERTAKE_FX := preload("res://scripts/ui/overtake_fx.gd")
const TOURNAMENT_SCREEN := preload("res://scripts/ui/tournament_screen.gd")
## Quanto do som dos motores fica nas telas de resultado (até "Continuar dirigindo" ou "Assistir").
const RESULT_ENGINE := 0.1
const MARGIN := 24.0
## Seletor de pneus (grid e boxes): fica embaixo, no centro, a esta distância da borda da tela.
const TYRE_SELECTOR_BOTTOM := 14.0
## Bandeira/safety car e votação ficam à esquerda, embaixo da classificação (fora da visão do
## piloto, que fica no meio da tela).
const FLAG_Y := 262.0
const VOTE_Y := 358.0
const LEFT_W := 430.0
const MINIMAP := 210.0

var manager: RaceManager
## Tela dividida: uma instância por jogador, dentro da metade dele. `local_entry` é a entrada que
## este HUD acompanha (vazio = o jogador principal) e `secondary` marca o do segundo jogador, que só
## mostra a corrida (classificação, minimapa, voltas, bandeiras e avisos): menus, pausa, resultado e
## atalhos ficam com o principal.
var local_entry: RaceEntry
var secondary := false
var standings: Standings
var minimap: Minimap
var banner: Banner
var flag_panel: FlagPanel
var vote_bar: VoteBar
var spectator: Spectator
var spectator_bar: SpectatorBar
var info: RaceInfo
var tyre_selector: Control
## Ultrapassagem do jogador: torcida e brilho verde nas bordas (scripts/ui/overtake_fx.gd).
var overtake_fx: Control
## "Assistir": o que fazer quando o jogador sai do modo espectador (voltar à tela de resultado).
var _watch_return := Callable()
var menu: Control
var results: Control
## Tela final: onde vai o prêmio e se a roleta do vencedor já foi girada.
var _prize: VBoxContainer
var _wheel_used := false
var _podium: PodiumScreen
## Engenheiro no rádio (RaceEngineer; null se nenhum está ligado nas configurações).
var engineer: Node
var pause_menu: Control
## Popup "voltar aos boxes?" (Select/K).
var pit_confirm: Control
var vote_popup: Control


## A entrada que este HUD acompanha.
func my_entry() -> RaceEntry:
	return local_entry if local_entry else manager.player_entry


func _ready() -> void:
	layer = 5
	process_mode = Node.PROCESS_MODE_ALWAYS
	# Nome dos outros jogadores acima do carro (corridas em rede), embaixo dos painéis do HUD
	var tags: Control = NAME_TAGS.new()
	tags.set("hud", self)
	add_child(tags)
	overtake_fx = OVERTAKE_FX.new()
	overtake_fx.name = "OvertakeFx"
	overtake_fx.set("hud", self)
	add_child(overtake_fx)
	standings = Standings.new()
	standings.hud = self
	standings.position = Vector2(MARGIN, MARGIN)
	add_child(standings)
	minimap = Minimap.new()
	minimap.hud = self
	minimap.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	minimap.position = Vector2(-MARGIN - MINIMAP, MARGIN)
	minimap.size = Vector2(MINIMAP, MINIMAP)
	add_child(minimap)
	info = RaceInfo.new()
	info.hud = self
	info.set_anchors_preset(Control.PRESET_CENTER_TOP)
	info.position = Vector2(-230, 16)
	info.size = Vector2(460, 250)
	add_child(info)
	tyre_selector = TYRE_SELECTOR.new()
	tyre_selector.name = "TyreSelector"
	tyre_selector.set("hud", self)
	tyre_selector.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	tyre_selector.position = Vector2(-TYRE_SELECTOR.WIDTH * 0.5, -TYRE_SELECTOR.HEIGHT - TYRE_SELECTOR_BOTTOM)
	tyre_selector.size = Vector2(TYRE_SELECTOR.WIDTH, TYRE_SELECTOR.HEIGHT)
	add_child(tyre_selector)
	flag_panel = FlagPanel.new()
	flag_panel.hud = self
	flag_panel.position = Vector2(MARGIN, FLAG_Y)
	flag_panel.size = Vector2(LEFT_W, 86)
	add_child(flag_panel)
	vote_bar = VoteBar.new()
	vote_bar.hud = self
	vote_bar.position = Vector2(MARGIN, VOTE_Y)
	vote_bar.size = Vector2(LEFT_W, 46)
	add_child(vote_bar)
	if not secondary:
		spectator = Spectator.new()
		spectator.name = "Spectator"
		spectator.hud = self
		add_child(spectator)
		spectator.changed.connect(_on_spectator_changed)
	spectator_bar = SpectatorBar.new()
	spectator_bar.hud = self
	spectator_bar.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	spectator_bar.position = Vector2(-430, -92)
	spectator_bar.size = Vector2(860, 60)
	add_child(spectator_bar)
	# Contagem grande antes do safety car entrar (3, 2, 1, 0)
	var countdown := ScCountdown.new()
	countdown.name = "ScCountdown"
	countdown.hud = self
	add_child(countdown)
	banner = Banner.new()
	banner.hud = self
	banner.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
	banner.position = Vector2(-640, -170)
	banner.size = Vector2(640, 150)
	add_child(banner)
	# Pista no céu: aviso quando o próprio carro cai da plataforma
	if manager.track and manager.track.layout and manager.track.layout.sky:
		var fall := FallAlert.new()
		fall.hud = self
		add_child(fall)
	# Engenheiro no rádio (só no HUD do jogador principal; a tela dividida não tem; no tutorial
	# quem fala é o Gerald, montado pelo próprio tutorial)
	if not secondary and not manager.split and manager.net != RaceManager.Net.SERVER and not RaceSettings.tutorial:
		engineer = RACE_ENGINEER.new()
		engineer.name = "RaceEngineer"
		add_child(engineer)
		if not engineer.call("setup", manager, self):
			engineer.queue_free()
			engineer = null
	manager.infraction.connect(_on_infraction)
	manager.state_changed.connect(_on_state)
	manager.leader_flag.connect(_on_leader_flag)
	manager.may_leave.connect(_on_may_leave)
	manager.reward_received.connect(func(_d: Dictionary) -> void: _refresh_prize())
	_on_state(manager.state)
	_move_base_hud()


## Abre espaço no HUD do carro: ajuda vai para baixo à esquerda (H mostra/esconde) e o nome do
## carro/câmera desce para baixo do minimapa.
func _move_base_hud() -> void:
	var base := get_parent().get_node_or_null("HUD")
	if base == null:
		return
	var help := base.get_node_or_null("Help") as Control
	if help:
		help.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
		help.offset_top = -150
		help.offset_bottom = -MARGIN
		help.offset_left = MARGIN
		help.grow_vertical = Control.GROW_DIRECTION_BEGIN
		help.visible = false
	var top_right := base.get_node_or_null("TopRight") as Control
	if top_right:
		top_right.offset_top = MARGIN + MINIMAP + 8
	# Garagem (Tab) abre embaixo da classificação
	var garage := base.get_node_or_null("Garage") as Control
	if garage:
		garage.offset_left = MARGIN
		garage.offset_top = MARGIN + 250
		garage.offset_bottom = -MARGIN


func _unhandled_input(event: InputEvent) -> void:
	if event.is_echo() or secondary:
		return
	if vote_popup:
		# Votação aberta pelo controle: A aceita, B recusa (Enter e Esc no teclado)
		var pad := event as InputEventJoypadButton
		if event.is_action_pressed("ui_accept") or (pad and pad.pressed and pad.button_index == JOY_BUTTON_A):
			_answer_vote(true)
			get_viewport().set_input_as_handled()
			return
		if event.is_action_pressed("ui_cancel") or event.is_action_pressed("pause") \
				or (pad and pad.pressed and pad.button_index == JOY_BUTTON_B):
			_answer_vote(false)
			get_viewport().set_input_as_handled()
			return
	if event.is_action_pressed("toggle_help"):
		var help := get_parent().get_node_or_null("HUD/Help") as Control
		if help:
			help.visible = not help.visible
	elif event.is_action_pressed("standings_next"):
		standings.page += 1
	elif event.is_action_pressed("standings_prev"):
		standings.page = maxi(standings.page - 1, 0)
	elif pit_confirm and event.is_action_pressed("go_to_pit"):
		_close_pit_confirm(true)
	elif pit_confirm and (event.is_action_pressed("ui_cancel") or event.is_action_pressed("pause")):
		_close_pit_confirm(false)
	elif event.is_action_pressed("vote_yes") and _vote_button(event):
		pass
	elif event.is_action_pressed("pause") and manager.state != RaceManager.State.MENU:
		_toggle_pause()
	elif event.is_action_pressed("ui_cancel") and pause_menu:
		_toggle_pause()
	else:
		return
	get_viewport().set_input_as_handled()


## Select/K: pergunta antes de voltar aos boxes (solo, o jogo pausa enquanto pergunta). Apertar de
## novo confirma; B/Esc cancela.
func ask_return_to_pit() -> void:
	if pit_confirm:
		_close_pit_confirm(true)
		return
	if pause_menu or menu or (spectator and spectator.active):
		return
	var online := manager.net == RaceManager.Net.CLIENT
	get_tree().paused = not online or manager.net_paused
	var box := _panel("BOXES", "VOLTAR AOS BOXES?", LEFT_W, 0.55, true)
	pit_confirm = box.get_meta("root")
	var e := manager.player_entry
	var damage := e.car.get_node_or_null("Damage") as CarDamage if e else null
	var fix := (damage != null and damage.get_overall() < 0.97) or (manager.control != null and manager.control.is_involved(e))
	var info := Label.new()
	info.theme_type_variation = "RetroMuted"
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.custom_minimum_size = Vector2(LEFT_W - 60, 0)
	info.text = "O carro é levado agora para o seu box: a volta em andamento recomeça e há um pit stop (pneu %s%s)." % [
		CarConfig.COMPOUND_NAMES[manager.pit_compound].to_lower(), " e conserto" if fix else ""]
	if online:
		info.text += " A corrida não para enquanto você decide."
	box.add_child(info)
	var yes := _button(box, "Voltar aos boxes %s" % RaceControl.key_label("go_to_pit"), _close_pit_confirm.bind(true), true)
	_button(box, "Cancelar", _close_pit_confirm.bind(false))
	yes.grab_focus.call_deferred()


## Tecla de voto. No teclado vota sim direto (ou retira o voto). No controle (Touchpad) é o botão de
## contexto: com uma votação aberta, ou a corrida pausada, abre a votação (A aceita, B recusa);
## sem votação e com o carro quebrado, leva direto ao box, sem perguntar.
func _vote_button(event: InputEvent) -> bool:
	if not (event is InputEventJoypadButton):
		return manager.vote_hotkey()
	if pause_menu or menu or pit_confirm or (spectator and spectator.active):
		return false
	var kind := manager.vote_pending()
	if kind != "":
		_open_vote_popup(kind)
		return true
	if not manager.split and _car_broken() and manager.can_return_to_pit():
		manager.return_to_pit()
		return true
	return false


func _car_broken() -> bool:
	var e := manager.player_entry
	if e == null or not is_instance_valid(e.car):
		return false
	var damage := e.car.get_node_or_null("Damage") as CarDamage
	return (damage != null and damage.get_overall() < 0.97) or (manager.control != null and manager.control.is_involved(e))


func _open_vote_popup(kind: String) -> void:
	if vote_popup:
		return
	var box := _panel("VOTAÇÃO", str(RaceManager.VOTE_NAMES.get(kind, kind)).to_upper() + "?", LEFT_W, 0.3, true)
	vote_popup = box.get_meta("root")
	vote_popup.set_meta("kind", kind)
	var status := Label.new()
	status.theme_type_variation = "RetroMuted"
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status.custom_minimum_size = Vector2(LEFT_W - 60, 0)
	box.add_child(status)
	var keys := Label.new()
	keys.text = "[A] Aceitar        [B] Recusar"
	keys.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(keys)
	# O texto acompanha a votação; se ela acabar, o quadro fecha sozinho
	var refresh := func() -> void:
		if manager.vote_pending() != kind:
			_close_vote_popup()
			return
		var v: Dictionary = manager.vote_state
		status.text = ("%d de %d votos · faltam %d s%s" % [int(v.get("yes", 0)), int(v.get("needed", 0)),
			ceili(manager.vote_left()), " · você já votou sim" if manager.my_vote else ""]) if not v.is_empty() \
			else "A corrida está pausada. Aceitar abre a votação para retomar."
	var tick := Timer.new()
	tick.wait_time = 0.2
	tick.autostart = true
	tick.process_mode = Node.PROCESS_MODE_ALWAYS
	tick.timeout.connect(refresh)
	vote_popup.add_child(tick)
	refresh.call()


func _close_vote_popup() -> void:
	if vote_popup:
		vote_popup.queue_free()
		vote_popup = null


func _answer_vote(yes: bool) -> void:
	if vote_popup == null:
		return
	var kind := str(vote_popup.get_meta("kind"))
	_close_vote_popup()
	if yes or not manager.vote_state.is_empty():
		manager.vote(kind, yes)


func _close_pit_confirm(confirm: bool) -> void:
	if pit_confirm == null:
		return
	pit_confirm.queue_free()
	pit_confirm = null
	if pause_menu == null:
		# Sala online pausada por votação: continua pausado
		get_tree().paused = manager.net_paused
	if confirm:
		manager.return_to_pit()


## Fecha a pausa e abre a garagem do carro (pelo controle, que não tem Tab).
func _open_garage() -> void:
	_toggle_pause()
	var garage := get_parent().get_node_or_null("HUD/Garage") as Control
	if garage:
		garage.visible = true
		get_tree().paused = true
		var first := Retro.first_focusable(garage)
		if first:
			first.grab_focus.call_deferred()


func _open_settings() -> void:
	var settings := get_node_or_null("/root/Settings") as GameSettings
	if settings:
		settings.open_menu()


func _on_state(state: int) -> void:
	var show_race := state != RaceManager.State.MENU
	standings.visible = show_race and state != RaceManager.State.PRACTICE and state != RaceManager.State.QUALIFYING
	minimap.visible = show_race
	flag_panel.visible = show_race
	vote_bar.visible = show_race
	info.visible = show_race
	if secondary:
		return
	if state == RaceManager.State.MENU:
		_show_menu()
	elif menu:
		menu.queue_free()
		menu = null
	# Resultado: quem terminou, no online quando a prova acaba, e o observador (sem carro)
	var observer := manager.observer and manager.player_entry == null
	if state == RaceManager.State.FINISHED and (observer or manager.split
			or (manager.player_entry and (manager.player_entry.finished or manager.net == RaceManager.Net.CLIENT))):
		get_tree().create_timer(2.5).timeout.connect(_show_finish)


## O primeiro cruzou a linha: avisa quem ainda está correndo (e quem assiste).
func _on_leader_flag(entry: RaceEntry) -> void:
	var me := my_entry()
	if me == entry or (me and me.finished):
		return
	var who := "Você" if me == null else entry.name
	banner.push("BANDEIRADA!", "%s venceu — complete sua última volta" % who if me else "%s venceu a corrida" % entry.name, false)


## Online: os três primeiros chegaram; quem ainda corre já pode sair sem perder os créditos.
func _on_may_leave() -> void:
	var me := manager.player_entry
	if manager.net != RaceManager.Net.CLIENT or me == null or me.finished or me.retired:
		return
	banner.push("PODE SAIR DA CORRIDA", "Os 3 primeiros chegaram: saia quando quiser (Esc → Sair da corrida) e receba os créditos da corrida", false)


func _on_infraction(entry: RaceEntry, title: String, detail: String, is_penalty: bool) -> void:
	# (tela dividida: cada jogador só vê os avisos dele)
	if entry.is_player and (not manager.split or entry == my_entry()):
		banner.push(title, detail, is_penalty)


# ---------------------------------------------------------------------------
# Painéis modais (céu synthwave + cartão com cantoneiras)
# ---------------------------------------------------------------------------
## `left`: o quadro fica à esquerda, embaixo da classificação, sem escurecer a tela (votação e
## boxes durante a corrida: o meio da tela é a visão do piloto).
func _panel(kicker: String, title: String, width: float, backdrop_alpha := 0.86, left := false) -> VBoxContainer:
	var root: Control
	var holder := VBoxContainer.new()
	holder.add_theme_constant_override("separation", -12)
	if left:
		root = Control.new()
		root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		root.mouse_filter = Control.MOUSE_FILTER_IGNORE
		root.theme = Retro.theme()
		var spot := MarginContainer.new()
		spot.position = Vector2(MARGIN, FLAG_Y)
		spot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		root.add_child(spot)
		spot.add_child(holder)
	else:
		root = Retro.backdrop(backdrop_alpha)
		root.theme = Retro.theme()
		var center := CenterContainer.new()
		center.set_anchors_preset(Control.PRESET_FULL_RECT)
		root.add_child(center)
		center.add_child(holder)
	var tag := Retro.tag_label(kicker, 13)
	tag.z_index = 1
	var tag_row := MarginContainer.new()
	tag_row.add_theme_constant_override("margin_left", 22)
	tag_row.add_child(tag)
	holder.add_child(tag_row)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", Retro.panel_style(30.0, 0.94))
	panel.custom_minimum_size = Vector2(width, 0)
	holder.add_child(panel)
	Retro.add_corners(panel)
	# Com o controle: as dicas de botão embaixo do painel
	var hint_row := MarginContainer.new()
	hint_row.add_theme_constant_override("margin_top", 22)
	hint_row.add_theme_constant_override("margin_left", 8)
	hint_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hint_row.add_child(PAD.bar([[PAD.DPAD, "Navegar"], [JOY_BUTTON_A, "Selecionar"], [JOY_BUTTON_B, "Voltar"]]))
	holder.add_child(hint_row)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	panel.add_child(box)
	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, 4)
	box.add_child(spacer)
	var label := Label.new()
	label.text = title
	label.theme_type_variation = "RetroTitle"
	box.add_child(label)
	add_child(root)
	box.set_meta("root", root)
	return box


func _option(box: VBoxContainer, label_text: String, items: Array, selected: int, on_select: Callable) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	var label := Label.new()
	label.text = label_text.to_upper()
	label.theme_type_variation = "RetroKicker"
	label.custom_minimum_size = Vector2(220, 0)
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(label)
	var option := OptionButton.new()
	option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for item in items:
		option.add_item(item)
	option.selected = selected
	option.item_selected.connect(on_select)
	row.add_child(option)
	box.add_child(row)


## Caixa de marcar na mesma linha da última opção adicionada.
func _row_check(box: VBoxContainer, text: String, value: bool, on_toggle: Callable) -> void:
	var row: Control = box.get_child(box.get_child_count() - 1)
	var cb := CheckBox.new()
	cb.text = text
	cb.button_pressed = value
	cb.toggled.connect(on_toggle)
	row.add_child(cb)


func _button(box: Container, text: String, on_press: Callable, primary := false) -> Button:
	var b := Button.new()
	b.text = text.to_upper() if primary else text
	b.custom_minimum_size = Vector2(0, 46)
	if primary:
		b.theme_type_variation = "PrimaryButton"
	b.pressed.connect(on_press)
	box.add_child(b)
	return b


func _show_menu() -> void:
	if menu:
		return
	var box := _panel("SPEEDORU", _track_name(), 600, 0.88)
	menu = box.get_meta("root")
	var sub := Label.new()
	sub.text = "Escolha o modo de jogo"
	sub.theme_type_variation = "RetroMuted"
	box.add_child(sub)
	_option(box, "Modo", ["Corrida (pit obrigatório)", "Treino livre"], RaceSettings.mode,
		func(i: int) -> void: RaceSettings.mode = i as RaceSettings.Mode)
	var lap_options := [3, 5, 10, 15, 20]
	_option(box, "Voltas", lap_options.map(func(v): return str(v)), lap_options.find(RaceSettings.laps),
		func(i: int) -> void: RaceSettings.laps = lap_options[i])
	var opp := [3, 5, 9, 13]
	_option(box, "Adversários", opp.map(func(v): return str(v)), maxi(opp.find(RaceSettings.opponents), 0),
		func(i: int) -> void: RaceSettings.opponents = opp[i])
	_option(box, "Dificuldade dos bots", ["Fácil", "Médio", "Difícil", "Mista"], RaceSettings.difficulty,
		func(i: int) -> void: RaceSettings.difficulty = i)
	_option(box, "Largada", ["Pole position", "Meio do grid", "Última fila"], RaceSettings.grid,
		func(i: int) -> void: RaceSettings.grid = i as RaceSettings.Grid)
	_option(box, "DRS", ["Livre", "Só a até 1 s do carro da frente"], RaceSettings.drs_rule,
		func(i: int) -> void: RaceSettings.drs_rule = i)
	_row_check(box, "Colisões no box", RaceSettings.pit_collisions, func(on: bool) -> void: RaceSettings.pit_collisions = on)
	_row_check(box, "Volta de aquecimento (aquece os pneus antes da largada)", RaceSettings.formation_lap,
		func(on: bool) -> void: RaceSettings.formation_lap = on)
	_option(box, "Classificatória", RaceSettings.QUALI_LAP_NAMES, RaceSettings.quali_laps,
		func(i: int) -> void: RaceSettings.quali_laps = i)
	_row_check(box, "Colisão", RaceSettings.quali_collisions, func(on: bool) -> void: RaceSettings.quali_collisions = on)
	_option(box, "Tempo da classif.", RaceSettings.QUALI_TIME_NAMES, RaceSettings.quali_time,
		func(i: int) -> void: RaceSettings.quali_time = i)
	_row_check(box, "Infração anula a volta", RaceSettings.quali_strict, func(on: bool) -> void: RaceSettings.quali_strict = on)
	_option(box, "Horário", Array(DaylightPresets.TIME_NAMES), RaceSettings.time_of_day,
		func(i: int) -> void: RaceSettings.time_of_day = i)
	_option(box, "Ambiente", Array(DaylightPresets.BIOME_NAMES), RaceSettings.biome,
		func(i: int) -> void: RaceSettings.biome = i)
	if manager.rain_allowed():
		_option(box, "Clima", Array(RaceManager.Weather.NAMES), RaceSettings.weather,
			func(i: int) -> void: RaceSettings.weather = i)
	var rules := Label.new()
	rules.text = "Regras: limites de pista (3 avisos, depois +5 s), cortar a pista +5 s, colisão +5/+10 s,\nlargada queimada +10 s, mais de 80 km/h nos boxes +5 s, sem pit stop = desclassificado.\nBoxes: entre logo depois da Parabolica, pare na sua vaga; 1/2/3 escolhem o pneu."
	rules.theme_type_variation = "RetroMuted"
	rules.add_theme_font_size_override("font_size", 13)
	box.add_child(rules)
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 12)
	box.add_child(buttons)
	var start := _button(buttons, "Iniciar", func() -> void: manager._start(), true)
	start.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var cfg := _button(buttons, "Configurações", _open_settings)
	cfg.custom_minimum_size.x = 190


## A corrida acabou para este jogador. Num torneio: a tela única (resultado no estilo do placar,
## detalhes em outra aba e todos os botões; scripts/ui/tournament_screen.gd) — quem só assiste a
## recebe do Net quando o placar chega. Fora de torneio: o pódio e depois a tabela de resultado.
func _show_finish() -> void:
	if manager.tournament_info().is_empty():
		_show_podium()
	elif not (manager.observer and manager.player_entry == null):
		_show_tournament_result()


## Torneio: abre a tela única por cima da corrida, esperando o placar do servidor.
func _show_tournament_result() -> void:
	var root := get_tree().root
	if root.get_node_or_null("TournamentScreen"):
		return
	var net := get_node_or_null("/root/Net")
	var account: Variant = net.get("account") if net else null
	var screen: CanvasLayer = TOURNAMENT_SCREEN.new()
	screen.name = "TournamentScreen"
	screen.set("manager", manager)
	screen.set("hud", self)
	screen.set("my_id", str((account as Dictionary).get("id", "")) if account is Dictionary else "")
	root.add_child(screen)


## Motores a 10% nas telas de resultado (devolvidos em "Continuar dirigindo", "Assistir" e ao sair).
func _duck_engines(on: bool) -> void:
	var settings := get_node_or_null("/root/Settings") as GameSettings
	if settings:
		settings.set_engine_duck(RESULT_ENGINE if on else 1.0)


func _exit_tree() -> void:
	var settings := get_node_or_null("/root/Settings") as GameSettings
	if settings:
		settings.set_engine_duck(1.0, 0.0)


## Ainda há alguém correndo e dá para abrir o modo espectador? (botão "Assistir")
func can_watch_others() -> bool:
	return spectator != null and not spectator.active and manager.others_racing() and spectator.can_enter()


## "Assistir": mostra os carros que ainda não terminaram (modo espectador, seguindo o primeiro
## deles). `on_return` é chamado quando o jogador sai do modo (F6).
func watch_others(on_return: Callable) -> void:
	if not can_watch_others():
		on_return.call()
		return
	spectator.enter()
	if not spectator.active:
		on_return.call()
		return
	for k in manager.entries.size():
		var e: RaceEntry = manager.entries[k]
		if e != manager.player_entry and not e.finished and not e.retired:
			spectator.follow = k
			break
	_watch_return = on_return
	banner.push("ASSISTINDO", "←/→ troca de carro · F6 volta ao resultado", false)


func _on_spectator_changed() -> void:
	if spectator.active or not _watch_return.is_valid():
		return
	var back := _watch_return
	_watch_return = Callable()
	back.call()


## Fora de torneio: "Assistir" a partir do pódio ou do resultado; ao sair, o resultado volta.
func _watch_from_results() -> void:
	if is_instance_valid(results):
		results.visible = false
	_duck_engines(false)
	watch_others(func() -> void:
		_duck_engines(true)
		if is_instance_valid(results):
			results.visible = true
		else:
			_show_results())


## Pódio pedido por outra tela (a do torneio): `after` é chamado quando ele fecha.
func open_podium(after: Callable) -> void:
	if is_instance_valid(_podium):
		return
	_show_podium(after)
	if not is_instance_valid(_podium):
		after.call()


## Tela de vitória: os três primeiros no pódio; ao fechar, a tabela de resultado (ou `after`).
func _show_podium(after := Callable()) -> void:
	if (results and not after.is_valid()) or is_instance_valid(_podium):
		return
	var top: Array[RaceEntry] = []
	for e in manager.final_classification():
		if top.size() < 3 and not e.disqualified and not e.retired:
			top.append(e)
	if top.is_empty():
		if not after.is_valid():
			_show_results()
		return
	_podium = PodiumScreen.new()
	_podium.entries = top
	_podium.manager = manager
	if after.is_valid():
		_podium.closed.connect(after)
	else:
		_duck_engines(true)
		_podium.can_watch = can_watch_others()
		_podium.watch.connect(_watch_from_results)
		_podium.closed.connect(func() -> void:
			if is_instance_valid(results):
				results.visible = true
			else:
				_show_results())
	get_tree().root.add_child(_podium)


## Detalhes do resultado para a tela do torneio (aba DETALHES): a tabela completa, as penalidades
## e o prêmio da corrida (com a roleta do vencedor).
func fill_result_details(body: VBoxContainer) -> void:
	var rows := _result_grid(body)
	_penalty_breakdown(body, rows)
	_prize = VBoxContainer.new()
	_prize.add_theme_constant_override("separation", 4)
	body.add_child(_prize)
	_refresh_prize()


func _show_results() -> void:
	if results:
		return
	_duck_engines(true)
	var box := _panel("BANDEIRA QUADRICULADA", "RESULTADO", 800)
	results = box.get_meta("root")
	# Classificação e penalidades rolam numa área do tamanho que cabe na tela; o prêmio e os botões
	# ficam sempre visíveis embaixo (com muitas penalidades a lista passava da borda)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(scroll)
	var body := VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 12)
	scroll.add_child(body)
	var rows := _result_grid(body)
	_penalty_breakdown(body, rows)
	# Altura da área: o conteúdo inteiro, ou o que sobra da tela (título, prêmio e botões fora dela).
	# As linhas com quebra de texto só sabem a altura depois de saber a largura: confere no quadro seguinte
	var fit := func() -> void:
		if not is_instance_valid(scroll):
			return
		var room := maxf(get_viewport().get_visible_rect().size.y - 300.0, 120.0)
		scroll.custom_minimum_size = Vector2(0, clampf(body.get_combined_minimum_size().y, 60.0, room))
	fit.call()
	get_tree().process_frame.connect(fit, CONNECT_ONE_SHOT)
	_prize = VBoxContainer.new()
	_prize.add_theme_constant_override("separation", 4)
	box.add_child(_prize)
	_refresh_prize()
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 16)
	box.add_child(buttons)
	if manager.net == RaceManager.Net.CLIENT:
		_button(buttons, "Voltar à sala", func() -> void: manager.restart(false), true)
	else:
		_button(buttons, "Correr de novo", func() -> void: manager.restart(true), true)
		_button(buttons, "Menu", func() -> void: manager.restart(false))
	_button(buttons, "Pódio", func() -> void:
		results.visible = false
		_show_podium_again())
	if can_watch_others():
		_button(buttons, "Assistir", _watch_from_results).name = "Watch"
	_button(buttons, "Continuar dirigindo", func() -> void:
		_duck_engines(false)
		results.queue_free()
		results = null)


## A tabela do resultado (posição, piloto, voltas, tempo, penalidade e melhor volta) dentro de
## `body`. Devolve a classificação usada.
func _result_grid(body: VBoxContainer) -> Array[RaceEntry]:
	var grid := GridContainer.new()
	grid.columns = 6
	grid.add_theme_constant_override("h_separation", 24)
	grid.add_theme_constant_override("v_separation", 6)
	body.add_child(grid)
	for h in ["POS", "PILOTO", "VOLTAS", "TEMPO", "PENAL.", "MELHOR VOLTA"]:
		var l := Label.new()
		l.text = h
		l.theme_type_variation = "RetroKicker"
		grid.add_child(l)
	var rows := manager.final_classification()
	var winner_time := 0.0
	var winner_laps := 0
	for k in rows.size():
		var e: RaceEntry = rows[k]
		if k == 0 and e.finished and not e.disqualified:
			winner_time = e.total_time()
			winner_laps = e.laps_completed()
		var gap := "em pista"
		if e.finished and e.laps_completed() < winner_laps:
			var down := winner_laps - e.laps_completed()
			gap = "+%d volta%s" % [down, "s" if down > 1 else ""]
		elif e.finished:
			gap = "+%.3f" % (e.total_time() - winner_time)
		var cells := [
			"DSQ" if e.disqualified else ("DNF" if e.retired else str(k + 1)),
			("► " if e.is_player else "") + e.name,
			str(e.laps_completed()),
			"Desclassificado" if e.disqualified else "Abandonou" if e.retired else (RaceManager.format_time(e.total_time()) if k == 0 or winner_time <= 0.0
				else gap),
			("+%ds" % roundi(e.penalty_seconds)) if e.penalty_seconds > 0.0 else "-",
			RaceManager.format_time(e.best_lap) + (" ⏱" if e == manager.fastest_entry else ""),
		]
		for c in cells.size():
			var l := Label.new()
			l.text = cells[c]
			if c == 0:
				l.add_theme_font_override("font", Retro.display(800))
			if e.is_player:
				l.add_theme_color_override("font_color", Retro.c("accent_2"))
			if e.disqualified or e.retired:
				l.add_theme_color_override("font_color", Retro.c("muted"))
			if c == 4 and e.penalty_seconds > 0.0:
				l.add_theme_color_override("font_color", Retro.c("bad"))
			if c == 5 and e == manager.fastest_entry:
				l.add_theme_color_override("font_color", Retro.FASTEST)
			grid.add_child(l)
	return rows


func _show_podium_again() -> void:
	var keep := results
	results = null
	_show_podium()
	results = keep


## Prêmio da corrida na tela final: créditos (online chegam depois que a sala fecha: "Calculando
## prêmio…" até lá), missões e conquistas completas, prêmio da semana e, para quem venceu online, o
## botão da roleta do vencedor.
func _refresh_prize() -> void:
	if not is_instance_valid(_prize):
		return
	for c in _prize.get_children():
		c.queue_free()
	var profile := get_node_or_null("/root/Profile") as PlayerProfile
	var from_server := manager.net == RaceManager.Net.CLIENT or (profile and profile.mode == "remote")
	if manager.player_reward > 0:
		var reward := Label.new()
		reward.text = "+%s %s" % [PlayerProfile.format_credits(manager.player_reward), ShopCatalog.CURRENCY]
		reward.add_theme_font_override("font", Retro.display(800))
		reward.add_theme_font_size_override("font_size", 22)
		reward.add_theme_color_override("font_color", Retro.c("good"))
		_prize.add_child(reward)
	elif manager.player_reward < 0 and from_server and manager.player_entry:
		var wait := Label.new()
		wait.text = "Calculando prêmio…"
		wait.theme_type_variation = "RetroMuted"
		_prize.add_child(wait)
	elif not from_server and manager.net == RaceManager.Net.OFF and manager.player_entry:
		_prize_line("Créditos só jogando conectado ao servidor", Retro.c("muted"))
	var ex := manager.player_reward_extras
	# Comportamento (corridas online): quanto mudou nesta corrida e por quê
	var beh: Dictionary = ex.get("behavior", {}) if ex.get("behavior") is Dictionary else {}
	if not beh.is_empty():
		var change := int(beh.get("delta", 0))
		var faults := int(beh.get("faults", 0))
		var why := ("%d colis%s por sua culpa" % [faults, "ão" if faults == 1 else "ões"]) if faults > 0 else (
			"corrida limpa" if change > 0 else "sem mudança")
		_prize_line("COMPORTAMENTO  %d → %d  (%s%s)" % [int(beh.get("before", 0)), int(beh.get("after", 0)),
			("%+d · " % change) if change != 0 else "", why],
			Retro.c("bad") if change < 0 else (Retro.c("good") if change > 0 else Retro.c("text_2")))
	for m: Dictionary in ex.get("missions", []):
		_prize_line("MISSÃO  %s · +%s" % [m.get("text", ""), PlayerProfile.format_credits(int(m.get("credits", 0)))], Retro.c("accent_2"))
	var week: Dictionary = ex.get("week", {}) if ex.get("week") is Dictionary else {}
	if not week.is_empty():
		var item := str(week.get("item", ""))
		_prize_line("SEMANA COMPLETA!  +%s%s" % [PlayerProfile.format_credits(int(week.get("credits", 0))),
			(" · " + str(ShopCatalog.item(item).get("name", ""))) if item != "" else ""], ShopCatalog.RARITY_COLORS[4])
	for a: Dictionary in ex.get("achievements", []):
		var item := str(a.get("item", ""))
		_prize_line("CONQUISTA  %s · +%s%s" % [a.get("name", ""), PlayerProfile.format_credits(int(a.get("credits", 0))),
			(" · " + str(ShopCatalog.item(item).get("name", ""))) if item != "" else ""], Retro.c("warn"))
	if bool(ex.get("spin", false)) and not _wheel_used:
		var b := Button.new()
		b.text = "GIRAR A ROLETA DO VENCEDOR"
		b.theme_type_variation = "PrimaryButton"
		b.custom_minimum_size = Vector2(320, 44)
		b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		b.pressed.connect(_open_wheel)
		_prize.add_child(b)
		b.grab_focus.call_deferred()


func _prize_line(text: String, color: Color) -> void:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", 14)
	l.add_theme_color_override("font_color", color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_prize.add_child(l)


func _open_wheel() -> void:
	if _wheel_used:
		return
	_wheel_used = true
	var wheel := PrizeWheel.new()
	get_tree().root.add_child(wheel)
	wheel.closed.connect(_refresh_prize)


## Detalhe das penalidades dos jogadores (você no solo; todos os humanos online).
func _penalty_breakdown(box: VBoxContainer, rows: Array[RaceEntry]) -> void:
	var title := Label.new()
	title.text = "PENALIDADES"
	title.theme_type_variation = "RetroKicker"
	box.add_child(title)
	var any := false
	for e in rows:
		if not (e.is_player or e.is_human):
			continue
		any = true
		var head := Label.new()
		var who := "Você" if e.is_player and not manager.split else e.name
		head.text = "%s — %s" % [who, ("+%d s no total" % roundi(e.penalty_seconds)) if e.penalty_seconds > 0.0 else "sem penalidades"]
		head.add_theme_color_override("font_color", Retro.c("accent_2") if e.is_player else Retro.c("text"))
		head.add_theme_font_size_override("font_size", 14)
		box.add_child(head)
		for item in e.penalty_log:
			var l := Label.new()
			l.text = "    · %s  +%d s — %s (volta %d)" % [item[0], roundi(float(item[1])), item[2], int(item[3])]
			l.add_theme_color_override("font_color", Retro.c("bad"))
			l.add_theme_font_size_override("font_size", 12)
			l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			box.add_child(l)
	if not any:
		title.queue_free()


func _toggle_pause() -> void:
	if pause_menu:
		pause_menu.queue_free()
		pause_menu = null
		# Sala online pausada por votação: continua pausado
		get_tree().paused = manager.net_paused
		return
	var online := manager.net == RaceManager.Net.CLIENT
	# Corrida em rede não pausa: o servidor segue correndo (o carro fica sem comandos), a não ser que a
	# sala esteja pausada por votação
	get_tree().paused = not online or manager.net_paused
	var box := _panel("SPEEDORU", "CORRIDA ONLINE" if online else ("TUTORIAL" if manager.tutorial else "PAUSA"), 440, 0.7)
	pause_menu = box.get_meta("root")
	_button(box, "Continuar", _toggle_pause, true)
	if manager.tutorial:
		# Tutorial: pular a etapa (quem já sabe), recomeçar do zero ou sair
		var tut: Node = manager.tutorial
		var skip := _button(box, "Pular esta etapa", func() -> void:
			_toggle_pause()
			tut.call("skip_step"))
		skip.disabled = not bool(tut.call("can_skip"))
		_button(box, "Configurações", _open_settings)
		_button(box, "Recomeçar o tutorial", func() -> void: manager.restart(true))
		_button(box, "Sair do tutorial", func() -> void: manager.restart(false))
		return
	# Desistir: depois que o primeiro recebeu a bandeirada, quem ainda corre pode parar aqui
	var quitters: Array[RaceEntry] = []
	for e in manager.entries:
		if (e == manager.player_entry or (not online and e.is_player)) and manager.can_give_up(e):
			quitters.append(e)
	if not quitters.is_empty():
		_button(box, "Desistir da corrida", func() -> void:
			_toggle_pause()
			for e in quitters:
				manager.give_up(e))
		var give_note := Label.new()
		give_note.theme_type_variation = "RetroMuted"
		give_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		give_note.custom_minimum_size = Vector2(380, 0)
		give_note.text = "O primeiro já recebeu a bandeirada: desistindo agora você termina com as voltas que completou, sem fechar a última."
		box.add_child(give_note)
	if spectator.can_enter() or spectator.active:
		_button(box, "Sair do modo espectador (F6)" if spectator.active else "Modo espectador (F6)", func() -> void:
			_toggle_pause()
			spectator.toggle())
	if online:
		_button(box, "Configurações", _open_settings)
		if manager.state != RaceManager.State.FINISHED:
			# Votações (maioria dos jogadores na corrida): pausar/retomar e recomeçar
			var v := manager.vote_state
			var open_kind := str(v.get("kind", "")) if manager.vote_left() > 0.0 else ""
			var items := [["restart", "recomeçar a corrida"]]
			items.push_front(["resume", "retomar a corrida"] if manager.net_paused else ["pause", "pausar a corrida"])
			for item in items:
				var kind: String = item[0]
				var mine := open_kind == kind and manager.my_vote
				var b := _button(box, ("Retirar voto para " if mine else "Votar para ") + item[1], func() -> void:
					manager.vote(kind, not mine)
					_toggle_pause())
				b.disabled = open_kind != "" and open_kind != kind
			var status := Label.new()
			status.theme_type_variation = "RetroMuted"
			status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			status.text = ("Votação aberta (%s): %d/%d votos · %d s · %s vota sim sem abrir o menu" % [
				str(RaceManager.VOTE_NAMES.get(open_kind, "")).to_lower(), v["yes"], v["needed"], ceili(manager.vote_left()),
				RaceControl.key_label("vote_yes")]) if open_kind != "" else \
				"Recomeçar descarta a corrida (sem resultado nem prêmio); a pausa dura até 3 min. %s vota sim nas votações abertas." \
				% RaceControl.key_label("vote_yes")
			box.add_child(status)
		var me := manager.player_entry
		if manager.podium_done and me and not me.finished and not me.retired and manager.state != RaceManager.State.FINISHED:
			var leave_note := Label.new()
			leave_note.theme_type_variation = "RetroMuted"
			leave_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			leave_note.add_theme_color_override("font_color", Retro.c("good"))
			leave_note.text = "Os 3 primeiros já chegaram: saindo agora você recebe os créditos das voltas que completou (sem a metade do abandono)."
			box.add_child(leave_note)
		_button(box, "Sair da corrida", func() -> void: manager.restart(false))
		return
	if manager.state == RaceManager.State.PRACTICE:
		_button(box, "Garagem (Tab)", _open_garage)
	_button(box, "Configurações", _open_settings)
	_button(box, "Reiniciar", func() -> void: manager.restart(true))
	_button(box, "Menu principal", func() -> void: manager.restart(false))


## Relógio roxo (volta mais rápida), com halo.
static func draw_stopwatch(ci: CanvasItem, c: Vector2) -> void:
	ci.draw_circle(c, 12, Color(Retro.FASTEST, 0.22))
	ci.draw_circle(c, 9, Retro.FASTEST)
	ci.draw_circle(c, 6.5, Color(0.12, 0.04, 0.2))
	ci.draw_rect(Rect2(c.x - 2, c.y - 13, 4, 4), Retro.FASTEST)
	ci.draw_line(c, c + Vector2(0, -5), Color.WHITE, 2.0)
	ci.draw_line(c, c + Vector2(3.5, 1.5), Color.WHITE, 2.0)


# ---------------------------------------------------------------------------
# Classificação (superior esquerdo), páginas de 5
# ---------------------------------------------------------------------------
class Standings extends Control:
	var hud: RaceModeHud
	var page := 0
	const W := 340.0
	const ROW := 36.0
	## O que a tabela mostrou no último desenho: só redesenha (cartão com retícula, textos) quando
	## isso muda — posições, intervalos, pneus, box, página.
	var _shown: Array = []

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		size = Vector2(W, 240)
		Retro.events.changed.connect(queue_redraw)

	func _process(_d: float) -> void:
		var now := _signature()
		if now != _shown:
			_shown = now
			queue_redraw()

	## Linhas da página atual (o jogador entra na última se não estiver nela) e o total de páginas.
	func _rows() -> Array[RaceEntry]:
		var m := hud.manager
		var entries := m.entries
		var rows: Array[RaceEntry] = []
		if entries.is_empty():
			return rows
		var pages := maxi(ceili(float(entries.size()) / PAGE_SIZE), 1)
		page = clampi(page, 0, pages - 1)
		var first := page * PAGE_SIZE
		for k in range(first, mini(first + PAGE_SIZE, entries.size())):
			rows.append(entries[k])
		var player := hud.my_entry()
		if player and not rows.has(player):
			rows[rows.size() - 1] = player
		return rows

	func _signature() -> Array:
		var m := hud.manager
		var player := hud.my_entry()
		var sig: Array = [page, m.entries.size(), player.current_lap() if player else 1, m.laps]
		for e in _rows():
			sig.append_array([e.position, e.code, e.color, e.car.config.tyre_compound if e.car and e.car.config else 1,
				e == m.fastest_entry, e.in_pit, roundi(e.penalty_seconds), e.disqualified, e.retired,
				"" if e.disqualified or e.retired else m.interval_text(e), e == player])
		return sig

	func _draw() -> void:
		var m := hud.manager
		var entries := m.entries
		if entries.is_empty():
			return
		var disp := Retro.display(800)
		var body := Retro.body(600)
		var pages := maxi(ceili(float(entries.size()) / PAGE_SIZE), 1)
		var rows := _rows()
		var player := hud.my_entry()
		var top := 12.0
		var panel := Rect2(0, top, W, rows.size() * ROW + 34)
		Retro.draw_panel(self, panel, 0.42, false)
		Retro.draw_corners(self, panel.grow(1.0))
		# Cabeçalho: etiqueta da volta + página
		var lap := clampi(player.current_lap() if player else 1, 1, m.laps)
		Retro.draw_tag(self, Vector2(14, 0), "VOLTA %d/%d" % [lap, m.laps], 13, 24.0)
		Retro.draw_label(self, Retro.display(600), Vector2(0, top + 26), "PÁG %d/%d · PgUp/PgDn" % [page + 1, pages],
			HORIZONTAL_ALIGNMENT_RIGHT, W - 14, 10, Retro.c("muted"))
		var y := top + 30.0
		for e in rows:
			var me := e == player
			var row := Rect2(8, y, W - 16, ROW - 4)
			if me:
				draw_rect(row, Color(Retro.c("accent"), 0.16))
				draw_rect(Rect2(row.position, Vector2(3, row.size.y)).grow(2.0), Color(Retro.c("accent"), 0.3))
				draw_rect(Rect2(row.position, Vector2(3, row.size.y)), Retro.c("accent"))
			else:
				draw_line(Vector2(row.position.x, row.end.y + 2), Vector2(row.end.x, row.end.y + 2), Retro.line(1), 1.0)
			# Posição: pódio aceso, demais com borda
			var pos_box := Rect2(row.position.x + 10, y + 4, 30, row.size.y - 8)
			if e.position <= 3:
				draw_rect(pos_box, Retro.c("text") if e.position > 1 else Retro.c("accent"))
			else:
				draw_rect(pos_box, Retro.line(3), false, 1.0)
			draw_string(disp, Vector2(pos_box.position.x, y + 22), str(e.position), HORIZONTAL_ALIGNMENT_CENTER,
				pos_box.size.x, 15, Retro.c("on_accent") if e.position <= 3 else Retro.c("text"))
			# Equipe e sigla
			var team := Retro.ctx(e.color)
			draw_rect(Rect2(row.position.x + 48, y + 6, 4, row.size.y - 12), team)
			draw_string(disp, Vector2(row.position.x + 60, y + 22), e.code, HORIZONTAL_ALIGNMENT_LEFT, -1, 15,
				Retro.c("accent_2") if me else Retro.c("text"))
			# Pneu (composto) e marcadores
			var x := row.position.x + 118.0
			var compound: int = e.car.config.tyre_compound if e.car and e.car.config else 1
			draw_circle(Vector2(x + 8, y + 16), 8, Retro.ctx(CarConfig.COMPOUND_COLORS[compound]))
			draw_circle(Vector2(x + 8, y + 16), 3.6, Retro.c("surface"))
			x += 24.0
			if e == m.fastest_entry:
				RaceModeHud.draw_stopwatch(self, Vector2(x + 9, y + 17))
				x += 24.0
			if e.in_pit:
				draw_string(Retro.display(800), Vector2(x, y + 21), "BOX", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Retro.c("warn"))
				x += 34.0
			if e.penalty_seconds > 0.0:
				draw_string(Retro.display(700), Vector2(x, y + 21), "+%ds" % roundi(e.penalty_seconds), HORIZONTAL_ALIGNMENT_LEFT,
					-1, 11, Retro.c("bad"))
			var gap := "DSQ" if e.disqualified else ("ABANDONOU" if e.retired else m.interval_text(e))
			draw_string(body, Vector2(row.position.x, y + 22), gap, HORIZONTAL_ALIGNMENT_RIGHT, row.size.x - 10, 14,
				Retro.c("bad") if e.disqualified else (Retro.c("muted") if e.retired else Retro.c("text_2")))
			y += ROW


# ---------------------------------------------------------------------------
# Minimapa (superior direito)
# ---------------------------------------------------------------------------
class Minimap extends Control:
	var hud: RaceModeHud
	var _poly := PackedVector2Array()
	var _pit := PackedVector2Array()
	var _xform := Transform2D.IDENTITY
	## O traçado (fixo) é desenhado aqui e só muda na montagem, no tema ou no tamanho; os carros e o
	## safety car ficam numa camada redesenhada todo quadro e os nomes numa por cima (a mesma ordem de
	## antes). Antes o traçado inteiro (~700 pontos, três linhas suavizadas) era refeito todo quadro.
	var _dots: Layer
	var _labels: Layer
	var _name := ""
	var _km := ""

	## Camada de desenho que chama uma função do Minimap.
	class Layer extends Control:
		var drawer: Callable

		func _draw() -> void:
			drawer.call(self)

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		for k in 2:
			var layer := Layer.new()
			layer.drawer = _draw_dots if k == 0 else _draw_labels
			layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
			layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			add_child(layer)
			if k == 0:
				_dots = layer
			else:
				_labels = layer
		Retro.events.changed.connect(_redraw_static)
		resized.connect(_redraw_static)

	func _redraw_static() -> void:
		queue_redraw()
		_labels.queue_redraw()

	func _process(_d: float) -> void:
		if _poly.is_empty() and hud.manager.track and hud.manager.track.is_built:
			_build()
			_redraw_static()
		_dots.queue_redraw()

	func _build() -> void:
		var track := hud.manager.track
		var p := track.path
		var r := p.bounds()
		var scale := minf((size.x - 40.0) / r.size.x, (size.y - 50.0) / r.size.y)
		var offset := size * 0.5 - r.get_center() * scale + Vector2(0, -6)
		_xform = Transform2D(Vector2(scale, 0), Vector2(0, scale), offset)
		for i in range(0, p.size(), 4):
			_poly.append(_xform * Vector2(p.points[i].x, p.points[i].z))
		_poly.append(_poly[0])
		var lay := track.layout
		if lay.has_pit:
			for idx in track.span_indices(lay.pit_entry_s, lay.pit_exit_s, 4):
				if track.pit_width[idx] > 2.0:
					var pt := track.edge_point(idx, lay.pit_side, RaceTrack.PIT_WALL_STRIP + 6.0)
					_pit.append(_xform * Vector2(pt.x, pt.z))
		_name = lay.display_name.to_upper()
		_km = ("%.2f km" % (p.length / 1000.0)).replace(".", ",")

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		draw_rect(r, Color(Retro.c("bg"), 0.3))
		Retro.draw_corners(self, r.grow(1.0), Color(Retro.c("accent"), 0.6), 10.0, 2.0)
		if _poly.size() < 2:
			return
		var accent := Retro.c("accent")
		# Traçado em neon: halo largo + linha clara
		draw_polyline(_poly, Color(accent, 0.18), 10.0, true)
		draw_polyline(_poly, Color(accent, 0.45), 5.0, true)
		draw_polyline(_poly, Retro.c("text"), 2.0, true)
		if _pit.size() > 1:
			draw_polyline(_pit, Color(Retro.c("warn"), 0.75), 1.5, true)
		var track := hud.manager.track
		var start := track.path.position_at(0.0)
		var s2 := _xform * Vector2(start.x, start.z)
		var t := track.path.tangent_at(0.0)
		var n := Vector2(-t.z, t.x) * 9.0
		draw_line(s2 - n, s2 + n, Retro.c("bad"), 3.0)

	## Safety car e carros (todo quadro).
	func _draw_dots(ci: CanvasItem) -> void:
		if _poly.size() < 2:
			return
		var control := hud.manager.control
		if control and control.safety_car:
			var sc := control.safety_car.global_position
			var sp := _xform * Vector2(sc.x, sc.z)
			ci.draw_rect(Rect2(sp - Vector2(6, 6), Vector2(12, 12)), Color("ffb000"))
			ci.draw_string(Retro.display(800), sp + Vector2(8, 4), "SC", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color("ffb000"))
		var player := hud.my_entry()
		var bg := Color(Retro.c("bg"), 0.85)
		for e: RaceEntry in hud.manager.entries:
			if e == player or e.car == null or e.retired:
				continue
			var pos := _xform * Vector2(e.car.global_position.x, e.car.global_position.z)
			ci.draw_circle(pos, 6.0, bg)
			ci.draw_circle(pos, 4.5, Retro.ctx(e.color))
		if player:
			var pos := _xform * Vector2(player.car.global_position.x, player.car.global_position.z)
			var pulse := 0.5 + 0.5 * sin(Time.get_ticks_msec() / 1000.0 * 5.0)
			ci.draw_circle(pos, 12.0 + pulse * 3.0, Color(Retro.c("accent_2"), 0.18))
			ci.draw_circle(pos, 8.0, Retro.c("bg"))
			ci.draw_circle(pos, 6.0, Retro.c("accent_2"))

	## Nome da pista e comprimento (por cima dos carros).
	func _draw_labels(ci: CanvasItem) -> void:
		if _poly.size() < 2:
			return
		Retro.draw_label(ci, Retro.display(800), Vector2(14, size.y - 14), _name, HORIZONTAL_ALIGNMENT_LEFT, -1, 12,
			Retro.c("accent_2"))
		Retro.draw_label(ci, Retro.body(500), Vector2(0, size.y - 14), _km, HORIZONTAL_ALIGNMENT_RIGHT, size.x - 14, 12,
			Retro.c("muted"))


# ---------------------------------------------------------------------------
# Banner de infrações (lateral direita)
# ---------------------------------------------------------------------------
## Avisa no banner quando o carro seguido pela câmera começa a cair (a câmera de corrida detecta a
## queda sozinha, então vale também online).
class FallAlert extends Node:
	var hud: RaceModeHud
	var _was := false

	func _process(_d: float) -> void:
		var cam := get_viewport().get_camera_3d() as RaceCamera
		var falling := cam != null and cam.is_target_falling()
		if falling and not _was:
			hud.banner.push("VOCÊ CAIU!", "Voltando pelos boxes para um pit stop", true)
		_was = falling


class Banner extends Control:
	var hud: RaceModeHud
	var _queue: Array = []
	var _current: Array = []
	var _t := 0.0
	const DURATION := 3.6

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func push(title: String, detail: String, is_penalty: bool) -> void:
		_queue.append([title, detail, is_penalty])

	func _process(delta: float) -> void:
		if _current.is_empty() and not _queue.is_empty():
			_current = _queue.pop_front()
			_t = 0.0
		var was := not _current.is_empty()
		if was:
			_t += delta
			if _t > DURATION:
				_current = []
		# Só enquanto há aviso (e uma vez ao terminar, para apagar)
		if was:
			queue_redraw()

	func _draw() -> void:
		if _current.is_empty():
			return
		var appear := clampf(_t / 0.25, 0.0, 1.0)
		var fade := 1.0 - clampf((_t - DURATION + 0.4) / 0.4, 0.0, 1.0)
		var slide := (1.0 - ease(appear, 0.3)) * 660.0
		var penalty: bool = _current[2]
		var main := Retro.c("bad") if penalty else Retro.c("warn")
		var x0 := 40.0 + slide
		var top := 16.0
		var k := 30.0
		var h := size.y - top
		# Bem no começo da entrada o aviso ainda está inteiro fora da tela (e o contorno dele se cruzaria)
		if x0 + k >= size.x + 40.0:
			return
		var shape := PackedVector2Array([Vector2(x0 + k, top), Vector2(size.x + 40, top),
			Vector2(size.x + 40, top + h), Vector2(x0, top + h)])
		# Brilho externo na cor da infração (só perto da borda)
		for g in 3:
			var off := 3.0 + g * 4.0
			draw_polyline(PackedVector2Array([Vector2(x0, top + h + off * 0.3), Vector2(x0 + k + off * 0.3, top - off),
				Vector2(size.x + 40, top - off)]), Color(main, (0.16 - g * 0.05) * fade), 3.0)
		var top_c := Color(Retro.c("surface_2"), 0.95 * fade)
		var bot_c := Color(Retro.c("bg"), 0.96 * fade)
		draw_polygon(shape, PackedColorArray([top_c, top_c, bot_c, bot_c]))
		# Trama de varredura por dentro
		draw_texture_rect(Retro.scan_texture(), Rect2(x0 + k, top, size.x + 40 - x0 - k, h), true, Color(main, 0.07 * fade))
		# Faixa inclinada na cor da infração + borda
		draw_colored_polygon(PackedVector2Array([Vector2(x0 + k, top), Vector2(x0 + k + 14, top),
			Vector2(x0 + 14, top + h), Vector2(x0, top + h)]), Color(main, fade))
		draw_polyline(PackedVector2Array([Vector2(x0, top + h), Vector2(x0 + k, top), Vector2(size.x + 40, top)]),
			Color(main, 0.8 * fade), 1.5)
		draw_line(Vector2(x0, top + h), Vector2(size.x + 40, top + h), Color(main, 0.35 * fade), 1.0)
		# Etiqueta chanfrada (pisca no começo)
		var label := "PENALIDADE" if penalty else "AVISO"
		if not (_t < 1.0 and int(_t * 8.0) % 2 == 0):
			Retro.draw_tag(self, Vector2(x0 + k + 20, 0), label, 14, 30.0, Color(main, fade), Color(main.lerp(Color.WHITE, 0.25), fade),
				Color(Retro.c("on_accent"), fade))
		Retro.draw_glow_text(self, Retro.display(900), Vector2(x0 + 52, top + 74), _current[0], HORIZONTAL_ALIGNMENT_LEFT,
			-1, 34, Color(Retro.c("text"), fade), main, fade)
		draw_string(Retro.body(600), Vector2(x0 + 52, top + 108), _current[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 18,
			Color(Retro.c("text_2"), fade))


# ---------------------------------------------------------------------------
# Voltas e tempos (centro superior), largada e boxes
# ---------------------------------------------------------------------------
class RaceInfo extends Control:
	## Painel do centro: posição, tempo da volta (grande), última/melhor volta e a volta mais rápida
	## da corrida. Ao fechar uma volta, o tempo dela fica em destaque por FLASH s: roxo se é a mais
	## rápida da corrida, verde se é o seu recorde, amarelo nos outros casos, com a diferença para o
	## seu melhor. Quando alguém bate a volta mais rápida, a linha dela pisca em roxo.
	const FLASH := 5.0

	var hud: RaceModeHud
	var _laps_seen := -1
	var _prev_best := 0.0
	var _lap_flash := 0.0
	var _flash_lap := 0.0
	var _flash_delta := 0.0
	var _flash_color := Color.WHITE
	var _fastest_seen := 0.0
	var _fastest_flash := 0.0
	## DRS liberado pela regra de 1 s (aviso curto quando passa a valer)
	var _drs_flash := 0.0
	var _drs_was := true

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _process(d: float) -> void:
		var m := hud.manager
		var e := hud.my_entry()
		if e:
			if _laps_seen < 0:
				_laps_seen = e.lap_times.size()
				_prev_best = e.best_lap
			elif e.lap_times.size() > _laps_seen:
				_laps_seen = e.lap_times.size()
				_on_lap(e, e.lap_times[_laps_seen - 1])
		if m.fastest_lap > 0.0 and absf(m.fastest_lap - _fastest_seen) > 0.0005:
			_fastest_seen = m.fastest_lap
			_fastest_flash = FLASH
		if e and e.car:
			var allowed := e.car.drs_rule_active and e.car.drs_allowed and m.state == RaceManager.State.RACING
			if allowed and not _drs_was and e.car.speed_kmh > 80.0:
				_drs_flash = 2.5
			_drs_was = allowed
		_lap_flash = maxf(_lap_flash - d, 0.0)
		_fastest_flash = maxf(_fastest_flash - d, 0.0)
		_drs_flash = maxf(_drs_flash - d, 0.0)
		queue_redraw()

	func _on_lap(e: RaceEntry, lap: float) -> void:
		var m := hud.manager
		if lap <= 0.0:
			return
		_flash_lap = lap
		_flash_delta = lap - _prev_best if _prev_best > 0.0 else 0.0
		if m.fastest_entry == e and absf(m.fastest_lap - lap) < 0.001:
			_flash_color = Retro.FASTEST
		elif absf(e.best_lap - lap) < 0.001:
			_flash_color = Retro.c("good")
		else:
			_flash_color = Retro.c("warn")
		_prev_best = e.best_lap
		_lap_flash = FLASH

	func _draw() -> void:
		var m := hud.manager
		var e := hud.my_entry()
		if e == null:
			return
		var disp := Retro.display(800)
		var body := Retro.body(600)
		var cx := size.x * 0.5
		var practice := m.state == RaceManager.State.PRACTICE
		var quali := m.state == RaceManager.State.QUALIFYING
		var current := m.race_time - e.lap_start if e.crossings >= 1 else 0.0
		var top := "TREINO LIVRE" if practice else "P%d/%d" % [e.position, m.entries.size()]
		if quali:
			top = "CLASSIFICATÓRIA"
			if m.quali and m.quali.data.has(e):
				var qd: Dictionary = m.quali.data[e]
				if qd["done"]:
					top += " · CONCLUÍDA"
				elif qd["start"] < 0.0:
					top += " · VOLTA DE SAÍDA"
				else:
					top += " · %s%s" % [m.quali._lap_label(int(qd["laps"]) + 1), " ANULADA" if qd["invalid"] else ""]
		var back := Rect2(cx - 175, 0, 350, 128 if practice else 156)
		draw_rect(back, Color(Retro.c("bg"), 0.36))
		Retro.draw_corners(self, back.grow(1.0), Color(Retro.c("accent"), 0.6), 10.0, 2.0)
		# Textos longos (classificatória) diminuem para caber no painel
		var top_size := 26
		while top_size > 14 and disp.get_string_size(top, HORIZONTAL_ALIGNMENT_LEFT, -1, top_size).x > back.size.x - 24:
			top_size -= 1
		Retro.draw_glow_text(self, disp, Vector2(0, 32), top, HORIZONTAL_ALIGNMENT_CENTER, size.x, top_size, Retro.c("text"))
		# Tempo da volta: grande; logo depois de fechar uma volta, o tempo dela com a cor do resultado
		if _lap_flash > 0.0:
			var a := clampf(_lap_flash / 0.6, 0.0, 1.0)
			var col := Color(_flash_color, a)
			Retro.draw_glow_text(self, Retro.display(900), Vector2(0, 66), RaceManager.format_time(_flash_lap),
				HORIZONTAL_ALIGNMENT_CENTER, size.x, 30, col, _flash_color)
			var tag := "VOLTA MAIS RÁPIDA" if _flash_color == Retro.FASTEST else ("RECORDE PESSOAL" if _flash_color == Retro.c("good") else "VOLTA")
			if absf(_flash_delta) > 0.0005:
				tag += "   %s%.3f" % ["+" if _flash_delta > 0.0 else "−", absf(_flash_delta)]
			Retro.draw_label(self, Retro.display(700), Vector2(0, 84), tag, HORIZONTAL_ALIGNMENT_CENTER, size.x, 11, col)
		else:
			Retro.draw_glow_text(self, Retro.display(800), Vector2(0, 66), RaceManager.format_time(current),
				HORIZONTAL_ALIGNMENT_CENTER, size.x, 28, Retro.c("accent_2"))
		# Última e melhor volta (a melhor em roxo, com o relógio, se é a mais rápida da corrida)
		var mine_fastest := e == m.fastest_entry and m.fastest_lap > 0.0
		var best_color := Retro.FASTEST if mine_fastest else Retro.c("text")
		Retro.draw_label(self, body, Vector2(cx - 215, 106), "ÚLTIMA " + RaceManager.format_time(e.last_lap), HORIZONTAL_ALIGNMENT_RIGHT,
			200, 16, Retro.c("text_2"))
		Retro.draw_label(self, Retro.body(700), Vector2(cx + 15, 106), "MELHOR " + RaceManager.format_time(e.best_lap), HORIZONTAL_ALIGNMENT_LEFT,
			200, 16, best_color)
		if mine_fastest:
			RaceModeHud.draw_stopwatch(self, Vector2(cx + 4, 100))
		# Volta mais rápida da corrida (pisca quando alguém bate o recorde)
		if m.fastest_entry and m.fastest_lap > 0.0:
			var who := "VOCÊ" if m.fastest_entry == e else m.fastest_entry.code
			var line := "VOLTA MAIS RÁPIDA  ·  %s  %s" % [who, RaceManager.format_time(m.fastest_lap)]
			var glow := _fastest_flash > 0.0 and fmod(_fastest_flash, 0.5) > 0.2
			if glow:
				Retro.draw_glow_text(self, Retro.display(800), Vector2(0, 126), line, HORIZONTAL_ALIGNMENT_CENTER, size.x, 13,
					Retro.FASTEST, Retro.FASTEST)
			else:
				Retro.draw_label(self, Retro.display(700), Vector2(0, 126), line, HORIZONTAL_ALIGNMENT_CENTER, size.x, 12,
					Color(Retro.FASTEST, 0.95))
		# Relógio da classificatória (tempo limite)
		var q_left := m.quali_time_left()
		if quali and q_left >= 0.0:
			var secs := int(ceilf(q_left))
			var clock := "TEMPO RESTANTE  %d:%02d" % [secs / 60, secs % 60] if secs > 0 else "TEMPO ESGOTADO · TERMINE A VOLTA"
			var urgent := secs <= 30
			Retro.draw_label(self, Retro.display(800), Vector2(0, 148), clock, HORIZONTAL_ALIGNMENT_CENTER, size.x, 13,
				Retro.c("warn") if urgent else Retro.c("text_2"))
		if not practice and not quali:
			var done := e.pit_count >= RaceSettings.mandatory_pits
			var pit_text := "PIT OBRIGATÓRIO: FEITO" if done else "PIT OBRIGATÓRIO: PENDENTE"
			var font := Retro.display(700)
			var w := font.get_string_size(pit_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x + 20
			var chip := Rect2(cx - w * 0.5, 132, w, 20)
			var col := Retro.c("good") if done else Retro.c("warn")
			draw_rect(chip, Color(col, 0.12))
			draw_rect(chip, Color(col, 0.6), false, 1.0)
			draw_string(font, Vector2(chip.position.x, chip.position.y + 14), pit_text, HORIZONTAL_ALIGNMENT_CENTER, w, 10, col)
		if _drs_flash > 0.0:
			var a := clampf(_drs_flash / 0.5, 0.0, 1.0)
			Retro.draw_glow_text(self, disp, Vector2(0, 192), "DRS LIBERADO", HORIZONTAL_ALIGNMENT_CENTER, size.x, 22,
				Color(Retro.c("good"), a), Retro.c("good"))
			Retro.draw_label(self, Retro.display(700), Vector2(0, 212), "a menos de 1 s do carro da frente · aperte o DRS",
				HORIZONTAL_ALIGNMENT_CENTER, size.x, 11, Color(Retro.c("good"), a))
		# Grid e boxes: o aviso fica aqui; os cartões dos pneus ficam embaixo (scripts/ui/tyre_selector.gd)
		if m.state == RaceManager.State.FORMATION:
			# Volta de aquecimento: as regras e quanto falta para a vaga
			Retro.draw_glow_text(self, disp, Vector2(0, 190), "VOLTA DE AQUECIMENTO", HORIZONTAL_ALIGNMENT_CENTER, size.x,
				20, Retro.c("warn"), Retro.c("warn"))
			var to_slot := m.formation_distance(e)
			var slot_text := "Pare na sua vaga" if absf(to_slot) < 3.0 else "Sua vaga: %d m" % roundi(maxf(to_slot, 0.0))
			Retro.draw_label(self, Retro.body(600), Vector2(0, 212), "Limite 80 km/h · a volta acaba na linha · %s" % slot_text,
				HORIZONTAL_ALIGNMENT_CENTER, size.x, 13, Retro.c("text_2"))
		elif m.state == RaceManager.State.GRID:
			Retro.draw_glow_text(self, disp, Vector2(0, 192), "AGUARDE AS LUZES APAGAREM", HORIZONTAL_ALIGNMENT_CENTER, size.x,
				22, Retro.c("bad"), Retro.c("bad"))
		elif e.in_pit:
			Retro.draw_glow_text(self, disp, Vector2(0, 190), "PIT STOP · TROCANDO OS PNEUS" if e.in_pit_stop else "BOXES · LIMITE 80 KM/H",
				HORIZONTAL_ALIGNMENT_CENTER, size.x, 17, Retro.c("warn"), Retro.c("warn"))
			if not e.in_pit_stop and m.track:
				var box := m.track.get_pit_box_transform(e.garage)
				Retro.draw_label(self, Retro.body(600), Vector2(0, 212), "Seu box: %d m — pare na vaga" % roundi(e.car.global_position.distance_to(box.origin)),
					HORIZONTAL_ALIGNMENT_CENTER, size.x, 13, Retro.c("text_2"))
		elif m.state == RaceManager.State.FINISHED and e.finished:
			Retro.draw_glow_text(self, disp, Vector2(0, 192), "BANDEIRA QUADRICULADA!", HORIZONTAL_ALIGNMENT_CENTER, size.x,
				24, Retro.c("text"))

# ---------------------------------------------------------------------------
# Bandeira e instruções (centro, abaixo dos tempos)
# ---------------------------------------------------------------------------
## Mostra a bandeira amarela e a instrução da situação do jogador, com a tecla/botão certo:
## batida ("pressione [K] para ir aos boxes ou vá sozinho 1:23"), amarela sem limitador
## ("pressione [P] para ativar o limitador"), ou só o lembrete das regras.
class FlagPanel extends Control:
	var hud: RaceModeHud
	var _t := 0.0
	## Instrução do quadro (vazia = nada a mostrar: só redesenha uma vez para apagar).
	var _info: Array = []

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _process(delta: float) -> void:
		_t += delta
		var m := hud.manager
		var info: Array = m.control.instruction_for(hud.my_entry()) if m.control and hud.my_entry() else []
		if not info.is_empty() or not _info.is_empty():
			queue_redraw()
		_info = info

	func _draw() -> void:
		var m := hud.manager
		var info := _info
		if info.is_empty():
			return
		var yellow := m.control.yellow
		var urgent: bool = info[2]
		var col := Color("ffc400") if yellow else Retro.c("warn")
		var blink := urgent and int(_t * 3.0) % 2 == 0
		var r := Rect2(Vector2.ZERO, size)
		draw_rect(r, Color(Retro.c("bg"), 0.62))
		draw_rect(Rect2(0, 0, 8, size.y), col if not blink else col.lightened(0.5))
		if yellow:
			# Bandeirinha amarela
			draw_rect(Rect2(20, 12, 3, 40), Color(0.85, 0.85, 0.9))
			draw_colored_polygon(PackedVector2Array([Vector2(23, 12), Vector2(52, 16), Vector2(48, 30), Vector2(23, 30)]), col)
		var x := 64.0 if yellow else 22.0
		Retro.draw_label(self, Retro.display(800), Vector2(x, 24), str(info[0]), HORIZONTAL_ALIGNMENT_LEFT, size.x - x - 10, 14, col)
		# (a instrução quebra em até duas linhas: o quadro fica à esquerda, mais estreito)
		var body := Retro.body(600)
		var text_col := Color.WHITE if urgent else Retro.c("text_2")
		var width := size.x - x - 12
		draw_multiline_string_outline(body, Vector2(x, 47), str(info[1]), HORIZONTAL_ALIGNMENT_LEFT, width, 15, 2, 4,
			Color(Retro.c("bg"), 0.85))
		draw_multiline_string(body, Vector2(x, 47), str(info[1]), HORIZONTAL_ALIGNMENT_LEFT, width, 15, 2, text_col)
		Retro.draw_corners(self, r.grow(1.0), Color(col, 0.8), 10.0, 2.0)


# ---------------------------------------------------------------------------
# Contagem do safety car
# ---------------------------------------------------------------------------
## No meio da tela, entre a bandeira amarela e a entrada do safety car: "SAFETY CAR" numa faixa
## amarela e o número grande (3, 2, 1, 0), que entra grande e assenta, e some no fim de cada segundo.
## Um bipe por número (o do 0 mais agudo); na tela dividida só o HUD do primeiro jogador toca.
class ScCountdown extends Control:
	## Painel de transmissão no alto da tela (entre o tempo e o aviso da bandeira amarela): faixas
	## zebradas que correm, o número num anel que esvazia a cada segundo, "SAFETY CAR" com o que
	## acontece, um marcador por número (3-2-1-0) e o giroflex piscando. Entra descendo e sai subindo.
	const YELLOW := Color("ffc400")
	const AMBER := Color("ff9a1f")
	const INK := Color(0.055, 0.05, 0.085)
	const PANEL := Vector2(560.0, 136.0)
	const IN_TIME := 0.3
	const OUT_TIME := 0.35
	var hud: RaceModeHud
	var _shown := -1
	var _last := 0
	var _age := 0.0
	## Desde que o painel abriu (entrada e faixas correndo) e desde que a contagem acabou (saída; < 0 = aberto).
	var _open := 0.0
	var _out := -1.0

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		set_anchors_preset(Control.PRESET_FULL_RECT)
		visible = false

	func _process(delta: float) -> void:
		var c := hud.manager.control
		var n := c.countdown_number() if c and c.yellow else -1
		if n != _shown:
			if n >= 0:
				if _shown < 0 and _out < 0.0:
					_open = 0.0
				_out = -1.0
				_last = n
				if not hud.secondary:
					UiSounds.play(self, UiSounds.countdown(n == 0), -9.0)
			elif _shown >= 0:
				_out = 0.0
			_shown = n
			_age = 0.0
		_age += delta
		_open += delta
		if _out >= 0.0:
			_out += delta
		visible = n >= 0 or (_out >= 0.0 and _out < OUT_TIME)
		if visible:
			queue_redraw()

	func _draw() -> void:
		var c := hud.manager.control
		# (filho de um CanvasLayer: o controle não ganha o tamanho da tela pelas âncoras)
		var screen := get_viewport_rect().size
		var s := minf(screen.y / 900.0, screen.x / 1200.0)
		var n := _shown if _shown >= 0 else _last
		# Fração que falta do segundo atual (o anel esvazia com ela)
		var left := 0.0
		if c and _shown >= 0:
			left = c.sc_countdown - floorf(c.sc_countdown)
			if left <= 0.0:
				left = 1.0
		var t_in := 1.0 - pow(1.0 - clampf(_open / IN_TIME, 0.0, 1.0), 3.0)
		var t_out := clampf(_out / OUT_TIME, 0.0, 1.0) if _out >= 0.0 else 0.0
		var a := t_in * (1.0 - t_out)
		if a <= 0.0:
			return
		var psize := PANEL * s
		psize.x *= lerpf(0.82, 1.0, t_in)
		var center := Vector2(screen.x * 0.5, screen.y * 0.255 - (1.0 - t_in) * 26.0 * s - t_out * 22.0 * s)
		var r := Rect2(center - psize * 0.5, psize)
		var cut := 20.0 * s
		var shape := PackedVector2Array([r.position + Vector2(cut, 0), Vector2(r.end.x, r.position.y),
			Vector2(r.end.x, r.end.y - cut), r.end - Vector2(cut, 0), Vector2(r.position.x, r.end.y), r.position + Vector2(0, cut)])
		# Sombra e fundo
		var shadow := PackedVector2Array()
		for p in shape:
			shadow.append(p + Vector2(6, 8) * s)
		draw_colored_polygon(shadow, Color(0, 0, 0, 0.35 * a))
		# (quase opaco: um aviso do meio da tela que caia atrás não aparece por baixo)
		draw_colored_polygon(shape, Color(INK, 0.97 * a))
		# Faixas zebradas em cima e embaixo, correndo para a direita
		var strip := 11.0 * s
		var run := fmod(_open * 70.0 * s, 22.0 * s)
		_hazard(Rect2(r.position.x + cut, r.position.y, r.size.x - cut, strip), run, a, shape)
		_hazard(Rect2(r.position.x, r.end.y - strip, r.size.x - cut, strip), -run, a, shape)
		var outline := shape.duplicate()
		outline.append(shape[0])
		draw_polyline(outline, Color(YELLOW, 0.85 * a), 2.0 * s, true)
		# O número no anel: o anel esvazia junto com o segundo; no 0 ele fica cheio e pisca
		var ring_c := Vector2(r.position.x + 30.0 * s + 52.0 * s, center.y)
		var ring_r := 46.0 * s
		var flash := exp(-_age * 7.0)
		var blink := 0.5 + 0.5 * sin(_open * TAU * 3.0)
		draw_circle(ring_c, ring_r + 10.0 * s, Color(YELLOW, (0.10 + 0.18 * flash) * a))
		draw_circle(ring_c, ring_r - 4.0 * s, Color(0.11, 0.1, 0.16, 0.95 * a))
		draw_arc(ring_c, ring_r, 0.0, TAU, 48, Color(YELLOW, 0.18 * a), 7.0 * s, true)
		var fill := 1.0 if n == 0 else left
		var ring_col := YELLOW.lerp(Color.WHITE, flash * 0.6)
		if n == 0:
			ring_col = YELLOW.lerp(AMBER, blink)
		draw_arc(ring_c, ring_r, -PI * 0.5, -PI * 0.5 + TAU * fill, 64, Color(ring_col, a), 7.0 * s, true)
		var big := Retro.display(900)
		var pop := 1.0 + 0.4 * exp(-_age * 10.0)
		var fs := int(70.0 * s * pop)
		var txt := str(n)
		var tw := big.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
		var base := ring_c + Vector2(-tw.x * 0.5, big.get_ascent(fs) * 0.5 - big.get_descent(fs) * 0.35)
		draw_string_outline(big, base, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, int(8.0 * s), Color(0, 0, 0, 0.75 * a))
		draw_string(big, base, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(YELLOW.lerp(Color.WHITE, flash * 0.5), a))
		# Título e o que está acontecendo
		var tx := ring_c.x + ring_r + 30.0 * s
		var tw_max := r.end.x - tx - 24.0 * s
		var head := Retro.display(900)
		draw_string(head, Vector2(tx, center.y - 8.0 * s), "SAFETY CAR", HORIZONTAL_ALIGNMENT_LEFT, tw_max, int(38.0 * s),
			Color(YELLOW, a))
		var sub := "NA PISTA AGORA · NÃO ULTRAPASSE" if n == 0 else "ENTRA NA PISTA · NÃO ULTRAPASSE"
		draw_string(Retro.body(700), Vector2(tx, center.y + 18.0 * s), sub, HORIZONTAL_ALIGNMENT_LEFT, tw_max, int(15.0 * s),
			Color(1, 1, 1, 0.88 * a))
		# Um marcador por número: acesos os que faltam, o atual pulsando
		var pip := Vector2(44.0 * s, 8.0 * s)
		for k in 4:
			var num := 3 - k
			var pr := Rect2(tx + k * (pip.x + 8.0 * s), center.y + 32.0 * s, pip.x, pip.y)
			var col := Color(1, 1, 1, 0.14 * a)
			if num < n:
				col = Color(YELLOW, 0.9 * a)
			elif num == n:
				col = Color(YELLOW.lerp(Color.WHITE, 0.35 * blink), a)
			draw_colored_polygon(PackedVector2Array([pr.position + Vector2(4.0 * s, 0), Vector2(pr.end.x, pr.position.y),
				pr.end - Vector2(4.0 * s, 0), Vector2(pr.position.x, pr.end.y)]), col)
		# Giroflex: duas luzes que piscam alternadas no canto de cima
		for k in 2:
			var on := fmod(_open * 4.0 + k * 0.5, 1.0) < 0.5
			var lc := Vector2(r.end.x - 52.0 * s + k * 26.0 * s, r.position.y + strip + 16.0 * s)
			if on:
				for g in 3:
					draw_circle(lc, (16.0 - g * 4.0) * s, Color(AMBER, (0.08 + g * 0.1) * a))
			draw_rect(Rect2(lc - Vector2(9, 4) * s, Vector2(18, 8) * s), Color(AMBER if on else Color(0.35, 0.22, 0.08), a))

	## Faixa zebrada (amarelo e preto, listras inclinadas) cortada no retângulo `r` e no contorno do painel.
	func _hazard(r: Rect2, offset: float, a: float, shape: PackedVector2Array) -> void:
		var band := PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)])
		for piece in Geometry2D.intersect_polygons(band, shape):
			_fill(piece, Color(YELLOW, 0.95 * a))
		var period := r.size.y * 2.0
		var x := r.position.x - period * 2.0 + fposmod(offset, period)
		while x < r.end.x + period:
			var stripe := PackedVector2Array([Vector2(x, r.end.y), Vector2(x + period * 0.5, r.end.y),
				Vector2(x + period * 0.5 + r.size.y, r.position.y), Vector2(x + r.size.y, r.position.y)])
			for piece in Geometry2D.intersect_polygons(stripe, band):
				for piece2 in Geometry2D.intersect_polygons(piece, shape):
					_fill(piece2, Color(INK, 0.95 * a))
			x += period

	## Pedaço de polígono recortado: os quase sem área (sobras do recorte na borda) não triangulam.
	func _fill(poly: PackedVector2Array, color: Color) -> void:
		if poly.size() < 3:
			return
		var area := 0.0
		for i in poly.size():
			area += poly[i].cross(poly[(i + 1) % poly.size()])
		if absf(area) < 2.0:
			return
		draw_colored_polygon(poly, color)


# ---------------------------------------------------------------------------
# Modo espectador
# ---------------------------------------------------------------------------
## Faixa embaixo da tela no modo espectador: o que está no ar e as teclas.
class SpectatorBar extends Control:
	var hud: RaceModeHud

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _process(_d: float) -> void:
		visible = hud.spectator != null and hud.spectator.active
		if visible:
			queue_redraw()

	func _draw() -> void:
		if hud.spectator == null:
			return
		var lines := hud.spectator.status_text()
		var r := Rect2(Vector2.ZERO, size)
		draw_rect(r, Color(Retro.c("bg"), 0.7))
		Retro.draw_corners(self, r.grow(1.0), Retro.c("accent"), 10.0, 2.0)
		Retro.draw_label(self, Retro.display(800), Vector2(0, 24), str(lines[0]), HORIZONTAL_ALIGNMENT_CENTER, size.x, 16,
			Retro.c("accent"))
		Retro.draw_label(self, Retro.body(600), Vector2(0, 46), str(lines[1]), HORIZONTAL_ALIGNMENT_CENTER, size.x, 13,
			Retro.c("text_2"))


# ---------------------------------------------------------------------------
# Votação para recomeçar (online)
# ---------------------------------------------------------------------------
## Faixa abaixo da bandeira enquanto há votação aberta: votos, tempo e como votar.
class VoteBar extends Control:
	var hud: RaceModeHud
	var _t := 0.0

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	var _active := false

	func _process(delta: float) -> void:
		_t += delta
		var m := hud.manager
		var active := m.net_paused or (not m.vote_state.is_empty() and m.vote_left() > 0.0)
		if active or _active:
			queue_redraw()
		_active = active

	func _draw() -> void:
		var m := hud.manager
		var voting := not m.vote_state.is_empty() and m.vote_left() > 0.0
		if m.net_paused:
			_draw_paused(m, voting)
		if not voting:
			return
		var v := m.vote_state
		var col := Retro.c("accent")
		var r := Rect2(Vector2.ZERO, size)
		draw_rect(r, Color(Retro.c("bg"), 0.62))
		draw_rect(Rect2(0, 0, 6, size.y), col if int(_t * 2.0) % 2 == 0 else col.lightened(0.4))
		var title := "VOTAÇÃO: %s  %d/%d" % [RaceManager.VOTE_NAMES.get(v["kind"], ""), v["yes"], v["needed"]]
		Retro.draw_label(self, Retro.display(800), Vector2(18, 20), title, HORIZONTAL_ALIGNMENT_LEFT, size.x - 26, 13, col)
		var key := RaceControl.key_label("vote_yes")
		var how := "Você votou sim · %s retira" % key if m.my_vote else "%s vota sim (sem abrir o menu)" % key
		Retro.draw_label(self, Retro.body(600), Vector2(18, 38), "%s · %d s" % [how, ceili(m.vote_left())],
			HORIZONTAL_ALIGNMENT_LEFT, size.x - 30, 13, Retro.c("text_2"))
		Retro.draw_corners(self, r.grow(1.0), Color(col, 0.8), 8.0, 2.0)

	## Corrida pausada (online): painel embaixo da faixa da votação, com quando retoma.
	func _draw_paused(m: RaceManager, voting: bool) -> void:
		var r := Rect2(Vector2(0, size.y + 10), Vector2(size.x, 84))
		draw_rect(r, Color(Retro.c("bg"), 0.78))
		Retro.draw_corners(self, r.grow(1.0), Retro.c("warn"), 10.0, 2.0)
		var left := ceili(m.pause_left())
		var title := "RETOMANDO EM %d" % left if m.net_resume_at >= 0.0 else "CORRIDA PAUSADA"
		Retro.draw_glow_text(self, Retro.display(900), Vector2(r.position.x, r.position.y + 38), title, HORIZONTAL_ALIGNMENT_CENTER,
			r.size.x, 26, Retro.c("warn"), Retro.c("warn"))
		var hint := "" if m.net_resume_at >= 0.0 else ("retoma sozinha em %d:%02d" % [left / 60, left % 60]) + 			("" if voting else " · %s abre a votação para retomar" % RaceControl.key_label("vote_yes"))
		Retro.draw_label(self, Retro.body(600), Vector2(r.position.x, r.position.y + 66), hint, HORIZONTAL_ALIGNMENT_CENTER,
			r.size.x, 14, Retro.c("text_2"))


## Nome da pista em jogo (do layout; antes de a pista existir, o escolhido no menu).
func _track_name() -> String:
	if manager and manager.track and manager.track.layout and manager.track.layout.display_name != "":
		return manager.track.layout.display_name.to_upper()
	return RaceSettings.track_name(RaceSettings.track).to_upper()
