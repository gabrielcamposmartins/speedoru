extends Control
## Seletor de pneus do HUD da corrida, na parte de baixo da tela: o mesmo componente no grid (o
## pneu da largada, até as luzes apagarem) e nos boxes (o pneu do pit stop). Um cartão por composto
## (macio, médio, duro e chuva) com a cor, o nome, o aviso quando o composto não combina com a
## pista (seco na chuva, chuva no seco) e, em torneio, um contador grande com os jogos daquele
## composto que o piloto ainda tem para o torneio inteiro ("×3"; o de chuva mostra o infinito).
## Composto esgotado fica riscado e não pode ser escolhido. Fora de torneio não há contador: todos
## os compostos são "sem limite".
##
## Os avisos da situação ("AGUARDE AS LUZES APAGAREM", "BOXES · LIMITE 80 KM/H", a distância até a
## vaga) ficam em cima, com os tempos (RaceModeHud.RaceInfo).
##
## Quem decide é o RaceManager (tyre_select_mode, choose_compound, cycle_compound): este painel só
## mostra, anima e toca os sons.
##   * teclado: 1 / 2 / 3 / 4 (ações pit_soft, pit_medium, pit_hard e pit_wet; o segundo jogador da
##     tela dividida usa 8 / 9 / 0 / -);
##   * controle (também na tela dividida): o analógico direito para a direita passa para o próximo
##     pneu e para a esquerda volta ao anterior, enquanto o seletor está aberto;
##   * mouse: clique no cartão.
## Animação: o painel sobe ao abrir, o marcador desliza até o cartão escolhido, o cartão pulsa, o
## esgotado treme quando é pedido e, quando um jogo é gasto, um "−1" sobe e o contador pisca. Sons
## (UiSounds, baixinhos): um toque ao trocar, um aviso grave no esgotado e duas notas quando o jogo
## passa a valer (as luzes apagaram ou o pit stop terminou).
##
## Sem class_name: o HUD carrega com preload.

const TyreStock := preload("res://scripts/net/tyre_stock.gd")
const Weather := preload("res://scripts/race/weather.gd")
const PAD := preload("res://scripts/ui/pad_hints.gd")
const LOCAL_INPUT := preload("res://scripts/race/local_input.gd")

const WIDTH := 580.0
const HEIGHT := 154.0
const CARD := Vector2(132.0, 72.0)
const GAP := 8.0
const CARDS_Y := 28.0
## Cor do aviso de chuva (independe da paleta: é a cor do pneu de chuva).
const RAIN_COLOR := Color(0.35, 0.68, 1.0)

var hud: RaceModeHud
## Modo aberto ("grid" ou "pit") e o último mostrado (para o painel sumir com o mesmo desenho).
var _mode := ""
var _shown := "grid"
var _open := 0.0
var _cursor_x := -1.0
var _pulse := 0.0
var _deny := 0.0
var _deny_card := -1
var _spent := 0.0
var _spent_card := -1
var _stock_seen: Array = []
var _hover := -1
var _was_stopped := false
var _time := 0.0
var _keys: Array = []


func _ready() -> void:
	custom_minimum_size = Vector2(WIDTH, HEIGHT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	hud.manager.tyre_choice.connect(_on_choice)
	mouse_exited.connect(func() -> void: _hover = -1)


## O jogador pediu um composto: pulsa e toca (aceito) ou treme e avisa (esgotado).
func _on_choice(entry: RaceEntry, compound: int, accepted: bool) -> void:
	if entry != hud.my_entry():
		return
	if accepted:
		_pulse = 1.0
		UiSounds.play(self, UiSounds.tyre_move(), -15.0)
	else:
		_deny = 1.0
		_deny_card = TyreStock.CHOICES.find(compound)
		UiSounds.play(self, UiSounds.tyre_denied(), -15.0)


func _process(delta: float) -> void:
	var m := hud.manager
	var e := hud.my_entry()
	var mode := m.tyre_select_mode(e) if e else ""
	if mode != _mode:
		# As luzes apagaram com o seletor do grid aberto: o jogo escolhido passou a valer
		if _mode == "grid" and mode == "" and m.state == RaceManager.State.RACING:
			UiSounds.play(self, UiSounds.tyre_confirm(), -15.0)
		_mode = mode
		if mode != "":
			_shown = mode
			_keys.clear()
	_open = move_toward(_open, 1.0 if mode != "" else 0.0, delta * 5.0)
	visible = _open > 0.001
	mouse_filter = Control.MOUSE_FILTER_STOP if mode != "" else Control.MOUSE_FILTER_IGNORE
	if not visible or e == null:
		return
	_time += delta
	# Pit stop terminou: os pneus novos estão no carro
	if _was_stopped and not e.in_pit_stop and mode == "pit":
		UiSounds.play(self, UiSounds.tyre_confirm(), -15.0)
	_was_stopped = e.in_pit_stop
	# Um jogo foi gasto (torneio): "−1" no cartão e o contador pisca
	if e.tyre_stock != _stock_seen:
		if _stock_seen.size() == 3 and e.tyre_stock.size() == 3:
			for c in 3:
				if int(e.tyre_stock[c]) < int(_stock_seen[c]):
					_spent = 1.0
					_spent_card = TyreStock.CHOICES.find(c)
		_stock_seen = e.tyre_stock.duplicate()
	var target := _card_x(maxi(TyreStock.CHOICES.find(m.selected_compound(e)), 0))
	_cursor_x = target if _cursor_x < 0.0 else lerpf(_cursor_x, target, clampf(delta * 16.0, 0.0, 1.0))
	_pulse = move_toward(_pulse, 0.0, delta * 4.0)
	_deny = move_toward(_deny, 0.0, delta * 3.2)
	_spent = move_toward(_spent, 0.0, delta * 1.3)
	modulate.a = _open
	queue_redraw()


func _card_x(k: int) -> float:
	var total := CARD.x * TyreStock.CHOICES.size() + GAP * (TyreStock.CHOICES.size() - 1)
	return (size.x - total) * 0.5 + (CARD.x + GAP) * k


func _card_at(pos: Vector2) -> int:
	for k in TyreStock.CHOICES.size():
		if Rect2(_card_x(k), CARDS_Y, CARD.x, CARD.y).has_point(pos):
			return k
	return -1


func _gui_input(event: InputEvent) -> void:
	var e := hud.my_entry()
	if e == null or _mode == "":
		return
	if event is InputEventMouseMotion:
		_hover = _card_at((event as InputEventMouseMotion).position)
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var k := _card_at((event as InputEventMouseButton).position)
		if k >= 0:
			hud.manager.choose_compound(e, TyreStock.CHOICES[k])
			accept_event()


## Tecla de cada cartão para este jogador (o segundo da tela dividida usa 8 / 9 / 0 / -). As do
## jogador principal são as das ações pit_soft / pit_medium / pit_hard / pit_wet (remapeáveis),
## lidas uma vez a cada abertura do seletor.
func _key_labels() -> Array:
	if hud.secondary:
		return ["8", "9", "0", "-"]
	if _keys.is_empty():
		var settings := get_node_or_null("/root/Settings") as GameSettings
		for action: String in ["pit_soft", "pit_medium", "pit_hard", "pit_wet"]:
			var ev: InputEvent = settings.get_binding(action, false) if settings else null
			_keys.append(GameSettings.event_label(ev) if ev else "")
	return _keys


## Como trocar de pneu sem as teclas dos cartões ("" = não há): no controle, o analógico direito.
const STICK_HINT := "analógico direito ◄ ►: trocar o pneu"


func _cycle_hint() -> String:
	var m := hud.manager
	if m.split:
		var scheme: int = RaceSettings.local_devices[1 if hud.secondary else 0]
		return STICK_HINT if scheme >= 2 else ""
	return STICK_HINT if PAD.active else ""


func _draw() -> void:
	var m := hud.manager
	var e := hud.my_entry()
	if e == null or e.car == null:
		return
	var grid := _shown == "grid"
	var rain := m.rain
	var stock := e.tyre_stock
	var limited := TyreStock.limited(stock)
	var selected := m.selected_compound(e)
	var ease_in := 1.0 - pow(1.0 - _open, 3.0)
	# O painel sobe da borda de baixo ao abrir
	draw_set_transform(Vector2(0.0, (1.0 - ease_in) * 18.0))
	# Fundo e título
	var back := Rect2(0, 0, size.x, size.y)
	var accent := RAIN_COLOR if rain else Retro.c("warn")
	draw_rect(back, Color(Retro.c("bg"), 0.7))
	Retro.draw_corners(self, back.grow(1.0), accent, 10.0, 2.0)
	var name_font := Retro.display(800)
	var small := Retro.body(600)
	var title := "PNEUS DA LARGADA" if grid else "PNEUS DO PIT STOP"
	if limited:
		title += " · ESTOQUE DO TORNEIO"
	draw_string(name_font, Vector2(0, 19.0), title, HORIZONTAL_ALIGNMENT_CENTER, size.x, 12, accent)
	var keys := _key_labels()
	var show_keys := not PAD.active or m.split
	for k in TyreStock.CHOICES.size():
		var c: int = TyreStock.CHOICES[k]
		var col: Color = Retro.ctx(CarConfig.COMPOUND_COLORS[c])
		var usable := TyreStock.can_use(stock, c)
		var is_sel := c == selected
		var left := TyreStock.left(stock, c)
		var used := TyreStock.is_used_set(stock, c)
		var r := Rect2(_card_x(k), CARDS_Y, CARD.x, CARD.y)
		if is_sel:
			r = r.grow(1.0 + _pulse * 3.0)
			r.position.y -= 2.0
		if k == _deny_card and _deny > 0.0:
			r.position.x += sin(_deny * 38.0) * 5.0 * _deny
		# Cartão
		if is_sel:
			draw_rect(r.grow(3.0), Color(col, 0.14 + 0.3 * _pulse))
		draw_rect(r, Color(Retro.c("surface"), 0.92))
		if is_sel:
			draw_rect(r, Color(col, 0.2 + 0.25 * _pulse))
		elif k == _hover and usable:
			draw_rect(r, Color(col, 0.1))
		draw_rect(Rect2(r.position, Vector2(r.size.x, 3.0)), Color(col, 1.0 if usable else 0.35))
		draw_rect(r, col if is_sel else Retro.line(1), false, 2.0 if is_sel else 1.0)
		# Pneu: aro na cor do composto
		var hub := Vector2(r.position.x + 22.0, r.position.y + 31.0)
		draw_circle(hub, 14.0, Color(0.03, 0.03, 0.05, 0.95))
		draw_arc(hub, 11.0, 0.0, TAU, 28, Color(col, 1.0 if usable else 0.4), 3.0, true)
		draw_circle(hub, 3.5, Color(Retro.c("text_2"), 0.9 if usable else 0.4))
		# Nome e situação do composto
		var text_col := Retro.c("text") if is_sel else (Retro.c("text_2") if usable else Retro.c("muted"))
		draw_string(name_font, Vector2(r.position.x + 43.0, r.position.y + 25.0), str(CarConfig.COMPOUND_NAMES[c]).to_upper(),
			HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 62.0, 13, text_col)
		var units := "SEM LIMITE"
		var units_col := Retro.c("muted")
		if used:
			units = "USADO %d%%" % roundi(TyreStock.USED_WEAR * 100.0)
			units_col = Retro.c("warn")
		elif left == 0:
			units = "ESGOTADO"
			units_col = Retro.c("bad")
		elif left > 0:
			units = "RESTA" if left == 1 else "RESTAM"
			units_col = Retro.c("warn") if left == 1 else Retro.c("text_2")
		draw_string(small, Vector2(r.position.x + 43.0, r.position.y + 41.0), units, HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 47.0, 11, units_col)
		# Um traço por jogo que resta
		if left > 0:
			for p in mini(left, 5):
				draw_rect(Rect2(r.position.x + 43.0 + p * 9.0, r.position.y + 47.0, 7.0, 3.0), Color(col, 0.9))
		# Contador (torneio): os jogos deste composto que ainda há para o torneio inteiro
		if limited:
			_draw_count(r, k, left, used, usable, name_font)
		# Tecla do cartão
		if show_keys and str(keys[k]) != "":
			var kr := Rect2(r.end.x - 19.0, r.position.y + 7.0, 14.0, 14.0)
			draw_rect(kr, Color(Retro.c("bg"), 0.8))
			draw_rect(kr, Retro.line(1), false, 1.0)
			draw_string(name_font, Vector2(kr.position.x, kr.position.y + 11.0), str(keys[k]), HORIZONTAL_ALIGNMENT_CENTER, kr.size.x, 9,
				Retro.c("text_2"))
		# Composto que não combina com a pista: triângulo de aviso embaixo do pneu
		if usable and Weather.is_wet_tyre(c) != rain:
			var tip := Vector2(r.position.x + 14.0, r.end.y - 19.0)
			draw_colored_polygon(PackedVector2Array([tip, tip + Vector2(8.0, 13.0), tip + Vector2(-8.0, 13.0)]), Retro.c("warn"))
			draw_string(name_font, Vector2(tip.x - 8.0, tip.y + 12.0), "!", HORIZONTAL_ALIGNMENT_CENTER, 16.0, 9, Color(0.05, 0.04, 0.02))
		# Esgotado: apagado e riscado
		if not usable:
			draw_rect(r, Color(Retro.c("bg"), 0.5))
			var start := r.position.x - r.size.y
			while start < r.end.x:
				# Risco em diagonal (sobe para a direita), cortado nas bordas do cartão
				var x0 := maxf(start, r.position.x)
				var x1 := minf(start + r.size.y, r.end.x)
				if x1 > x0:
					draw_line(Vector2(x0, r.end.y - (x0 - start)), Vector2(x1, r.end.y - (x1 - start)), Color(Retro.c("bad"), 0.3), 1.0)
				start += 16.0
		# Jogo gasto: "−1" subindo
		if k == _spent_card and _spent > 0.0:
			draw_string(name_font, Vector2(r.position.x, r.position.y + 8.0 - (1.0 - _spent) * 16.0), "−1 JOGO", HORIZONTAL_ALIGNMENT_CENTER,
				r.size.x, 12, Color(Retro.c("bad"), minf(_spent * 2.0, 1.0)))
	# Marcador que desliza até o cartão escolhido
	var sel_col: Color = Retro.ctx(CarConfig.COMPOUND_COLORS[clampi(selected, 0, CarConfig.COMPOUND_COLORS.size() - 1)])
	var bar_y := CARDS_Y + CARD.y + 3.0
	draw_rect(Rect2(_cursor_x, bar_y, CARD.x, 3.0), sel_col)
	var mid := _cursor_x + CARD.x * 0.5
	draw_colored_polygon(PackedVector2Array([Vector2(mid - 6.0, bar_y + 3.0), Vector2(mid + 6.0, bar_y + 3.0), Vector2(mid, bar_y + 9.0)]), sel_col)
	# Pista e conselho para o composto marcado
	var advice := ""
	var advice_col := Retro.c("text_2")
	var wet_sel := Weather.is_wet_tyre(selected)
	# (a chuva começa e para durante a corrida: a pista molha e seca aos poucos)
	var rain_track := "CHUVA · PISTA MOLHADA" if m.wet >= Weather.WET_LINE else "CHUVA · PISTA MOLHANDO"
	var dry_track := "PISTA SECA" if m.wet < 0.05 else "A CHUVA PAROU · PISTA SECANDO"
	if rain and wet_sel:
		advice = "%s: o pneu de chuva é o certo" % rain_track
		advice_col = RAIN_COLOR
	elif rain:
		advice = "%s: pneu de seco quase não segura" % rain_track
		advice_col = Retro.c("warn")
	elif wet_sel:
		advice = "%s: o pneu de chuva esquenta e acaba depressa" % dry_track
		advice_col = Retro.c("warn")
	elif limited and m.wet < 0.05:
		advice = "TORNEIO: o jogo é gasto quando as luzes apagam" if grid else "TORNEIO: cada jogo novo é descontado do seu estoque"
	else:
		advice = dry_track
	draw_string(small, Vector2(0, bar_y + 24.0), advice, HORIZONTAL_ALIGNMENT_CENTER, size.x, 12, advice_col)
	# Como escolher
	var parts := PackedStringArray()
	var cycle := _cycle_hint()
	if show_keys:
		parts.append("%s %s %s %s ou clique" % keys)
	if cycle != "":
		parts.append(cycle)
	draw_string(small, Vector2(0, bar_y + 40.0), " · ".join(parts), HORIZONTAL_ALIGNMENT_CENTER, size.x, 11, Retro.c("muted"))
	draw_set_transform(Vector2.ZERO)


## Contador do cartão `k` (torneio), à direita: "×" pequeno e o número grande; o pneu de chuva, sem
## limite, mostra o símbolo do infinito. Sem jogos fica vermelho; com um só, amarelo. Quando um jogo
## é gasto o número pisca e cresce por um instante.
func _draw_count(r: Rect2, k: int, left: int, used: bool, usable: bool, font: Font) -> void:
	var right := r.end.x - 9.0
	var base := r.end.y - 11.0
	var col := Retro.c("text")
	if left == 0:
		col = Retro.c("warn") if used else Retro.c("bad")
	elif left == 1:
		col = Retro.c("warn")
	elif not usable:
		col = Retro.c("muted")
	if left < 0:
		# Sem limite: infinito desenhado (duas argolas), para não depender da fonte
		var c := Vector2(right - 13.0, base - 10.0)
		var ring := Color(Retro.c("text_2"), 0.95)
		draw_arc(c - Vector2(5.5, 0.0), 5.5, 0.0, TAU, 20, ring, 2.0, true)
		draw_arc(c + Vector2(5.5, 0.0), 5.5, 0.0, TAU, 20, ring, 2.0, true)
		return
	var flash := _spent if k == _spent_card else 0.0
	var fs := 30 + roundi(8.0 * flash)
	var text := str(left)
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	if flash > 0.0:
		col = col.lerp(Retro.c("bad"), minf(flash * 1.5, 1.0))
	draw_string_outline(font, Vector2(right - w, base), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 4, Color(0.02, 0.02, 0.04, 0.85))
	draw_string(font, Vector2(right - w, base), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
	draw_string(font, Vector2(right - w - 11.0, base - 3.0), "×", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(col, 0.75))
