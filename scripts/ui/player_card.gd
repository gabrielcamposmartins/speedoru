extends Control
## Card de jogador: o banner de fundo, o ícone na moldura (cor da raridade), nome, título, nível e
## comportamento. Aparece na sala de espera, no perfil e no editor do card. O ícone e o banner são
## itens ganhos nas roletas (ShopCatalog, tipos "icon" e "banner"; arte em CardArt).
##
## `data`: {name, title, level, behavior, icon, banner, wins, races} e, na sala, {ready, host,
## spectator, me}. Chaves que faltam somem do desenho (behavior < 0 = sem selo).
##
## Sem class_name: quem usa carrega com preload.

const CardArt := preload("res://scripts/ui/card_art.gd")
const Behavior := preload("res://scripts/net/behavior.gd")

var data := {}:
	set(value):
		data = value
		_refresh()
## Versão baixa (uma linha de detalhes), para listas.
var compact := false:
	set(value):
		compact = value
		_refresh()
## Ícone à direita, com o texto alinhado à direita e o banner espelhado (a versão do menu principal: o
## card do canto de cima à direita e o do perfil). Na sala fica a versão normal, com o ícone à esquerda.
var icon_right := false:
	set(value):
		icon_right = value
		_refresh()
## Só o ícone na moldura (o card minimizado, na garagem).
var icon_only := false:
	set(value):
		icon_only = value
		_refresh()

var _title: TitleLabel
var _t := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_PASS
	clip_contents = true
	Retro.events.changed.connect(queue_redraw)
	_refresh()


func _refresh() -> void:
	custom_minimum_size = Vector2(40, 40) if icon_only else (Vector2(230, 62) if compact else Vector2(280, 92))
	var title := str(data.get("title", ""))
	if title != "" and is_inside_tree() and not icon_only:
		if _title == null:
			_title = TitleLabel.new()
			_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
			add_child(_title)
		_title.font_size = 11 if compact else 12
		_title.grade = maxi(Progression.title_grade(title), 1)
		_title.text = title
		_title.visible = true
	elif _title:
		_title.visible = false
	set_process(CardArt.animated(_banner_art()) and is_inside_tree() and not icon_only)
	queue_redraw()


func _wins_text() -> String:
	return "%d vitória%s" % [int(data.get("wins", 0)), "" if int(data.get("wins", 0)) == 1 else "s"]


func _banner_art() -> String:
	return ShopCatalog.card_art(str(data.get("banner", "")), "banner")


func _process(delta: float) -> void:
	_t += delta
	queue_redraw()


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED or what == NOTIFICATION_ENTER_TREE:
		_refresh.call_deferred()


func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	var h := size.y
	var spectator := bool(data.get("spectator", false))
	var alpha := 0.6 if spectator else 1.0
	var bg := Retro.c("bg")
	var icon_id := str(data.get("icon", ""))
	var rarity := ShopCatalog.card_rarity(icon_id)
	var frame_col: Color = Retro.c("text_2") if rarity < 0 else ShopCatalog.RARITY_COLORS[rarity]
	if icon_only:
		# Só o ícone: um quadrado com a moldura da raridade
		var s := minf(size.x, size.y)
		var sq := Rect2((size.x - s) * 0.5, (size.y - s) * 0.5, s, s)
		draw_rect(sq, Color(bg, 0.9))
		CardArt.icon(self, ShopCatalog.card_art(icon_id, "icon"), sq.grow(-7.0), 1.0)
		draw_rect(sq.grow(-3.0), frame_col, false, 2.0)
		draw_rect(sq, Retro.c("accent_2") if bool(data.get("me", false)) else Retro.line(2), false, 2.0)
		return
	# Fundo: o banner, escurecido do lado do texto para ele ler bem
	CardArt.banner(self, _banner_art(), r, alpha, _t, icon_right)
	var shade := PackedColorArray([Color(bg, 0.82), Color(bg, 0.12), Color(bg, 0.3), Color(bg, 0.9)])
	if icon_right:
		shade = PackedColorArray([Color(bg, 0.12), Color(bg, 0.82), Color(bg, 0.9), Color(bg, 0.3)])
	draw_polygon(PackedVector2Array([r.position, Vector2(r.end.x, 0), r.end, Vector2(0, r.end.y)]), shade)
	# Ícone na moldura (à esquerda; com icon_right, à direita)
	var pad := 7.0 if compact else 9.0
	var fr := Rect2(size.x - h + pad if icon_right else pad, pad, h - pad * 2.0, h - pad * 2.0)
	draw_rect(fr, Color(bg, 0.85))
	CardArt.icon(self, ShopCatalog.card_art(icon_id, "icon"), fr.grow(-3.0), alpha)
	draw_rect(fr, Color(frame_col, alpha), false, 2.0)
	# Nome (com icon_right, a faixa do texto vai de 8 px até antes do ícone, alinhada à direita)
	var x := fr.end.x + (9.0 if compact else 12.0)
	var xr := fr.position.x - (9.0 if compact else 12.0)
	var name_font := Retro.display(800)
	var name_size := 15 if compact else 18
	var name := str(data.get("name", ""))
	var right_room := 34.0 if data.has("ready") or spectator else 8.0
	var y := (20.0 if compact else 27.0)
	var nx := 8.0 if icon_right else x
	var nw := xr - 8.0 if icon_right else size.x - x - right_room
	var align := HORIZONTAL_ALIGNMENT_RIGHT if icon_right else HORIZONTAL_ALIGNMENT_LEFT
	draw_string(name_font, Vector2(nx + 1, y + 1), name, align, nw, name_size, Color(0, 0, 0, 0.6))
	draw_string(name_font, Vector2(nx, y), name, align, nw, name_size,
		Color(Retro.c("accent_2") if bool(data.get("me", false)) else Retro.c("text"), alpha))
	# Título (TitleLabel filho) logo abaixo do nome
	if _title and _title.visible:
		if icon_right:
			# (o TitleLabel desenha a 4 px da borda esquerda dele: encosta o fim do texto em xr)
			var tw := _title.get_combined_minimum_size().x
			_title.position = Vector2(maxf(xr - tw + 4.0, 8.0), y + (3.0 if compact else 5.0))
			_title.size = Vector2(tw, 16)
		else:
			_title.position = Vector2(x, y + (3.0 if compact else 5.0))
			_title.size = Vector2(size.x - x - 8.0, 16)
	# Linha de baixo: nível, comportamento e vitórias
	var by := h - (9.0 if compact else 12.0)
	var small := Retro.display(700)
	var fs := 10 if compact else 11
	var bx := x
	var show_wins := false
	if icon_right:
		# Começa onde a linha inteira termina encostada no ícone
		var total := 0.0
		if data.has("level"):
			total += small.get_string_size("NV %d" % int(data["level"]), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + 10.0
		var sc := int(data.get("behavior", -1))
		if sc >= 0:
			total += small.get_string_size("%d %s" % [sc, Behavior.band_name(sc).to_upper()], HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + 30.0
		# (as vitórias entram quando cabem)
		if not compact and not spectator and data.has("wins"):
			var ww := Retro.body(600).get_string_size(_wins_text(), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			if total + ww <= xr - 16.0:
				total += ww + 10.0
				show_wins = true
		bx = maxf(xr - total + 10.0, 8.0)
	if data.has("level"):
		var lvl := int(data["level"])
		var txt := "NV %d" % lvl
		draw_string(small, Vector2(bx, by), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(Progression.level_color(lvl), alpha))
		bx += small.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + 10.0
	var score := int(data.get("behavior", -1))
	if score >= 0:
		var col := Retro.c(Behavior.band_color_token(score))
		var txt := "%d %s" % [score, Behavior.band_name(score).to_upper()]
		var w := small.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var chip := Rect2(bx, by - fs - 1.0, w + 20.0, fs + 6.0)
		draw_rect(chip, Color(bg, 0.7))
		draw_rect(chip, Color(col, 0.8 * alpha), false, 1.0)
		draw_circle(Vector2(chip.position.x + 7.0, chip.get_center().y), 3.0, Color(col, alpha))
		draw_string(small, Vector2(chip.position.x + 14.0, by), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(col, alpha))
		bx = chip.end.x + 10.0
	if not compact and not spectator and data.has("wins") and (show_wins if icon_right else bx < size.x - 90.0):
		draw_string(Retro.body(600), Vector2(bx, by), _wins_text(),
			HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(Retro.c("text_2"), alpha))
	# Estado na sala (canto direito)
	var mark := ""
	var mark_col := Retro.c("muted")
	if spectator:
		mark = "◉"
		mark_col = Retro.c("accent_2")
	elif data.has("ready"):
		mark = "✔" if bool(data["ready"]) else "…"
		mark_col = Retro.c("good") if bool(data["ready"]) else Retro.c("muted")
	if mark != "":
		draw_string(Retro.body(700), Vector2(size.x - 28.0, 26.0 if compact else 30.0), mark, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, mark_col)
	if bool(data.get("host", false)):
		var tag := "ANFITRIÃO"
		var tw := small.get_string_size(tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 9).x + 10.0
		var tr := Rect2(size.x - tw - 6.0, h - 20.0, tw, 14.0)
		draw_rect(tr, Color(Retro.c("warn"), 0.9))
		draw_string(small, tr.position + Vector2(5, 10.5), tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Retro.c("bg"))
	if spectator and not compact:
		draw_string(small, Vector2(size.x - 92.0, h - 9.0), "OBSERVADOR", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Retro.c("accent_2"))
	# Borda: a sua em destaque
	if bool(data.get("me", false)):
		draw_rect(r, Retro.c("accent_2"), false, 2.0)
	else:
		draw_rect(r, Retro.line(2), false, 1.0)
