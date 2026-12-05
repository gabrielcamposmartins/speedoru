extends CanvasLayer
## Tela única do fim de uma corrida de torneio (e o placar entre as corridas), igual para todos os
## jogadores da sala. Junta o que antes eram três telas seguidas (pódio, resultado e placar):
##
## * Aba RESULTADO DA CORRIDA: o grid desta corrida no estilo do placar (posição, piloto, tempo,
##   melhor volta e os pontos que a posição vale), ao vivo: quem ainda corre aparece "em pista".
## * Aba PLACAR DO TORNEIO: o servidor manda as linhas já somadas (Tournament.apply_round) quando
##   TODOS terminam; elas entram na ordem de ANTES da corrida, os pontos ganhos aparecem ao lado
##   ("+18") e os totais sobem contando; depois as linhas trocam de lugar até a ordem nova.
## * Aba DETALHES: a tabela completa (voltas, tempo, penalidades, melhor volta), as penalidades
##   uma a uma e o prêmio da corrida (créditos, comportamento, missões, roleta do vencedor) —
##   montada pelo HUD da corrida (RaceModeHud.fill_result_details).
## * Botões (os de todas as telas antigas): PRÓXIMA CORRIDA, Pódio, Assistir, Continuar dirigindo
##   e, pequeno e vermelho no canto, "sair do torneio" (pede confirmação). Não há "voltar".
##
## Quem termina a corrida antes dos outros já vê a tela (o HUD a cria: `manager` e `hud`), com
## PRÓXIMA CORRIDA desligado e o aviso de que está esperando os outros terminarem. Quando o placar
## chega (`set_standings`, a mensagem "tournament" do servidor: {round, total, track, next,
## next_mood, rows, final, wait, in, prizes}), a aba do placar abre, o botão liga e a contagem
## para a largada começa (quando todos pedem, o intervalo acaba). Na última corrida: o campeão, os
## créditos do torneio e o botão de voltar à sala. Sem corrida por baixo (quem só assistia, ou já
## estava no menu) a tela nasce direto com o placar, sem as abas da corrida.
##
## Enquanto a tela está aberta por cima de uma corrida o som dos motores fica a 10%
## (GameSettings.set_engine_duck); "Continuar dirigindo" e "Assistir" a escondem e devolvem o som,
## e ela volta sozinha quando o placar chega.
##
## A próxima pista aparece com o horário, o ambiente e o clima dela (`next_mood`: {time_of_day,
## biome, weather, rain}; o servidor já sorteou se vai chover, para o piloto saber antes de escolher
## o pneu). Cada linha de jogador mostra os jogos de pneus que restam a ele (`tyres` da linha:
## [macios, médios, duros]). Servidor antigo, sem esses campos: nada disso aparece.
##
## Sem class_name: quem usa carrega com preload.

signal closed

const Tournament := preload("res://scripts/net/tournament.gd")
const PAD := preload("res://scripts/ui/pad_hints.gd")
const TyreStock := preload("res://scripts/net/tyre_stock.gd")
## Cor do aviso de chuva (a do pneu de chuva).
const RAIN_COLOR := Color(0.35, 0.68, 1.0)
## Quanto do som dos motores fica com a tela aberta por cima da corrida.
const ENGINE_DUCK := 0.1
## Abas.
const TAB_RACE := 0
const TAB_STANDINGS := 1
const TAB_DETAILS := 2
const TAB_NAMES := ["RESULTADO DA CORRIDA", "PLACAR DO TORNEIO", "DETALHES"]
## Tempo (s) para confirmar o "sair do torneio".
const QUIT_CONFIRM := 4.0

## Tempos da animação do placar (s, a partir de ele aparecer).
const T_IN := 0.5
const T_COUNT_START := 0.9
const T_COUNT := 1.6
const T_MOVE_START := 2.9
const T_MOVE := 0.9

## Placar do servidor (vazio enquanto os outros ainda correm).
var data := {}
var my_id := ""
var delay := 0.0
## Tempo desde que o placar apareceu (os testes adiantam).
var t := 0.0
## Corrida por baixo da tela e o HUD dela (quando o jogador terminou a corrida nesta cena).
var manager: RaceManager
var hud: Node
## Aba aberta.
var tab := TAB_STANDINGS

var _root: Control
var _board: Board
var _race_board: RaceBoard
var _details: ScrollContainer
var _pages: Array[Control] = []
var _tab_buttons: Array[Button] = []
var _next_label: Label
var _mood_label: Label
var _button: Button
var _watch_button: Button
var _drive_button: Button
var _quit_button: Button
var _left := 0.0
var _shown := false
var _ready_sent := false
var _confetti_done := false
var _quit_armed := 0.0
var _ducked := false
## Escondida por "Continuar dirigindo" ou "Assistir" (volta quando o placar chega).
var _away := false


func _ready() -> void:
	layer = 112
	process_mode = Node.PROCESS_MODE_ALWAYS
	_left = float(data.get("in", Tournament.BREAK_TIME))
	visible = false
	if delay <= 0.0:
		_show()


func _exit_tree() -> void:
	_duck(false)


## Há uma corrida viva por baixo da tela (para as abas e os botões dela)?
func _racing_scene() -> bool:
	return manager != null and is_instance_valid(manager) and manager.is_inside_tree()


func _has_standings() -> bool:
	return not data.is_empty()


func _is_final() -> bool:
	return bool(data.get("final", false))


func _process(delta: float) -> void:
	if not _shown:
		delay -= delta
		if delay <= 0.0:
			_show()
		return
	if _quit_armed > 0.0:
		_quit_armed -= delta
		if _quit_armed <= 0.0 and is_instance_valid(_quit_button):
			_quit_button.text = "sair do torneio"
	if is_instance_valid(_watch_button):
		_watch_button.visible = _can_watch()
	if not _has_standings():
		return
	t += delta
	_board.t = t
	_board.queue_redraw()
	if _is_final():
		if not _confetti_done and t > T_MOVE_START + T_MOVE and visible:
			_confetti_done = true
			add_child(Confetti.new())
		return
	_left = maxf(_left - delta, 0.0)
	_next_label.text = "PRÓXIMA: %s  ·  larga em %d s" % [RaceSettings.track_name(str(data.get("next", ""))).to_upper(), ceili(_left)]


## Aparece: fecha o pódio que ainda estiver aberto e monta a tela.
func _show() -> void:
	if _shown:
		return
	_shown = true
	visible = true
	for n in get_tree().root.get_children():
		if n is PodiumScreen:
			(n as PodiumScreen)._close()
	tab = TAB_STANDINGS if _has_standings() else TAB_RACE
	_build()
	_duck(true)


## O placar do servidor chegou (todos terminaram): abre a aba dele, liga PRÓXIMA CORRIDA e, se a
## tela estava escondida ("Continuar dirigindo" / "Assistir"), ela volta.
func set_standings(d: Dictionary) -> void:
	data = d
	t = 0.0
	_left = float(data.get("in", Tournament.BREAK_TIME))
	_ready_sent = false
	_confetti_done = false
	if not _shown:
		delay = 0.0
		_show()
		return
	tab = TAB_STANDINGS
	_away = false
	visible = true
	for n in get_tree().root.get_children():
		if n is PodiumScreen:
			(n as PodiumScreen)._close()
	if is_instance_valid(_root):
		_root.queue_free()
	_build()
	_duck(true)


## Motores a 10% enquanto a tela está por cima de uma corrida.
func _duck(on: bool) -> void:
	on = on and _racing_scene()
	if on == _ducked:
		return
	_ducked = on
	var settings := get_node_or_null("/root/Settings") as GameSettings
	if settings:
		settings.set_engine_duck(ENGINE_DUCK if on else 1.0)


func _round_info() -> Array:
	if _has_standings():
		return [int(data.get("round", 1)), int(data.get("total", 1)), str(data.get("track", "monza"))]
	var tour: Dictionary = manager.tournament_info() if _racing_scene() else {}
	return [int(tour.get("round", 1)), int(tour.get("total", 1)), RaceSettings.track]


func _build() -> void:
	_pages.clear()
	_tab_buttons.clear()
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.theme = Retro.theme()
	add_child(_root)
	_root.add_child(Retro.backdrop(0.93))
	var final := _is_final()
	var standings := _has_standings()
	var racing := _racing_scene()
	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_FULL_RECT)
	box.offset_left = 120
	box.offset_right = -120
	box.offset_top = 30
	box.offset_bottom = -30
	box.add_theme_constant_override("separation", 8)
	_root.add_child(box)
	var info := _round_info()
	var kicker := Label.new()
	kicker.text = "TORNEIO  ·  CORRIDA %d DE %d  ·  %s" % [info[0], info[1], RaceSettings.track_name(str(info[2])).to_upper()]
	kicker.theme_type_variation = "RetroKicker"
	kicker.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(kicker)
	var title := Label.new()
	title.name = "Title"
	title.text = "RESULTADO FINAL" if final else ("PLACAR" if standings else "RESULTADO DA CORRIDA")
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_override("font", Retro.display(900))
	title.add_theme_font_size_override("font_size", 38)
	title.add_theme_color_override("font_color", Color("ffcf4a") if final else Retro.c("text"))
	box.add_child(title)
	# Abas (só as que existem: sem corrida por baixo, só o placar)
	var tabs := HBoxContainer.new()
	tabs.name = "Tabs"
	tabs.alignment = BoxContainer.ALIGNMENT_CENTER
	tabs.add_theme_constant_override("separation", 10)
	box.add_child(tabs)
	var stack := Control.new()
	stack.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(stack)
	_pages.resize(3)
	_tab_buttons.resize(3)
	if racing:
		_race_board = RaceBoard.new()
		_race_board.manager = manager
		_page(stack, tabs, TAB_RACE, _race_board)
	_board = Board.new()
	_board.rows = data.get("rows", [])
	_board.my_id = my_id
	_board.final = final
	_board.arrows = int(data.get("round", 1)) > 1
	_board.prizes = data.get("prizes", {}) if data.get("prizes") is Dictionary else {}
	_board.waiting = not standings
	_page(stack, tabs, TAB_STANDINGS, _board)
	if racing and hud and hud.has_method("fill_result_details"):
		_details = ScrollContainer.new()
		_details.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		var center := CenterContainer.new()
		center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_details.add_child(center)
		var body := VBoxContainer.new()
		body.custom_minimum_size = Vector2(760, 0)
		body.add_theme_constant_override("separation", 12)
		center.add_child(body)
		hud.call("fill_result_details", body)
		_page(stack, tabs, TAB_DETAILS, _details)
	tabs.visible = tabs.get_child_count() > 1
	if _pages[tab] == null:
		tab = TAB_STANDINGS
	_select_tab(tab)
	# A próxima pista: horário, ambiente e clima (com chuva, em destaque) e os pneus que restam
	_mood_label = Label.new()
	_mood_label.name = "NextMood"
	_mood_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_mood_label.add_theme_font_override("font", Retro.body(600))
	_mood_label.add_theme_font_size_override("font_size", 15)
	_mood_label.text = next_mood_text(data, my_id)
	_mood_label.visible = not final and _mood_label.text != ""
	var mood: Dictionary = data.get("next_mood", {}) if data.get("next_mood") is Dictionary else {}
	_mood_label.add_theme_color_override("font_color", RAIN_COLOR if bool(mood.get("rain", false)) else Retro.c("text_2"))
	box.add_child(_mood_label)
	_next_label = Label.new()
	_next_label.name = "Status"
	_next_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_next_label.add_theme_font_override("font", Retro.display(800))
	_next_label.add_theme_font_size_override("font_size", 17)
	box.add_child(_next_label)
	var foot := HBoxContainer.new()
	foot.name = "Buttons"
	foot.alignment = BoxContainer.ALIGNMENT_CENTER
	foot.add_theme_constant_override("separation", 14)
	box.add_child(foot)
	_button = Button.new()
	_button.name = "Next"
	_button.theme_type_variation = "PrimaryButton"
	_button.custom_minimum_size = Vector2(300, 46)
	foot.add_child(_button)
	if final:
		var champion := ""
		for r: Dictionary in data.get("rows", []):
			if int(r.get("pos", 0)) == 1:
				champion = str(r.get("name", ""))
		_next_label.text = "CAMPEÃO: %s" % champion.to_upper()
		_next_label.add_theme_color_override("font_color", Color("ffcf4a"))
		_button.text = "VOLTAR À SALA"
		_button.pressed.connect(_leave)
	elif standings:
		_button.text = "PRÓXIMA CORRIDA"
		_button.pressed.connect(_ask_next)
	else:
		# Os outros ainda correm: o botão espera o placar
		_button.text = "PRÓXIMA CORRIDA"
		_button.disabled = true
		_next_label.text = "Aguardando os outros jogadores terminarem a corrida…"
		_next_label.add_theme_color_override("font_color", Retro.c("warn"))
	PAD.attach(_button, JOY_BUTTON_A, "badge", 22.0)
	_watch_button = null
	_drive_button = null
	if racing:
		_side_button(foot, "Podium", "Pódio", _open_podium)
		_watch_button = _side_button(foot, "Watch", "Assistir", _watch)
		_watch_button.visible = _can_watch()
		# (depois que a corrida fecha no servidor não há mais o que dirigir)
		if not standings and manager.player_entry and not manager.observer:
			_drive_button = _side_button(foot, "Drive", "Continuar dirigindo", _keep_driving)
	# Sair do torneio: pequeno, discreto e vermelho, no canto (pede confirmação). Não na última.
	_quit_button = null
	if not final:
		_quit_button = Button.new()
		_quit_button.name = "QuitTournament"
		_quit_button.text = "sair do torneio"
		_quit_button.flat = true
		_quit_button.focus_mode = Control.FOCUS_CLICK
		_quit_button.add_theme_font_size_override("font_size", 11)
		for state: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
			_quit_button.add_theme_color_override(state, Color(Retro.c("bad"), 0.8 if state == "font_color" else 1.0))
		_quit_button.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
		_quit_button.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		_quit_button.grow_vertical = Control.GROW_DIRECTION_BEGIN
		_quit_button.offset_right = -18
		_quit_button.offset_bottom = -10
		_quit_button.pressed.connect(_quit_pressed)
		_root.add_child(_quit_button)
	if _button.disabled:
		for b in foot.get_children():
			if b is Button and b != _button and (b as Button).visible:
				(b as Button).grab_focus.call_deferred()
				break
	else:
		_button.grab_focus.call_deferred()


func _side_button(foot: Container, node_name: String, text: String, on_press: Callable) -> Button:
	var b := Button.new()
	b.name = node_name
	b.text = text
	b.custom_minimum_size = Vector2(0, 46)
	b.pressed.connect(on_press)
	foot.add_child(b)
	return b


## Uma aba: o botão dela e a página (todas empilhadas no mesmo lugar; só a aberta aparece).
func _page(stack: Control, tabs: Container, index: int, page: Control) -> void:
	page.set_anchors_preset(Control.PRESET_FULL_RECT)
	page.visible = false
	stack.add_child(page)
	_pages[index] = page
	var b := Button.new()
	b.name = "Tab%d" % index
	b.text = TAB_NAMES[index]
	b.toggle_mode = true
	b.custom_minimum_size = Vector2(0, 34)
	b.add_theme_font_size_override("font_size", 13)
	b.pressed.connect(_select_tab.bind(index))
	tabs.add_child(b)
	_tab_buttons[index] = b


func _select_tab(index: int) -> void:
	if index < 0 or index >= _pages.size() or _pages[index] == null:
		return
	tab = index
	for k in _pages.size():
		if _pages[k]:
			_pages[k].visible = k == index
		if _tab_buttons[k]:
			_tab_buttons[k].set_pressed_no_signal(k == index)


## Texto da próxima pista: "Noite · Outono · VAI CHOVER: pista molhada · seus pneus: …" ("" sem os
## dados, como num servidor antigo).
static func next_mood_text(d: Dictionary, me: String) -> String:
	var parts := PackedStringArray()
	var mood: Variant = d.get("next_mood")
	if mood is Dictionary:
		parts.append(str(DaylightPresets.TIME_NAMES[clampi(int(mood.get("time_of_day", 0)), 0, DaylightPresets.TIME_NAMES.size() - 1)]))
		parts.append(str(DaylightPresets.BIOME_NAMES[clampi(int(mood.get("biome", 0)), 0, DaylightPresets.BIOME_NAMES.size() - 1)]))
		# (clima "Chuva": chove da largada ao fim; no padrão, a chuva sorteada vem durante a corrida)
		if not bool(mood.get("rain", false)):
			parts.append("tempo seco")
		elif int(mood.get("weather", 0)) == 1:
			parts.append("VAI CHOVER: pista molhada, pneu de chuva")
		else:
			parts.append("PREVISÃO DE CHUVA durante a corrida")
	for r: Variant in d.get("rows", []):
		if r is Dictionary and str(r.get("key", "")) == me and me != "":
			var stock := TyreStock.clean(r.get("tyres"))
			if TyreStock.limited(stock):
				parts.append("seus pneus: %s" % TyreStock.text(stock).to_lower())
	return "  ·  ".join(parts)


## "Próxima corrida": avisa o servidor (quando todos os pilotos pedem, o intervalo acaba).
func _ask_next() -> void:
	if _ready_sent:
		return
	_ready_sent = true
	_button.disabled = true
	_button.text = "AGUARDANDO OS OUTROS…"
	var net := get_node_or_null("/root/Net")
	if net:
		net.send_to_server("tour_ready")


## Quantos já pediram a próxima corrida (mensagem "tournament_ready" do servidor).
func set_ready_count(ready: int, needed: int) -> void:
	if _shown and _has_standings() and is_instance_valid(_button) and not _is_final():
		_button.text = ("AGUARDANDO OS OUTROS… %d/%d" if _ready_sent else "PRÓXIMA CORRIDA  %d/%d") % [ready, needed]


# ---------------------------------------------------------------------------
# Botões que eram das telas antigas
# ---------------------------------------------------------------------------
## Pódio: a tela some enquanto ele está aberto e volta quando fecha.
func _open_podium() -> void:
	if not _racing_scene() or hud == null:
		return
	visible = false
	hud.call("open_podium", func() -> void:
		if is_instance_valid(self):
			visible = not _away)


## Ainda há alguém correndo para assistir (e o modo espectador pode abrir)?
func _can_watch() -> bool:
	if not _racing_scene() or hud == null or not hud.has_method("can_watch_others"):
		return false
	return bool(hud.call("can_watch_others"))


## Assistir: esconde a tela e mostra os carros que ainda não terminaram; ao sair do modo
## espectador (ou quando o placar chega) ela volta.
func _watch() -> void:
	if not _can_watch():
		return
	_away = true
	visible = false
	_duck(false)
	hud.call("watch_others", _back)


## Continuar dirigindo: esconde a tela (os motores voltam ao volume normal); ela volta sozinha
## quando o placar chega.
func _keep_driving() -> void:
	_away = true
	visible = false
	_duck(false)


func _back() -> void:
	if not is_instance_valid(self) or not _away:
		return
	_away = false
	visible = true
	_duck(true)


## "sair do torneio": o primeiro clique pede confirmação, o segundo sai da sala.
func _quit_pressed() -> void:
	if _quit_armed <= 0.0:
		_quit_armed = QUIT_CONFIRM
		_quit_button.text = "sair do torneio? clique de novo para confirmar"
		return
	_quit_tournament()


func _quit_tournament() -> void:
	var net := get_node_or_null("/root/Net")
	var racing := _racing_scene()
	var m := manager
	closed.emit()
	queue_free()
	if racing and m.net == RaceManager.Net.CLIENT:
		m.restart(false)
	if net:
		net.send_to_server("room_leave")


## Fim do torneio: volta para a sala (se ainda está na cena da corrida, sai dela).
func _leave() -> void:
	var scene := get_tree().current_scene
	var m := scene.get_node_or_null("RaceManager") as RaceManager if scene else null
	closed.emit()
	queue_free()
	if m and m.net == RaceManager.Net.CLIENT:
		m.restart(false)


func _unhandled_input(event: InputEvent) -> void:
	if not _shown or not visible:
		return
	# A tela fica por cima de tudo: nada passa para a corrida ou o menu embaixo
	if event.is_action_pressed("ui_cancel") or event.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()


static func _ease(x: float) -> float:
	x = clampf(x, 0.0, 1.0)
	return x * x * (3.0 - 2.0 * x)


## Moldura de uma linha dos dois quadros (a do jogador em destaque, a do líder em dourado).
static func _row_frame(ci: CanvasItem, rect: Rect2, mine: bool, leader: bool, a: float) -> void:
	ci.draw_rect(rect, Color(Retro.c("surface_2"), 0.75 * a))
	if mine:
		ci.draw_rect(rect, Color(Retro.c("accent_2"), 0.16 * a))
		ci.draw_rect(rect, Color(Retro.c("accent_2"), a), false, 2.0)
	elif leader:
		ci.draw_rect(rect, Color(Color("ffcf4a"), 0.8 * a), false, 1.5)
	else:
		ci.draw_rect(rect, Color(Retro.line(1), a), false, 1.0)


## O resultado desta corrida (desenhado, ao vivo), no estilo do placar: posição, piloto, tempo (ou
## "em pista"), melhor volta e os pontos que a posição vale no torneio.
class RaceBoard extends Control:
	const Screen := preload("res://scripts/ui/tournament_screen.gd")
	var manager: RaceManager
	var _since := 0.0

	func _ready() -> void:
		clip_contents = true
		Retro.events.changed.connect(queue_redraw)

	func _process(delta: float) -> void:
		_since += delta
		if _since > 0.25 and is_visible_in_tree():
			_since = 0.0
			queue_redraw()

	## Linhas: [{pos, name, mine, bot, time, best, fastest, points (-1 = ainda em pista), out}].
	func rows() -> Array:
		var out := []
		if manager == null or not is_instance_valid(manager):
			return out
		var list := manager.final_classification()
		var winner_time := 0.0
		var winner_laps := 0
		for k in list.size():
			var e: RaceEntry = list[k]
			if k == 0 and e.finished and not e.disqualified:
				winner_time = e.total_time()
				winner_laps = e.laps_completed()
			var scored := e.finished and not e.disqualified and not e.retired
			var time := "em pista"
			if e.disqualified:
				time = "Desclassificado"
			elif e.retired:
				time = "Abandonou"
			elif e.finished and (k == 0 or winner_time <= 0.0):
				time = RaceManager.format_time(e.total_time())
			elif e.finished and e.laps_completed() < winner_laps:
				var down := winner_laps - e.laps_completed()
				time = "+%d volta%s" % [down, "s" if down > 1 else ""]
			elif e.finished:
				time = "+%.3f" % (e.total_time() - winner_time)
			out.append({"pos": k + 1, "name": e.name, "mine": e.is_player and not manager.split, "bot": not (e.is_player or e.is_human),
				"time": time, "best": RaceManager.format_time(e.best_lap) if e.best_lap > 0.0 else "—", "fastest": e == manager.fastest_entry,
				"points": Tournament.points_for(k + 1, true) if scored else (0 if e.finished or e.retired else -1),
				"out": e.disqualified or e.retired})
		return out

	func _draw() -> void:
		var list := rows()
		var n := list.size()
		if n == 0:
			return
		var w := minf(size.x, 980.0)
		var x0 := (size.x - w) * 0.5
		var head_h := 26.0
		var row_h := clampf((size.y - head_h) / n, 24.0, 46.0)
		var gap := minf(row_h * 0.12, 4.0)
		var f := Retro.display(800)
		var body := Retro.body(600)
		var fs := int(clampf(row_h * 0.44, 12.0, 20.0))
		var c_time := x0 + w - 420.0
		var c_best := x0 + w - 230.0
		var c_points := x0 + w - 24.0
		for h: Array in [[x0 + 14.0, "POS", HORIZONTAL_ALIGNMENT_LEFT, 60.0], [x0 + 86.0, "PILOTO", HORIZONTAL_ALIGNMENT_LEFT, 300.0],
				[c_time - 60.0, "TEMPO", HORIZONTAL_ALIGNMENT_RIGHT, 200.0], [c_best - 60.0, "MELHOR VOLTA", HORIZONTAL_ALIGNMENT_RIGHT, 160.0],
				[c_points - 120.0, "PONTOS", HORIZONTAL_ALIGNMENT_RIGHT, 120.0]]:
			draw_string(f, Vector2(float(h[0]), 16.0), str(h[1]), h[2], float(h[3]), 10, Retro.c("muted"))
		var medal := [Color("ffd319"), Color("d6dbe4"), Color("e08a4a")]
		for k in n:
			var r: Dictionary = list[k]
			var rect := Rect2(x0, head_h + k * row_h, w, row_h - gap)
			var out := bool(r["out"])
			var racing := int(r["points"]) < 0
			var a := 0.55 if out else 1.0
			Screen._row_frame(self, rect, bool(r["mine"]), k == 0 and not racing and not out, a)
			var base := rect.position.y + rect.size.y * 0.5 + fs * 0.36
			var pos_col: Color = medal[k] if k < 3 and not racing and not out else Retro.c("text_2")
			draw_string(f, Vector2(rect.position.x + 14.0, base), str(r["pos"]), HORIZONTAL_ALIGNMENT_LEFT, -1, fs + 2, Color(pos_col, a))
			var name := str(r["name"])
			var name_w := c_time - 80.0 - (x0 + 86.0)
			var name_col := Retro.c("accent_2") if r["mine"] else (Retro.c("text_2") if r["bot"] else Retro.c("text"))
			draw_string(body, Vector2(rect.position.x + 86.0, base), name, HORIZONTAL_ALIGNMENT_LEFT, name_w, fs, Color(name_col, a))
			var tag := "BOT" if r["bot"] else ("VOCÊ" if r["mine"] else "")
			if tag != "":
				var nw := minf(body.get_string_size(name, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x, name_w)
				draw_string(f, Vector2(rect.position.x + 86.0 + nw + 10.0, base - 1.0), tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 9,
					Color(Retro.c("accent_2") if r["mine"] else Retro.c("muted"), a))
			draw_string(f, Vector2(c_time - 60.0, base), str(r["time"]), HORIZONTAL_ALIGNMENT_RIGHT, 200.0, fs - 2,
				Color(Retro.c("warn") if racing else Retro.c("text_2"), a))
			draw_string(f, Vector2(c_best - 60.0, base), str(r["best"]), HORIZONTAL_ALIGNMENT_RIGHT, 160.0, fs - 2,
				Color(Retro.FASTEST if r["fastest"] else Retro.c("text_2"), a))
			var points := int(r["points"])
			draw_string(f, Vector2(c_points - 120.0, base), "—" if racing else "+%d" % points, HORIZONTAL_ALIGNMENT_RIGHT, 120.0, fs + 2,
				Color(Retro.c("muted") if racing or points <= 0 else Retro.c("good"), a))


## O quadro do placar (desenhado): posição, piloto, resultado da corrida, pontos ganhos e total.
class Board extends Control:
	const Screen := preload("res://scripts/ui/tournament_screen.gd")
	var rows: Array = []
	var my_id := ""
	var final := false
	## Setas de subiu/desceu (não na primeira corrida: ainda não havia ordem).
	var arrows := true
	var prizes := {}
	var t := 0.0
	## O placar ainda não chegou (os outros estão correndo).
	var waiting := false

	func _ready() -> void:
		clip_contents = true
		Retro.events.changed.connect(queue_redraw)

	static func _ease(x: float) -> float:
		return Screen._ease(x)

	func _draw() -> void:
		var n := rows.size()
		if n == 0:
			if waiting:
				draw_string(Retro.body(600), Vector2(0.0, size.y * 0.4), "O placar do torneio aparece quando todos terminarem a corrida.",
					HORIZONTAL_ALIGNMENT_CENTER, size.x, 16, Retro.c("text_2"))
			return
		var w := minf(size.x, 980.0)
		var x0 := (size.x - w) * 0.5
		var head_h := 26.0
		var row_h := clampf((size.y - head_h) / n, 24.0, 46.0)
		var gap := minf(row_h * 0.12, 4.0)
		var f := Retro.display(800)
		var body := Retro.body(600)
		var fs := int(clampf(row_h * 0.44, 12.0, 20.0))
		# Colunas
		var c_pos := x0 + 14.0
		var c_name := x0 + 86.0
		var c_last := x0 + w - 300.0
		var c_gain := x0 + w - 190.0
		var c_total := x0 + w - 24.0
		# Pneus que restam a cada jogador (torneio em andamento)
		var show_tyres := not final and rows.any(func(row: Variant) -> bool:
			return row is Dictionary and TyreStock.limited(TyreStock.clean(row.get("tyres"))))
		var c_tyres := c_last - 236.0
		var name_w := c_last - c_name - (250.0 if show_tyres else 90.0)
		if show_tyres:
			draw_string(f, Vector2(c_tyres, 16.0), "PNEUS QUE RESTAM", HORIZONTAL_ALIGNMENT_LEFT, 160.0, 10, Retro.c("muted"))
		for h: Array in [[c_pos, "POS", HORIZONTAL_ALIGNMENT_LEFT, 60.0], [c_name, "PILOTO", HORIZONTAL_ALIGNMENT_LEFT, 300.0],
				[c_last - 60.0, "CORRIDA", HORIZONTAL_ALIGNMENT_RIGHT, 100.0], [c_gain - 60.0, "GANHOU", HORIZONTAL_ALIGNMENT_RIGHT, 100.0],
				[c_total - 120.0, "PONTOS", HORIZONTAL_ALIGNMENT_RIGHT, 120.0]]:
			draw_string(f, Vector2(float(h[0]), 16.0), str(h[1]), h[2], float(h[3]), 10, Retro.c("muted"))
		var count := _ease((t - Screen.T_COUNT_START) / Screen.T_COUNT)
		var move := _ease((t - Screen.T_MOVE_START) / Screen.T_MOVE)
		for k in n:
			var r: Dictionary = rows[k]
			var pos := int(r.get("pos", k + 1))
			var prev := int(r.get("prev_pos", pos))
			var slot := lerpf(float(prev - 1), float(pos - 1), move)
			var appear := _ease((t - (prev - 1) * 0.04) / Screen.T_IN)
			var y := head_h + slot * row_h
			var rect := Rect2(x0 + (1.0 - appear) * 60.0, y, w, row_h - gap)
			var mine := str(r.get("key", "")) == my_id
			var bot := bool(r.get("bot", false))
			var left := bool(r.get("left", false))
			var a := appear * (0.55 if left else 1.0)
			var shown_pos := pos if move > 0.5 else prev
			var leader := shown_pos == 1
			Screen._row_frame(self, rect, mine, leader, a)
			var base := rect.position.y + rect.size.y * 0.5 + fs * 0.36
			var medal := [Color("ffd319"), Color("d6dbe4"), Color("e08a4a")]
			var pos_col: Color = medal[shown_pos - 1] if shown_pos <= 3 else Retro.c("text_2")
			draw_string(f, Vector2(rect.position.x + 14.0, base), str(shown_pos), HORIZONTAL_ALIGNMENT_LEFT, -1, fs + 2, Color(pos_col, a))
			# Subiu ou desceu (depois que as linhas trocam de lugar)
			if arrows and move >= 1.0 and prev != pos:
				var up := pos < prev
				draw_string(f, Vector2(rect.position.x + 46.0, base), ("▲%d" if up else "▼%d") % absi(prev - pos), HORIZONTAL_ALIGNMENT_LEFT, -1,
					maxi(fs - 6, 9), Color(Retro.c("good") if up else Retro.c("bad"), a))
			var name := str(r.get("name", ""))
			var name_col := Retro.c("accent_2") if mine else (Retro.c("text_2") if bot else Retro.c("text"))
			draw_string(body, Vector2(rect.position.x + 86.0, base), name, HORIZONTAL_ALIGNMENT_LEFT, name_w, fs, Color(name_col, a))
			# Pneus: uma bolinha da cor do composto e quantos jogos restam (zero em vermelho)
			var stock := TyreStock.clean(r.get("tyres")) if show_tyres else []
			if TyreStock.limited(stock):
				for c in 3:
					var tx := c_tyres + c * 50.0 + (rect.position.x - x0)
					var col: Color = Retro.ctx(CarConfig.COMPOUND_COLORS[c])
					var n_left := int(stock[c])
					draw_arc(Vector2(tx + 8.0, rect.position.y + rect.size.y * 0.5), 6.0, 0.0, TAU, 20, Color(col, a * (1.0 if n_left > 0 else 0.4)), 2.5, true)
					draw_string(f, Vector2(tx + 19.0, base), str(n_left), HORIZONTAL_ALIGNMENT_LEFT, -1, fs - 3,
						Color(Retro.c("text") if n_left > 0 else Retro.c("bad"), a))
			var tag := "BOT" if bot else ("SAIU" if left else ("VOCÊ" if mine else ""))
			if tag != "":
				var nw := minf(body.get_string_size(name, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x, name_w)
				draw_string(f, Vector2(rect.position.x + 86.0 + nw + 10.0, base - 1.0), tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 9,
					Color(Retro.c("accent_2") if mine else Retro.c("muted"), a))
			# Resultado desta corrida
			var last := int(r.get("last_pos", 0))
			var last_text := "P%d" % last if last > 0 else "—"
			draw_string(f, Vector2(c_last - 60.0 + (rect.position.x - x0), base), last_text, HORIZONTAL_ALIGNMENT_RIGHT, 100.0, fs - 2,
				Color(Retro.c("text_2"), a))
			if bool(r.get("fastest", false)):
				draw_string(f, Vector2(c_last + 46.0 + (rect.position.x - x0), base), "⏱", HORIZONTAL_ALIGNMENT_LEFT, -1, fs - 2, Color(Retro.FASTEST, a))
			# Pontos ganhos: aparecem e, enquanto o total conta, vão sumindo para dentro dele
			var gained := int(r.get("gained", 0))
			var points := int(r.get("points", 0))
			var before := int(r.get("prev_points", points - gained))
			if gained > 0 and t > Screen.T_COUNT_START - 0.4:
				var pop := _ease((t - (Screen.T_COUNT_START - 0.4)) / 0.3)
				draw_string(f, Vector2(c_gain - 60.0 + (rect.position.x - x0), base - (1.0 - pop) * 8.0), "+%d" % gained, HORIZONTAL_ALIGNMENT_RIGHT, 100.0, fs,
					Color(Retro.c("good"), a * pop * lerpf(1.0, 0.45, count)))
			var value := int(round(lerpf(float(before), float(points), count)))
			var bump := 1.0 + 0.18 * sin(count * PI) if gained > 0 else 1.0
			draw_string(f, Vector2(c_total - 120.0 + (rect.position.x - x0), base + (bump - 1.0) * 4.0), str(value), HORIZONTAL_ALIGNMENT_RIGHT, 120.0,
				int((fs + 4) * bump), Color(Color("ffcf4a") if leader and move >= 1.0 else Retro.c("text"), a))
			# Fim do torneio: créditos de quem ganhou prêmio
			if final and move >= 1.0 and prizes.has(str(r.get("key", ""))):
				draw_string(body, Vector2(c_last - 250.0, base), "+%s %s" % [PlayerProfile.format_credits(int(prizes[str(r.get("key", ""))])),
					ShopCatalog.CURRENCY], HORIZONTAL_ALIGNMENT_RIGHT, 180.0, fs - 4, Color(Retro.c("good"), a))
