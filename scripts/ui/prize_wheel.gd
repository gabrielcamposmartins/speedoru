class_name PrizeWheel
extends CanvasLayer
## Roleta do vencedor (tela final de corrida online, 1º lugar): uma roda com as fatias de
## ShopCatalog.WINNER_WHEEL no tamanho das chances (5% exclusivo, 50% 500 créditos, 30% 1.000
## créditos, 15% ticket). Pede o sorteio ao servidor ("race_spin") girando rápido; quando a resposta
## chega, desacelera e para dentro da fatia sorteada, e mostra o prêmio (o item exclusivo no cartão
## da Galeria, com confetes).
## Visual: holofote e raios girando atrás, roda com sombra, fatias em degradê separadas por filetes
## dourados, aro dourado com lâmpadas (correm enquanto gira, piscam todas quando para), pinos na borda
## que o ponteiro vai batendo (ele balança e faz o tique), miolo dourado com o troféu, a fatia
## ganhadora pulsando e, embaixo, a legenda com a chance de cada prêmio enquanto gira.

signal closed

const SPIN_TIME := 3.6
const SLICE_COLORS := [Color("ffd84d"), Color("2f9bff"), Color("b14dff"), Color("3dfc9a")]
const IconAtlas := preload("res://scripts/ui/icon_atlas.gd")
## Ícone de cada prêmio na fatia (folha "loja").
const SLICE_ICONS := {"exclusive": "roulette_exclusive", "credits": "credits", "ticket": "ticket"}
## Aro: lâmpadas e pinos em volta da roda.
const BULBS := 28
const PEGS := 24
## Dourado do aro, dos filetes, dos pinos e do ponteiro (escuro, médio, claro).
const GOLD := [Color("8a5a12"), Color("e8b33a"), Color("fff0a8")]
## Intervalo mínimo entre dois tiques do ponteiro (s): girando rápido os pinos passam aos montes.
const TICK_GAP := 0.045

## Testes/offline: resultado já sorteado (pula o pedido ao servidor).
var preset := {}
var result := {}
var _angle := 0.0
var _speed := 9.0
var _t := 0.0
var _start_angle := 0.0
var _target := 0.0
var _landing := false
var _done := false
var _last_slice := -1
## Relógio da animação (s), último pino que passou pelo ponteiro, quanto o ponteiro está tombado (0 a
## 1, volta sozinho) e quando foi o último tique.
var _time := 0.0
var _last_peg := -1
var _flick := 0.0
var _tick_at := -1.0
## Depois que para (0 a 1): a roda sobe e diminui um pouco para o prêmio caber embaixo.
var _shrink := 0.0
var _wheel: Control
var _status: Label


func _ready() -> void:
	layer = 115
	process_mode = Node.PROCESS_MODE_ALWAYS
	var bg := Retro.backdrop(0.9)
	bg.theme = Retro.theme()
	add_child(bg)
	_wheel = Control.new()
	_wheel.set_anchors_preset(Control.PRESET_FULL_RECT)
	_wheel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_wheel.draw.connect(_draw_wheel)
	bg.add_child(_wheel)
	_status = Label.new()
	_status.text = "Girando…"
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_status.position.y -= 90
	_status.theme_type_variation = "RetroMuted"
	bg.add_child(_status)
	if preset.is_empty():
		_ask.call_deferred()
	else:
		_land(preset)


func _ask() -> void:
	var net := get_node_or_null("/root/Net")
	if net == null:
		_fail("Sem conexão com o servidor.")
		return
	var res: Dictionary = await net.request("race_spin", {})
	if not is_inside_tree():
		return
	if not res.get("ok", false):
		_fail(str(res.get("error", "A roleta não respondeu.")))
		return
	_land(res)


func _fail(msg: String) -> void:
	_done = true
	_speed = 0.0
	_status.text = msg
	_add_close()


## Começa a desacelerar até o meio (com folga) da fatia sorteada, debaixo do ponteiro (em cima).
func _land(res: Dictionary) -> void:
	result = res
	var k := int(res.get("slice", 0))
	var a0 := 0.0
	for j in k:
		a0 += float(ShopCatalog.WINNER_WHEEL[j][1]) / 100.0 * TAU
	var w := float(ShopCatalog.WINNER_WHEEL[k][1]) / 100.0 * TAU
	var inside := a0 + w * randf_range(0.2, 0.8)
	# O ponteiro fica em −π/2; a roda girou _angle: a fatia sob o ponteiro é −π/2 − _angle
	var want := -PI * 0.5 - inside
	var turns := 4.0 * TAU
	_start_angle = _angle
	_target = _angle + turns + fposmod(want - _angle, TAU)
	_t = 0.0
	_landing = true


func _process(delta: float) -> void:
	_time += delta
	_flick = maxf(_flick - delta * 7.0, 0.0)
	if _done and not _landing and not result.is_empty():
		_shrink = move_toward(_shrink, 1.0, delta * 2.5)
	if _done and not _landing:
		_wheel.queue_redraw()
		return
	if _landing:
		_t += delta
		var u := clampf(_t / SPIN_TIME, 0.0, 1.0)
		_angle = lerpf(_start_angle, _target, 1.0 - pow(1.0 - u, 3.0))
		if u >= 1.0:
			_landing = false
			_done = true
			_reveal()
	else:
		_angle += _speed * delta
	_last_slice = _slice_under()
	# Cada pino que passa pelo ponteiro: ele tomba um pouco e faz o tique (com um intervalo mínimo)
	var peg := int(fposmod(-PI * 0.5 - _angle, TAU) / (TAU / PEGS))
	if peg != _last_peg:
		_last_peg = peg
		_flick = 1.0
		if _time - _tick_at >= TICK_GAP:
			_tick_at = _time
			UiSounds.play(self, UiSounds.tick(), -19.0, randf_range(0.96, 1.06))
	_wheel.queue_redraw()


func _slice_under() -> int:
	var a := fposmod(-PI * 0.5 - _angle, TAU)
	var acc := 0.0
	for k in ShopCatalog.WINNER_WHEEL.size():
		acc += float(ShopCatalog.WINNER_WHEEL[k][1]) / 100.0 * TAU
		if a < acc:
			return k
	return ShopCatalog.WINNER_WHEEL.size() - 1


static func slice_label(k: int) -> String:
	var s: Array = ShopCatalog.WINNER_WHEEL[k]
	match str(s[0]):
		"exclusive":
			return "EXCLUSIVO"
		"credits":
			return "%s" % PlayerProfile.format_credits(int(s[2]))
		"ticket":
			return "TICKET"
	return ""


## Pontos de um setor (a fatia) da roda, de [param a] a [param a] + [param w], com o centro primeiro.
static func _sector(c: Vector2, r: float, a: float, w: float) -> PackedVector2Array:
	var pts := PackedVector2Array([c])
	var steps := maxi(int(w / 0.04), 2)
	for q in steps + 1:
		pts.append(c + Vector2.from_angle(a + w * q / steps) * r)
	return pts


## Texto com contorno escuro, centrado em (0, 0) do transform atual.
func _label(text: String, size: int, color: Color, y := 0.0) -> void:
	var font := Retro.display(900)
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var at := Vector2(-w * 0.5, y + size * 0.35)
	_wheel.draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, maxi(4, size / 3), Color(0.04, 0.03, 0.1, 0.9))
	_wheel.draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)


func _draw_wheel() -> void:
	var vp := _wheel.size
	var s := smoothstep(0.0, 1.0, _shrink)
	var c := Vector2(vp.x * 0.5, vp.y * lerpf(0.45, 0.37, s))
	var r := minf(vp.x, vp.y) * lerpf(0.25, 0.205, s)
	var won := _done and not _landing and not result.is_empty()
	var win_k := int(result.get("slice", -1)) if won else -1
	var pulse := 0.5 + 0.5 * sin(_time * 7.0)
	# Escurece o fundo e acende um holofote atrás da roda
	_wheel.draw_rect(Rect2(Vector2.ZERO, vp), Color(0, 0, 0, 0.35))
	var spot: Color = SLICE_COLORS[win_k] if won else Retro.c("accent")
	for g in 7:
		_wheel.draw_circle(c, r * (2.3 - g * 0.18), Color(spot, 0.035 + (0.02 if won else 0.0)))
	# Raios de luz girando devagar (mais fortes quando sai o prêmio)
	var rays := 14
	for k in rays:
		var ra := _time * 0.25 + TAU * k / rays
		_wheel.draw_colored_polygon(PackedVector2Array([c, c + Vector2.from_angle(ra - 0.07) * r * 2.6,
			c + Vector2.from_angle(ra + 0.07) * r * 2.6]), Color(spot.lightened(0.3), 0.06 if won else 0.04))
	# Título
	# (com a roda menor, depois que para, o subtítulo sai: o prêmio aparece embaixo)
	Retro.draw_glow_text(_wheel, Retro.display(900), Vector2(0, c.y - r - lerpf(100.0, 84.0, s)), "ROLETA DO VENCEDOR",
		HORIZONTAL_ALIGNMENT_CENTER, vp.x, 34, Retro.c("text"), Retro.c("accent"))
	if s < 0.99:
		_wheel.draw_string(Retro.display(800), Vector2(0, c.y - r - 74), "1º LUGAR · O PRÊMIO É SEU", HORIZONTAL_ALIGNMENT_CENTER, vp.x, 13,
			Color(GOLD[2], 0.9 * (1.0 - s)))
	# Sombra e fundo da roda
	_wheel.draw_circle(c + Vector2(0, r * 0.07), r + 30, Color(0, 0, 0, 0.45))
	_wheel.draw_circle(c, r + 26, Color(0.05, 0.04, 0.09))
	# Fatias: degradê do centro (escuro) para a borda (claro), com um brilho perto da borda
	var a := _angle
	var starts := []
	for k in ShopCatalog.WINNER_WHEEL.size():
		var w := float(ShopCatalog.WINNER_WHEEL[k][1]) / 100.0 * TAU
		starts.append(a)
		var pts := _sector(c, r, a, w)
		var col: Color = SLICE_COLORS[k]
		var cols := PackedColorArray()
		cols.append(col.darkened(0.5))
		for q in pts.size() - 1:
			cols.append(col.lightened(0.08))
		_wheel.draw_polygon(pts, cols)
		var band := PackedVector2Array()
		var steps := maxi(int(w / 0.04), 2)
		for q in steps + 1:
			band.append(c + Vector2.from_angle(a + w * q / steps) * r * 0.9)
		_wheel.draw_polyline(band, Color(1, 1, 1, 0.16), r * 0.07)
		# O exclusivo brilha de leve o tempo todo
		if str(ShopCatalog.WINNER_WHEEL[k][0]) == "exclusive":
			_wheel.draw_colored_polygon(pts, Color(1, 1, 1, 0.08 + 0.1 * (0.5 + 0.5 * sin(_time * 5.0))))
		if k == win_k:
			_wheel.draw_colored_polygon(pts, Color(1, 1, 1, 0.12 + 0.22 * pulse))
		a += w
	# Conteúdo de cada fatia: ícone e nome (as largas com o nome deitado ao longo da borda; a estreita,
	# do exclusivo, com o nome ao longo do raio e o ícone perto da borda)
	for k in ShopCatalog.WINNER_WHEEL.size():
		var w := float(ShopCatalog.WINNER_WHEEL[k][1]) / 100.0 * TAU
		var mid: float = starts[k] + w * 0.5
		var kind := str(ShopCatalog.WINNER_WHEEL[k][0])
		var icon_id: String = SLICE_ICONS.get(kind, "")
		var narrow := w < 0.7
		var isz := clampf(w * r * 0.5, r * 0.16, r * 0.3) if not narrow else minf(w * r * 0.85, r * 0.2)
		var icon_at := c + Vector2.from_angle(mid) * r * (0.84 if narrow else 0.4)
		if icon_id != "":
			IconAtlas.draw_fit(_wheel, "loja", icon_id, Rect2(icon_at - Vector2(isz, isz) * 0.5, Vector2(isz, isz)))
		if narrow:
			var rot := mid
			var flip := cos(rot) < 0.0
			if flip:
				rot += PI
			_wheel.draw_set_transform(c + Vector2.from_angle(mid) * r * 0.5, rot, Vector2.ONE)
			_label(slice_label(k), 13, Color.WHITE)
		else:
			var rot := mid + PI * 0.5
			var up := cos(rot) >= 0.0
			if not up:
				rot += PI
			_wheel.draw_set_transform(c + Vector2.from_angle(mid) * r * 0.7, rot, Vector2.ONE)
			if kind == "credits":
				_label(slice_label(k), 26, Color.WHITE, -6.0 if up else 6.0)
				_label("CRÉDITOS", 11, Color(1, 1, 1, 0.85), 14.0 if up else -18.0)
			else:
				_label(slice_label(k), 22, Color.WHITE)
		_wheel.draw_set_transform_matrix(Transform2D.IDENTITY)
	# Filetes dourados entre as fatias
	for k in starts.size():
		var d := Vector2.from_angle(starts[k])
		_wheel.draw_line(c + d * r * 0.16, c + d * r, GOLD[0], 5.0, true)
		_wheel.draw_line(c + d * r * 0.16, c + d * r, GOLD[1], 2.5, true)
	# Contorno da fatia ganhadora
	if win_k >= 0:
		var ww := float(ShopCatalog.WINNER_WHEEL[win_k][1]) / 100.0 * TAU
		var edge := _sector(c, r - 2.0, starts[win_k], ww)
		edge.append(c)
		_wheel.draw_polyline(edge, Color(GOLD[2], 0.6 + 0.4 * pulse), 4.0, true)
	# Aro dourado com as lâmpadas
	_wheel.draw_arc(c, r + 13, 0, TAU, 128, GOLD[0], 22.0, true)
	_wheel.draw_arc(c, r + 13, 0, TAU, 128, GOLD[1], 16.0, true)
	_wheel.draw_arc(c, r + 18, 0, TAU, 128, Color(GOLD[2], 0.55), 2.0, true)
	_wheel.draw_arc(c, r + 3, 0, TAU, 128, GOLD[0], 3.0, true)
	var chase := int(_time * 14.0)
	for i in BULBS:
		var p := c + Vector2.from_angle(TAU * i / BULBS - PI * 0.5) * (r + 13)
		var lit: bool
		if won:
			lit = (i + int(_time * 4.0)) % 2 == 0
		else:
			lit = (i + chase) % 4 == 0 or (_done and (i + chase) % 2 == 0)
		if lit:
			_wheel.draw_circle(p, 9.0, Color(1.0, 0.9, 0.55, 0.25))
			_wheel.draw_circle(p, 5.0, Color(1.0, 0.97, 0.8))
		else:
			_wheel.draw_circle(p, 4.5, Color(0.45, 0.3, 0.1))
	# Pinos na borda (giram com a roda: o ponteiro bate neles)
	for i in PEGS:
		var p := c + Vector2.from_angle(_angle + TAU * i / PEGS) * (r - 7.0)
		_wheel.draw_circle(p, 4.2, GOLD[0])
		_wheel.draw_circle(p - Vector2(0.8, 0.8), 2.8, GOLD[2])
	# Miolo dourado com o troféu
	_wheel.draw_circle(c, r * 0.19, GOLD[0])
	_wheel.draw_circle(c, r * 0.17, GOLD[1])
	_wheel.draw_circle(c, r * 0.13, Color(0.08, 0.06, 0.14))
	_wheel.draw_arc(c, r * 0.155, PI * 1.1, PI * 1.65, 16, Color(GOLD[2], 0.8), 2.0, true)
	if not IconAtlas.draw_fit(_wheel, "perfil_icones", "trophy", Rect2(c - Vector2.ONE * r * 0.11, Vector2.ONE * r * 0.22)):
		_wheel.draw_circle(c, r * 0.05, GOLD[1])
	# Ponteiro dourado em cima: tomba quando um pino passa e volta
	var top := c + Vector2(0, -r - 18)
	_wheel.draw_set_transform(top, -_flick * 0.35, Vector2.ONE)
	var arrow := PackedVector2Array([Vector2(-20, -26), Vector2(20, -26), Vector2(0, 22)])
	_wheel.draw_colored_polygon(PackedVector2Array([Vector2(-23, -29), Vector2(23, -29), Vector2(0, 27)]), Color(0.05, 0.03, 0.08))
	_wheel.draw_colored_polygon(arrow, GOLD[1])
	_wheel.draw_colored_polygon(PackedVector2Array([Vector2(-20, -26), Vector2(0, -26), Vector2(0, 22)]), GOLD[2])
	_wheel.draw_circle(Vector2(0, -15), 6.0, GOLD[0])
	_wheel.draw_circle(Vector2(0, -15), 3.0, Color(1, 0.4, 0.5))
	_wheel.draw_set_transform_matrix(Transform2D.IDENTITY)
	# Legenda das chances (só enquanto gira: depois o prêmio ocupa a parte de baixo)
	if not _done:
		var font := Retro.display(800)
		var items := []
		var total := 0.0
		for k in ShopCatalog.WINNER_WHEEL.size():
			var txt := "%s  %d%%" % [slice_label(k), roundi(float(ShopCatalog.WINNER_WHEEL[k][1]))]
			var tw := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x + 30.0
			items.append([txt, tw, SLICE_COLORS[k]])
			total += tw + 10.0
		var x := c.x - (total - 10.0) * 0.5
		var y := c.y + r + 46.0
		for it: Array in items:
			var box := Rect2(x, y, float(it[1]), 26)
			_wheel.draw_rect(box, Color(0.05, 0.04, 0.1, 0.85))
			_wheel.draw_rect(box, Color(it[2], 0.8), false, 1.5)
			_wheel.draw_circle(Vector2(x + 12, y + 13), 5.0, it[2])
			_wheel.draw_string(font, Vector2(x + 22, y + 18), str(it[0]), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Retro.c("text"))
			x += float(it[1]) + 10.0


func _reveal() -> void:
	var kind := str(result.get("kind", ""))
	var credits := int(result.get("credits", 0))
	var item := str(result.get("item", ""))
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	get_child(0).add_child(center)
	var box := VBoxContainer.new()
	box.alignment = BoxContainer.ALIGNMENT_END
	box.custom_minimum_size = Vector2(0, get_viewport().get_visible_rect().size.y * 0.92)
	box.add_theme_constant_override("separation", 10)
	center.add_child(box)
	var head := Label.new()
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	head.add_theme_font_override("font", Retro.display(900))
	head.add_theme_font_size_override("font_size", 28)
	head.add_theme_color_override("font_color", Retro.c("good"))
	match kind:
		"exclusive":
			if item != "":
				head.text = "PRÊMIO EXCLUSIVO!" if not bool(result.get("dup", false)) else "EXCLUSIVO REPETIDO · +%s %s" % [
					PlayerProfile.format_credits(int(result.get("refund", 0))), ShopCatalog.CURRENCY]
				head.add_theme_color_override("font_color", ShopCatalog.RARITY_COLORS[4])
			else:
				head.text = "VOCÊ JÁ TEM TODOS OS EXCLUSIVOS · +%s %s" % [PlayerProfile.format_credits(credits), ShopCatalog.CURRENCY]
		"credits":
			head.text = "+%s %s" % [PlayerProfile.format_credits(credits), ShopCatalog.CURRENCY]
		"ticket":
			head.text = "+1 TICKET DA ROLETA DA LOJA"
			head.add_theme_color_override("font_color", SLICE_COLORS[3])
	box.add_child(head)
	_status.text = ""
	if item != "":
		var card := GalleryPanel.ItemCard.new()
		card.item_id = item
		card.owned = true
		card.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		box.add_child(card)
	UiSounds.play(self, UiSounds.prize(4 if kind == "exclusive" else 2), -11.0)
	var confetti := Confetti.new()
	confetti.colors.append_array([SLICE_COLORS[int(result.get("slice", 0))], Retro.c("accent"), Color.WHITE])
	add_child(confetti)
	_add_close(box)


func _add_close(parent: Control = null) -> void:
	var ok := Button.new()
	ok.text = "Fechar"
	ok.custom_minimum_size = Vector2(180, 44)
	ok.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	ok.pressed.connect(_close)
	if parent:
		parent.add_child(ok)
	else:
		var center := CenterContainer.new()
		center.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
		center.position.y -= 50
		get_child(0).add_child(center)
		center.add_child(ok)
	ok.grab_focus.call_deferred()


func _unhandled_input(event: InputEvent) -> void:
	if _done and event.is_action_pressed("ui_cancel"):
		_close()
		get_viewport().set_input_as_handled()


func _close() -> void:
	closed.emit()
	queue_free()
