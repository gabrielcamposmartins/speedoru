extends CanvasLayer
## Placar do torneio: a tela entre as corridas, igual para todos os jogadores da sala. O servidor
## manda as linhas já somadas (Tournament.apply_round); aqui elas entram na ordem de ANTES da
## corrida, os pontos ganhos aparecem ao lado ("+18") e os totais sobem contando; depois as linhas
## trocam de lugar até a ordem nova. Embaixo, a próxima pista e a contagem para a largada (ou
## "PRÓXIMA CORRIDA": quando todos pedem, o intervalo acaba). Na última corrida, o campeão, os
## créditos do torneio e o botão de voltar à sala.
##
## `data` é a mensagem "tournament" do servidor: {round, total, track, next, rows, final, wait, in,
## prizes}. `delay` segura a tela (o pódio da corrida aparece antes).
##
## Sem class_name: quem usa carrega com preload.

signal closed

const Tournament := preload("res://scripts/net/tournament.gd")
const PAD := preload("res://scripts/ui/pad_hints.gd")

## Tempos da animação (s, a partir de a tela aparecer).
const T_IN := 0.5
const T_COUNT_START := 0.9
const T_COUNT := 1.6
const T_MOVE_START := 2.9
const T_MOVE := 0.9

var data := {}
var my_id := ""
var delay := 0.0
## Tempo desde que a tela apareceu (os testes adiantam).
var t := 0.0

var _root: Control
var _board: Board
var _next_label: Label
var _button: Button
var _left := 0.0
var _shown := false
var _ready_sent := false
var _confetti_done := false


func _ready() -> void:
	layer = 112
	process_mode = Node.PROCESS_MODE_ALWAYS
	_left = float(data.get("in", Tournament.BREAK_TIME))
	visible = false
	if delay <= 0.0:
		_show()


func _process(delta: float) -> void:
	if not _shown:
		delay -= delta
		if delay <= 0.0:
			_show()
		return
	t += delta
	_board.t = t
	_board.queue_redraw()
	if bool(data.get("final", false)):
		if not _confetti_done and t > T_MOVE_START + T_MOVE:
			_confetti_done = true
			add_child(Confetti.new())
		return
	_left = maxf(_left - delta, 0.0)
	_next_label.text = "PRÓXIMA: %s  ·  larga em %d s" % [RaceSettings.track_name(str(data.get("next", ""))).to_upper(), ceili(_left)]


## Aparece: fecha o pódio que ainda estiver aberto e monta o placar.
func _show() -> void:
	if _shown:
		return
	_shown = true
	visible = true
	for n in get_tree().root.get_children():
		if n is PodiumScreen:
			(n as PodiumScreen)._close()
	_build()


func _build() -> void:
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.theme = Retro.theme()
	add_child(_root)
	_root.add_child(Retro.backdrop(0.93))
	var final := bool(data.get("final", false))
	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_FULL_RECT)
	box.offset_left = 120
	box.offset_right = -120
	box.offset_top = 36
	box.offset_bottom = -30
	box.add_theme_constant_override("separation", 10)
	_root.add_child(box)
	var kicker := Label.new()
	kicker.text = "TORNEIO  ·  CORRIDA %d DE %d  ·  %s" % [int(data.get("round", 1)), int(data.get("total", 1)),
		RaceSettings.track_name(str(data.get("track", "monza"))).to_upper()]
	kicker.theme_type_variation = "RetroKicker"
	kicker.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(kicker)
	var title := Label.new()
	title.text = "RESULTADO FINAL" if final else "PLACAR"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_override("font", Retro.display(900))
	title.add_theme_font_size_override("font_size", 40)
	title.add_theme_color_override("font_color", Color("ffcf4a") if final else Retro.c("text"))
	box.add_child(title)
	_board = Board.new()
	_board.rows = data.get("rows", [])
	_board.my_id = my_id
	_board.final = final
	_board.arrows = int(data.get("round", 1)) > 1
	_board.prizes = data.get("prizes", {}) if data.get("prizes") is Dictionary else {}
	_board.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(_board)
	var foot := HBoxContainer.new()
	foot.alignment = BoxContainer.ALIGNMENT_CENTER
	foot.add_theme_constant_override("separation", 18)
	box.add_child(foot)
	_next_label = Label.new()
	_next_label.add_theme_font_override("font", Retro.display(800))
	_next_label.add_theme_font_size_override("font_size", 18)
	_next_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	foot.add_child(_next_label)
	_button = Button.new()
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
	else:
		_button.text = "PRÓXIMA CORRIDA"
		_button.pressed.connect(_ask_next)
	PAD.attach(_button, JOY_BUTTON_A, "badge", 22.0)
	_button.grab_focus.call_deferred()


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
	if _shown and is_instance_valid(_button) and not bool(data.get("final", false)):
		_button.text = ("AGUARDANDO OS OUTROS… %d/%d" if _ready_sent else "PRÓXIMA CORRIDA  %d/%d") % [ready, needed]


## Fim do torneio: volta para a sala (se ainda está na cena da corrida, sai dela).
func _leave() -> void:
	var scene := get_tree().current_scene
	var manager := scene.get_node_or_null("RaceManager") as RaceManager if scene else null
	closed.emit()
	queue_free()
	if manager and manager.net == RaceManager.Net.CLIENT:
		manager.restart(false)


func _unhandled_input(event: InputEvent) -> void:
	if not _shown:
		return
	# A tela fica por cima de tudo: nada passa para a corrida ou o menu embaixo
	if event.is_action_pressed("ui_cancel") or event.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()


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

	func _ready() -> void:
		clip_contents = true
		Retro.events.changed.connect(queue_redraw)

	static func _ease(x: float) -> float:
		x = clampf(x, 0.0, 1.0)
		return x * x * (3.0 - 2.0 * x)

	func _draw() -> void:
		var n := rows.size()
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
		# Colunas
		var c_pos := x0 + 14.0
		var c_name := x0 + 86.0
		var c_last := x0 + w - 300.0
		var c_gain := x0 + w - 190.0
		var c_total := x0 + w - 24.0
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
			draw_rect(rect, Color(Retro.c("surface_2"), 0.75 * a))
			if mine:
				draw_rect(rect, Color(Retro.c("accent_2"), 0.16 * a))
				draw_rect(rect, Color(Retro.c("accent_2"), a), false, 2.0)
			elif leader:
				draw_rect(rect, Color(Color("ffcf4a"), 0.8 * a), false, 1.5)
			else:
				draw_rect(rect, Color(Retro.line(1), a), false, 1.0)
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
			draw_string(body, Vector2(rect.position.x + 86.0, base), name, HORIZONTAL_ALIGNMENT_LEFT, c_last - c_name - 90.0, fs, Color(name_col, a))
			var tag := "BOT" if bot else ("SAIU" if left else ("VOCÊ" if mine else ""))
			if tag != "":
				var nw := minf(body.get_string_size(name, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x, c_last - c_name - 90.0)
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
