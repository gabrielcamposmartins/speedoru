class_name GalleryPanel
extends HBoxContainer
## Galeria: a coleção do jogador (não vende nada), no mesmo layout do Estúdio: coluna de abas só
## com ícones (um por tipo colecionável) e grade de 2 colunas com opções do mesmo tamanho.
##
## Responde "o que me falta e onde consigo": cada peça mostra a arte, a raridade e o estado
## ("✓" sua, "FALTA", "GRÁTIS"). Clicar numa peça mostra no carro como ficaria (sem equipar; a
## câmera vai até a peça) e o cartão de detalhes: nome, raridade e roleta onde cai (com o estado, a
## chance exata e quanto devolve se sair repetida no tooltip). O botão Equipar (se for sua) ou Ir à
## loja (se faltar) fica embaixo da paginação.

const TYPE_ICONS := {"part": "parts", "kit": "kit", "decal": "decals", "boost": "boost", "neon": "neon", "trail": "trail", "fx": "fx", "signal": "signal",
	"title": "title", "icon": "icon", "banner": "banner"}
## Abas cujo pictograma é desenhado no código (StudioPanel.IconTab), sem imagem na folha "abas"
## (nenhuma hoje: a dos body kits ganhou o pictograma dela).
const CODE_ICONS: Array[String] = []
const CardArt := preload("res://scripts/ui/card_art.gd")
const IconAtlas := preload("res://scripts/ui/icon_atlas.gd")
const PAGED_BOX := preload("res://scripts/ui/paged_box.gd")

var type := "part"
var selected_id := ""
## Menu principal (prévia no carro); pode ser null.
var menu: Node
## Chamado com o id da roleta quando o jogador quer ir à loja girar.
var on_go_shop: Callable

var _profile: PlayerProfile
var _tabs: VBoxContainer
var _title: Label
var _note: Label
var _details: VBoxContainer
## O botão do item escolhido (Equipar / Girar na roleta…): fica embaixo da paginação.
var _action: VBoxContainer
var _grid: GridContainer
## Sub-abas da aba Peças (um botão por tipo de peça; a aberta é StudioPanel.part_slot), fora da paginação.
var _subtabs: HFlowContainer
## Garagem do menu (ligar antes do setup): a grade de peças fica num paginador no lugar da rolagem
## e a coluna de abas em outro, compacto (como no Estúdio: StudioPanel.paged).
var paged := false
var pager: PAGED_BOX
var tabs_pager: PAGED_BOX
## Altura reservada ao cartão de detalhes quando a grade é paginada. O cartão só existe com uma peça
## escolhida e muda de altura de peça para peça; sem a reserva, cada clique numa peça mudava o
## espaço da grade e as páginas eram refeitas (a peça clicada ia parar em outra página). Se algum
## cartão passar da reserva ela cresce uma vez e fica.
const DETAILS_HEIGHT := 92.0
const ACTION_HEIGHT := 34.0
var _details_height := DETAILS_HEIGHT


func setup(p_menu: Node = null) -> void:
	menu = p_menu
	_profile = get_node("/root/Profile") as PlayerProfile
	add_theme_constant_override("separation", 10)
	_tabs = VBoxContainer.new()
	_tabs.add_theme_constant_override("separation", 6)
	if paged:
		tabs_pager = PAGED_BOX.new()
		tabs_pager.name = "TabsPager"
		tabs_pager.compact = true
		add_child(tabs_pager)
		tabs_pager.set_content(_tabs)
	else:
		add_child(_tabs)
	var right := VBoxContainer.new()
	right.add_theme_constant_override("separation", 8)
	add_child(right)
	_title = Label.new()
	_title.add_theme_font_override("font", Retro.display(800))
	_title.add_theme_font_size_override("font_size", 14)
	right.add_child(_title)
	_note = Label.new()
	_note.theme_type_variation = "RetroMuted"
	_note.add_theme_font_size_override("font_size", 12)
	right.add_child(_note)
	_subtabs = HFlowContainer.new()
	_subtabs.name = "PartTabs"
	_subtabs.add_theme_constant_override("h_separation", 4)
	_subtabs.add_theme_constant_override("v_separation", 4)
	_subtabs.visible = false
	right.add_child(_subtabs)
	_details = VBoxContainer.new()
	_details.add_theme_constant_override("separation", 4)
	_details.custom_minimum_size = Vector2(StudioPanel.TILE.x * 2 + 8, _details_height if paged else 0.0)
	right.add_child(_details)
	_grid = GridContainer.new()
	_grid.columns = 2
	_grid.add_theme_constant_override("h_separation", 8)
	_grid.add_theme_constant_override("v_separation", 8)
	if paged:
		pager = PAGED_BOX.new()
		pager.name = "Pager"
		pager.prev_button = PAGED_BOX.PAD.LT
		pager.next_button = PAGED_BOX.PAD.RT
		pager.size_flags_vertical = Control.SIZE_EXPAND_FILL
		right.add_child(pager)
		pager.set_content(_grid)
	else:
		right.add_child(_grid)
	# (altura reservada mesmo sem item escolhido: a grade não muda de tamanho a cada clique)
	_action = VBoxContainer.new()
	_action.name = "Action"
	_action.custom_minimum_size = Vector2(0, ACTION_HEIGHT)
	right.add_child(_action)
	if not _profile.changed.is_connected(_rebuild_deferred):
		_profile.changed.connect(_rebuild_deferred)
	_rebuild()


func _rebuild_deferred() -> void:
	_rebuild.call_deferred()


func _rebuild() -> void:
	StudioPanel.keep_scroll(self)
	for c in _tabs.get_children():
		c.queue_free()
	for t in ShopCatalog.TYPES:
		var tab := StudioPanel.IconTab.new()
		tab.icon_kind = TYPE_ICONS[t[0]]
		var count := _profile.collection_count(t[0])
		tab.tooltip_text = t[1]
		tab.tip_text = "%d de %d na sua coleção (as que vêm com o jogo não contam)." % [count.x, count.y]
		tab.selected = t[0] == type
		tab.tint = Retro.c("text_2")
		tab.pressed.connect(func() -> void:
			# (outro tipo: as peças recomeçam da primeira página)
			if pager and type != t[0]:
				pager.reset()
			type = t[0]
			selected_id = ""
			_rebuild())
		_tabs.add_child(tab)
		if tabs_pager and tab.selected:
			tabs_pager.reveal(tab)
	var count := _profile.collection_count(type)
	_title.text = str(ShopCatalog.type_info(type)[1]).to_upper()
	_note.text = "%d de %d · as que vêm com o jogo não contam" % [count.x, count.y]
	_build_details()
	for c in _grid.get_children():
		c.queue_free()
	for c in _subtabs.get_children():
		c.queue_free()
	_subtabs.visible = false
	var ids := ShopCatalog.items_of_type(type)
	if type == "part":
		_build_parts(ids)
		return
	for id in ids:
		_grid.add_child(_tile(id))


## Peças por tipo (como no Estúdio): uma sub-aba por lugar do carro e, na grade, as peças do lugar
## aberto; a nota diz quantas a conta tem (as que vêm com o jogo não contam).
func _build_parts(ids: Array[String]) -> void:
	var present := []
	for id in ids:
		var s := str(ShopCatalog.item(id).get("slot", ""))
		if s != "" and not s in present:
			present.append(s)
	var slots := StudioPanel.part_tab_slots(present)
	if slots.is_empty():
		return
	if not StudioPanel.part_slot in slots:
		StudioPanel.part_slot = slots[0]
	var counts := {}
	for s: String in slots:
		var have := 0
		var total := 0
		for id in ids:
			if str(ShopCatalog.item(id).get("slot", "")) == s and not ShopCatalog.is_free(id):
				total += 1
				have += 1 if _profile.owns(id) else 0
		counts[s] = "%d de %d" % [have, total]
	StudioPanel.fill_part_tabs(_subtabs, slots, StudioPanel.part_slot, counts, func(s: String) -> void:
		if s == StudioPanel.part_slot:
			return
		StudioPanel.part_slot = s
		selected_id = ""
		if pager:
			pager.reset()
		_rebuild())
	var slot: String = StudioPanel.part_slot
	_note.text = "%s · %s · as que vêm com o jogo não contam" % [StudioPanel.part_name(slot), counts[slot]]
	for id in ids:
		if str(ShopCatalog.item(id).get("slot", "")) == slot:
			_grid.add_child(_tile(id))


func _tile(id: String) -> StudioPanel.OptionTile:
	var it := ShopCatalog.item(id)
	var owned := _profile.owns(id)
	var t := StudioPanel.OptionTile.new()
	t.item_id = id
	t.title = it["name"]
	match it["type"]:
		"livery":
			t.art_kind = "livery"
		"boost", "neon":
			t.art_kind = "glow"
		"trail", "fx":
			t.art_kind = "trail"
		"signal", "title", "icon", "banner":
			t.art_kind = it["type"]
		"part":
			t.art_kind = "part"
			t.part_slot = it["slot"]
			t.part_variant = it["variant"]
		"kit":
			# (a arte do kit é a silhueta da cabine dele)
			t.art_kind = "part"
			t.part_slot = "halo"
			t.part_variant = str(ShopCatalog.kit_parts(id).get("halo", ""))
		"decal":
			t.art_kind = "decal"
			t.decal = CarDecals.texture(ShopCatalog.decal_of(id))
			t.color = Color.WHITE
		_:
			t.art_kind = "color"
	var cols := ShopCatalog.colors_of(id)
	if not cols.is_empty() and it["type"] != "decal":
		t.color = cols[0]
	t.selected = id == selected_id
	t.dim = not owned
	if ShopCatalog.is_free(id):
		t.badge = "GRÁTIS"
		t.badge_color = Retro.c("muted")
	elif owned:
		# Só de um lado (conta no servidor ou este aparelho): o selo diz qual
		var origin := _profile.badge_of(id)
		t.badge = "✓" if origin[0] == "" else "✓ " + str(origin[0])
		t.badge_color = Retro.c("good") if origin[0] == "" else Retro.c(origin[1])
	elif _profile.known(id):
		# Ganha do outro lado (SÓ ONLINE / SÓ OFFLINE): não dá para usar agora
		t.badge = _profile.badge_of(id)[0]
		t.badge_color = Retro.c("muted")
	else:
		t.badge = "FALTA"
		t.badge_color = ShopCatalog.RARITY_COLORS[it["rarity"]]
	t.tip_text = "Clique para ver no carro."
	t.tip_rows = _tip_rows(id, owned)
	t.pressed.connect(_select.bind(id))
	return t


func _tip_rows(id: String, owned: bool) -> Array:
	if ShopCatalog.is_free(id):
		return [["Estado", "já vem com o jogo", Retro.c("muted")]]
	var it := ShopCatalog.item(id)
	var rows := [
		["Raridade", ShopCatalog.RARITY_NAMES[it["rarity"]], ShopCatalog.RARITY_COLORS[it["rarity"]]],
		["Estado", "sua" if owned else "falta", Retro.c("good") if owned else Retro.c("warn")],
	]
	var where := _where(id)
	if where != "":
		rows.append(["Coleção", where, Retro.c(_profile.badge_of(id)[1])])
	if ShopCatalog.is_exclusive(id):
		rows.append(["Origem", "exclusivo: conquistas, missões da semana e roleta do vencedor"])
		return rows
	rows.append_array([
		["Roleta", ShopCatalog.ROULETTES[it["roulette"]]["name"]],
		["Chance", ShopPanel._pct(ShopCatalog.chance_of(id)) + " por giro"],
		["Repetida", "devolve %s" % PlayerProfile.format_credits(ShopCatalog.refund_of(id))],
	])
	return rows


## Em qual coleção está um item que só um lado tem ("" = nos dois, grátis, não tem ou não se sabe).
func _where(id: String) -> String:
	match _profile.origin(id):
		"account":
			return "só na conta do servidor" + ("" if _profile.owns(id) else " (conecte para usar)")
		"device":
			return "só neste aparelho" + ("" if _profile.owns(id) else " (este servidor não aceita)")
	return ""


func _select(id: String) -> void:
	selected_id = id
	if menu and menu.has_method("preview_item"):
		menu.preview_item(id)
	_rebuild()


## Cartão de detalhes da peça selecionada.
## Confere se o cartão de detalhes coube na altura reservada (um quadro depois, com os textos já
## quebrados em linhas); se não coube, a reserva cresce.
func _fit_details() -> void:
	if not paged or not is_inside_tree():
		return
	await get_tree().process_frame
	if not is_instance_valid(_details):
		return
	var need := 0.0
	var count := 0
	for c in _details.get_children():
		var ctl := c as Control
		if ctl == null or ctl.is_queued_for_deletion() or not ctl.visible:
			continue
		need += ctl.get_combined_minimum_size().y
		count += 1
	need += float(_details.get_theme_constant("separation")) * maxi(count - 1, 0)
	if need > _details_height + 0.5:
		_details_height = ceilf(need)
		_details.custom_minimum_size.y = _details_height


func _build_details() -> void:
	_fit_details()
	for c in _details.get_children():
		c.queue_free()
	for c in _action.get_children():
		c.queue_free()
	if selected_id == "":
		var hint := Label.new()
		hint.text = "Clique numa peça para ver no carro."
		hint.theme_type_variation = "RetroMuted"
		_details.add_child(hint)
		return
	var it := ShopCatalog.item(selected_id)
	var free := ShopCatalog.is_free(selected_id)
	var owned := _profile.owns(selected_id)
	var name_l := Label.new()
	name_l.text = it["name"]
	name_l.add_theme_font_override("font", Retro.body(700))
	name_l.add_theme_font_size_override("font_size", 17)
	_details.add_child(name_l)
	var rarity_l := StudioPanel.TipLabel.new()
	rarity_l.add_theme_font_override("font", Retro.display(700))
	rarity_l.add_theme_font_size_override("font_size", 11)
	if free:
		rarity_l.text = "GRÁTIS · JÁ VEM COM O JOGO"
		rarity_l.add_theme_color_override("font_color", Retro.c("muted"))
	else:
		rarity_l.text = "%s · %s" % [str(ShopCatalog.RARITY_NAMES[it["rarity"]]).to_upper(), str(ShopCatalog.ROULETTES[it["roulette"]]["name"]).to_upper()]
		rarity_l.add_theme_color_override("font_color", ShopCatalog.RARITY_COLORS[it["rarity"]])
	_details.add_child(rarity_l)
	if not free:
		# (estado, chance por giro e devolução da repetida: no tooltip da raridade)
		var state := "✓ Sua" if owned else "Falta"
		if _where(selected_id) != "":
			state = ("✓ Sua, " if owned else "Sua, ") + _where(selected_id)
		var tip_rows := [["Estado", state, Retro.c("good") if owned else Retro.c("text_2")]]
		if ShopCatalog.is_exclusive(selected_id):
			tip_rows.append(["Como ganhar", "prêmio exclusivo (conquistas, missões da semana e roleta do vencedor)"])
		else:
			tip_rows.append(["Chance por giro", ShopPanel._pct(ShopCatalog.chance_of(selected_id))])
			tip_rows.append(["Repetida devolve", PlayerProfile.format_credits(ShopCatalog.refund_of(selected_id))])
		rarity_l.mouse_filter = Control.MOUSE_FILTER_STOP
		rarity_l.tooltip_text = rarity_l.text
		rarity_l.make_tip = func() -> Control: return Retro.make_tooltip(str(it["name"]), "", tip_rows)
	if it["type"] == "kit":
		# Body kit: o carro inteiro. Diz quais peças vêm e quantas a conta já tem
		var kit := ShopCatalog.kit_parts(selected_id)
		var have := 0
		var names := []   # linhas do tooltip: [lugar, nome da peça, cor (verde = já sua)]
		for slot: String in kit:
			var mine: bool = _profile.owns(PlayerProfile.part_item(slot, str(kit[slot])))
			names.append([CarPartCatalog.slot_label(slot), CarPartCatalog.variant_label(slot, str(kit[slot])) + (" ✓" if mine else ""),
				Retro.c("good") if mine else Retro.c("text_2")])
			if mine:
				have += 1
		var kl := StudioPanel.TipLabel.new()
		kl.text = "O carro inteiro: %d peças (%d já suas). Quem ganha o kit ganha todas." % [kit.size(), have]
		# (os nomes das peças ficam no tooltip: passe o mouse)
		kl.mouse_filter = Control.MOUSE_FILTER_STOP
		kl.tooltip_text = "Peças do kit"
		kl.make_tip = func() -> Control: return Retro.make_tooltip("Peças do " + str(it["name"]), "", names)
		kl.theme_type_variation = "RetroMuted"
		kl.add_theme_font_size_override("font_size", 12)
		kl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_details.add_child(kl)
	if it["type"] == "part":
		var st := Label.new()
		st.text = _stats_text(it["slot"], it["variant"])
		st.theme_type_variation = "RetroMuted"
		st.add_theme_font_size_override("font_size", 12)
		_details.add_child(st)
	var b := Button.new()
	b.custom_minimum_size = Vector2(0, 34)
	if it["type"] == "title":
		b.text = "Escolha o título no seu perfil online" if owned else "Prêmio exclusivo"
		b.disabled = true
	elif it["type"] in ["icon", "banner"] and owned and str(_profile.equipped.get("card_" + str(it["type"]), "")) == ("" if free else selected_id):
		b.text = "✓ NO SEU CARD"
		b.disabled = true
	elif not owned and _profile.known(selected_id):
		b.text = "Conecte para usar" if _profile.mode == "local" else "Só vale offline"
		b.disabled = true
	elif not owned and ShopCatalog.is_exclusive(selected_id):
		b.text = "Prêmio exclusivo"
		b.disabled = true
	elif owned:
		b.text = "EQUIPAR"
		b.theme_type_variation = "PrimaryButton"
		b.add_theme_font_size_override("font_size", 12)
		b.pressed.connect(_equip.bind(selected_id))
	else:
		b.text = "Girar na %s" % ShopCatalog.ROULETTES[it["roulette"]]["name"]
		b.pressed.connect(func() -> void:
			if on_go_shop.is_valid():
				on_go_shop.call(it["roulette"]))
	b.name = "ActionButton"
	_action.add_child(b)
	var sep := HSeparator.new()
	sep.add_theme_constant_override("separation", 10)
	_details.add_child(sep)


func _equip(id: String) -> void:
	var it := ShopCatalog.item(id)
	var cols := ShopCatalog.colors_of(id)
	match it["type"]:
		"livery":
			_profile.equip_livery(id)
		"neon":
			_profile.equip_color("neon", cols[0])
			_profile.set_neon(true)
		"part":
			_profile.equip_part(it["slot"], it["variant"])
		"kit":
			# O carro inteiro: equipa as oito peças do kit
			var kit := ShopCatalog.kit_parts(id)
			for slot: String in kit:
				_profile.equip_part(slot, str(kit[slot]))
		"trail":
			_profile.equip_trail(id)
		"fx":
			_profile.equip_fx(id)
		"signal":
			_profile.equip_signal(id)
		"title":
			pass
		"icon", "banner":
			_profile.equip_card(it["type"], id)
		"decal":
			# Nas laterais (o lugar mais visível); o Estúdio troca de lugar, cor, posição e tamanho
			_profile.set_decal("sidepods", ShopCatalog.decal_of(id))
		_:
			_profile.equip_color(it["type"], cols[0])


func _stats_text(slot: String, variant: String) -> String:
	var st := CarPartCatalog.variant_stats(slot, variant)
	if st.is_empty():
		return "Peça de referência"
	var parts := PackedStringArray()
	if st.has("downforce"):
		parts.append("downforce %+.2f m²" % st["downforce"])
	if st.has("drag"):
		parts.append("arrasto %+.2f m²" % st["drag"])
	if st.has("balance"):
		parts.append("balanço %+d%%" % roundi(st["balance"] * 100.0))
	return ", ".join(parts)


## Cartão de uma peça (usado no resultado do giro da loja, grande).
class ItemCard extends Control:
	var item_id := ""
	var owned := false
	var big := false

	func _ready() -> void:
		custom_minimum_size = Vector2(300, 260) if big else Vector2(176, 168)
		mouse_filter = Control.MOUSE_FILTER_PASS
		Retro.events.changed.connect(queue_redraw)
		PartSilhouette.notifier().rendered.connect(queue_redraw)

	func _draw() -> void:
		var it := ShopCatalog.item(item_id)
		var free := ShopCatalog.is_free(item_id)
		var rarity := -1 if free else int(it["rarity"])
		var rc: Color = Retro.c("muted") if rarity < 0 else ShopCatalog.RARITY_COLORS[rarity]
		var r := Rect2(Vector2.ZERO, size)
		Retro.draw_panel(self, r, 0.9, owned and rarity >= 3)
		draw_rect(Rect2(0, 0, size.x, 3), rc)
		var s := 1.7 if big else 1.0
		var art := Rect2(10 * s, 12 * s, size.x - 20 * s, 66 * s)
		ItemCard.draw_art(self, item_id, art, owned)
		var stamp := "GRÁTIS" if free else str(ShopCatalog.RARITY_NAMES[rarity]).to_upper()
		var font := Retro.display(800)
		var fs := int(10 * s)
		var w := font.get_string_size(stamp, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + 14
		var st := Rect2(art.position + Vector2(4, 4), Vector2(w, 16 * s))
		draw_rect(st, Color(Retro.c("bg"), 0.85))
		draw_rect(st, rc, false, 1.0)
		draw_string(font, st.position + Vector2(7, 12 * s), stamp, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, rc)
		var y := art.end.y + 18 * s
		draw_string(Retro.body(700), Vector2(10 * s, y), it.get("name", item_id), HORIZONTAL_ALIGNMENT_LEFT, size.x - 20 * s,
			int(14 * s), Retro.c("text"))
		y += 15 * s
		var type_name: String = ShopCatalog.type_info(it.get("type", ""))[1]
		draw_string(Retro.body(500), Vector2(10 * s, y), type_name, HORIZONTAL_ALIGNMENT_LEFT, -1, int(11 * s), Retro.c("muted"))
		y += 18 * s
		var body := Retro.body(600)
		if free:
			draw_string(body, Vector2(10 * s, y), "Já vem com o jogo", HORIZONTAL_ALIGNMENT_LEFT, -1, int(12 * s), Retro.c("text_2"))
		elif owned:
			draw_string(body, Vector2(10 * s, y), "✓ Sua", HORIZONTAL_ALIGNMENT_LEFT, -1, int(13 * s), Retro.c("good"))
			draw_string(body, Vector2(10 * s, y + 15 * s), "repetida devolve %s" % PlayerProfile.format_credits(ShopCatalog.refund_of(item_id)),
				HORIZONTAL_ALIGNMENT_LEFT, -1, int(11 * s), Retro.c("muted"))

	## Arte de uma peça: pintura = faixas diagonais; cor = disco com brilho; peça = silhueta branca
	## (o nome do lugar enquanto ela não fica pronta).
	static func draw_art(ci: CanvasItem, id: String, art: Rect2, owned: bool) -> void:
		var it := ShopCatalog.item(id)
		ci.draw_rect(art, Color(Retro.c("bg"), 0.7))
		var dim := 1.0 if owned or ShopCatalog.is_free(id) else 0.55
		var cols := ShopCatalog.colors_of(id)
		match it.get("type", ""):
			"livery":
				var w := art.size.x
				var k := art.size.y * 0.35
				var xs := [0.0, w * 0.45, w * 0.72, w]
				for i in 3:
					var a: float = xs[i]
					var b: float = xs[i + 1]
					ci.draw_colored_polygon(PackedVector2Array([art.position + Vector2(a + (k if i > 0 else 0.0), 0),
						art.position + Vector2(b + (k if i < 2 else 0.0), 0), art.position + Vector2(b, art.size.y),
						art.position + Vector2(a, art.size.y)]), Color(cols[i], dim))
			"decal":
				var tex := CarDecals.texture(ShopCatalog.decal_of(id))
				if tex:
					var aspect := float(tex.get_width()) / maxf(tex.get_height(), 1.0)
					var box := art.grow(-8.0)
					var w := minf(box.size.x, box.size.y * aspect)
					ci.draw_texture_rect(tex, Rect2(box.get_center() - Vector2(w, w / aspect) * 0.5, Vector2(w, w / aspect)), false,
						Color(1, 1, 1, dim))
			"trail", "fx":
				# Abaixo do selo de raridade
				CarParticles.draw_icon(ci, ShopCatalog.effect_of(id), Rect2(art.position.x, art.position.y + art.size.y * 0.22,
					art.size.x, art.size.y * 0.78), dim)
			"signal":
				StudioPanel.draw_signal_art(ci, Rect2(art.position.x, art.position.y + art.size.y * 0.22, art.size.x,
					art.size.y * 0.78), ShopCatalog.signal_of(id), dim)
			"title":
				StudioPanel.draw_title_art(ci, Rect2(art.position.x, art.position.y + art.size.y * 0.22, art.size.x,
					art.size.y * 0.78), ShopCatalog.title_of(id), dim)
			"icon":
				CardArt.icon(ci, ShopCatalog.card_art(id, "icon"), Rect2(art.position.x, art.position.y + art.size.y * 0.2, art.size.x,
					art.size.y * 0.8), dim)
			"banner":
				CardArt.banner(ci, ShopCatalog.card_art(id, "banner"), Rect2(art.position.x + 6.0, art.position.y + art.size.y * 0.32,
					art.size.x - 12.0, art.size.y * 0.6), dim)
			"kit":
				# A silhueta da cabine do kit, abaixo do selo de raridade
				var kbox := Rect2(art.position.x + 8.0, art.position.y + art.size.y * 0.32, art.size.x - 16.0, art.size.y * 0.6)
				if not PartSilhouette.draw(ci, "halo", str(ShopCatalog.kit_parts(id).get("halo", "")), kbox, Color(1, 1, 1, dim)):
					ci.draw_string(Retro.display(800), art.position + Vector2(0, art.size.y * 0.62), "BODY KIT", HORIZONTAL_ALIGNMENT_CENTER,
						art.size.x, int(art.size.y * 0.2), Color(Retro.c("accent_2"), dim))
			"part":
				# Abaixo do selo de raridade
				var box := Rect2(art.position.x + 8.0, art.position.y + art.size.y * 0.32, art.size.x - 16.0, art.size.y * 0.6)
				if not PartSilhouette.draw(ci, it["slot"], it["variant"], box, Color(1, 1, 1, dim)):
					ci.draw_string(Retro.display(800), art.position + Vector2(0, art.size.y * 0.62),
						CarPartCatalog.slot_label(it["slot"]).to_upper(), HORIZONTAL_ALIGNMENT_CENTER, art.size.x,
						int(art.size.y * 0.2), Color(Retro.c("accent_2"), dim))
			_:
				var c := art.get_center()
				var rad := art.size.y * 0.36
				# Brilho do boost e neon: a imagem em cinza da folha tingida com a cor do item
				if it["type"] in ["boost", "neon"] and IconAtlas.draw_fit(ci, "loja", it["type"],
						Rect2(art.position.x + 6.0, art.position.y + art.size.y * 0.24, art.size.x - 12.0, art.size.y * 0.72), Color(cols[0], dim)):
					return
				if it["type"] in ["boost", "neon"]:
					for g in 4:
						ci.draw_circle(c, rad * (1.6 - g * 0.15), Color(cols[0], 0.08 * dim))
				ci.draw_circle(c, rad, Color(cols[0], dim))
				ci.draw_arc(c, rad, 0, TAU, 40, Color(0, 0, 0, 0.4), 2.0)
