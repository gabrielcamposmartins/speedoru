class_name StudioPanel
extends HBoxContainer
## Estúdio: cores livres (seletor + sugestões) e o que a conta tem de peças e decalques. Usado na garagem do menu
## principal (painel à direita, carro em foco) e no painel da garagem durante a corrida (Tab).
##
## Layout compacto (painel da corrida): uma coluna de abas só com ícones (o nome aparece no topo e no
## tooltip) e uma grade de 2 colunas em que toda opção tem o mesmo tamanho (TILE).
## Garagem do menu (list_mode): as categorias viram sub-abas de texto no topo da tela (tab_bar, fora do
## painel), as opções viram linhas numa lista com rolagem vertical (OptionTile.row) e o Estúdio inclui
## o que era da Galeria: o que a conta não tem aparece desativado (clicar mostra no carro e onde ganhar).
## Equipar algo no carro toca a parafusadeira do pit stop. Cores do capacete e do macacão ficam na aba
## Piloto (pilot_panel.gd).
## * Pinturas prontas (grátis) aplicam as 3 cores de uma vez; cada cor (carro, capacete, macacão,
##   rodas) é livre: seletor de qualquer cor e sugestões. Boost e neon: as cores ganhas nas roletas.
## * Aura: o rastro que o carro solta (bolhas, estrelas, fogo no chão…), dos ganhos.
## * Efeitos extras: o efeito que aparece nas trocas de marcha e no limite do giro (fogo de
##   escapamento, raios), dos ganhos, e a cor dele (as opções de ShopCatalog.FX_COLORS).
## * Sons: o som do pedir passagem (o pisca, a Sirene, as buzinas), dos ganhos.
## * Peças: as variantes ganhas (a padrão sempre), com o efeito na aerodinâmica no tooltip, uma
##   sub-aba por tipo de peça (o lugar do carro: asa dianteira, bico, coberturas…); a câmera da
##   garagem vai até a peça da sub-aba aberta.
## * Engenharia: o comportamento do carro (aerodinâmica, freios, pneus, direção, câmbio,
##   suspensão, assistências), com slider, ajuste grosso/fino e explicação de cada parâmetro.
## * Decalques: SVG (padrão ganho ou da pasta do jogador) em cada lugar do carro, com cor livre
##   (seletor), e posição/tamanho/largura/giro numa prévia do lugar (arrastar e roda) ou nos sliders;
##   a câmera da garagem vai até o lugar (focus_request).
## * Skin: exporta o MOLDE (o carro planificado, CarSkinTemplate) para pintar num editor de imagem
##   e importa a pintura (CarSkin), que vale por cima das cores e aparece também online.
## Cada escolha vai para o Profile (que confere e salva) e para o carro na hora.

const CardArt := preload("res://scripts/ui/card_art.gd")
const IconAtlas := preload("res://scripts/ui/icon_atlas.gd")
const PAGED_BOX := preload("res://scripts/ui/paged_box.gd")
## O botão "?" redondo do menu (aqui, o da Skin, que abre a janela de instruções).
const HELP_BUTTON := preload("res://scripts/ui/help_button.gd")

const TILE := Vector2(148, 92)
const CATEGORIES := [
	["engineering", "Engenharia"],
	["livery", "Pinturas"],
	["scheme", "Esquema de pintura"],
	["finish", "Acabamento"],
	["decals", "Decalques"],
	["skin", "Skin (pintura livre)"],
	["primary", "Cor principal"],
	["secondary", "Cor secundária"],
	["accent", "Cor de destaque"],
	["rim", "Cor das rodas"],
	["boost", "Brilho do boost"],
	["neon", "Neon embaixo do carro"],
	["trail", "Aura"],
	["fx", "Efeitos extras"],
	["signal", "Sons"],
	["parts", "Peças"],
]
## Categorias da garagem do menu (list_mode), na ordem das sub-abas (os ícones de IconTab; o nome vai
## no tooltip). Body kits vieram da Galeria. As três cores do carro ficam em Pinturas, nos quadradinhos
## do canto do painel (color_square). O Card (ícones, banners e títulos) é do menu de perfil
## (only_category = "card").
const LIST_CATEGORIES := [
	["engineering", "Engenharia"], ["livery", "Pinturas"], ["scheme", "Esquemas"], ["finish", "Acabamento"], ["rim", "Cor das rodas"],
	["decals", "Decalques"], ["skin", "Skin"], ["parts", "Peças"], ["kit", "Body kits"],
	["boost", "Boost"], ["neon", "Neon"], ["trail", "Aura"], ["fx", "Efeitos extras"], ["signal", "Sons"],
]
## Explicação de cada aba (tooltip).
const CATEGORY_TIPS := {
	"kit": "O carro inteiro de uma vez: as oito peças de um carro de referência. Quem ganha o kit ganha todas.",
	"card": "O seu card de jogador: ícone, banner e título.",
	"engineering": "Comportamento do carro: aerodinâmica, freios, pneus, direção, câmbio, suspensão e assistências. Não muda a aparência.",
	"livery": "Pinturas prontas (grátis). Uma pintura aplica as 3 cores do carro de uma vez.",
	"scheme": "Como as 3 cores se dividem pelo carro: faixas, diagonal, metades, flechas, ondas, camuflagem… Todos vêm com o jogo.",
	"finish": "Acabamento da pintura (brilhante, metálico, perolado, acetinado, fosco, cromado) e das rodas. Todos vêm com o jogo.",
	"decals": "Adesivos SVG nas laterais, no bico, na entrada de ar e na asa traseira, na cor, posição e tamanho que você quiser. Ganhe mais nas roletas ou use os seus próprios SVGs.",
	"skin": "Pinte o carro inteiro num editor de imagem: exporte o molde, pinte por cima e importe. Aparece para todos online.",
	"primary": "Cor principal do carro: qualquer cor.",
	"secondary": "Cor secundária do carro: qualquer cor.",
	"accent": "Cor de destaque (detalhes e faixas): qualquer cor.",
	"helmet": "Cor do capacete do piloto.",
	"suit": "Cor do macacão do piloto.",
	"rim": "Cor das rodas.",
	"boost": "Cor do brilho das rodas, do rastro e das partículas quando o boost está ligado. Ganhe mais cores nas roletas.",
	"neon": "Luz de neon embaixo do carro (fica mais forte à noite). As cores saem nas roletas.",
	"trail": "A aura que o carro solta: bolhas, estrelinhas, fogo no chão… Mais forte em velocidade; aparece para todos online. Saem nas roletas.",
	"fx": "Efeitos que aparecem em momentos da pilotagem: fogo de escapamento e raios nas trocas de marcha e acelerando no limite do giro, na cor que você escolher. Saem nas roletas.",
	"parts": "Peças de desempenho que você ganhou: trocam aderência por velocidade.",
	"signal": "O som do carro ao pedir passagem (tecla X), junto com o pisca dos retrovisores. As buzinas saem nas roletas; a Sirene, com luz vermelha e azul, é prêmio da conquista Interceptor.",
}

var car: F1Car
var category := "engineering"
## Lugar do carro escolhido na aba de decalques.
var decal_slot := "sidepods"

## Ajustes do decalque (sliders): [rótulo, chave, mín, máx, passo, formato, multiplicador, padrão].
const DECAL_SLIDERS := [
	["TAMANHO", "scale", 0.2, 2.5, 0.05, "%d%%", 100.0, 1.0],
	["LARGURA", "stretch", 0.4, 2.5, 0.05, "%d%%", 100.0, 1.0],
	["GIRO", "rot", -180.0, 180.0, 5.0, "%d°", 1.0, 0.0],
	["HORIZONTAL", "x", -1.0, 1.0, 0.02, "%d", 100.0, 0.0],
	["VERTICAL", "y", -1.0, 1.0, 0.02, "%d", 100.0, 0.0],
]
## Lugar do decalque → ponto da câmera da garagem (MainMenu.FOCUS).
const DECAL_FOCUS := {"sidepods": "sidepods", "nose": "nose", "airbox": "airbox", "wing": "rear_wing"}

## Pede à garagem para levar a câmera até um ponto do carro ("" = volta à órbita).
signal focus_request(key: String)
## Abas que acendem a luz no carro da garagem (prévia): o pedido de foco leva o nome da aba.
const LIGHT_PREVIEW := ["boost", "signal"]
## Abas que só levam a câmera da garagem até o lugar do efeito (o pedido de foco leva o nome da aba).
const CAMERA_TABS := ["fx"]
## Sub-abas da aba Peças (Estúdio e Galeria), da frente para a traseira do carro: [lugar, nome curto]
## (o nome inteiro, CarPartCatalog.slot_label, fica no tooltip e na nota). Lugar com peças que não
## está aqui entra no fim, com o nome inteiro.
const PART_TABS := [["front_wing", "Asa dianteira"], ["nose", "Bico"], ["fender_front", "Cob. dianteira"],
	["halo", "Canopy"], ["mirrors", "Retrovisores"], ["sidepods", "Sidepods"], ["engine_cover", "Cob. do motor"],
	["fender_rear", "Cob. traseira"], ["rear_wing", "Asa traseira"], ["rim", "Rodas"]]
## Sub-aba de peças aberta (lugar do carro), a mesma no Estúdio e na Galeria e lembrada entre as
## aberturas do painel ("" = a primeira).
static var part_slot := ""

## Garagem do menu em lista (ligar antes do setup, com tab_bar): ver o comentário do topo.
var list_mode := false
## Lista de uma categoria só, sem abas (o Card no menu de perfil); "" = a garagem.
var only_category := ""
## Engenharia em lista: os grupos abertos (lembrados entre as aberturas; o primeiro começa aberto) e o
## recuo dos ajustes em relação ao item do grupo.
static var open_groups := {"Aerodinâmica": true}
## Garagem em lista: a categoria aberta (lembrada entre as aberturas da garagem; as abas principais da
## garagem, em MenuUI, abrem por ela).
static var last_category := "engineering"
const GROUP_INDENT := 22
## Pinturas em lista: o campo do nome só aparece depois de "Salvar a atual".
var _naming_paint := false
## Onde vão as sub-abas das categorias em list_mode (no topo da tela, fora do painel).
var tab_bar: Container
## Menu principal (prévia no carro do que falta, em list_mode); pode ser null.
var menu: Node
## Chamado com o id da roleta quando o jogador quer ir à loja girar (botão do que falta).
var on_go_shop: Callable
var _scroll: ScrollContainer
## Linha de cima do painel em lista: a nota e, à direita, os quadradinhos de cor da categoria.
var _squares: HBoxContainer
## Embaixo da lista: o item que falta escolhido (nome, raridade, onde ganhar e o botão da roleta).
var _footer: VBoxContainer
var _locked_pick := ""
## Categoria da última montagem (a lista nova entra em cascata só quando ela muda).
var _built_category := ""
## Equipamento visto por último (só o que muda o carro) e a última vez que o jogador clicou: a
## parafusadeira toca quando o carro muda por um clique dele (não por uma atualização do servidor).
var _eq_sig := ""
var _pressed_at := -100000

var _profile: PlayerProfile
var _tabs: VBoxContainer
var _title: Label
var _note: Label
var _grid: GridContainer
## Cores de opção do efeito equipado (abas Efeitos extras e Aura): uma fileira de discos entre a nota e
## a lista, fora da paginação (fica à vista em qualquer página). Escondida nas outras abas.
var _swatches: VBoxContainer
## Sub-abas da aba Peças (um botão por tipo de peça), também fora da paginação.
var _subtabs: HFlowContainer
## Garagem do menu (ligar antes do setup): no lugar da rolagem, a grade de opções fica num
## paginador (`pager`, scripts/ui/paged_box.gd) e a coluna de abas em outro, compacto
## (`tabs_pager`): as abas, o título e a página de opções ficam sempre à vista. O painel precisa de
## altura fixa (SIZE_EXPAND_FILL num lugar com tamanho). Desligado (painel da corrida), tudo fica
## como era: quem rola é o ScrollContainer de fora.
var paged := false
var pager: PAGED_BOX
var tabs_pager: PAGED_BOX
## Aba de decalques: prévia do lugar e sliders (atualizados juntos sem reconstruir a tela).
var _pad: PositionPad
var _decal_sliders := {}
## Selos de origem que aparecem na aba atual (a legenda embaixo da nota explica só esses).
var _origin_shown := {}
var _legend: Label
const ORIGIN_LEGEND := {"CONTA": "só na conta do servidor", "APARELHO": "só neste aparelho",
	"SÓ ONLINE": "na conta, conecte para usar", "SÓ OFFLINE": "só neste aparelho, este servidor não aceita"}


func setup(target: F1Car, _compact := false) -> void:
	car = target
	_profile = get_node("/root/Profile") as PlayerProfile
	add_theme_constant_override("separation", 10)
	_tabs = VBoxContainer.new()
	_tabs.add_theme_constant_override("separation", 6)
	if list_mode:
		# (as abas são as principais da garagem, montadas pelo MenuUI em tab_bar; a coluna de ícones nem
		# entra na árvore)
		paged = false
		category = only_category if only_category != "" else last_category
		_eq_sig = _equip_signature()
		tree_exiting.connect(_tabs.queue_free)
	elif paged:
		tabs_pager = PAGED_BOX.new()
		tabs_pager.name = "TabsPager"
		tabs_pager.compact = true
		add_child(tabs_pager)
		tabs_pager.set_content(_tabs)
	else:
		add_child(_tabs)
	var right := VBoxContainer.new()
	right.add_theme_constant_override("separation", 8)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(right)
	_title = Label.new()
	_title.add_theme_font_override("font", Retro.display(800))
	_title.add_theme_font_size_override("font_size", 14)
	_title.add_theme_color_override("font_color", Retro.c("text"))
	right.add_child(_title)
	_note = Label.new()
	_note.theme_type_variation = "RetroMuted"
	_note.add_theme_font_size_override("font_size", 12)
	if list_mode:
		var head := HBoxContainer.new()
		head.name = "ListHead"
		head.add_theme_constant_override("separation", 6)
		right.add_child(head)
		_note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_note.clip_text = true
		_note.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		head.add_child(_note)
		_squares = HBoxContainer.new()
		_squares.name = "ColorSquares"
		_squares.add_theme_constant_override("separation", 4)
		# (à direita mesmo sem a nota ao lado)
		_squares.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_squares.alignment = BoxContainer.ALIGNMENT_END
		head.add_child(_squares)
	else:
		right.add_child(_note)
	_legend = Label.new()
	_legend.theme_type_variation = "RetroMuted"
	_legend.add_theme_font_size_override("font_size", 11)
	_legend.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_legend.visible = false
	right.add_child(_legend)
	_swatches = VBoxContainer.new()
	_swatches.name = "EffectColors"
	_swatches.add_theme_constant_override("separation", 4)
	_swatches.visible = false
	right.add_child(_swatches)
	_subtabs = HFlowContainer.new()
	_subtabs.name = "PartTabs"
	_subtabs.add_theme_constant_override("h_separation", 4)
	_subtabs.add_theme_constant_override("v_separation", 4)
	_subtabs.visible = false
	right.add_child(_subtabs)
	_grid = GridContainer.new()
	_grid.columns = 2
	_grid.add_theme_constant_override("h_separation", 8)
	_grid.add_theme_constant_override("v_separation", 8)
	if list_mode:
		_title.visible = false
		_grid.columns = 1
		_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_scroll = ScrollContainer.new()
		_scroll.name = "List"
		_scroll.follow_focus = true
		_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		# (rola pela roda do mouse e pelo foco do controle; a barra fica escondida)
		_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
		_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
		right.add_child(_scroll)
		_scroll.add_child(list_margin(_grid))
		_footer = VBoxContainer.new()
		_footer.name = "LockedInfo"
		_footer.add_theme_constant_override("separation", 6)
		_footer.visible = false
		right.add_child(_footer)
	elif paged:
		pager = PAGED_BOX.new()
		pager.name = "Pager"
		pager.prev_button = PAGED_BOX.PAD.LT
		pager.next_button = PAGED_BOX.PAD.RT
		pager.size_flags_vertical = Control.SIZE_EXPAND_FILL
		right.add_child(pager)
		pager.set_content(_grid)
	else:
		right.add_child(_grid)
	if not _profile.changed.is_connected(_on_profile_changed):
		_profile.changed.connect(_on_profile_changed)
	if not _profile.decals_changed.is_connected(_on_decals_changed):
		_profile.decals_changed.connect(_on_decals_changed)
	_build()


## Cor/tamanho/giro de decalque (sliders): só o carro, sem reconstruir a tela.
func _on_decals_changed() -> void:
	if car and car.config:
		_profile.apply_to_config(car.config)
	_sync_decal_controls()


func _on_profile_changed() -> void:
	if car and car.config:
		_profile.apply_to_config(car.config)
	if list_mode:
		# Equipou algo no carro com um clique: a parafusadeira do pit stop (e a prévia do que falta sai)
		var sig := _equip_signature()
		var by_user := Time.get_ticks_msec() - _pressed_at < 1500
		if sig != _eq_sig and by_user and is_inside_tree():
			UiSounds.play(self, UiSounds.drill(), -9.0, randf_range(0.96, 1.05))
		_eq_sig = sig
		if by_user and _locked_pick != "":
			_clear_locked(true)
	_build.call_deferred()


## O que está equipado no carro (sem a engenharia, o card e o piloto; dos decalques só o desenho e a
## cor): muda quando algo é trocado de fato no carro.
func _equip_signature() -> String:
	var eq := _profile.equipped.duplicate(true)
	for k in ["setup", "edited", "card_icon", "card_banner", "helmet", "suit"]:
		eq.erase(k)
	var decals := {}
	var src: Variant = eq.get("decals", {})
	if src is Dictionary:
		for s: Variant in src:
			var d: Variant = (src as Dictionary)[s]
			decals[s] = (str((d as Dictionary).get("id", "")) + "/" + str((d as Dictionary).get("color", ""))) if d is Dictionary else str(d)
	eq["decals"] = decals
	return var_to_str(eq)


func _input(event: InputEvent) -> void:
	if not list_mode:
		return
	if (event is InputEventMouseButton and (event as InputEventMouseButton).pressed) or event.is_action_pressed("ui_accept"):
		_pressed_at = Time.get_ticks_msec()


## Mantém a rolagem ao remontar o painel (trocar de aba, escolher uma opção, a conta mudar no
## servidor): sem isto a lista volta para o topo (conteúdo novo e o foco puxando o ScrollContainer,
## que segue o foco). Repõe a posição nos quadros seguintes, depois do layout e do foco.
static func keep_scroll(node: Control) -> void:
	if not node.is_inside_tree():
		return
	var sc: ScrollContainer = null
	var p := node.get_parent()
	while p:
		if p is ScrollContainer:
			sc = p
			break
		p = p.get_parent()
	if sc == null:
		return
	var v := sc.scroll_vertical
	var tree := node.get_tree()
	for k in 3:
		await tree.process_frame
		if not is_instance_valid(sc):
			return
		sc.scroll_vertical = v


func _build() -> void:
	keep_scroll(_grid if list_mode else self)
	# Controle: o foco volta ao mesmo lugar depois de reconstruir (escolher uma opção refaz a tela)
	var focus_index := -1
	var owner := get_viewport().gui_get_focus_owner() if is_inside_tree() else null
	if owner != null and is_ancestor_of(owner):
		focus_index = focusables().find(owner)
	_after_build.call_deferred(focus_index)
	# (garagem em lista: as opções novas entram como linhas; ao trocar de categoria elas entram em cascata)
	OptionTile.make_rows = list_mode
	OptionTile.make_intro = list_mode and _built_category != category
	if list_mode:
		_fill_tab_bar()
	else:
		for c in _tabs.get_children():
			c.queue_free()
		for cat in CATEGORIES:
			var t := IconTab.new()
			t.icon_kind = cat[0]
			t.tooltip_text = cat[1]
			t.tip_text = CATEGORY_TIPS.get(cat[0], "")
			t.selected = cat[0] == category
			t.tint = _tab_tint(cat[0])
			t.pressed.connect(_select_category.bind(cat[0]))
			_tabs.add_child(t)
	for c in _grid.get_children():
		c.queue_free()
	for c in _swatches.get_children():
		c.queue_free()
	_swatches.visible = false
	for c in _subtabs.get_children():
		c.queue_free()
	_subtabs.visible = false
	if _squares:
		for c in _squares.get_children():
			_squares.remove_child(c)
			c.queue_free()
	_pad = null
	_decal_sliders.clear()
	_grid.columns = 1 if list_mode or category in ["engineering", "decals", "skin"] else 2
	_origin_shown = {}
	var eq := _profile.equipped
	for cat in CATEGORIES:
		if cat[0] == category:
			_title.text = str(cat[1]).to_upper()
	match category:
		"livery":
			_note.text = "%d prontas · grátis · salve as suas combinações" % ShopCatalog.PAINTS.size()
			if list_mode:
				# As três cores do carro, livres: quadradinhos no canto do painel
				for f: Array in [["primary", "Cor principal"], ["secondary", "Cor secundária"], ["accent", "Cor de destaque"]]:
					_squares.add_child(color_square(f[0], f[1], _profile, _live_color))
			_build_custom_paints()
			# As pinturas dos body kits (as cores do carro de referência de cada kit): as dos kits da conta
			# primeiro; as dos outros, apagadas, depois das prontas
			if ShopCatalog.KIT_PAINTS.keys().any(func(k: String) -> bool: return _profile.owns(ShopCatalog.paint_kit(k))):
				_section("DOS SEUS BODY KITS · EXCLUSIVAS")
				_kit_paint_tiles(true)
			_section("PRONTAS")
			for id in ShopCatalog.PAINTS:
				_tile(id, ShopCatalog.PAINTS[id]["name"], eq["livery"] == id, _profile.equip_livery.bind(id))
			if ShopCatalog.KIT_PAINTS.keys().any(func(k: String) -> bool: return not _profile.owns(ShopCatalog.paint_kit(k))):
				_section("DE OUTROS BODY KITS · GANHE O KIT")
				_kit_paint_tiles(false)
		"primary", "secondary", "accent", "helmet", "suit", "rim":
			if list_mode and category == "rim":
				# Garagem em lista: a cor das rodas no quadradinho do canto e, na lista, o acabamento delas
				_note.text = "cor no quadradinho · acabamento das rodas"
				_squares.add_child(color_square("rim", "Cor das rodas", _profile, _live_color))
				_build_finishes(false, true)
			else:
				_note.text = "qualquer cor · seletor ou sugestões"
				_color_tiles(category)
		"boost":
			var have := _profile.collection_count("boost")
			_note.text = "%d de %d cores ganhas · mais nas roletas" % [have.x, have.y]
			for c in _profile.owned_colors("boost", true):
				var t := OptionTile.new()
				t.item_id = c[0]
				t.title = c[1]
				t.art_kind = "glow"
				t.color = c[2]
				t.selected = str(eq["boost"]) == (c[2] as Color).to_html(false)
				if _origin(t, c[0]):
					t.pressed.connect(_profile.equip_color.bind("boost", c[2]))
				_add(t)
			_add_locked("boost")
		"neon":
			var have := _profile.collection_count("neon")
			_note.text = ("%d de %d cores ganhas · fica mais forte à noite" % [have.x, have.y]) if have.x > 0 \
				else "nenhum neon ainda · ganhe nas roletas Neon e Dragão"
			var off := OptionTile.new()
			off.title = "Desligado"
			off.art_kind = "off"
			off.selected = not eq["neon_on"]
			off.pressed.connect(_profile.set_neon.bind(false))
			_add(off)
			for c in _profile.owned_colors("neon", true):
				var col: Color = c[2]
				var t := OptionTile.new()
				t.item_id = c[0]
				t.title = c[1]
				t.art_kind = "glow"
				t.color = col
				t.selected = eq["neon_on"] and str(eq["neon"]) == col.to_html(false)
				if _origin(t, c[0]):
					t.pressed.connect(func() -> void:
						_profile.equip_color("neon", col)
						_profile.set_neon(true))
				_add(t)
			_add_locked("neon")
		"trail":
			var have := _profile.collection_count("trail")
			_note.text = ("%d de %d auras · mais forte em velocidade" % [have.x, have.y]) if have.x > 0 				else "nenhuma aura ainda · ganhe nas roletas Neon e Dragão"
			var none := OptionTile.new()
			none.title = "Nenhum"
			none.art_kind = "off"
			none.selected = str(eq.get("trail", "")) == ""
			none.pressed.connect(_profile.equip_trail.bind(""))
			_add(none)
			for id in _profile.owned_of_type("trail", true):
				var t := OptionTile.new()
				t.item_id = id
				t.title = ShopCatalog.item(id)["name"]
				t.art_kind = "trail"
				t.selected = str(eq.get("trail", "")) == id
				if _origin(t, id):
					t.pressed.connect(_profile.equip_trail.bind(id))
				_add(t)
			_add_locked("trail")
			# Aura com cores de opção (Raios no chão): as cores dela, numa fileira acima da lista
			_effect_color_strip(str(eq.get("trail", "")))
		"fx":
			var have := _profile.collection_count("fx")
			_note.text = ("%d de %d efeitos · nas trocas de marcha e no limite do giro" % [have.x, have.y]) if have.x > 0 \
				else "nenhum efeito extra ainda · ganhe nas roletas Neon e Dragão"
			var none := OptionTile.new()
			none.title = "Nenhum"
			none.art_kind = "off"
			none.selected = str(eq.get("fx", "")) == ""
			none.pressed.connect(_profile.equip_fx.bind(""))
			_add(none)
			for id in _profile.owned_of_type("fx", true):
				var t := OptionTile.new()
				t.item_id = id
				t.title = ShopCatalog.item(id)["name"]
				t.art_kind = "trail"
				t.selected = str(eq.get("fx", "")) == id
				if _origin(t, id):
					t.pressed.connect(_profile.equip_fx.bind(id))
				_add(t)
			_add_locked("fx")
			# A cor do efeito equipado: as opções dele, numa fileira acima da lista
			_effect_color_strip(str(eq.get("fx", "")))
		"signal":
			var have := _profile.collection_count("signal")
			_note.text = "%d de %d sons · toca ao pedir passagem (X)" % [have.x, have.y]
			var amber := OptionTile.new()
			amber.title = "Pisca"
			amber.art_kind = "signal"
			amber.selected = str(eq.get("signal", "")) == ""
			amber.pressed.connect(_profile.equip_signal.bind(""))
			_add(amber)
			for id in _profile.owned_of_type("signal", true):
				var t := OptionTile.new()
				t.item_id = id
				t.title = ShopCatalog.item(id)["name"]
				t.art_kind = "signal"
				t.selected = str(eq.get("signal", "")) == id
				if _origin(t, id):
					t.pressed.connect(_profile.equip_signal.bind(id))
				_add(t)
			_add_locked("signal")
		"scheme":
			_note.text = "como as 3 cores se dividem · todos grátis"
			var cols := [Color(str(eq["primary"])), Color(str(eq["secondary"])), Color(str(eq["accent"]))]
			for k in CarConfig.PAINT_SCHEMES.size():
				var t := OptionTile.new()
				t.title = CarConfig.PAINT_SCHEMES[k][0]
				t.art_kind = "scheme"
				t.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
				t.scheme = k
				t.scheme_cols = cols
				t.tip_text = CarConfig.PAINT_SCHEMES[k][1]
				t.selected = int(eq.get("paint_scheme", 0)) == k
				t.pressed.connect(_profile.set_finish.bind("paint_scheme", k))
				_add(t)
		"engineering":
			_build_engineering()
		"finish":
			if list_mode:
				# (o acabamento das rodas fica na categoria Cor das rodas)
				_note.text = "como a luz reflete na pintura"
				_build_finishes(true, false)
			else:
				_note.text = "como a luz reflete na pintura e nas rodas"
				_build_finishes()
		"skin":
			_note.text = "pinte o carro inteiro numa imagem · aparece online"
			_build_skin()
		"decals":
			_note.text = "%d de %d decalques · ganhe mais nas roletas · seus SVGs são livres" % [
				_profile.owned_decals().size(), CarDecals.PRESETS.size()]
			_build_decals()
		"parts":
			_note.text = "trocam aderência por velocidade · por categoria"
			_build_parts()
		"kit":
			_build_kits()
		"card":
			_build_card()
	OptionTile.make_rows = false
	OptionTile.make_intro = false
	if list_mode:
		_show_footer()
	var legend := PackedStringArray()
	for b in ORIGIN_LEGEND:
		if _origin_shown.has(b):
			legend.append("%s = %s" % [b, ORIGIN_LEGEND[b]])
	_legend.text = " · ".join(legend)
	_legend.visible = not legend.is_empty() and not list_mode
	if list_mode:
		# Garagem em lista: sem a nota de instrução/informação no topo (as da Skin ficam no ?)
		_note.visible = false


## Controles focáveis do painel (abas e conteúdo), na ordem da árvore; ignora o que vai ser apagado.
func focusables(from: Node = self) -> Array[Control]:
	var out: Array[Control] = []
	_collect_focusable(from, out)
	return out


static func _collect_focusable(node: Node, out: Array[Control]) -> void:
	for child in node.get_children():
		if child.is_queued_for_deletion():
			continue
		if child is Control:
			var c := child as Control
			if not c.visible:
				continue
			if c.focus_mode == Control.FOCUS_ALL and (c is BaseButton or c is Range) and not (c is BaseButton and c.disabled):
				out.append(c)
		_collect_focusable(child, out)


func _after_build(focus_index: int) -> void:
	if not is_inside_tree():
		return
	if list_mode and _built_category != category:
		_built_category = category
		_intro_rows()
	if focus_index >= 0:
		var list := focusables()
		if not list.is_empty():
			list[mini(focus_index, list.size() - 1)].grab_focus()
	# As posições só valem depois que os contêineres arrumarem a tela nova
	await get_tree().process_frame
	_link_focus()
	# A aba da categoria aberta fica à vista na coluna de abas paginada
	if tabs_pager:
		for t in _tabs.get_children():
			if t is IconTab and (t as IconTab).selected and not t.is_queued_for_deletion():
				tabs_pager.reveal(t)


## Controle: ↑/↓ andam pelas linhas do conteúdo (pela geometria o foco pularia para a coluna de abas,
## que fica colada à esquerda); ← de um botão volta para a aba aberta e → da aba entra no conteúdo.
func _link_focus() -> void:
	if not is_inside_tree():
		return
	var tab: Control = null
	for t in _tabs.get_children():
		if t is IconTab and (t as IconTab).selected and not t.is_queued_for_deletion():
			tab = t
	var items := focusables(_grid)
	if items.is_empty():
		return
	if list_mode:
		# Lista: ↓ das sub-abas entra no primeiro item; ↑ do primeiro item volta à sub-aba aberta
		if tab_bar:
			for t in tab_bar.get_children():
				if (t is SubTab or t is IconTab) and not t.is_queued_for_deletion():
					(t as Control).focus_neighbor_bottom = (t as Control).get_path_to(items[0])
					if bool(t.get("selected")):
						tab = t
		if tab:
			items[0].focus_neighbor_top = items[0].get_path_to(tab)
		_link_squares(tab, items[0])
		tab = null
	if tab:
		# (paginado: → da aba entra no primeiro item da página aberta)
		var entry: Control = items[0]
		if pager:
			for c in items:
				if pager.on_page(c):
					entry = c
					break
		tab.focus_neighbor_right = tab.get_path_to(entry)
	# Linhas pela altura na tela (na ordem da árvore, de cima para baixo)
	var rows: Array = []
	for c in items:
		if rows.is_empty() or absf(c.global_position.y - (rows[-1][0] as Control).global_position.y) > 6.0:
			rows.append([c])
		else:
			rows[-1].append(c)
	for r in rows.size():
		for c: Control in rows[r]:
			var above: Control = _nearest_x(rows[r - 1], c) if r > 0 else null
			var below: Control = _nearest_x(rows[r + 1], c) if r + 1 < rows.size() else c
			if above:
				c.focus_neighbor_top = c.get_path_to(above)
			c.focus_neighbor_bottom = c.get_path_to(below)
			if tab and c == rows[r][0]:
				c.focus_neighbor_left = c.get_path_to(tab)
	if list_mode and not rows.is_empty() and tab_bar:
		for t in tab_bar.get_children():
			if (t is SubTab or t is IconTab) and bool(t.get("selected")) and not t.is_queued_for_deletion():
				(rows[0][0] as Control).focus_neighbor_top = (rows[0][0] as Control).get_path_to(t)
		_link_squares(null, rows[0][0])


## Controle: os quadradinhos de cor ficam entre as sub-abas e a lista (↓ das sub-abas cai neles, ↓ deles
## na lista, ↑ do primeiro item volta para eles).
func _link_squares(tab: Control, first: Control) -> void:
	var squares := live_squares(_squares)
	# (Peças: o seletor do tipo de peça fica no mesmo caminho)
	if squares.is_empty() and _subtabs:
		squares = live_squares(_subtabs).filter(func(c: Node) -> bool: return c is OptionButton)
	if squares.is_empty() or first == null:
		return
	first.focus_neighbor_top = first.get_path_to(squares[0])
	for sq: Control in squares:
		sq.focus_neighbor_bottom = sq.get_path_to(first)
	if tab_bar:
		for t in tab_bar.get_children():
			if (t is SubTab or t is IconTab) and not t.is_queued_for_deletion():
				(t as Control).focus_neighbor_bottom = (t as Control).get_path_to(squares[0])
				if bool(t.get("selected")):
					for sq: Control in squares:
						sq.focus_neighbor_top = sq.get_path_to(t)


## Os quadradinhos de cor à vista em `box` (os que não estão saindo da árvore).
static func live_squares(box: Node) -> Array:
	if box == null:
		return []
	return box.get_children().filter(func(c: Node) -> bool:
		return c is Control and (c as Control).focus_mode == Control.FOCUS_ALL and not c.is_queued_for_deletion() and (c as Control).visible)


## Linha da engenharia na lista: o mesmo fundo escuro das outras linhas.
func _row_panel(content: Control) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(Retro.c("bg").lerp(Retro.c("surface_2"), 0.3), 0.9)
	sb.border_color = Retro.line(1)
	sb.set_border_width_all(1)
	sb.content_margin_left = 12.0
	sb.content_margin_right = 12.0
	sb.content_margin_top = 6.0
	sb.content_margin_bottom = 6.0
	# (cantos cortados na diagonal, como as outras linhas: raio com um passo só)
	sb.corner_radius_top_left = int(OptionTile.CHAMFER)
	sb.corner_radius_bottom_right = int(OptionTile.CHAMFER)
	sb.corner_detail = 1
	panel.add_theme_stylebox_override("panel", sb)
	panel.add_child(content)
	return panel


# ---------------------------------------------------------------------------
# Garagem do menu em lista (list_mode)
# ---------------------------------------------------------------------------
## Troca de categoria (aba de ícone, sub-aba do topo ou L2/R2): a câmera da garagem vai até o lugar
## dela (ou volta à órbita) e a lista é refeita.
func _select_category(cat: String) -> void:
	# (outra categoria: as opções recomeçam da primeira página)
	if pager and category != cat:
		pager.reset()
	var was_decals := category == "decals"
	var was_light := category in LIGHT_PREVIEW or category in CAMERA_TABS or category == "parts"
	if _locked_pick != "":
		_clear_locked(false)
		was_light = true
	_naming_paint = false
	category = cat
	if list_mode and only_category == "":
		last_category = cat
	if category == "decals" and not was_decals:
		focus_request.emit(DECAL_FOCUS.get(decal_slot, ""))
	elif category == "parts":
		# Peças: a câmera vai até a peça da sub-aba aberta
		focus_request.emit(_part_focus())
	elif category in LIGHT_PREVIEW or category in CAMERA_TABS:
		# Boost e som do pedir passagem: a garagem acende a luz no carro parado; efeitos extras: a
		# câmera vai para a traseira, onde eles aparecem
		focus_request.emit(category)
	elif was_decals or was_light:
		focus_request.emit("")
	_build()


## LT/RT na garagem: em Peças, o tipo de peça anterior/seguinte (o seletor); nas outras categorias nada.
func step_sub(dir: int) -> void:
	if category != "parts":
		return
	var slots := _part_slots()
	if slots.is_empty():
		return
	var i := slots.find(part_slot)
	part_slot = slots[posmod(i + dir, slots.size())]
	focus_request.emit(_part_focus())
	_build()


## Próxima (ou anterior) categoria da garagem em lista.
func step_tab(dir: int) -> void:
	if only_category != "":
		return
	var ids: Array = LIST_CATEGORIES.map(func(c: Array) -> String: return c[0])
	var i := ids.find(category)
	_select_category(ids[posmod(i + dir, ids.size())])


## Sub-abas das categorias no topo da tela: montadas uma vez; depois só a marcada muda (montar de novo
## a cada escolha tiraria o foco do controle de cima delas).
func _fill_tab_bar() -> void:
	if tab_bar == null:
		return
	var live: Array = tab_bar.get_children().filter(func(c: Node) -> bool: return c is IconTab and not c.is_queued_for_deletion())
	# (garagem: as abas principais são do MenuUI — com o Piloto no fim; aqui só marca a aberta)
	if live.size() >= LIST_CATEGORIES.size():
		for t: IconTab in live:
			var key := str(t.get_meta("cat", ""))
			t.selected = key == category
			t.queue_redraw()
		return
	for c in tab_bar.get_children():
		c.queue_free()
	for cat: Array in LIST_CATEGORIES:
		var b := IconTab.new()
		b.name = "CatTab_" + str(cat[0])
		b.set_meta("cat", cat[0])
		b.icon_kind = "icon" if cat[0] == "card" else cat[0]
		b.tooltip_text = cat[1]
		b.tip_text = CATEGORY_TIPS.get(cat[0], "")
		b.selected = cat[0] == category
		b.tint = _tab_tint(cat[0])
		b.pressed.connect(func() -> void:
			if category != cat[0]:
				_select_category(cat[0]))
		tab_bar.add_child(b)
		b.custom_minimum_size = Vector2(42, 42)


## Quadradinho de uma cor livre (Pinturas: as três cores do carro): mostra a cor e abre o seletor de
## qualquer cor, com as sugestões como amostras. Arrastar só muda o carro (`live`); a cor fica no perfil
## quando o seletor fecha (no quadro seguinte, com a janela já fechada).
static func color_square(field: String, label: String, profile: PlayerProfile, live: Callable) -> ColorPickerButton:
	var p := ColorPickerButton.new()
	p.name = "Square_" + field
	p.custom_minimum_size = Vector2(30, 30)
	p.color = Color(str(profile.equipped.get(field, "ffffff")))
	p.edit_alpha = false
	p.tooltip_text = "%s: clique para escolher qualquer cor" % label
	var picker := p.get_picker()
	for sug: Array in profile.color_suggestions(field):
		if not picker.get_presets().has(sug[1]):
			picker.add_preset(sug[1])
	p.color_changed.connect(func(c: Color) -> void:
		profile.equipped[field] = c.to_html(false)
		live.call())
	p.popup_closed.connect(func() -> void:
		var chosen := p.color
		profile.equip_color.call_deferred(field, chosen))
	paint_square(p)
	focus_popup(p, p.get_popup())
	# Controle: A abre a paleta de cores (o seletor do Godot é difícil sem mouse)
	p.gui_input.connect(func(ev: InputEvent) -> void:
		if Retro.using_pad and ev.is_action_pressed("ui_accept") and not ev.is_echo():
			p.accept_event()
			var on_live := func(c: Color) -> void:
				profile.equipped[field] = c.to_html(false)
				p.color = c
				live.call()
			var on_done := func(c: Color) -> void:
				p.color = c
				profile.equip_color(field, c)
			pad_palette(p, label, p.color, profile.color_suggestions(field), on_live, on_done))
	return p


## Paleta de cores para o controle: as sugestões e uma grade de matizes e tons (e cinzas), andando com o
## direcional. Passar por uma cor já mostra no carro (`on_live`); A escolhe e fecha (`on_done` com a
## cor); B/Esc fecha e volta à cor de antes (`on_done` com ela).
static func pad_palette(owner_c: Control, label: String, current: Color, suggestions: Array, on_live: Callable, on_done: Callable) -> void:
	var popup := PopupPanel.new()
	popup.name = "PadPalette"
	popup.theme = Retro.theme()
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	popup.add_child(box)
	var head := Label.new()
	head.text = "%s  ·  A escolhe  ·  B volta" % label.to_upper()
	head.theme_type_variation = "RetroKicker"
	head.add_theme_font_size_override("font_size", 11)
	box.add_child(head)
	var grid := GridContainer.new()
	grid.columns = 12
	grid.add_theme_constant_override("h_separation", 2)
	grid.add_theme_constant_override("v_separation", 2)
	box.add_child(grid)
	var colors: Array[Color] = []
	for s: Array in suggestions:
		colors.append(s[1])
	while colors.size() % 12 != 0:
		colors.append(Color(0, 0, 0, 0))
	for tone: Array in [[0.3, 1.0], [0.6, 1.0], [0.9, 0.95], [0.95, 0.7], [0.95, 0.42]]:
		for i in 12:
			colors.append(Color.from_hsv(i / 12.0, tone[0], tone[1]))
	for i in 12:
		colors.append(Color(i / 11.0, i / 11.0, i / 11.0))
	var picked := [false]
	var focus: Control = null
	for c: Color in colors:
		if c.a == 0.0:
			grid.add_child(Control.new())
			continue
		var sw := ColorSwatch.new()
		sw.color = c
		sw.selected = c.to_html(false) == current.to_html(false)
		sw.focus_entered.connect(func() -> void: on_live.call(c))
		sw.pressed.connect(func() -> void:
			picked[0] = true
			popup.hide()
			on_done.call_deferred(c))
		grid.add_child(sw)
		if focus == null or sw.selected:
			focus = sw
	popup.popup_hide.connect(func() -> void:
		if not picked[0]:
			on_done.call_deferred(current)
		popup.queue_free()
		if is_instance_valid(owner_c) and owner_c.is_inside_tree():
			owner_c.grab_focus.call_deferred())
	owner_c.add_child(popup)
	var origin := owner_c.get_screen_position() - owner_c.global_position
	var at := owner_c.get_screen_position() + Vector2(owner_c.size.x - 12 * 32.0, owner_c.size.y + 4.0)
	at.x = maxf(at.x, origin.x + 8.0)
	popup.popup(Rect2i(Vector2i(at), Vector2i.ZERO))
	if focus:
		focus.grab_focus.call_deferred()


## Controle: ao abrir o seletor de um quadradinho, o foco entra nele (B/Esc fecha).
static func focus_popup(owner_button: Control, popup: Window) -> void:
	popup.about_to_popup.connect(func() -> void:
		if not Retro.using_pad:
			return
		(func() -> void:
			var list: Array[Control] = []
			_collect_focusable(popup, list)
			if not list.is_empty():
				list[0].grab_focus()).call_deferred())
	popup.popup_hide.connect(func() -> void:
		if is_instance_valid(owner_button) and owner_button.is_inside_tree() and Retro.using_pad:
			owner_button.grab_focus.call_deferred())


## Quadradinho de uma cor de opção (as cores de um efeito: ShopCatalog.FX_COLORS): mostra a cor escolhida
## e abre uma janelinha com as opções (os discos); escolher uma chama `on_pick` com a cor e fecha.
static func option_square(label: String, options: Array, current: Color, on_pick: Callable) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(30, 30)
	b.tooltip_text = label + ": clique para escolher"
	b.draw.connect(func() -> void:
		var r := Rect2(Vector2(3, 3), b.size - Vector2(6, 6))
		b.draw_rect(r, current)
		b.draw_rect(r, Color(0, 0, 0, 0.55), false, 1.0)
		if b.is_hovered() or b.has_focus():
			b.draw_rect(Rect2(Vector2.ZERO, b.size), Retro.c("accent_2"), false, 2.0))
	b.mouse_entered.connect(b.queue_redraw)
	b.mouse_exited.connect(b.queue_redraw)
	var popup := PopupPanel.new()
	popup.name = "Options"
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	popup.add_child(box)
	var head := Label.new()
	head.text = label.to_upper()
	head.theme_type_variation = "RetroKicker"
	head.add_theme_font_size_override("font_size", 11)
	box.add_child(head)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	box.add_child(row)
	for o: Array in options:
		var tone := Color(str(o[1]))
		var swatch := ColorSwatch.new()
		swatch.name = "FxColor_" + tone.to_html(false)
		swatch.color = tone
		swatch.selected = tone.to_html(false) == current.to_html(false)
		swatch.tooltip_text = str(o[0])
		swatch.pressed.connect(func() -> void:
			popup.hide()
			on_pick.call_deferred(tone))
		row.add_child(swatch)
	b.add_child(popup)
	focus_popup(b, popup)
	b.pressed.connect(func() -> void:
		popup.theme = Retro.theme()
		popup.popup(Rect2i(Vector2i(b.get_screen_position() + Vector2(b.size.x - 10.0, b.size.y + 4.0)) - Vector2i(int(36 * options.size()), 0), Vector2i.ZERO)))
	return b


## O quadradinho mostra a cor por inteiro (o botão de cor do Godot, pequeno assim, some nas margens do
## estilo): a cor por cima do botão, com uma borda fina.
static func paint_square(p: ColorPickerButton) -> void:
	p.draw.connect(func() -> void:
		var r := Rect2(Vector2(3, 3), p.size - Vector2(6, 6))
		p.draw_rect(r, p.color)
		p.draw_rect(r, Color(0, 0, 0, 0.55), false, 1.0)
		if p.is_hovered() or p.has_focus():
			p.draw_rect(Rect2(Vector2.ZERO, p.size), Retro.c("accent_2"), false, 2.0))
	p.color_changed.connect(func(_c: Color) -> void: p.queue_redraw())
	p.mouse_entered.connect(p.queue_redraw)
	p.mouse_exited.connect(p.queue_redraw)


func _live_color() -> void:
	if car and car.config:
		_profile.apply_to_config(car.config)


## A lista dentro da rolagem com margem à direita (a linha em seleção cresce e vai para lá sem ser
## cortada) e um respiro em cima e embaixo.
const LIST_MARGIN := 36
## Lista do lado direito da tela (garagem espelhada, MenuUI._apply_garage_side): a linha em seleção vai
## para a esquerda, e a margem fica desse lado.
static var list_mirror := false
static func list_margin(grid: Control) -> MarginContainer:
	var pad := MarginContainer.new()
	pad.name = "ListMargin"
	pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	set_list_side(pad, list_mirror)
	pad.add_theme_constant_override("margin_top", 6)
	pad.add_theme_constant_override("margin_bottom", 6)
	pad.add_child(grid)
	return pad


## Margem da lista do lado para onde a linha em seleção cresce.
static func set_list_side(pad: MarginContainer, mirror: bool) -> void:
	pad.add_theme_constant_override("margin_right", 6 if mirror else LIST_MARGIN)
	pad.add_theme_constant_override("margin_left", LIST_MARGIN if mirror else 6)


## Ponto da câmera da garagem para a categoria aberta ("" = órbita normal).
func _category_focus() -> String:
	match category:
		"decals":
			return DECAL_FOCUS.get(decal_slot, "")
		"parts":
			return _part_focus()
	return category if category in LIGHT_PREVIEW or category in CAMERA_TABS else ""


## A lista nova (outra categoria) entra em cascata: cada linha desliza da esquerda, uma depois da outra.
func _intro_rows() -> void:
	var k := 0
	for t in _tiles():
		if t.intro <= 0.0:
			continue
		var tw := t.create_tween()
		tw.tween_interval(0.022 * mini(k, 14))
		tw.tween_property(t, "intro", 0.0, 0.24).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		k += 1


## As opções da lista (também as de dentro das grades internas, como as dos decalques).
func _tiles() -> Array[OptionTile]:
	var out: Array[OptionTile] = []
	for c in _grid.find_children("*", "Button", true, false):
		if c is OptionTile and not c.is_queued_for_deletion():
			out.append(c)
	return out


## Fecha a linha da grade de 2 colunas (no painel da corrida); na lista não faz nada.
func _filler(into: Container = null) -> void:
	if list_mode:
		return
	(into if into else _grid).add_child(Control.new())


## O que falta de um tipo (não está na conta nem neste aparelho), desativado, no fim da lista: clicar
## mostra no carro e onde ganhar (_pick_locked). `filter`: só os itens que passam (ex.: peças de um lugar).
func _add_locked(type: String, into: Container = null, filter := Callable()) -> void:
	if not list_mode:
		return
	for id in ShopCatalog.items_of_type(type):
		if ShopCatalog.is_free(id) or _profile.known(id):
			continue
		if filter.is_valid() and not filter.call(id):
			continue
		var t := _locked_tile(id)
		if into:
			into.add_child(t)
		else:
			_add(t)


func _locked_tile(id: String) -> OptionTile:
	var it := ShopCatalog.item(id)
	var t := OptionTile.new()
	t.item_id = id
	t.title = str(it.get("name", id))
	var cols := ShopCatalog.colors_of(id)
	match str(it.get("type", "")):
		"boost", "neon":
			t.art_kind = "glow"
		"trail", "fx":
			t.art_kind = "trail"
		"signal", "title", "icon", "banner":
			t.art_kind = str(it["type"])
		"part":
			t.art_kind = "part"
			t.part_slot = it["slot"]
			t.part_variant = it["variant"]
		"kit":
			t.art_kind = "kit"
		"decal":
			t.art_kind = "decal"
			t.decal = CarDecals.texture(ShopCatalog.decal_of(id))
		_:
			t.art_kind = "color"
	if not cols.is_empty() and t.art_kind != "decal":
		t.color = cols[0]
	t.dim = true
	t.locked = true
	t.picked = id == _locked_pick
	t.badge = "FALTA"
	t.badge_color = ShopCatalog.RARITY_COLORS[it["rarity"]]
	t.tip_text = "Falta na sua coleção. Clique para ver no carro e onde ganhar."
	t.tip_rows = _locked_rows(id)
	t.pressed.connect(_pick_locked.bind(id))
	return t


func _locked_rows(id: String) -> Array:
	var it := ShopCatalog.item(id)
	var rows := [["Raridade", ShopCatalog.RARITY_NAMES[it["rarity"]], ShopCatalog.RARITY_COLORS[it["rarity"]]],
		["Estado", "falta", Retro.c("warn")]]
	if ShopCatalog.is_exclusive(id):
		rows.append(["Origem", "exclusivo: conquistas, missões da semana e roleta do vencedor"])
		return rows
	rows.append_array([
		["Roleta", ShopCatalog.ROULETTES[it["roulette"]]["name"]],
		["Chance", ShopPanel._pct(ShopCatalog.chance_of(id)) + " por giro"],
		["Repetida", "devolve %s" % PlayerProfile.format_credits(ShopCatalog.refund_of(id))],
	])
	return rows


## Um item que falta foi clicado: ele aparece no carro (sem equipar; a câmera vai até ele) e embaixo da
## lista ficam o nome, a raridade e o botão da roleta onde ele cai.
func _pick_locked(id: String) -> void:
	_locked_pick = id
	if menu and menu.has_method("preview_item"):
		menu.preview_item(id)
	for t in _tiles():
		if t.picked != (t.item_id == id):
			t.picked = t.item_id == id
			t.queue_redraw()
	_show_footer()


## Sai da prévia do que falta: o carro volta ao equipado e (com `refocus`) a câmera ao lugar da categoria.
func _clear_locked(refocus: bool) -> void:
	_locked_pick = ""
	if menu and menu.has_method("clear_preview"):
		menu.clear_preview()
	if refocus:
		focus_request.emit(_category_focus())
	for t in _tiles():
		if t.picked:
			t.picked = false
			t.queue_redraw()
	_show_footer()


func _show_footer() -> void:
	if _footer == null:
		return
	for c in _footer.get_children():
		c.queue_free()
	_footer.visible = _locked_pick != ""
	if _locked_pick == "":
		return
	var it := ShopCatalog.item(_locked_pick)
	var rc: Color = ShopCatalog.RARITY_COLORS[it["rarity"]]
	var head := Label.new()
	head.text = "%s · %s" % [str(it["name"]), str(ShopCatalog.RARITY_NAMES[it["rarity"]]).to_upper()]
	head.add_theme_font_override("font", Retro.display(800))
	head.add_theme_font_size_override("font_size", 12)
	head.add_theme_color_override("font_color", rc)
	head.clip_text = true
	_footer.add_child(head)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	_footer.add_child(row)
	var go := Button.new()
	go.name = "LockedAction"
	go.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	go.custom_minimum_size = Vector2(0, 34)
	go.add_theme_font_size_override("font_size", 12)
	if ShopCatalog.is_exclusive(_locked_pick):
		go.text = "Prêmio exclusivo"
		go.tooltip_text = "Conquistas, missões da semana e roleta do vencedor"
		go.disabled = true
	else:
		var roulette := str(it["roulette"])
		go.text = "Girar na %s · %s" % [ShopCatalog.ROULETTES[roulette]["name"], ShopPanel._pct(ShopCatalog.chance_of(_locked_pick))]
		go.theme_type_variation = "PrimaryButton"
		go.pressed.connect(func() -> void:
			if on_go_shop.is_valid():
				on_go_shop.call(roulette))
	row.add_child(go)
	var back := Button.new()
	back.text = "Meu carro"
	back.tooltip_text = "Voltar a ver o carro como ele está"
	back.custom_minimum_size = Vector2(0, 34)
	back.add_theme_font_size_override("font_size", 12)
	back.pressed.connect(_clear_locked.bind(true))
	row.add_child(back)


## Body kits: os da conta (equipar = as oito peças de uma vez) e, desativados, os que faltam.
func _build_kits() -> void:
	var have := _profile.collection_count("kit")
	_note.text = "%d de %d body kits · o carro inteiro de uma vez" % [have.x, have.y]
	var parts: Dictionary = _profile.equipped["parts"]
	for id in ShopCatalog.items_of_type("kit"):
		if not _profile.known(id):
			continue
		var kit := ShopCatalog.kit_parts(id)
		var t := OptionTile.new()
		t.item_id = id
		t.title = str(ShopCatalog.item(id)["name"])
		t.art_kind = "kit"
		t.selected = not kit.is_empty() and kit.keys().all(func(s: String) -> bool: return str(parts.get(s, CarPartCatalog.default_variant(s))) == str(kit[s]))
		var names := []
		for slot: String in kit:
			names.append([CarPartCatalog.slot_label(slot), CarPartCatalog.variant_label(slot, str(kit[slot]))])
		t.tip_rows = names
		if _origin(t, id):
			t.pressed.connect(func() -> void:
				for slot: String in kit:
					_profile.equip_part(slot, str(kit[slot])))
		_add(t)
	_add_locked("kit")


## Card de jogador: ícones e banners (equipar) e os títulos (escolhidos no perfil online); o que falta,
## desativado, no fim de cada seção.
func _build_card() -> void:
	_note.text = "o seu card de jogador · o título só muda conectado"
	var eq := _profile.equipped
	var net := get_node_or_null("/root/Net")
	var online: bool = net != null and net.online
	var now_title := str((net.account if online else net.cached("account")).get("title", "")) if net else ""
	for kind: String in ["icon", "banner", "title"]:
		_section({"icon": "ÍCONES", "banner": "BANNERS", "title": "TÍTULOS"}[kind])
		for id in ShopCatalog.items_of_type(kind):
			if not _profile.known(id):
				continue
			var t := OptionTile.new()
			t.item_id = id
			t.title = str(ShopCatalog.item(id)["name"])
			t.art_kind = kind
			if kind == "title":
				# O título é da conta: só muda conectado (o servidor confere se ela tem)
				var title := ShopCatalog.title_of(id)
				t.selected = title != "" and title == now_title
				t.tip_text = "Usar no seu card." if online else "Conecte ao servidor para trocar o título."
				if _origin(t, id) and online:
					t.pressed.connect(_set_title.bind("" if t.selected else title))
			else:
				t.selected = str(eq.get("card_" + kind, "")) == ("" if ShopCatalog.is_free(id) else id)
				if _origin(t, id):
					t.pressed.connect(_profile.equip_card.bind(kind, id))
			_add(t)
		_add_locked(kind)


## Card: troca o título da conta (de novo no escolhido = sem título).
func _set_title(title: String) -> void:
	var net := get_node_or_null("/root/Net")
	if net == null or not net.online:
		return
	var r: Dictionary = await net.request("set_title", {"title": title})
	if not is_inside_tree():
		return
	if r.get("ok", false):
		net.account["title"] = title
		net.account_changed.emit()
	_build()


static func _nearest_x(row: Array, to: Control) -> Control:
	var best: Control = null
	var cx := to.global_position.x + to.size.x * 0.5
	for c: Control in row:
		if best == null or absf(c.global_position.x + c.size.x * 0.5 - cx) < absf(best.global_position.x + best.size.x * 0.5 - cx):
			best = c
	return best


const PAINT_TIPS := ["Verniz liso e brilhante (padrão).", "Flocos metálicos sob o verniz: brilha e cintila.",
	"Verniz espesso com borda clara iridescente.", "Brilho suave, meio fosco.", "Sem reflexo: cor sólida e chapada.",
	"Espelhado: reflete tudo ao redor."]
const RIM_TIPS := ["Metal polido com faixa de reflexo.", "Espelhado, reflexo forte.", "Metal escovado, reflexo suave.",
	"Pintura fosca, sem reflexo."]


func _build_finishes(paint_group := true, rim_group := true) -> void:
	var eq := _profile.equipped
	var paint := Color(str(eq["primary"]))
	var rim := Color(str(eq["rim"]))
	var groups := []
	if paint_group:
		groups.append(["PINTURA", "paint_finish", CarConfig.PAINT_FINISHES, PAINT_TIPS, paint])
	if rim_group:
		groups.append(["RODAS", "rim_finish", CarConfig.RIM_FINISHES, RIM_TIPS, rim])
	for group in groups:
		var head := Label.new()
		head.text = group[0]
		head.theme_type_variation = "RetroKicker"
		head.add_theme_font_size_override("font_size", 11)
		_grid.add_child(head)
		_filler()
		var names: Array = group[2]
		for k in names.size():
			var t := OptionTile.new()
			t.title = names[k]
			t.art_kind = "finish"
			t.finish = k if group[1] == "paint_finish" else [0, 5, 3, 4][k]
			t.color = group[4]
			t.selected = int(eq[group[1]]) == k
			t.tip_text = group[3][k]
			t.pressed.connect(_profile.set_finish.bind(group[1], k))
			_add(t)
		if names.size() % 2 == 1:
			_filler()


## Título de seção na grade de 2 colunas (ocupa a linha inteira).
## Cores de opção do efeito de um item equipado (efeito extra, ou aura que tem cores): o nome do
## efeito e uma fileira de discos (ColorSwatch) acima da lista, sempre à vista.
func _effect_color_strip(item_id: String) -> void:
	var effect := ShopCatalog.effect_of(item_id)
	var options := ShopCatalog.fx_colors(effect)
	if options.is_empty():
		return
	if list_mode:
		# Garagem em lista: o quadradinho do canto, que abre as cores do efeito
		var sq := option_square("Cor · " + str(ShopCatalog.item(item_id)["name"]), options, _profile.fx_color(effect),
			func(c: Color) -> void: _profile.set_fx_color(effect, c))
		sq.name = "Square_fx"
		_squares.add_child(sq)
		return
	var head := Label.new()
	head.text = "COR · %s" % str(ShopCatalog.item(item_id)["name"]).to_upper()
	head.theme_type_variation = "RetroKicker"
	head.add_theme_font_size_override("font_size", 11)
	_swatches.add_child(head)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	_swatches.add_child(row)
	var current := _profile.fx_color(effect).to_html(false)
	for o: Array in options:
		var tone := Color(str(o[1]))
		var swatch := ColorSwatch.new()
		swatch.name = "FxColor_" + tone.to_html(false)
		swatch.color = tone
		swatch.selected = tone.to_html(false) == current
		swatch.tooltip_text = str(o[0])
		swatch.pressed.connect(_profile.set_fx_color.bind(effect, tone))
		row.add_child(swatch)
	_swatches.visible = true


func _section(text: String) -> void:
	var head := Label.new()
	head.text = text
	head.theme_type_variation = "RetroKicker"
	head.add_theme_font_size_override("font_size", 11)
	_grid.add_child(head)
	_filler()


## Minhas pinturas: salvar a combinação atual (3 cores, esquema e acabamento) com um nome, aplicar e
## apagar as salvas (ficam no aparelho).
func _build_custom_paints() -> void:
	var list := _profile.custom_paints()
	_section("MINHAS PINTURAS · %d de %d" % [list.size(), PlayerProfile.MAX_CUSTOM_PAINTS])
	var current := -1
	for k in list.size():
		if _profile.is_custom_paint_on(list[k]):
			current = k
	if list_mode and not _naming_paint:
		var start := Button.new()
		start.name = "SavePaint"
		start.text = "Atualizar \"%s\"" % str(list[current]["name"]) if current >= 0 else "Salvar a atual"
		start.tooltip_text = "Salva as 3 cores, o esquema e o acabamento de agora com um nome"
		start.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		start.custom_minimum_size = Vector2(0, 34)
		start.disabled = list.size() >= PlayerProfile.MAX_CUSTOM_PAINTS and current < 0
		start.pressed.connect(func() -> void:
			if current >= 0:
				_profile.save_custom_paint(str(list[current]["name"]))
				return
			_naming_paint = true
			_build())
		_grid.add_child(start)
		_custom_paint_tiles(list, current)
		return
	var name_edit := LineEdit.new()
	name_edit.name = "PaintName"
	name_edit.placeholder_text = "nome da pintura"
	name_edit.max_length = 24
	name_edit.custom_minimum_size = Vector2(TILE.x, 34)
	name_edit.text = str(list[current]["name"]) if current >= 0 else ""
	_grid.add_child(name_edit)
	var save := Button.new()
	save.text = "Atualizar" if current >= 0 and name_edit.text != "" else "Salvar a atual"
	save.tooltip_text = "Salva as 3 cores, o esquema e o acabamento de agora (mesmo nome = substitui)"
	save.custom_minimum_size = Vector2(TILE.x, 34)
	save.disabled = list.size() >= PlayerProfile.MAX_CUSTOM_PAINTS and current < 0
	var do_save := func() -> void:
		_naming_paint = false
		if _profile.save_custom_paint(name_edit.text) < 0:
			_note.text = "limite de %d pinturas salvas · apague uma" % PlayerProfile.MAX_CUSTOM_PAINTS
	save.pressed.connect(do_save)
	name_edit.text_submitted.connect(func(_t: String) -> void: do_save.call())
	name_edit.text_changed.connect(func(t: String) -> void:
		save.text = "Atualizar" if current >= 0 and t.strip_edges() == str(list[current]["name"]) else "Salvar a atual")
	_grid.add_child(save)
	if list_mode:
		save.text = "Salvar"
		var cancel := Button.new()
		cancel.text = "Cancelar"
		cancel.custom_minimum_size = Vector2(0, 30)
		cancel.pressed.connect(func() -> void:
			_naming_paint = false
			_build())
		_grid.add_child(cancel)
		name_edit.grab_focus.call_deferred()
	_custom_paint_tiles(list, current)


## As pinturas salvas (e o botão de apagar a que está no carro).
func _custom_paint_tiles(list: Array, current: int) -> void:
	for k in list.size():
		var p: Dictionary = list[k]
		var t := OptionTile.new()
		t.title = str(p["name"])
		t.art_kind = "livery"
		t.paint_cols = [Color(str(p["primary"])), Color(str(p["secondary"])), Color(str(p["accent"]))]
		t.selected = k == current
		t.tip_text = "%s · %s" % [CarConfig.PAINT_SCHEMES[clampi(int(p.get("scheme", 0)), 0, CarConfig.PAINT_SCHEMES.size() - 1)][0],
			CarConfig.PAINT_FINISHES[clampi(int(p.get("finish", 0)), 0, CarConfig.PAINT_FINISHES.size() - 1)]]
		t.pressed.connect(_profile.apply_custom_paint.bind(k))
		_add(t)
	if list.size() % 2 == 1:
		_filler()
	if current >= 0:
		var del := Button.new()
		del.text = "Apagar \"%s\"" % str(list[current]["name"])
		del.custom_minimum_size = Vector2(TILE.x, 30)
		del.pressed.connect(_profile.delete_custom_paint.bind(current))
		_grid.add_child(del)
		_filler()


## Peças separadas por categoria (cada lugar do carro: bico, asas, sidepods…), com o título da
## categoria e quantas variantes a conta tem dela.
## Lugares do carro com peças para trocar no Estúdio (mais de uma variante), na ordem das sub-abas.
func _part_slots() -> Array:
	return part_tab_slots(CarPartCatalog.all_slots().filter(func(s: String) -> bool: return CarPartCatalog.variants(s).size() >= 2))


## Ponto da câmera da garagem para a sub-aba de peças aberta (o próprio lugar, se ele está em PART_TABS:
## todos esses têm ponto em MainMenu.FOCUS; "" = volta à órbita).
func _part_focus() -> String:
	var slots := _part_slots()
	var s: String = part_slot if part_slot in slots else (str(slots[0]) if not slots.is_empty() else "")
	for tab: Array in PART_TABS:
		if tab[0] == s:
			return s
	return ""


## [param slots] na ordem das sub-abas da aba Peças (PART_TABS); os que não estão lá vão no fim.
static func part_tab_slots(slots: Array) -> Array:
	var out := []
	for tab: Array in PART_TABS:
		if tab[0] in slots:
			out.append(tab[0])
	for s in slots:
		if not s in out:
			out.append(s)
	return out


## Nome de um lugar do carro na nota e no tooltip da sub-aba: o do catálogo, menos o halo, cujas peças a
## loja chama de Canopy.
static func part_name(slot: String) -> String:
	return "Canopy" if slot == "halo" else CarPartCatalog.slot_label(slot)


## Nome curto de um lugar do carro na sub-aba (PART_TABS; senão o nome inteiro).
static func part_tab_label(slot: String) -> String:
	for tab: Array in PART_TABS:
		if tab[0] == slot:
			return tab[1]
	return CarPartCatalog.slot_label(slot)


## Monta as sub-abas da aba Peças em [param box]: um botão por lugar de [param slots], o de [param current]
## marcado; clicar chama [param on_pick] com o lugar. [param counts]: lugar -> "ganhas de total" (tooltip).
static func fill_part_tabs(box: HFlowContainer, slots: Array, current: String, counts: Dictionary, on_pick: Callable) -> void:
	for s: String in slots:
		var b := SubTab.new()
		# (o nome do nó pode vir trocado enquanto as sub-abas antigas não saem da árvore: o lugar vai em slot)
		b.name = "PartTab_" + s
		b.slot = s
		b.label = part_tab_label(s)
		b.selected = s == current
		b.tooltip_text = part_name(s) + (" · " + str(counts[s]) if counts.has(s) else "")
		b.pressed.connect(on_pick.bind(s))
		box.add_child(b)
	box.visible = not slots.is_empty()


func _build_parts() -> void:
	var eq := _profile.equipped
	var slots := _part_slots()
	if slots.is_empty():
		return
	if not part_slot in slots:
		part_slot = slots[0]
	var counts := {}
	for s: String in slots:
		counts[s] = "%d de %d" % [_profile.owned_variants(s).size(), CarPartCatalog.variants(s).size()]
	var pick_slot := func(s: String) -> void:
		if s == part_slot:
			return
		part_slot = s
		if pager:
			pager.reset()
		focus_request.emit(_part_focus())
		_build()
	if list_mode:
		# Garagem em lista: o tipo de peça num seletor (filtro) no lugar das sub-abas
		var filter := OptionButton.new()
		filter.name = "PartFilter"
		filter.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		filter.custom_minimum_size = Vector2(320, 34)
		filter.tooltip_text = "Tipo de peça"
		for i in slots.size():
			var s: String = slots[i]
			filter.add_item("%s  ·  %s" % [part_name(s), counts[s]], i)
			if s == part_slot:
				filter.selected = i
		filter.item_selected.connect(func(i: int) -> void: pick_slot.call(slots[i]))
		_subtabs.add_child(filter)
		_subtabs.visible = true
	else:
		fill_part_tabs(_subtabs, slots, part_slot, counts, pick_slot)
	var slot: String = part_slot
	_note.text = "%s · %s · trocam aderência por velocidade" % [part_name(slot), counts[slot]]
	var current: String = eq["parts"].get(slot, CarPartCatalog.default_variant(slot))
	for variant in _profile.owned_variants(slot, true):
		var t := OptionTile.new()
		t.title = CarPartCatalog.variant_label(slot, variant)
		t.subtitle = _stat_badge(slot, variant)
		t.art_kind = "part"
		t.part_slot = slot
		t.part_variant = variant
		t.selected = variant == current
		t.tip_title = "%s: %s" % [CarPartCatalog.slot_label(slot), t.title]
		t.tip_rows = _stats_rows(slot, variant)
		var item := PlayerProfile.part_item(slot, variant)
		if item == "" or _origin(t, item):
			t.pressed.connect(_profile.equip_part.bind(slot, variant))
		_add(t)
	_add_locked("part", null, func(id: String) -> bool: return str(ShopCatalog.item(id).get("slot", "")) == slot)


func _build_decals() -> void:
	var decals: Dictionary = _profile.equipped["decals"]
	var row := row_box()
	row.add_child(_kicker("LUGAR"))
	var place := OptionButton.new()
	place.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	place.clip_text = true
	for k in CarDecals.SLOT_ORDER.size():
		var s: String = CarDecals.SLOT_ORDER[k]
		place.add_item(CarDecals.slot_label(s) + ("  ●" if decals.has(s) else ""))
		if s == decal_slot:
			place.selected = k
	place.item_selected.connect(func(i: int) -> void:
		decal_slot = CarDecals.SLOT_ORDER[i]
		focus_request.emit(DECAL_FOCUS.get(decal_slot, ""))
		_build())
	row.add_child(place)
	_grid.add_child(row)
	var cur: Dictionary = decals.get(decal_slot, {})
	if not cur.is_empty():
		_decal_controls(cur)
	_grid.add_child(_kicker("DESENHO"))
	var tiles := GridContainer.new()
	tiles.columns = 1 if list_mode else 2
	tiles.add_theme_constant_override("h_separation", 8)
	tiles.add_theme_constant_override("v_separation", 8)
	tiles.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_grid.add_child(tiles)
	var none := OptionTile.new()
	none.title = "Nenhum"
	none.art_kind = "off"
	none.selected = cur.is_empty()
	none.pressed.connect(_profile.set_decal.bind(decal_slot, ""))
	tiles.add_child(none)
	var tint := Color(str(cur.get("color", "ffffff")))
	var ids: Array = _profile.owned_decals(true)
	ids.append_array(CarDecals.custom_ids())
	for id: String in ids:
		var t := OptionTile.new()
		t.title = CarDecals.preset_name(id)
		t.subtitle = "seu SVG" if id.begins_with(CarDecals.CUSTOM_PREFIX) else ""
		t.art_kind = "decal"
		t.decal = CarDecals.texture(id)
		t.color = tint
		t.selected = str(cur.get("id", "")) == id
		t.tip_text = "Seu arquivo em decals/%s (só você vê online)." % id.substr(CarDecals.CUSTOM_PREFIX.length()) \
			if id.begins_with(CarDecals.CUSTOM_PREFIX) else "Decalque padrão."
		var item := ShopCatalog.decal_item(id)
		if item == "" or _origin(t, item):
			t.pressed.connect(_profile.set_decal.bind(decal_slot, id))
		tiles.add_child(t)
	_add_locked("decal", tiles)
	var files := HBoxContainer.new()
	files.add_theme_constant_override("separation", 8)
	var open := Button.new()
	open.text = "Pasta dos meus SVG"
	open.add_theme_font_size_override("font_size", 12)
	open.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	open.tooltip_text = "Coloque arquivos .svg (desenho branco, fundo transparente) nesta pasta e clique em Recarregar."
	open.pressed.connect(func() -> void: OS.shell_open(CarDecals.ensure_user_dir()))
	files.add_child(open)
	var reload := Button.new()
	reload.text = "Recarregar"
	reload.add_theme_font_size_override("font_size", 12)
	reload.pressed.connect(func() -> void:
		CarDecals.clear_cache()
		if car and car.assembly:
			car.assembly.refresh_decals()
		_build())
	files.add_child(reload)
	_grid.add_child(files)


## Skin: molde para pintar, importar, tirar e as skins já importadas neste aparelho.
## Como fazer uma skin (texto da janela do ? na garagem e da instrução no painel da corrida).
const SKIN_HELP := "1. Exporte o molde: o seu carro planificado (lados, cima, frente e trás) e, ao lado, o _linhas.png com o contorno e o nome de cada peça.\n2. Pinte por cima num editor de imagem (Krita, Photoshop, GIMP…), com as linhas numa camada de cima como guia.\n3. Esconda as linhas e importe a imagem (PNG, JPG ou WebP; o ideal é 2048×2048). O que ficar transparente mostra as cores e o esquema.\n\nA skin vale por cima das cores e aparece para todos online."


func _build_skin() -> void:
	var current := str(_profile.equipped.get("skin", ""))
	if list_mode:
		# Garagem em lista: as instruções numa janela, no ? do canto
		var q := HELP_BUTTON.new()
		q.name = "SkinHelp"
		q.diameter = 30.0
		q.tooltip_text = "Como importar uma skin"
		q.pressed.connect(func() -> void:
			var ui: Variant = menu.get("ui") if menu else null
			if ui and (ui as Object).has_method("show_info"):
				ui.call("show_info", "Como importar uma skin", SKIN_HELP))
		_squares.add_child(q)
	var help := Label.new()
	help.visible = not list_mode
	help.text = "1. Exporte o molde: o seu carro planificado (lados, cima, frente e trás) e, ao lado, o _linhas.png com o contorno e o nome de cada peça.\n2. Pinte por cima num editor de imagem (Krita, Photoshop, GIMP…), com as linhas numa camada de cima como guia.\n3. Esconda as linhas e importe a imagem (PNG). O que ficar transparente mostra as cores e o esquema."
	help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	help.custom_minimum_size = Vector2(TILE.x * 2 + 8, 0)
	help.add_theme_font_size_override("font_size", 12)
	help.add_theme_color_override("font_color", Retro.c("text_2"))
	_grid.add_child(help)
	var row := row_box()
	var export := Button.new()
	export.text = "Exportar molde…"
	export.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	export.tooltip_text = "Salva um PNG 2048×2048 com o carro como está agora (cores, esquema e skin atual) e o _linhas.png (guia das peças)."
	export.pressed.connect(_export_template)
	row.add_child(export)
	var import := Button.new()
	import.text = "Importar skin…"
	import.theme_type_variation = "PrimaryButton"
	import.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	import.tooltip_text = "PNG, JPG ou WebP pintado sobre o molde (o ideal é 2048×2048)."
	import.pressed.connect(_import_skin)
	row.add_child(import)
	_grid.add_child(row)
	if current != "":
		var off := Button.new()
		off.text = "Tirar a skin (volta às cores)"
		off.pressed.connect(_profile.set_skin.bind(""))
		_grid.add_child(off)
	var own := CarSkin.own_skins()
	if current != "" and not current in own:
		own.push_front(current)
	if own.is_empty():
		return
	_grid.add_child(_kicker("SUAS SKINS"))
	var tiles := GridContainer.new()
	tiles.columns = 2
	tiles.add_theme_constant_override("h_separation", 8)
	tiles.add_theme_constant_override("v_separation", 8)
	_grid.add_child(tiles)
	for h: String in own.slice(0, 8):
		var tex := CarSkin.texture(h)
		var b := Button.new()
		b.custom_minimum_size = TILE
		b.toggle_mode = true
		b.button_pressed = h == current
		b.tooltip_text = "Skin em uso" if h == current else "Usar esta skin (botão direito: apagar)"
		if tex:
			# Miniatura: lado direito e vista de cima (o resto do molde é quase vazio)
			var full := tex.get_image()
			full.clear_mipmaps()
			var k := float(full.get_width()) / CarSkin.SIZE
			var side: Rect2i = CarSkin.RECTS[CarSkin.Face.RIGHT]
			var top: Rect2i = CarSkin.RECTS[CarSkin.Face.TOP]
			var crop := Rect2i(Vector2i(Vector2(side.position) * k), Vector2i(Vector2(side.size.x, top.end.y - side.position.y) * k))
			var thumb := full.get_region(crop)
			thumb.resize(int(TILE.x) - 16, int((TILE.x - 16) * crop.size.y / crop.size.x), Image.INTERPOLATE_BILINEAR)
			b.icon = ImageTexture.create_from_image(thumb)
			b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		else:
			b.text = "baixando…"
		b.pressed.connect(_profile.set_skin.bind(h))
		b.gui_input.connect(func(ev: InputEvent) -> void:
			if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_RIGHT and h != current:
				CarSkin.delete(h)
				_build())
		tiles.add_child(b)


## Pasta inicial dos diálogos de arquivo: Documentos/Speedoru.
static func _docs_dir() -> String:
	var d := OS.get_system_dir(OS.SYSTEM_DIR_DOCUMENTS).path_join("Speedoru")
	DirAccess.make_dir_recursive_absolute(d)
	return d


func _file_dialog(mode: FileDialog.FileMode, title: String, file_name: String, filters: PackedStringArray, on_file: Callable) -> void:
	var fd := FileDialog.new()
	fd.file_mode = mode
	fd.access = FileDialog.ACCESS_FILESYSTEM
	fd.use_native_dialog = true
	fd.title = title
	fd.filters = filters
	fd.current_dir = _docs_dir()
	if file_name != "":
		fd.current_file = file_name
	fd.file_selected.connect(func(path: String) -> void:
		fd.queue_free()
		on_file.call(path))
	fd.canceled.connect(fd.queue_free)
	add_child(fd)
	fd.popup_centered_ratio(0.6)


func _export_template() -> void:
	_file_dialog(FileDialog.FILE_MODE_SAVE_FILE, "Salvar o molde da skin", "speedoru_molde.png",
		PackedStringArray(["*.png ; Imagem PNG"]), func(path: String) -> void: export_template_to(path))


## Gera o molde do carro e salva em `path` (PNG), com as linhas em <nome>_linhas.png ao lado.
## Devolve o erro (OK se salvou).
func export_template_to(path: String, show := true) -> Error:
	if car == null or car.config == null:
		return ERR_UNCONFIGURED
	_note.text = "gerando o molde…"
	var layers := await CarSkinTemplate.render_layers(self, car.config)
	if path.get_extension().to_lower() != "png":
		path += ".png"
	var lines_path := path.get_basename() + "_linhas.png"
	var err: Error = (layers["template"] as Image).save_png(path)
	if err == OK:
		err = (layers["lines"] as Image).save_png(lines_path)
	_note.text = ("molde salvo em %s (e as linhas em %s)" % [path, lines_path.get_file()]) if err == OK else "não deu para salvar o molde (%d)" % err
	if err == OK and show:
		OS.shell_show_in_file_manager(path)
	return err


func _import_skin() -> void:
	_file_dialog(FileDialog.FILE_MODE_OPEN_FILE, "Importar a skin pintada", "",
		PackedStringArray(["*.png, *.jpg, *.jpeg, *.webp ; Imagens"]), func(path: String) -> void: import_skin_from(path))


## Importa a imagem pintada e já equipa. Devolve o resultado de CarSkin.import_file.
func import_skin_from(path: String) -> Dictionary:
	_note.text = "importando…"
	var res := await CarSkin.import_file_async(path)
	if res.get("ok", false):
		_profile.set_skin(res["hash"])
		_note.text = "skin importada e equipada"
	else:
		_note.text = str(res.get("error", "não deu para importar"))
	return res


## Cor (seletor livre), prévia do lugar (arrastar = mover) e os ajustes do decalque escolhido.
func _decal_controls(cur: Dictionary) -> void:
	var colors := row_box()
	colors.add_child(_kicker("COR"))
	var picker := ColorPickerButton.new()
	picker.color = Color(str(cur.get("color", "ffffff")))
	picker.edit_alpha = false
	picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	picker.custom_minimum_size = Vector2(0, 28)
	picker.tooltip_text = "Qualquer cor"
	var hex := Label.new()
	hex.text = "#" + picker.color.to_html(false)
	hex.custom_minimum_size = Vector2(64, 0)
	hex.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	hex.add_theme_font_size_override("font_size", 12)
	picker.color_changed.connect(func(c: Color) -> void:
		hex.text = "#" + c.to_html(false)
		_profile.set_decal_value(decal_slot, "color", c.to_html(false)))
	colors.add_child(picker)
	colors.add_child(hex)
	_grid.add_child(colors)
	_pad = PositionPad.new()
	_pad.studio = self
	_pad.slot = decal_slot
	_grid.add_child(_pad)
	# Lugares de dois lados: o esquerdo espelha o direito (desligar para textos)
	if (CarDecals.SLOTS[decal_slot]["places"] as Array).size() > 1:
		var mirror := CheckButton.new()
		mirror.text = "Espelhar no lado esquerdo"
		mirror.add_theme_font_size_override("font_size", 12)
		mirror.button_pressed = bool(cur.get("mirror", CarDecals.default_mirror(str(cur.get("id", "")))))
		mirror.tooltip_text = "Ligado: o lado esquerdo é o reflexo do direito (chamas e setas apontam para o mesmo lado do carro).\nDesligado: os dois lados leem o desenho normalmente (bom para textos)."
		mirror.toggled.connect(func(on: bool) -> void: _profile.set_decal_value(decal_slot, "mirror", on))
		_grid.add_child(mirror)
	var hint := Label.new()
	hint.text = "arraste para mover · roda: tamanho · Shift+roda: giro · duplo clique: centraliza"
	hint.theme_type_variation = "RetroMuted"
	hint.add_theme_font_size_override("font_size", 11)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.custom_minimum_size = Vector2(200, 0)
	_grid.add_child(hint)
	for spec in DECAL_SLIDERS:
		var r := row_box()
		r.add_child(_kicker(spec[0], 84))
		var sl := HSlider.new()
		sl.min_value = spec[2]
		sl.max_value = spec[3]
		sl.step = spec[4]
		sl.value = float(cur.get(spec[1], spec[7]))
		sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		sl.custom_minimum_size = Vector2(60, 20)
		StudioPanel.style_slider(sl)
		var value := Label.new()
		value.custom_minimum_size = Vector2(44, 0)
		value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		value.add_theme_font_size_override("font_size", 12)
		value.text = spec[5] % roundi(sl.value * spec[6])
		sl.value_changed.connect(func(v: float) -> void: _profile.set_decal_value(decal_slot, spec[1], v))
		r.add_child(sl)
		r.add_child(value)
		_grid.add_child(r)
		_decal_sliders[spec[1]] = [sl, value, spec]
	var reset := Button.new()
	reset.text = "Centralizar e tamanho padrão"
	reset.add_theme_font_size_override("font_size", 12)
	reset.pressed.connect(func() -> void:
		for spec in DECAL_SLIDERS:
			_profile.set_decal_value(decal_slot, spec[1], spec[7]))
	_grid.add_child(reset)


## Valor de um ajuste do decalque atual (o padrão se ainda não mudou).
func decal_value(key: String) -> float:
	var cur: Dictionary = (_profile.equipped["decals"] as Dictionary).get(decal_slot, {})
	for spec in DECAL_SLIDERS:
		if spec[1] == key:
			return float(cur.get(key, spec[7]))
	return 0.0


## Mudança vinda da prévia (arrastar/roda): dentro dos limites, vai para o perfil.
func set_decal_from_pad(key: String, value: float) -> void:
	for spec in DECAL_SLIDERS:
		if spec[1] == key:
			value = clampf(value, spec[2], spec[3])
	_profile.set_decal_value(decal_slot, key, value)


## Sliders e prévia acompanham o perfil (sem reconstruir a tela).
func _sync_decal_controls() -> void:
	if _pad and is_instance_valid(_pad):
		_pad.queue_redraw()
	for key in _decal_sliders:
		var e: Array = _decal_sliders[key]
		var sl: HSlider = e[0]
		if not is_instance_valid(sl):
			continue
		var v := decal_value(key)
		if absf(sl.value - v) > 0.0001:
			sl.set_value_no_signal(v)
		(e[1] as Label).text = e[2][5] % roundi(v * e[2][6])


func row_box() -> HBoxContainer:
	var r := HBoxContainer.new()
	r.add_theme_constant_override("separation", 6)
	return r


func _kicker(text: String, width := 64.0) -> Label:
	var l := Label.new()
	l.text = text
	l.theme_type_variation = "RetroKicker"
	l.add_theme_font_size_override("font_size", 11)
	l.custom_minimum_size = Vector2(width, 0)
	return l


func _build_engineering() -> void:
	_note.text = "só o comportamento do carro · passe o mouse para a explicação"
	var reset_all := Button.new()
	reset_all.text = "Restaurar tudo ao padrão"
	reset_all.add_theme_font_size_override("font_size", 14 if list_mode else 12)
	reset_all.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	reset_all.pressed.connect(func() -> void:
		_profile.reset_setup()
		_profile.apply_setup(car)
		_build())
	_grid.add_child(reset_all)
	for group in CarSetup.GROUPS:
		if list_mode:
			# Garagem em lista: o grupo é um item que abre (os ajustes dele aparecem embaixo, recuados)
			var params := CarSetup.PARAMS.filter(func(p: Array) -> bool: return p[1] == group)
			var changed := 0
			var std := CarSetup.standard(car)
			var setup: Dictionary = _profile.equipped.get("setup", {})
			for p: Array in params:
				if setup.has(p[0]) and absf(float(setup[p[0]]) - float(std[p[0]])) > 0.0001:
					changed += 1
			var open: bool = open_groups.has(group)
			var t := OptionTile.new()
			t.name = "Group_" + str(group)
			t.title = str(group)
			t.subtitle = "%d ajuste%s%s" % [params.size(), "" if params.size() == 1 else "s", (" · %d alterado%s" % [changed, "s" if changed > 1 else ""]) if changed > 0 else ""]
			t.art_kind = ""
			t.fold = 1 if open else 0
			t.tip_text = "Clique para %s os ajustes de %s." % ["fechar" if open else "abrir", str(group).to_lower()]
			t.pressed.connect(func() -> void:
				if open_groups.has(group):
					open_groups.erase(group)
				else:
					open_groups[group] = true
				_build())
			_add(t)
			if not open:
				continue
			for p: Array in params:
				var row := SetupRow.new()
				row.param = p
				row.studio = self
				var indent := MarginContainer.new()
				indent.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				indent.add_theme_constant_override("margin_left", GROUP_INDENT)
				indent.add_child(_row_panel(row))
				_grid.add_child(indent)
			continue
		var head := Label.new()
		head.text = str(group).to_upper()
		head.theme_type_variation = "RetroKicker"
		head.add_theme_font_size_override("font_size", 11)
		_grid.add_child(head)
		for p in CarSetup.PARAMS:
			if p[1] == group:
				var row := SetupRow.new()
				row.param = p
				row.studio = self
				_grid.add_child(row)


## Buzina desenhada à mão (sem a imagem na folha): a corneta com a boca para a direita e as ondas do
## som; [param air] = a buzina a ar, comprida e cromada (a clássica é curta e vermelha).
static func draw_horn(ci: CanvasItem, c: Vector2, s: float, air: bool, alpha: float) -> void:
	var body := Color(0.8, 0.84, 0.9, alpha) if air else Color(0.86, 0.2, 0.18, alpha)
	var dark := Color(0.12, 0.13, 0.17, alpha)
	var back := -26.0 if air else -13.0
	ci.draw_colored_polygon(PackedVector2Array([c + Vector2(back, -2.5) * s, c + Vector2(-2, -3.5) * s, c + Vector2(7, -11) * s,
		c + Vector2(10, -11) * s, c + Vector2(10, 11) * s, c + Vector2(7, 11) * s, c + Vector2(-2, 3.5) * s, c + Vector2(back, 2.5) * s]), body)
	ci.draw_rect(Rect2(c + Vector2(back - 5.0, -5.0) * s, Vector2(6, 10) * s), dark)
	ci.draw_rect(Rect2(c + Vector2(9, -11) * s, Vector2(2.5, 22) * s), dark)
	for k in 3:
		ci.draw_arc(c + Vector2(11, 0) * s, (6.0 + k * 5.0) * s, -0.75, 0.75, 12, Color(1.0, 0.85, 0.3, (0.95 - k * 0.25) * alpha),
			2.0 * s, true)


## Arte de um som do pedir passagem: os dois retrovisores com o LED aceso ([param style] "" = pisca
## âmbar, "police" = sirene vermelha e azul) ou a buzina ("horn", "airhorn").
static func draw_signal_art(ci: CanvasItem, art: Rect2, style: String, alpha: float) -> void:
	if IconAtlas.draw_fit(ci, "loja", "signal_" + (style if style != "" else "amber"), art, Color(1, 1, 1, alpha)):
		return
	var c := art.get_center()
	var s := minf(art.size.x, art.size.y * 1.6) / 70.0
	if style in CarSignalSounds.HORNS:
		draw_horn(ci, c, s, style == "airhorn", alpha)
		return
	var cols := [F1Car.SIGNAL_COLOR, F1Car.SIGNAL_COLOR]
	if style == "police":
		cols = [F1Car.SIREN_COLORS[0], F1Car.SIREN_COLORS[1]]
	for k in 2:
		var side := -1.0 if k == 0 else 1.0
		var p := c + Vector2(side * 16.0 * s, 0)
		var lc: Color = cols[k]
		for g in 4:
			ci.draw_circle(p + Vector2(side * 9.0 * s, 0), (12.0 - g * 2.8) * s, Color(lc, 0.12 * alpha))
		ci.draw_rect(Rect2(p - Vector2(11, 7) * s, Vector2(22, 14) * s), Color(0.12, 0.13, 0.17, alpha))
		ci.draw_rect(Rect2(p - Vector2(9, 5) * s, Vector2(18, 10) * s), Color(0.45, 0.55, 0.65, 0.6 * alpha))
		ci.draw_rect(Rect2(p + Vector2(side * 9.0 - 1.5, -6.0) * s, Vector2(3.0, 12.0) * s), Color(lc, alpha))


## Arte de um título: o próprio título no estilo dele, centrado e cabendo no espaço.
static func draw_title_art(ci: CanvasItem, art: Rect2, title: String, alpha: float) -> void:
	if title == "":
		return
	var font := TitleLabel.font_of(title)
	var fs := int(clampf(art.size.y * 0.32, 12.0, 26.0))
	var w := font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	if w > art.size.x - 12.0:
		fs = maxi(int(fs * (art.size.x - 12.0) / w), 8)
		w = font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	TitleLabel.draw_title(ci, Vector2(art.get_center().x - w * 0.5, art.get_center().y + fs * 0.35), title, fs,
		Time.get_ticks_msec() / 1000.0, Retro.c("text"), alpha)


func _tab_tint(kind: String) -> Color:
	var eq := _profile.equipped
	match kind:
		"primary", "secondary", "accent", "helmet", "suit", "rim", "boost":
			return Color(str(eq[kind]))
		"neon":
			return Color(str(eq["neon"])) if eq["neon_on"] and str(eq["neon"]) != "" else Retro.c("muted")
		"trail":
			var aura := ShopCatalog.effect_of(str(eq.get("trail", "")))
			if not ShopCatalog.fx_colors(aura).is_empty():
				return _profile.fx_color(aura)
			return Retro.c("accent") if str(eq.get("trail", "")) != "" else Retro.c("muted")
		"fx":
			var fx := ShopCatalog.effect_of(str(eq.get("fx", "")))
			return _profile.fx_color(fx) if fx != "" else Retro.c("muted")
		"signal":
			return Color(1.0, 0.62, 0.08) if str(eq.get("signal", "")) == "" else Retro.c("accent")
	return Retro.c("text_2")


func _add(tile: OptionTile) -> void:
	_grid.add_child(tile)


## Selo de origem de um item ganho (Profile.badge_of): CONTA (só no servidor), APARELHO (só aqui) ou,
## apagado e sem clique, o que só vale do outro lado (SÓ ONLINE / SÓ OFFLINE). Devolve se dá para
## usar agora.
func _origin(t: OptionTile, item_id: String) -> bool:
	var b := _profile.badge_of(item_id)
	var usable: bool = b[2]
	if b[0] == "":
		return usable
	_origin_shown[b[0]] = true
	t.badge = b[0]
	t.badge_color = Retro.c(b[1])
	var where := "só na conta do servidor" if _profile.origin(item_id) == "account" else "só neste aparelho"
	t.tip_rows = t.tip_rows + [["Coleção", where, Retro.c(b[1])]]
	if not usable:
		t.dim = true
		t.disabled = true
		t.focus_mode = Control.FOCUS_NONE
		t.tip_text = "Está na sua conta do servidor: conecte para usar." if b[0] == "SÓ ONLINE" else "Só neste aparelho: este servidor não aceita os itens do aparelho."
	return usable


## Pinturas dos body kits (ShopCatalog.KIT_PAINTS): as dos kits que a conta tem (owned) ou as dos que
## faltam, apagadas e sem clique.
func _kit_paint_tiles(owned: bool) -> void:
	for id: String in ShopCatalog.KIT_PAINTS:
		if _profile.owns(ShopCatalog.paint_kit(id)) != owned:
			continue
		var kit_name := str(ShopCatalog.KIT_PAINTS[id]["name"])
		_tile(id, kit_name, _profile.equipped["livery"] == id, _profile.equip_livery.bind(id))
		var kt := _grid.get_child(_grid.get_child_count() - 1) as OptionTile
		if kt == null:
			continue
		kt.name = "KitPaint_" + str(ShopCatalog.KIT_PAINTS[id]["kit"])
		kt.subtitle = "cores do kit" if owned else "ganhe o body kit"
		kt.tip_text = "As três cores do carro que inspirou o kit, nos mesmos lugares (aplica o esquema Clássico)." if owned 				else "Exclusiva de quem tem o body kit %s (Estúdio > Body kits)." % kit_name
		kt.disabled = not owned


func _tile(id: String, title: String, selected: bool, on_press: Callable) -> void:
	var t := OptionTile.new()
	t.item_id = id
	t.title = title
	t.art_kind = "livery"
	t.selected = selected
	t.pressed.connect(on_press)
	_add(t)


func _color_tiles(field: String) -> void:
	var current := str(_profile.equipped.get(field, ""))
	_color_picker_tile(field)
	for sug in _profile.color_suggestions(field):
		var c: Color = sug[1]
		var t := OptionTile.new()
		t.title = sug[0]
		t.art_kind = "color"
		t.color = c
		t.selected = c.to_html(false) == current
		t.pressed.connect(_profile.equip_color.bind(field, c))
		_add(t)


## Primeira opção da grade: a cor atual com o seletor livre (qualquer cor).
func _color_picker_tile(field: String) -> void:
	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(0, 64) if list_mode else TILE
	box.add_theme_constant_override("separation", 4)
	var picker := ColorPickerButton.new()
	picker.color = Color(str(_profile.equipped.get(field, "ffffff")))
	picker.edit_alpha = false
	picker.size_flags_vertical = Control.SIZE_EXPAND_FILL
	picker.tooltip_text = "Escolher qualquer cor"
	# Ao arrastar no seletor só o carro muda; a tela é refeita quando ele fecha
	picker.color_changed.connect(func(c: Color) -> void:
		_profile.equipped[field] = c.to_html(false)
		if car and car.config:
			_profile.apply_to_config(car.config))
	picker.popup_closed.connect(func() -> void: _profile.equip_color(field, picker.color))
	box.add_child(picker)
	var l := Label.new()
	l.text = "Qualquer cor · #%s" % picker.color.to_html(false)
	l.add_theme_font_size_override("font_size", 12)
	l.add_theme_color_override("font_color", Retro.c("text"))
	box.add_child(l)
	_grid.add_child(box)


func _stats_rows(slot: String, variant: String) -> Array:
	var st := CarPartCatalog.variant_stats(slot, variant)
	if st.is_empty():
		return [["Efeito", "peça de referência"]]
	var rows := []
	if st.has("downforce"):
		rows.append(["Carga", "%+.2f m²" % st["downforce"], Retro.c("good") if st["downforce"] > 0 else Retro.c("warn")])
	if st.has("drag"):
		rows.append(["Arrasto", "%+.2f m²" % st["drag"], Retro.c("good") if st["drag"] < 0 else Retro.c("warn")])
	if st.has("balance"):
		rows.append(["Balanço", "%+d%% frente" % roundi(st["balance"] * 100.0)])
	return rows


## Efeito principal da peça, curto, para a arte do cartão (o resto fica no tooltip).
func _stat_badge(slot: String, variant: String) -> String:
	if variant == CarPartCatalog.default_variant(slot):
		return "padrão"
	var st := CarPartCatalog.variant_stats(slot, variant)
	if st.has("downforce") and absf(float(st["downforce"])) > 0.001:
		return "carga %+.2f" % st["downforce"]
	if st.has("drag") and absf(float(st["drag"])) > 0.001:
		return "arrasto %+.2f" % st["drag"]
	return "visual"


func _stats_text(slot: String, variant: String) -> String:
	var st := CarPartCatalog.variant_stats(slot, variant)
	if st.is_empty():
		return "Referência"
	var parts := PackedStringArray()
	if st.has("downforce"):
		parts.append("downforce %+.2f m²" % st["downforce"])
	if st.has("drag"):
		parts.append("arrasto %+.2f m²" % st["drag"])
	if st.has("balance"):
		parts.append("balanço %+d%%" % roundi(st["balance"] * 100.0))
	return ", ".join(parts)


## Esfera ilustrando um acabamento: sombra, brilho especular (tamanho/força pelo acabamento),
## flocos (metálico), borda clara (perolado) e reflexo de céu/chão (cromado).
static func draw_finish_ball(ci: CanvasItem, c: Vector2, r: float, base: Color, finish: int) -> void:
	var steps := 10
	for k in steps:
		var f := float(k) / steps
		var col := base.darkened(0.45 * (1.0 - f))
		if finish == 5:
			col = Color(0.25, 0.3, 0.36).lerp(Color(0.85, 0.92, 1.0), f).lerp(base, 0.35)
		ci.draw_circle(c + Vector2(r, r) * 0.18 * f, r * (1.0 - f * 0.55), col)
	if finish == 1:
		var rng := RandomNumberGenerator.new()
		rng.seed = 7
		for k in 26:
			var a := rng.randf() * TAU
			var d := sqrt(rng.randf()) * r * 0.9
			ci.draw_circle(c + Vector2(cos(a), sin(a)) * d, 1.0, Color(1, 1, 1, rng.randf_range(0.3, 0.8)))
	if finish == 2:
		ci.draw_arc(c, r * 0.95, 0, TAU, 40, Color(0.85, 0.95, 1.0, 0.7), r * 0.12)
	var spec: float = [0.9, 1.0, 1.0, 0.45, 0.0, 1.0][clampi(finish, 0, 5)]
	var size: float = [0.22, 0.16, 0.18, 0.4, 0.0, 0.12][clampi(finish, 0, 5)]
	if spec > 0.0:
		ci.draw_circle(c - Vector2(r, r) * 0.35, r * size, Color(1, 1, 1, spec))
	if finish == 5:
		ci.draw_line(c + Vector2(-r * 0.8, r * 0.1), c + Vector2(r * 0.8, r * 0.1), Color(1, 1, 1, 0.8), 2.0)
	ci.draw_arc(c, r, 0, TAU, 40, Color(0, 0, 0, 0.45), 1.5)


## Opção do Estúdio: todas do mesmo tamanho (arte em cima, nome embaixo).
class OptionTile extends Button:
	var item_id := ""
	var title := ""
	var subtitle := ""
	var art_kind := "color"
	var color := Color.WHITE
	## Acabamento (arte "finish"): mesmo índice de CarConfig.PAINT_FINISHES.
	var finish := 0
	## Esquema de pintura (art_kind "scheme") e as 3 cores da prévia.
	var scheme := 0
	var scheme_cols: Array = []
	## Pintura (art_kind "livery") sem item da loja: as 3 cores (padrão salvo pelo jogador).
	var paint_cols: Array = []
	var selected := false
	## Tooltip em cartão: título (padrão = nome), texto e linhas de valores.
	var tip_title := ""
	var tip_text := ""
	var tip_rows: Array = []
	## Decalque (art_kind "decal"): o desenho, tingido com `color`.
	var decal: Texture2D
	## Galeria: selo de estado ("✓", "FALTA", "GRÁTIS") e peça que falta apagada.
	var badge := ""
	var badge_color := Color.WHITE
	var dim := false
	## Peça (art_kind "part"): a silhueta branca dela; `subtitle` vai pequeno no canto.
	var part_slot := ""
	var part_variant := ""
	## Linha da lista da garagem (em vez do cartão): nome na cor da raridade e, para o que se vê no próprio
	## carro (ROW_SWATCH), só um retângulo pequeno no começo; o resto leva a arte pequena à direita.
	## Vale o make_rows de quando a opção foi criada (o painel liga durante a montagem).
	static var make_rows := false
	static var make_intro := false
	const ROW_H := 42.0
	## Prévia da linha: à direita, da altura da linha, e o degradê para escuro na ponta esquerda dela.
	const PREVIEW_W := 120.0
	const PREVIEW_FADE := 50.0
	## Em seleção (mouse ou foco) a linha cresce um pouco e vai para a direita, longe do canto da tela
	## (a lista guarda essa margem à direita: LIST_MARGIN).
	const ROW_GROW := 0.03
	const ROW_SHIFT := 10.0
	## Tamanho do corte diagonal dos cantos da linha (px).
	const CHAMFER := 9.0
	## Som discreto ao passar o mouse numa linha (no máximo um a cada HOVER_GAP ms).
	const HOVER_GAP := 45
	static var _last_hover := 0
	const ROW_SWATCH := ["livery", "color", "scheme", "finish", "part", "kit", "look"]
	var row := false
	## Item que abre e fecha (grupos da engenharia): -1 = não é; 0 = fechado; 1 = aberto (seta à direita).
	var fold := -1
	## O que a conta não tem (desativado, clicar mostra onde ganhar) e se é o escolhido para ver no carro.
	var locked := false
	var picked := false
	## Animação da linha: o destaque que desliza da esquerda com o mouse ou o foco (0 a 1) e a entrada
	## em cascata quando a lista muda de categoria (1 = fora, 0 = no lugar).
	var hl := 0.0:
		set(v):
			hl = v
			# (a linha que cresce fica por cima das vizinhas)
			z_index = 1 if v > 0.01 else 0
			queue_redraw()
	var intro := 0.0:
		set(v):
			intro = v
			modulate.a = 1.0 - v
			queue_redraw()
	var _hl_tween: Tween

	func _init() -> void:
		row = make_rows
		if row and make_intro:
			intro = 1.0

	func _ready() -> void:
		custom_minimum_size = StudioPanel.TILE
		flat = true
		if row:
			custom_minimum_size = Vector2(0, ROW_H)
			size_flags_horizontal = Control.SIZE_EXPAND_FILL
			for s: Signal in [mouse_entered, mouse_exited, focus_entered, focus_exited]:
				s.connect(func() -> void: _hover_anim.call_deferred())
			mouse_entered.connect(_hover_sound)
		if tooltip_text == "":
			tooltip_text = title
		if art_kind in ["part", "kit"]:
			PartSilhouette.notifier().rendered.connect(queue_redraw)
		mouse_entered.connect(queue_redraw)
		mouse_exited.connect(queue_redraw)
		focus_entered.connect(queue_redraw)
		focus_exited.connect(queue_redraw)

	func _make_custom_tooltip(_for_text: String) -> Object:
		return Retro.make_tooltip(tip_title if tip_title != "" else title, tip_text, tip_rows)

	## Onde a linha está desenhada agora (crescida e deslocada na seleção): o marcador de seleção do
	## controle (FocusHint) segue isto em vez do retângulo parado do botão.
	func focus_rect() -> Rect2:
		var r := get_global_rect()
		if not row:
			return r
		var scl := 1.0 + ROW_GROW * hl
		var k := get_global_transform().get_scale()
		return Rect2(r.position + Vector2(_shift_x(scl), -size.y * (scl - 1.0) * 0.5) * k, r.size * scl)

	## Deslocamento da linha em seleção: para a direita, ou (lista espelhada) para a esquerda, crescendo
	## para lá.
	func _shift_x(scl: float) -> float:
		if StudioPanel.list_mirror:
			return -ROW_SHIFT * hl - size.x * (scl - 1.0)
		return ROW_SHIFT * hl

	func _hover_sound() -> void:
		var now := Time.get_ticks_msec()
		if disabled or now - _last_hover < HOVER_GAP:
			return
		_last_hover = now
		UiSounds.play(self, UiSounds.tyre_move(), -17.0)

	func _hover_anim() -> void:
		if not is_inside_tree():
			return
		var on := is_hovered() or has_focus()
		if _hl_tween:
			_hl_tween.kill()
		_hl_tween = create_tween()
		_hl_tween.tween_property(self, "hl", 1.0 if on else 0.0, 0.14 if on else 0.26).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

	func _draw() -> void:
		if row:
			_draw_row()
			return
		var r := Rect2(Vector2.ZERO, size)
		draw_rect(r, Color(Retro.c("surface_2"), 0.55))
		var art := Rect2(6, 6, size.x - 12, size.y - 36)
		draw_rect(art, Color(Retro.c("bg"), 0.55))
		var a_mul := 0.5 if dim else 1.0
		_draw_art(art, a_mul)
		draw_string(Retro.body(600), Vector2(8, size.y - 11), title, HORIZONTAL_ALIGNMENT_LEFT, size.x - 16, 13,
			Retro.c("text") if selected else Retro.c("text_2"))
		if badge != "":
			var f := Retro.display(800)
			var bw := f.get_string_size(badge, HORIZONTAL_ALIGNMENT_LEFT, -1, 9).x + 10
			var br := Rect2(size.x - bw - 8, 9, bw, 15)
			draw_rect(br, Color(Retro.c("bg"), 0.85))
			draw_rect(br, badge_color, false, 1.0)
			draw_string(f, br.position + Vector2(5, 11), badge, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, badge_color)
		if selected:
			draw_rect(r.grow(1.0), Color(Retro.c("accent"), 0.3))
			draw_rect(r, Retro.c("accent"), false, 2.0)
		elif is_hovered():
			draw_rect(r, Retro.line(3), false, 1.0)
		else:
			draw_rect(r, Retro.line(1), false, 1.0)
		if has_focus():
			draw_rect(r.grow(3.0), Retro.c("accent_2"), false, 2.0)

	## Linha da lista: fundo, destaque deslizante, retângulo da cor (o que se vê no carro) ou arte pequena
	## à direita, nome na cor da raridade, selo e moldura. Equipada: barra e fundo na cor de destaque.
	func _draw_row() -> void:
		var shape := _shape()
		var a_mul := 0.5 if dim else 1.0
		var scl := 1.0 + ROW_GROW * hl
		var base := Vector2(_shift_x(scl), -size.y * (scl - 1.0) * 0.5)
		draw_set_transform(base, 0.0, Vector2(scl, scl))
		# (sem o painel atrás: a linha tem o seu próprio fundo escuro)
		draw_colored_polygon(shape, Color(Retro.c("bg"), 0.62 if dim else 0.86))
		draw_colored_polygon(shape, Color(Retro.c("surface_2"), 0.22 if dim else 0.4))
		var mir := StudioPanel.list_mirror
		if hl > 0.0:
			# (o destaque desliza do lado do nome: da esquerda, ou da direita na lista espelhada)
			var hx := size.x * (1.0 - hl) if mir else 0.0
			_clip_rect(Rect2(hx, 0, size.x * hl, size.y), Color(Retro.c("accent"), 0.16 * hl))
			_clip_rect(Rect2(hx, size.y - 2.0, size.x * hl, 2.0), Color(Retro.c("accent_2"), 0.7 * hl))
		if selected:
			draw_colored_polygon(shape, Color(Retro.c("accent"), 0.22))
		elif picked:
			draw_colored_polygon(shape, Color(Retro.c("warn"), 0.12))
		draw_set_transform(base + Vector2((28.0 if mir else -28.0) * intro, 0.0), 0.0, Vector2(scl, scl))
		# Faixa do texto [left, right]. Lista espelhada (à direita da tela): a prévia vem para a esquerda e o
		# nome encosta à direita.
		var left := 14.0 + 6.0 * hl
		var right := size.x - 10.0
		if mir:
			left = 10.0
			right = size.x - 14.0 - 6.0 * hl
		if fold >= 0:
			# Seta: para fora fechado (para a direita; espelhada, para a esquerda), para baixo aberto
			var c := Vector2(22.0 if mir else size.x - 22.0, size.y * 0.5)
			var ink: Color = Retro.c("accent_2") if fold == 1 or hl > 0.5 else Retro.c("text_2")
			var s := -1.0 if mir else 1.0
			var pts := PackedVector2Array([c + Vector2(-4 * s, -7), c + Vector2(4 * s, 0), c + Vector2(-4 * s, 7)]) if fold == 0 \
				else PackedVector2Array([c + Vector2(-7, -4), c + Vector2(7, -4), c + Vector2(0, 4)])
			draw_colored_polygon(pts, ink)
			if mir:
				left = 40.0
			else:
				right = size.x - 40.0
		if art_kind != "":
			var pv := Rect2(0.0 if mir else size.x - PREVIEW_W, 0.0, PREVIEW_W, size.y)
			if art_kind in ROW_SWATCH:
				_draw_swatch(pv, a_mul)
			else:
				_clip_rect(pv, Color(Retro.c("bg"), 0.5))
				# (os ícones ocupam a prévia na altura toda, sem a faixa de raridade embaixo)
				var ax := pv.position.x + (2.0 if mir else PREVIEW_FADE * 0.5)
				_draw_art(Rect2(ax, pv.position.y + 1.0, pv.size.x - PREVIEW_FADE * 0.5 - 2.0, pv.size.y - 2.0), a_mul)
			# (mescla com o fundo da linha: escuro na ponta do lado do nome, sumindo para fora)
			var dark := Color(Retro.c("bg"), 0.97)
			var clear := Color(Retro.c("bg"), 0.0)
			var fx := pv.end.x - PREVIEW_FADE if mir else pv.position.x
			var cols := PackedColorArray([clear, dark, dark, clear]) if mir else PackedColorArray([dark, clear, clear, dark])
			draw_polygon(PackedVector2Array([Vector2(fx, pv.position.y), Vector2(fx + PREVIEW_FADE, pv.position.y),
				Vector2(fx + PREVIEW_FADE, pv.end.y), Vector2(fx, pv.end.y)]), cols)
			if mir:
				left = pv.end.x + 6.0
			else:
				right = pv.position.x - 6.0
		if badge != "":
			var f := Retro.display(800)
			var bw := f.get_string_size(badge, HORIZONTAL_ALIGNMENT_LEFT, -1, 9).x + 10.0
			var br := Rect2(left if mir else right - bw, (size.y - 15.0) * 0.5, bw, 15.0)
			draw_rect(br, Color(Retro.c("bg"), 0.85))
			draw_rect(br, badge_color, false, 1.0)
			draw_string(f, br.position + Vector2(5, 11), badge, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, badge_color)
			if mir:
				left = br.end.x + 8.0
			else:
				right = br.position.x - 8.0
		var name_col: Color = Retro.c("text") if selected else Retro.c("text_2")
		if ShopCatalog.ITEMS.has(item_id):
			name_col = ShopCatalog.RARITY_COLORS[ShopCatalog.item(item_id)["rarity"]]
		if dim:
			name_col = Color(name_col, 0.42)
		var ty := size.y * 0.5 + (0.0 if subtitle == "" else -2.0) + 5.0
		var align := HORIZONTAL_ALIGNMENT_RIGHT if mir else HORIZONTAL_ALIGNMENT_LEFT
		draw_string(Retro.body(800), Vector2(left, ty), title, align, maxf(right - left, 10.0), 15, name_col)
		if subtitle != "":
			draw_string(Retro.body(500), Vector2(left, ty + 14.0), subtitle, align, maxf(right - left, 10.0), 10,
				Color(Retro.c("muted"), a_mul))
		draw_set_transform(base, 0.0, Vector2(scl, scl))
		var outline := shape.duplicate()
		outline.append(shape[0])
		var bar_x := size.x - 4.0 if mir else 0.0
		if selected:
			_clip_rect(Rect2(bar_x, 0, 4, size.y), Retro.c("accent"))
			draw_polyline(outline, Color(Retro.c("accent"), 0.8), 1.0, true)
		elif picked:
			_clip_rect(Rect2(bar_x, 0, 4, size.y), Retro.c("warn"))
			draw_polyline(outline, Color(Retro.c("warn"), 0.7), 1.0, true)
		else:
			draw_polyline(outline, Retro.line(2 if hl > 0.5 else 1), 1.0, true)

	## A forma da linha: os cantos de cima à esquerda e de baixo à direita cortados na diagonal (chanfrados),
	## como os botões do jogo.
	func _shape() -> PackedVector2Array:
		var c := minf(CHAMFER, size.y * 0.4)
		return PackedVector2Array([Vector2(c, 0), Vector2(size.x, 0), Vector2(size.x, size.y - c), Vector2(size.x - c, size.y),
			Vector2(0, size.y), Vector2(0, c)])

	## Pinta a parte de `poly` que fica dentro da linha chanfrada.
	func _clip_poly(poly: PackedVector2Array, color: Color) -> void:
		for p: PackedVector2Array in Geometry2D.intersect_polygons(poly, _shape()):
			draw_colored_polygon(p, color)

	func _clip_rect(rect: Rect2, color: Color) -> void:
		_clip_poly(PackedVector2Array([rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)]), color)

	## Uma textura em `dest`, recortada pela linha chanfrada.
	func _clip_texture(tex: Texture2D, dest: Rect2) -> void:
		var rect := PackedVector2Array([dest.position, Vector2(dest.end.x, dest.position.y), dest.end, Vector2(dest.position.x, dest.end.y)])
		for p: PackedVector2Array in Geometry2D.intersect_polygons(rect, _shape()):
			var uvs := PackedVector2Array()
			for v in p:
				uvs.append((v - dest.position) / dest.size)
			draw_polygon(p, PackedColorArray([Color.WHITE]), uvs, tex)

	## Prévia do que se vê no carro, ocupando a prévia inteira (recortada nos cantos chanfrados): as 3 cores
	## da pintura, a cor, o esquema, o acabamento, a peça ou o kit sobre a cor da raridade.
	func _draw_swatch(pv: Rect2, a_mul: float) -> void:
		var body := preview_body(pv)
		match art_kind:
			"livery":
				# As três cores em faixas inclinadas, ocupando a prévia
				var cols: Array = paint_cols if not paint_cols.is_empty() else Array(ShopCatalog.colors_of(item_id))
				if cols.size() >= 3:
					var xs := [0.0, 0.5, 0.78, 1.0]
					var k := pv.size.y * 0.4
					for i in 3:
						var a: float = pv.position.x + pv.size.x * float(xs[i])
						var b: float = pv.position.x + pv.size.x * float(xs[i + 1])
						_clip_poly(PackedVector2Array([Vector2(a + (k if i > 0 else 0.0), 0.0), Vector2(b + (k if i < 2 else 0.0), 0.0),
							Vector2(b, pv.size.y), Vector2(a, pv.size.y)]), Color(cols[i], a_mul))
			"color":
				_clip_rect(pv, Color(color, a_mul))
			"finish":
				_clip_rect(pv, Color(color.darkened(0.45), a_mul))
				StudioPanel.draw_finish_ball(self, Vector2(body.get_center().x + 8.0, pv.get_center().y), pv.size.y * 0.4, color, finish)
			"scheme":
				# Só o padrão (as 3 cores como ficam na lateral), sem o desenho do carro
				_clip_texture(CarLivery.scheme_pattern(scheme, scheme_cols), pv)
			"part", "kit":
				# Fundo na cor da raridade e a silhueta da peça (do kit: a cabine dele)
				var rc: Color = Retro.c("muted")
				if ShopCatalog.ITEMS.has(item_id):
					rc = ShopCatalog.RARITY_COLORS[ShopCatalog.item(item_id)["rarity"]]
				elif art_kind == "part":
					var pid := PlayerProfile.part_item(part_slot, part_variant)
					if pid != "":
						rc = ShopCatalog.RARITY_COLORS[ShopCatalog.item(pid)["rarity"]]
				_clip_rect(pv, Color(rc.darkened(0.55), 0.9 * a_mul))
				var slot := part_slot if art_kind == "part" else "halo"
				var variant := part_variant if art_kind == "part" else str(ShopCatalog.kit_parts(item_id).get("halo", ""))
				PartSilhouette.draw(self, slot, variant, body.grow(-2.0), Color(1, 1, 1, a_mul))

	## Onde a arte vai dentro da prévia da linha (à direita do degradê).
	func preview_body(pv: Rect2) -> Rect2:
		if StudioPanel.list_mirror and row:
			# (lista espelhada: o degradê fica do lado direito da prévia)
			return Rect2(pv.position.x + 4.0, pv.position.y + 3.0, pv.size.x - PREVIEW_FADE * 0.6 - 4.0, pv.size.y - 6.0)
		return Rect2(pv.position.x + PREVIEW_FADE * 0.6, pv.position.y + 3.0, pv.size.x - PREVIEW_FADE * 0.6 - 4.0, pv.size.y - 6.0)

	## A arte da opção dentro de `art` (o cartão inteiro, ou a arte pequena da linha).
	func _draw_art(art: Rect2, a_mul: float) -> void:
		match art_kind:
			"livery":
				var cols: Array = paint_cols if not paint_cols.is_empty() else Array(ShopCatalog.colors_of(item_id))
				var w := art.size.x
				var k := art.size.y * 0.35
				var xs := [0.0, w * 0.45, w * 0.72, w]
				for i in 3:
					var a: float = xs[i]
					var b: float = xs[i + 1]
					draw_colored_polygon(PackedVector2Array([art.position + Vector2(a + (k if i > 0 else 0.0), 0),
						art.position + Vector2(b + (k if i < 2 else 0.0), 0), art.position + Vector2(b, art.size.y),
						art.position + Vector2(a, art.size.y)]), Color(cols[i], a_mul))
				if ShopCatalog.ITEMS.has(item_id):
					var rc: Color = ShopCatalog.RARITY_COLORS[ShopCatalog.item(item_id)["rarity"]]
					draw_rect(Rect2(art.position.x, art.end.y - 3, art.size.x, 3), rc)
			"color":
				draw_circle(art.get_center(), art.size.y * 0.36, Color(color, a_mul))
				draw_arc(art.get_center(), art.size.y * 0.36, 0, TAU, 32, Color(0, 0, 0, 0.45), 1.5)
			"glow":
				# Brilho do boost: a chama em cinza da folha, tingida com a cor (ou o disco de antes)
				if not IconAtlas.draw_fit(self, "loja", "boost", art if row else art.grow(-2.0), Color(color, a_mul)):
					for g in 4:
						draw_circle(art.get_center(), art.size.y * (0.55 - g * 0.07), Color(color, 0.1))
					draw_circle(art.get_center(), art.size.y * 0.26, Color(color, a_mul))
			"signal":
				StudioPanel.draw_signal_art(self, art, ShopCatalog.signal_of(item_id), a_mul)
				if ShopCatalog.ITEMS.has(item_id) and not row:
					var rc: Color = ShopCatalog.RARITY_COLORS[ShopCatalog.item(item_id)["rarity"]]
					draw_rect(Rect2(art.position.x, art.end.y - 3, art.size.x, 3), rc)
			"title":
				StudioPanel.draw_title_art(self, art, ShopCatalog.title_of(item_id), a_mul)
			"icon", "banner":
				# Card de jogador: o ícone no meio, ou o banner preenchendo a arte
				if art_kind == "icon":
					CardArt.icon(self, ShopCatalog.card_art(item_id, "icon"), art.grow(-4.0), a_mul)
				else:
					CardArt.banner(self, ShopCatalog.card_art(item_id, "banner"), art, a_mul)
				if ShopCatalog.ITEMS.has(item_id) and not row:
					var rc: Color = ShopCatalog.RARITY_COLORS[ShopCatalog.item(item_id)["rarity"]]
					draw_rect(Rect2(art.position.x, art.end.y - 3, art.size.x, 3), rc)
			"trail":
				CarParticles.draw_icon(self, ShopCatalog.effect_of(item_id), art if row else art.grow(-4.0), a_mul)
				if ShopCatalog.ITEMS.has(item_id) and not row:
					var rc: Color = ShopCatalog.RARITY_COLORS[ShopCatalog.item(item_id)["rarity"]]
					draw_rect(Rect2(art.position.x, art.end.y - 3, art.size.x, 3), rc)
			"finish":
				StudioPanel.draw_finish_ball(self, art.get_center(), art.size.y * 0.4, color, finish)
			"scheme":
				# O carro de lado (em cima) e de cima (embaixo), frente para a direita
				var tex := CarLivery.scheme_preview(scheme, scheme_cols)
				var box := art.grow(-3.0)
				var k := minf(box.size.x / tex.get_width(), box.size.y / tex.get_height())
				var sz := Vector2(tex.get_width(), tex.get_height()) * k
				draw_texture_rect(tex, Rect2(box.get_center() - sz * 0.5, sz), false, Color(1, 1, 1, a_mul))
			"off":
				draw_arc(art.get_center(), art.size.y * 0.3, 0, TAU, 32, Retro.c("muted"), 2.0)
				draw_line(art.get_center() + Vector2(-12, 12), art.get_center() + Vector2(12, -12), Retro.c("muted"), 2.0)
			"part":
				# Abaixo do efeito (canto esquerdo) e do selo da Galeria (canto direito)
				var box := art.grow(-8.0)
				if (subtitle != "" or badge != "") and not row:
					box = Rect2(box.position + Vector2(0, 10), box.size - Vector2(0, 10))
				if not PartSilhouette.draw(self, part_slot, part_variant, box, Color(1, 1, 1, a_mul)):
					draw_string(Retro.display(800), Vector2(art.position.x, art.get_center().y + 5),
						CarPartCatalog.slot_label(part_slot).to_upper(), HORIZONTAL_ALIGNMENT_CENTER, art.size.x, 11,
						Color(Retro.c("accent_2"), a_mul))
				if subtitle != "":
					draw_string(Retro.display(700), Vector2(art.position.x + 4, art.position.y + 12), subtitle.to_upper(),
						HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Retro.c("accent_2"))
			"decal":
				# Fundo cinza-escuro (decalques claros e escuros aparecem) e o desenho na proporção
				draw_rect(art, Color(0.24, 0.25, 0.3, 0.9))
				if decal:
					var aspect := float(decal.get_width()) / maxf(decal.get_height(), 1.0)
					var box := art.grow(-6.0)
					var w := minf(box.size.x, box.size.y * aspect)
					var dr := Rect2(box.get_center() - Vector2(w, w / aspect) * 0.5, Vector2(w, w / aspect))
					draw_texture_rect(decal, dr, false, Color(color, a_mul))
				else:
					draw_string(Retro.body(600), Vector2(art.position.x, art.get_center().y + 5), "SVG inválido",
						HORIZONTAL_ALIGNMENT_CENTER, art.size.x, 11, Retro.c("bad"))
				if subtitle != "" and not row:
					draw_string(Retro.display(700), Vector2(art.position.x + 4, art.position.y + 12), subtitle.to_upper(),
						HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Retro.c("accent_2"))
			"kit":
				var kbox := art.grow(-6.0)
				if not PartSilhouette.draw(self, "halo", str(ShopCatalog.kit_parts(item_id).get("halo", "")), kbox, Color(1, 1, 1, a_mul)):
					draw_string(Retro.display(800), Vector2(art.position.x, art.get_center().y + 5), "BODY KIT",
						HORIZONTAL_ALIGNMENT_CENTER, art.size.x, 11, Color(Retro.c("accent_2"), a_mul))


## Sub-aba de texto (os tipos de peça dentro da aba Peças, no Estúdio e na Galeria).
class SubTab extends Button:
	const FONT_SIZE := 11
	var label := ""
	## Lugar do carro da sub-aba (aba Peças).
	var slot := ""
	var selected := false

	func _ready() -> void:
		flat = true
		var w := Retro.body(700).get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x
		custom_minimum_size = Vector2(ceilf(w) + 16.0, 26)
		mouse_entered.connect(queue_redraw)
		mouse_exited.connect(queue_redraw)
		focus_entered.connect(queue_redraw)
		focus_exited.connect(queue_redraw)

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		# (fundo escuro: no topo da garagem as sub-abas ficam sobre a cena 3D)
		draw_rect(r, Color(Retro.c("bg"), 0.8))
		if selected:
			draw_rect(r, Color(Retro.c("accent"), 0.28))
			draw_rect(Rect2(0, size.y - 2.0, size.x, 2.0), Retro.c("accent"))
		elif is_hovered():
			draw_rect(r, Color(Retro.c("accent"), 0.12))
		draw_rect(r, Retro.line(2 if selected else 1), false, 1.0)
		if has_focus():
			draw_rect(r.grow(2.0), Retro.c("accent_2"), false, 2.0)
		draw_string(Retro.body(700), Vector2(8, size.y * 0.5 + 4.0), label, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE,
			Retro.c("text") if selected or is_hovered() else Retro.c("text_2"))


## Cor de opção de um efeito (abas Efeitos extras e Aura): um disco pequeno na cor; o nome fica no tooltip.
class ColorSwatch extends Button:
	var color := Color.WHITE
	var selected := false

	func _ready() -> void:
		custom_minimum_size = Vector2(30, 30)
		flat = true
		mouse_entered.connect(queue_redraw)
		mouse_exited.connect(queue_redraw)
		focus_entered.connect(queue_redraw)
		focus_exited.connect(queue_redraw)

	func _draw() -> void:
		var c := size * 0.5
		var r := minf(size.x, size.y) * 0.5 - 5.0
		draw_circle(c, r, color)
		draw_arc(c, r, 0, TAU, 28, Color(0, 0, 0, 0.5), 1.5, true)
		if selected:
			draw_arc(c, r + 3.0, 0, TAU, 32, Retro.c("accent"), 2.0, true)
		elif is_hovered():
			draw_arc(c, r + 3.0, 0, TAU, 32, Retro.line(3), 1.0, true)
		if has_focus():
			draw_rect(Rect2(Vector2.ZERO, size), Retro.c("accent_2"), false, 2.0)


## Aba da coluna: só o ícone (pictograma da folha "abas" ou desenho à mão), nome no tooltip.
class IconTab extends Button:
	## Abas cujo ícone leva a cor equipada (`tint`).
	const TINTED_TABS := ["primary", "secondary", "accent", "helmet", "suit", "rim", "boost", "neon", "trail", "fx", "signal"]
	var icon_kind := "livery"
	## Aba principal da garagem: o botão do tema (o mesmo visual dos botões principais; a aberta é o
	## botão em destaque) com o ícone por cima.
	var big := false
	var selected := false:
		set(v):
			selected = v
			if big:
				theme_type_variation = "PrimaryButton" if v else ""
			queue_redraw()
	var tint := Color.WHITE
	var tip_text := ""
	var tip_rows: Array = []

	func _ready() -> void:
		custom_minimum_size = Vector2(58, 46) if big else Vector2(48, 48)
		flat = not big
		if big:
			theme_type_variation = "PrimaryButton" if selected else ""
		mouse_entered.connect(queue_redraw)
		mouse_exited.connect(queue_redraw)
		focus_entered.connect(queue_redraw)
		focus_exited.connect(queue_redraw)

	func _make_custom_tooltip(for_text: String) -> Object:
		return Retro.make_tooltip(for_text, tip_text, tip_rows)

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		if big:
			# (o fundo e a moldura são o estilo do botão do tema; aqui só o ícone)
			var bc := size * 0.5
			var bink: Color = Retro.c("on_accent") if selected else (Retro.c("text") if is_hovered() or has_focus() else Retro.c("text_2"))
			var bglyph := "paint" if icon_kind in ["primary", "secondary", "accent"] else ("sound" if icon_kind == "signal" else icon_kind)
			if IconAtlas.draw_fit(self, "abas", bglyph, Rect2(bc - Vector2(15, 15), Vector2(30, 30)), bink):
				return
			_draw_glyph(bc, bink)
			return
		# (fundo escuro: no topo da garagem as abas ficam sobre a cena 3D)
		draw_rect(r, Color(Retro.c("bg"), 0.8))
		if selected:
			draw_rect(r, Color(Retro.c("accent"), 0.28))
			draw_rect(Rect2(0, 0, 3, size.y), Retro.c("accent"))
		elif is_hovered():
			draw_rect(r, Color(Retro.c("accent"), 0.12))
		draw_rect(r, Retro.line(2 if selected else 1), false, 1.0)
		if has_focus():
			draw_rect(r.grow(2.0), Retro.c("accent_2"), false, 2.0)
		var c := size * 0.5
		var ink := Retro.c("text") if selected or is_hovered() else Retro.c("text_2")
		# Pictograma da folha "abas", tingido com a cor equipada (abas de cor) ou com a do texto;
		# sem a folha, o desenho à mão abaixo
		var fields := ["primary", "secondary", "accent"]
		# (a aba de sons guarda o id antigo, "signal"; o pictograma dela é o alto-falante, "sound")
		var glyph := "paint" if icon_kind in fields else ("sound" if icon_kind == "signal" else icon_kind)
		var gcol := ink
		if icon_kind in TINTED_TABS and tint != Color.WHITE:
			gcol = tint if tint.get_luminance() >= 0.28 else tint.lerp(ink, 0.55)
		if IconAtlas.draw_fit(self, "abas", glyph, Rect2(c - Vector2(15, 15), Vector2(30, 30)), gcol):
			if icon_kind in fields:
				var num: String = {"primary": "1", "secondary": "2", "accent": "3"}[icon_kind]
				draw_string(Retro.display(900), Vector2(size.x - 14, size.y - 6), num, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, ink)
			return
		_draw_glyph(c, ink)

	## O ícone desenhado à mão (sem a imagem na folha "abas"), centrado em `c`.
	func _draw_glyph(c: Vector2, ink: Color) -> void:
		match icon_kind:
			"driver":
				# Quem pilota: o busto com o capacete
				draw_colored_polygon(PackedVector2Array([c + Vector2(-13, 13), c + Vector2(-10, 4), c + Vector2(10, 4), c + Vector2(13, 13)]), ink)
				draw_circle(c + Vector2(0, -5), 7.5, tint if tint != Color.WHITE else ink)
				draw_rect(Rect2(c + Vector2(-1, -7), Vector2(8, 4)), Retro.c("bg"))
			"kit":
				# Body kits: um carro visto de cima (corpo em gota e as quatro rodas)
				draw_colored_polygon(PackedVector2Array([c + Vector2(0, -13), c + Vector2(4, -6), c + Vector2(5, 6), c + Vector2(3, 13),
					c + Vector2(-3, 13), c + Vector2(-5, 6), c + Vector2(-4, -6)]), ink)
				for p: Vector2 in [Vector2(-10, -8), Vector2(10, -8), Vector2(-10, 9), Vector2(10, 9)]:
					draw_rect(Rect2(c + p - Vector2(2.5, 4), Vector2(5, 8)), ink)
			"livery":
				var cols := [Retro.c("accent"), Color.WHITE, Retro.c("accent_2")]
				for i in 3:
					var x := c.x - 13 + i * 9
					draw_colored_polygon(PackedVector2Array([Vector2(x + 4, c.y - 11), Vector2(x + 11, c.y - 11), Vector2(x + 7, c.y + 11),
						Vector2(x, c.y + 11)]), cols[i])
			"primary", "secondary", "accent":
				# Gota de tinta na cor equipada + número do campo
				draw_circle(c + Vector2(0, 4), 8, tint)
				draw_colored_polygon(PackedVector2Array([c + Vector2(-7, 1), c + Vector2(0, -12), c + Vector2(7, 1)]), tint)
				draw_arc(c + Vector2(0, 4), 8, 0.0, PI, 16, Color(0, 0, 0, 0.4), 1.0)
				var n: String = {"primary": "1", "secondary": "2", "accent": "3"}[icon_kind]
				draw_string(Retro.display(900), Vector2(size.x - 14, size.y - 6), n, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, ink)
			"helmet":
				draw_circle(c + Vector2(0, 1), 11, tint)
				draw_rect(Rect2(c + Vector2(-2, -3), Vector2(13, 6)), Retro.c("bg"))
				draw_rect(Rect2(c + Vector2(-11, 9), Vector2(22, 3)), tint.darkened(0.3))
			"suit":
				draw_colored_polygon(PackedVector2Array([c + Vector2(-12, -8), c + Vector2(-4, -11), c + Vector2(4, -11), c + Vector2(12, -8),
					c + Vector2(9, -1), c + Vector2(6, -3), c + Vector2(6, 12), c + Vector2(-6, 12), c + Vector2(-6, -3), c + Vector2(-9, -1)]), tint)
			"rim":
				draw_circle(c, 12, Color(0.08, 0.08, 0.1))
				draw_arc(c, 8, 0, TAU, 24, tint, 3.0)
				for k in 5:
					var a := TAU * k / 5.0
					draw_line(c, c + Vector2(cos(a), sin(a)) * 8.0, tint, 2.0)
			"boost":
				draw_colored_polygon(PackedVector2Array([c + Vector2(3, -13), c + Vector2(-8, 2), c + Vector2(-1, 2), c + Vector2(-4, 13),
					c + Vector2(8, -3), c + Vector2(1, -3)]), tint)
			"trail":
				# Estrelinhas saindo de um rastro
				draw_line(c + Vector2(-14, 10), c + Vector2(4, 2), Color(tint, 0.5), 3.0)
				draw_colored_polygon(CarParticles._star_points(c + Vector2(5, -3), 9.0, 4.0, 5, -PI / 2.0), tint)
				draw_colored_polygon(CarParticles._star_points(c + Vector2(-8, -9), 4.5, 2.0, 5, -PI / 2.0), ink)
				draw_circle(c + Vector2(12, 9), 2.5, ink)
			"fx":
				# Efeitos extras: uma chama (na cor do efeito equipado) e um raio
				draw_colored_polygon(PackedVector2Array([c + Vector2(-10, 12), c + Vector2(-13, 3), c + Vector2(-9, -3), c + Vector2(-8, 2),
					c + Vector2(-4, -12), c + Vector2(1, -2), c + Vector2(2, 6), c + Vector2(-2, 12)]), tint)
				draw_colored_polygon(PackedVector2Array([c + Vector2(10, -12), c + Vector2(3, 0), c + Vector2(8, 0), c + Vector2(4, 12),
					c + Vector2(14, -3), c + Vector2(9, -3), c + Vector2(13, -12)]), ink)
			"signal":
				# Sons: alto-falante com duas ondas
				draw_colored_polygon(PackedVector2Array([c + Vector2(-13, -4), c + Vector2(-8, -4), c + Vector2(-2, -10), c + Vector2(-2, 10),
					c + Vector2(-8, 4), c + Vector2(-13, 4)]), tint)
				draw_arc(c + Vector2(-1, 0), 6.0, -0.9, 0.9, 10, tint, 2.0, true)
				draw_arc(c + Vector2(-1, 0), 11.5, -0.9, 0.9, 12, Color(tint, 0.7), 2.0, true)
			"title":
				# Faixa de título com uma estrela
				draw_colored_polygon(PackedVector2Array([c + Vector2(-14, -5), c + Vector2(14, -5), c + Vector2(11, 0), c + Vector2(14, 5),
					c + Vector2(-14, 5), c + Vector2(-11, 0)]), Color(tint, 0.85))
				draw_colored_polygon(CarParticles._star_points(c + Vector2(0, -9), 5.0, 2.2, 5, -PI / 2.0), ink)
			"icon":
				# Card de jogador: moldura com um capacete
				draw_rect(Rect2(c + Vector2(-12, -12), Vector2(24, 24)), ink, false, 1.5)
				CardArt.icon(self, "helmet", Rect2(c + Vector2(-9, -9), Vector2(18, 18)))
			"banner":
				# Card de jogador: a faixa de fundo
				CardArt.banner(self, "grid", Rect2(c + Vector2(-14, -8), Vector2(28, 16)))
				draw_rect(Rect2(c + Vector2(-14, -8), Vector2(28, 16)), ink, false, 1.5)
			"neon":
				draw_rect(Rect2(c + Vector2(-13, -6), Vector2(26, 7)), ink)
				for g in 3:
					draw_line(c + Vector2(-12 + g * 2, 5 + g * 3), c + Vector2(12 - g * 2, 5 + g * 3), Color(tint, 0.9 - g * 0.25), 2.0)
			"finish":
				StudioPanel.draw_finish_ball(self, c, 12.0, Retro.c("accent"), 1)
			"scheme":
				# Carroceria dividida na diagonal em três faixas
				var body := Rect2(c + Vector2(-13, -7), Vector2(26, 14))
				var cols := [Retro.c("accent"), Color.WHITE, Retro.c("accent_2")]
				var xs := [-13.0, -2.0, 3.0, 13.0]
				for i in 3:
					var a: float = xs[i]
					var b: float = xs[i + 1]
					var pts := PackedVector2Array()
					for q in [Vector2(a + 3.0, -7), Vector2(b + 3.0, -7), Vector2(b - 3.0, 7), Vector2(a - 3.0, 7)]:
						pts.append(c + Vector2(clampf(q.x, -13.0, 13.0), q.y))
					draw_colored_polygon(pts, cols[i])
				draw_rect(body, ink, false, 1.0)
			"skin":
				# Rolo de pintura: rolo, cabo e um rastro de tinta colorida
				draw_rect(Rect2(c + Vector2(-12, 5), Vector2(24, 6)), Retro.c("accent"))
				draw_rect(Rect2(c + Vector2(-12, 5), Vector2(12, 6)), Retro.c("accent_2"))
				draw_rect(Rect2(c + Vector2(-9, -12), Vector2(18, 8)), ink)
				draw_line(c + Vector2(9, -8), c + Vector2(13, -8), ink, 2.0)
				draw_line(c + Vector2(13, -8), c + Vector2(13, -1), ink, 2.0)
				draw_line(c + Vector2(13, -1), c + Vector2(1, -1), ink, 2.0)
				draw_line(c + Vector2(1, -1), c + Vector2(1, 4), ink, 3.0)
			"decals":
				# Estrela (adesivo) com a ponta descolando
				var pts := PackedVector2Array()
				for k in 10:
					var rad := 12.0 if k % 2 == 0 else 5.0
					var ang := -PI * 0.5 + k * PI / 5.0
					pts.append(c + Vector2(cos(ang), sin(ang)) * rad)
				draw_colored_polygon(pts, ink)
				draw_colored_polygon(PackedVector2Array([c + Vector2(6, 6), c + Vector2(12, 6), c + Vector2(6, 12)]), Retro.c("accent"))
			"engineering":
				# Chave inglesa
				draw_line(c + Vector2(-10, 10), c + Vector2(5, -5), ink, 4.0)
				draw_arc(c + Vector2(7, -7), 6.0, deg_to_rad(-200), deg_to_rad(70), 12, ink, 3.0)
			"parts":
				# Asa traseira: plano + placas laterais
				draw_rect(Rect2(c + Vector2(-13, -6), Vector2(26, 5)), ink)
				draw_rect(Rect2(c + Vector2(-14, -10), Vector2(3, 16)), ink)
				draw_rect(Rect2(c + Vector2(11, -10), Vector2(3, 16)), ink)
				draw_rect(Rect2(c + Vector2(-2, -1), Vector2(4, 11)), ink)


## Um parâmetro de engenharia, em duas linhas alinhadas com as outras:
##   nome ......................... valor  ↺   (↺ só aparece quando mudou do de fábrica)
##   (−) ━━━━━━━━━━●━━━━━|━━━━━━━━━ (+)        (a marca | é o valor de fábrica)
## Clique em −/+ = passo fino; com Shift = passo grosso. Todos os controles mostram o mesmo
## tooltip em cartão (explicação, valor atual, fábrica, limites e passos).
class SetupRow extends VBoxContainer:
	var param: Array
	var studio: StudioPanel
	var _slider: TipSlider
	var _value: Label
	var _reset: TipButton
	var _syncing := false

	func _ready() -> void:
		custom_minimum_size = Vector2(0 if studio.list_mode else StudioPanel.TILE.x * 2 + 8, 52)
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		add_theme_constant_override("separation", 4)
		var car := studio.car
		var d := float(CarSetup.standard(car)[param[0]])
		var top := HBoxContainer.new()
		top.add_theme_constant_override("separation", 6)
		add_child(top)
		var name_l := TipLabel.new()
		name_l.text = param[2]
		name_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		# (na garagem em lista o nome vai em negrito e um pouco maior, como o das outras linhas)
		if studio.list_mode:
			name_l.add_theme_font_override("font", Retro.body(800))
		# (o mesmo tamanho do nome nas linhas das outras abas: OptionTile, 15)
		name_l.add_theme_font_size_override("font_size", 15 if studio.list_mode else 13)
		name_l.add_theme_color_override("font_color", Retro.c("text_2"))
		name_l.mouse_filter = Control.MOUSE_FILTER_STOP
		name_l.tooltip_text = param[2]
		name_l.make_tip = make_tip.bind("")
		top.add_child(name_l)
		_value = Label.new()
		_value.add_theme_font_override("font", Retro.display(700))
		_value.add_theme_font_size_override("font_size", 14 if studio.list_mode else 12)
		_value.custom_minimum_size = Vector2(78, 0)
		_value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		top.add_child(_value)
		_reset = TipButton.new()
		_reset.text = "↺"
		_reset.flat = true
		_reset.focus_mode = Control.FOCUS_NONE
		_reset.tooltip_text = param[2]
		_reset.make_tip = make_tip.bind("volta ao padrão (%s)" % CarSetup.format(param, d))
		_reset.custom_minimum_size = Vector2(20, 18)
		_reset.add_theme_font_size_override("font_size", 13)
		_reset.add_theme_color_override("font_color", Retro.c("accent_2"))
		_reset.pressed.connect(func() -> void:
			studio._profile.reset_setup(param[0])
			studio._profile.apply_setup(car)
			_sync())
		top.add_child(_reset)
		var bottom := HBoxContainer.new()
		bottom.add_theme_constant_override("separation", 8)
		add_child(bottom)
		bottom.add_child(_step_button(-1.0))
		_slider = TipSlider.new()
		_slider.min_value = param[5]
		_slider.max_value = param[6]
		_slider.step = param[7]
		_slider.factory = d
		_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_slider.custom_minimum_size = Vector2(0, 20)
		_slider.tooltip_text = param[2]
		_slider.make_tip = make_tip.bind("arraste para ajustar · a marca é o valor padrão")
		_slider.value_changed.connect(_on_value)
		StudioPanel.style_slider(_slider)
		bottom.add_child(_slider)
		bottom.add_child(_step_button(1.0))
		studio._profile.setup_changed.connect(_sync)
		_sync()

	## Cartão do tooltip: explicação + valores (o atual em destaque se mudou do padrão).
	func make_tip(action: String) -> Control:
		var v := studio._profile.setup_value(studio.car, param[0])
		var d := float(CarSetup.standard(studio.car)[param[0]])
		var changed := not is_equal_approx(v, d)
		var rows := [
			["Atual", CarSetup.format(param, v), Retro.c("accent_2") if changed else Retro.c("text")],
			["Padrão", CarSetup.format(param, d)],
			["Limites", "%s  a  %s" % [CarSetup.format(param, param[5]), CarSetup.format(param, param[6])]],
			["Passo", "fino %s · grosso %s" % [CarSetup.format(param, param[7]), CarSetup.format(param, param[8])]],
		]
		if action != "":
			rows.append(["Este botão", action, Retro.c("warn")])
		return Retro.make_tooltip("%s · %s" % [param[1], param[2]], param[12], rows)

	## Botão redondo − / +: passo fino; com Shift, passo grosso.
	func _step_button(sign: float) -> TipButton:
		var b := TipButton.new()
		b.text = "+" if sign > 0.0 else "−"
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(24, 24)
		b.add_theme_font_size_override("font_size", 14)
		StudioPanel.style_round_button(b)
		b.tooltip_text = param[2]
		b.make_tip = make_tip.bind("%s%s (Shift: %s%s)" % ["+" if sign > 0.0 else "−", CarSetup.format(param, float(param[7])),
			"+" if sign > 0.0 else "−", CarSetup.format(param, float(param[8]))])
		b.pressed.connect(func() -> void:
			var step: float = float(param[8]) if Input.is_key_pressed(KEY_SHIFT) else float(param[7])
			_slider.value = clampf(_slider.value + sign * step, param[5], param[6]))
		return b

	func _on_value(v: float) -> void:
		if _syncing:
			return
		studio._profile.set_setup_value(param[0], v)
		studio._profile.apply_setup(studio.car)
		_sync()

	func _sync() -> void:
		var v := studio._profile.setup_value(studio.car, param[0])
		var d := float(CarSetup.standard(studio.car)[param[0]])
		_syncing = true
		_slider.value = v
		_syncing = false
		var changed := not is_equal_approx(v, d)
		_value.text = CarSetup.format(param, v)
		_value.add_theme_color_override("font_color", Retro.c("accent_2") if changed else Retro.c("text"))
		_reset.disabled = not changed
		_reset.modulate.a = 1.0 if changed else 0.0


## Prévia do lugar do decalque, na proporção real: a área do lugar na cor da pintura, o limite até
## onde ele pode ir e o desenho na posição, tamanho, largura e giro atuais (as mesmas contas de
## CarDecals.build). Arrastar move; roda = tamanho; Shift+roda = giro; Ctrl+roda = largura; duplo
## clique centraliza.
class PositionPad extends Control:
	var studio: StudioPanel
	var slot := "sidepods"
	var _drag := false

	func _ready() -> void:
		custom_minimum_size = Vector2(0, 150)
		mouse_filter = Control.MOUSE_FILTER_STOP
		mouse_default_cursor_shape = Control.CURSOR_MOVE
		tooltip_text = "Arraste o desenho para mover"

	## [centro (px), px por metro, largura e altura do lugar (m)].
	func _frame() -> Array:
		var place: Array = CarDecals.SLOTS[slot]["places"][0]
		var w: float = place[3]
		var h: float = place[4]
		# Espaço para o centro andar ±MOVE do lugar e o desenho ainda caber
		var span := Vector2(w * (2.0 * CarDecals.MOVE + 1.0), h * (2.0 * CarDecals.MOVE + 1.0))
		var area := Rect2(Vector2.ZERO, size).grow(-10.0)
		var k := minf(area.size.x / span.x, area.size.y / span.y)
		return [area.get_center(), k, w, h]

	func _draw() -> void:
		var f := _frame()
		var c: Vector2 = f[0]
		var k: float = f[1]
		var w: float = f[2]
		var h: float = f[3]
		draw_rect(Rect2(Vector2.ZERO, size), Color(Retro.c("bg"), 0.85))
		Retro.draw_corners(self, Rect2(Vector2.ZERO, size), Color(Retro.c("accent"), 0.5), 8.0, 2.0)
		var eq: Dictionary = studio._profile.equipped
		# Lugar (na cor da pintura) e até onde o centro pode ir
		var body := Rect2(c - Vector2(w, h) * k * 0.5, Vector2(w, h) * k)
		draw_rect(body, Color(Color(str(eq["primary"])), 0.9))
		draw_rect(body, Color(Retro.c("text"), 0.35), false, 1.0)
		var travel := Rect2(c - Vector2(w, h) * k * CarDecals.MOVE, Vector2(w, h) * k * 2.0 * CarDecals.MOVE)
		draw_rect(travel, Color(Retro.c("accent_2"), 0.35), false, 1.0)
		draw_line(Vector2(c.x, travel.position.y), Vector2(c.x, travel.end.y), Color(Retro.c("text"), 0.12), 1.0)
		draw_line(Vector2(travel.position.x, c.y), Vector2(travel.end.x, c.y), Color(Retro.c("text"), 0.12), 1.0)
		var cur: Dictionary = (eq["decals"] as Dictionary).get(slot, {})
		var tex := CarDecals.texture(str(cur.get("id", "")))
		if tex:
			var aspect := float(tex.get_width()) / maxf(tex.get_height(), 1.0)
			var scale := studio.decal_value("scale")
			var dw := w * scale
			var dh := dw / aspect
			if dh > h * scale:
				dh = h * scale
				dw = dh * aspect
			dw *= studio.decal_value("stretch")
			var at := c + Vector2(studio.decal_value("x") * w, -studio.decal_value("y") * h) * CarDecals.MOVE * k
			# Giro: o Decal gira em volta da normal (anti-horário visto de fora); na tela o ângulo cresce no horário
			draw_set_transform(at, -deg_to_rad(studio.decal_value("rot")), Vector2.ONE)
			var r := Rect2(-Vector2(dw, dh) * k * 0.5, Vector2(dw, dh) * k)
			draw_texture_rect(tex, r, false, Color(str(cur.get("color", "ffffff"))))
			draw_rect(r, Color(Retro.c("accent_2"), 0.8 if _drag else 0.45), false, 1.0)
			draw_set_transform(Vector2.ZERO)
		var label := CarDecals.slot_label(slot)
		if (CarDecals.SLOTS[slot]["places"] as Array).size() > 1:
			label += " · visto pelo lado direito"
		Retro.draw_label(self, Retro.body(600), Vector2(10, size.y - 8), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 11,
			Color(Retro.c("text_2"), 0.8))

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton:
			var mb := event as InputEventMouseButton
			if mb.button_index == MOUSE_BUTTON_LEFT:
				if mb.double_click:
					studio.set_decal_from_pad("x", 0.0)
					studio.set_decal_from_pad("y", 0.0)
				_drag = mb.pressed
				if _drag:
					_move_to(mb.position)
				queue_redraw()
				accept_event()
			elif mb.pressed and mb.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
				var dir := 1.0 if mb.button_index == MOUSE_BUTTON_WHEEL_UP else -1.0
				if mb.shift_pressed:
					studio.set_decal_from_pad("rot", wrapf(studio.decal_value("rot") + dir * 5.0, -180.0, 180.0))
				elif mb.ctrl_pressed:
					studio.set_decal_from_pad("stretch", studio.decal_value("stretch") + dir * 0.05)
				else:
					studio.set_decal_from_pad("scale", studio.decal_value("scale") + dir * 0.05)
				accept_event()
		elif event is InputEventMouseMotion and _drag:
			_move_to((event as InputEventMouseMotion).position)
			accept_event()

	func _move_to(pos: Vector2) -> void:
		var f := _frame()
		var d: Vector2 = (pos - (f[0] as Vector2)) / (f[1] as float) / CarDecals.MOVE
		studio.set_decal_from_pad("x", clampf(d.x / float(f[2]), -1.0, 1.0))
		studio.set_decal_from_pad("y", clampf(-d.y / float(f[3]), -1.0, 1.0))


## Trilho fino e escuro, parte preenchida na cor de destaque (sliders da engenharia).
static func style_slider(sl: HSlider) -> void:
	var track := StyleBoxFlat.new()
	track.bg_color = Color(Retro.c("bg"), 0.9)
	track.border_color = Color(Retro.c("muted"), 0.6)
	track.set_border_width_all(1)
	track.set_corner_radius_all(3)
	track.content_margin_top = 3
	track.content_margin_bottom = 3
	sl.add_theme_stylebox_override("slider", track)
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color(Retro.c("accent"), 0.85)
	fill.set_corner_radius_all(3)
	fill.content_margin_top = 3
	fill.content_margin_bottom = 3
	sl.add_theme_stylebox_override("grabber_area", fill)
	var fill_hi := fill.duplicate() as StyleBoxFlat
	fill_hi.bg_color = Retro.c("accent_2")
	sl.add_theme_stylebox_override("grabber_area_highlight", fill_hi)


## Botão redondo discreto (contorno fino; destaca no hover).
static func style_round_button(b: Button) -> void:
	for state in ["normal", "hover", "pressed", "disabled", "focus"]:
		var sb := StyleBoxFlat.new()
		sb.set_corner_radius_all(12)
		sb.set_border_width_all(1)
		match state:
			"normal":
				sb.bg_color = Color(Retro.c("bg"), 0.6)
				sb.border_color = Color(Retro.c("muted"), 0.8)
			"hover":
				sb.bg_color = Color(Retro.c("accent"), 0.18)
				sb.border_color = Retro.c("accent_2")
			"pressed":
				sb.bg_color = Color(Retro.c("accent"), 0.4)
				sb.border_color = Retro.c("accent_2")
			"disabled":
				sb.bg_color = Color(Retro.c("bg"), 0.3)
				sb.border_color = Color(Retro.c("muted"), 0.3)
			"focus":
				sb.bg_color = Color(0, 0, 0, 0)
				sb.border_color = Color(0, 0, 0, 0)
		b.add_theme_stylebox_override(state, sb)
	b.add_theme_color_override("font_color", Retro.c("text"))
	b.add_theme_color_override("font_hover_color", Retro.c("accent_2"))


## Controles com tooltip em cartão (o conteúdo vem de make_tip, montado na hora do hover).
class TipButton extends Button:
	var make_tip: Callable

	func _make_custom_tooltip(_for_text: String) -> Object:
		return make_tip.call() if make_tip.is_valid() else null


class TipSlider extends HSlider:
	var make_tip: Callable
	## Valor padrão: marca fina sobre o trilho.
	var factory := NAN

	func _make_custom_tooltip(_for_text: String) -> Object:
		return make_tip.call() if make_tip.is_valid() else null

	func _draw() -> void:
		if is_nan(factory) or max_value <= min_value:
			return
		var grab: float = float(get_theme_icon("grabber").get_width()) if has_theme_icon("grabber") else 12.0
		var t: float = (factory - min_value) / (max_value - min_value)
		var x: float = grab * 0.5 + t * (size.x - grab)
		draw_rect(Rect2(x - 1.0, size.y * 0.5 - 7.0, 2.0, 14.0), Color(Retro.c("text"), 0.55))


class TipLabel extends Label:
	var make_tip: Callable

	func _make_custom_tooltip(_for_text: String) -> Object:
		return make_tip.call() if make_tip.is_valid() else null
