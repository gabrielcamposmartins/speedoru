extends VBoxContainer
## Tela "Piloto" da garagem: quem pilota (os dois modelos), o capacete (formato, desenho e cor) e
## o macacão (desenho e cor). Tudo já vem com o jogo (CarPartCatalog.LOOK_SLOTS e o slot "driver").
## A prévia é o próprio piloto, em pé ao lado do carro (MainMenu.show_pilot): cada clique equipa
## na hora. As cores 2 e 3 dos desenhos são as do carro.
##
## Sem class_name: o menu carrega com preload.

const DRIVER_LOOK := preload("res://scripts/car/driver_look.gd")
const SECTIONS := [["driver", "PILOTO"], ["helmet", "CAPACETE"], ["suit", "MACACÃO"]]
const SECTION_TIPS := {
	"driver": "Quem pilota o carro. Os dois têm o mesmo tamanho e usam os mesmos capacetes e macacões.",
	"helmet": "Formato (enfeites em cima do capacete), desenho e cor do capacete.",
	"suit": "Desenho e cor do macacão. O desenho troca só a pintura da roupa.",
}
## Regiões do atlas do piloto (fração da imagem: x, y, largura, altura) usadas nas miniaturas: a
## frente do capacete e o tronco de frente.
const THUMB_RECT := {"helmet": Rect2(0.1875, 0.02, 0.375, 0.34), "suit": Rect2(0.012, 0.385, 0.226, 0.355)}
const THUMB_SIZE := Vector2i(84, 60)

static var section := "helmet"
static var _thumbs := {}

var menu: Node
var _profile: PlayerProfile
const PAGED_BOX := preload("res://scripts/ui/paged_box.gd")

var _grid: GridContainer
## Garagem do menu (ligar antes do setup): a grade fica num paginador (scripts/ui/paged_box.gd) no
## lugar da rolagem; os botões das seções e a explicação ficam sempre à vista. A tela é refeita
## por inteiro a cada escolha: a página aberta passa para o paginador novo (e volta à primeira ao
## trocar de seção).
var paged := false
var pager: PAGED_BOX
var _first_page := false
## Seletor de cor aberto: a tela só é refeita depois que ele fecha (refazer com ele aberto tira o
## botão da árvore no meio do fechamento da janela dele e derruba o jogo).
var _picker_open := false
var _rebuild_pending := false
var _builds := 0


func setup(p_menu: Node) -> void:
	menu = p_menu
	_profile = get_node("/root/Profile") as PlayerProfile
	add_theme_constant_override("separation", 10)
	if not _profile.changed.is_connected(_rebuild):
		_profile.changed.connect(_rebuild)
	_rebuild()


func _exit_tree() -> void:
	if _profile and _profile.changed.is_connected(_rebuild):
		_profile.changed.disconnect(_rebuild)


func _rebuild() -> void:
	if _picker_open:
		_rebuild_pending = true
		return
	_rebuild_pending = false
	_builds += 1
	var keep_page := pager.page if is_instance_valid(pager) and not _first_page else 0
	_first_page = false
	var had_focus := get_viewport() != null and get_viewport().gui_get_focus_owner() != null \
		and is_ancestor_of(get_viewport().gui_get_focus_owner())
	# (os controles antigos saem no fim do quadro, sem remove_child: este método pode ter sido
	# chamado de dentro de um sinal de um deles)
	for c in get_children():
		if c is Control:
			(c as Control).hide()
		c.queue_free()
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 6)
	add_child(head)
	var first: Control = null
	for s: Array in SECTIONS:
		var b := Button.new()
		b.text = s[1]
		b.tooltip_text = SECTION_TIPS[s[0]]
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(0, 34)
		b.add_theme_font_override("font", Retro.display(700))
		b.add_theme_font_size_override("font_size", 11)
		if s[0] == section:
			b.theme_type_variation = "PrimaryButton"
			first = b
		b.pressed.connect(func() -> void:
			_first_page = section != s[0]
			section = s[0]
			_rebuild())
		head.add_child(b)
	var note := Label.new()
	note.text = SECTION_TIPS[section]
	note.theme_type_variation = "RetroMuted"
	note.add_theme_font_size_override("font_size", 12)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(note)
	_grid = GridContainer.new()
	_grid.columns = 2
	_grid.add_theme_constant_override("h_separation", 8)
	_grid.add_theme_constant_override("v_separation", 8)
	if paged:
		pager = PAGED_BOX.new()
		pager.name = "Pager"
		pager.prev_button = PAGED_BOX.PAD.LT
		pager.next_button = PAGED_BOX.PAD.RT
		pager.initial_page = keep_page
		pager.size_flags_vertical = Control.SIZE_EXPAND_FILL
		add_child(pager)
		pager.set_content(_grid)
	else:
		add_child(_grid)
	match section:
		"driver":
			_kicker("QUEM PILOTA")
			_part_tiles("driver")
		"helmet":
			_kicker("FORMATO")
			_part_tiles("helmet_shape")
			_kicker("DESENHO · cores 2 e 3 do carro")
			_part_tiles("helmet_skin")
			_kicker("COR")
			_color_tiles("helmet")
		"suit":
			_kicker("DESENHO · cores 2 e 3 do carro")
			_part_tiles("suit_skin")
			_kicker("COR")
			_color_tiles("suit")
	if had_focus and first:
		first.grab_focus.call_deferred()


func _kicker(text: String) -> void:
	# (fecha a linha anterior da grade de 2 colunas, se ela ficou pela metade)
	if _grid.get_child_count() % 2 == 1:
		_grid.add_child(Control.new())
	var l := Label.new()
	l.text = text
	l.theme_type_variation = "RetroKicker"
	l.add_theme_font_size_override("font_size", 11)
	_grid.add_child(l)
	_grid.add_child(Control.new())


func _colors() -> Array:
	var eq := _profile.equipped
	return [Color(str(eq["helmet"])), Color(str(eq["suit"])), Color(str(eq["secondary"])), Color(str(eq["accent"]))]


func _part_tiles(slot: String) -> void:
	var current: String = _profile.equipped["parts"].get(slot, CarPartCatalog.default_variant(slot))
	var cols := _colors()
	for variant: String in CarPartCatalog.variants(slot):
		var t := LookTile.new()
		t.title = CarPartCatalog.variant_label(slot, variant)
		t.selected = variant == current
		t.art_kind = "look"
		t.look_slot = slot
		t.look_variant = variant
		t.look_cols = cols
		if slot == "helmet_skin":
			t.thumb = thumb("helmet", variant, cols[0], cols[2], cols[3])
		elif slot == "suit_skin":
			t.thumb = thumb("suit", variant, cols[1], cols[2], cols[3])
		t.pressed.connect(_profile.equip_part.bind(slot, variant))
		_grid.add_child(t)


func _color_tiles(field: String) -> void:
	var current := str(_profile.equipped.get(field, ""))
	var box := VBoxContainer.new()
	box.custom_minimum_size = StudioPanel.TILE
	box.add_theme_constant_override("separation", 4)
	var picker := ColorPickerButton.new()
	picker.color = Color(str(_profile.equipped.get(field, "ffffff")))
	picker.edit_alpha = false
	picker.size_flags_vertical = Control.SIZE_EXPAND_FILL
	picker.tooltip_text = "Escolher qualquer cor"
	# Ao arrastar no seletor só o piloto e o carro mudam; a tela é refeita quando ele fecha
	picker.color_changed.connect(func(c: Color) -> void:
		_profile.equipped[field] = c.to_html(false)
		if menu and menu.get("car") and menu.car.config:
			_profile.apply_to_config(menu.car.config)
			menu.refresh_pilot())
	picker.pressed.connect(func() -> void: _picker_open = true)
	# Fechou: grava a cor e refaz a tela no quadro seguinte, com a janela do seletor já fechada
	picker.popup_closed.connect(func() -> void:
		var chosen := picker.color
		_close_picker.call_deferred(field, chosen))
	box.add_child(picker)
	var l := Label.new()
	l.text = "Qualquer cor · #%s" % picker.color.to_html(false)
	l.add_theme_font_size_override("font_size", 12)
	l.add_theme_color_override("font_color", Retro.c("text"))
	box.add_child(l)
	_grid.add_child(box)
	for sug in _profile.color_suggestions(field):
		var c: Color = sug[1]
		var t := StudioPanel.OptionTile.new()
		t.title = sug[0]
		t.art_kind = "color"
		t.color = c
		t.selected = c.to_html(false) == current
		t.pressed.connect(_profile.equip_color.bind(field, c))
		_grid.add_child(t)


func _close_picker(field: String, chosen: Color) -> void:
	_picker_open = false
	var before := _builds
	_profile.equip_color(field, chosen)
	# (equip_color avisa a mudança e a tela é refeita; se ele não avisou, refaz aqui)
	if _builds == before:
		_rebuild()


## Miniatura de um desenho, já nas cores do jogador: o pedaço do atlas (frente do capacete ou
## tronco de frente) com a máscara trocada pelas cores.
static func thumb(kind: String, variant: String, base: Color, secondary: Color, accent: Color) -> Texture2D:
	var key := "%s/%s/%s/%s/%s" % [kind, variant, base.to_html(false), secondary.to_html(false), accent.to_html(false)]
	if _thumbs.has(key):
		return _thumbs[key]
	if _thumbs.size() > 400:
		_thumbs.clear()
	var standard := variant == "standard"
	var tex: Texture2D = CarLivery.DRIVER_SKIN if standard else DRIVER_LOOK.design_texture(kind, variant)
	if tex == null:
		return null
	var src := tex.get_image()
	if src == null:
		return null
	if src.is_compressed():
		src.decompress()
	var r: Rect2 = THUMB_RECT[kind]
	var region := Rect2i(int(r.position.x * src.get_width()), int(r.position.y * src.get_height()),
		int(r.size.x * src.get_width()), int(r.size.y * src.get_height()))
	var img := src.get_region(region)
	img.convert(Image.FORMAT_RGBA8)
	img.resize(THUMB_SIZE.x, THUMB_SIZE.y, Image.INTERPOLATE_BILINEAR)
	var dark := Color(0.07, 0.075, 0.09)
	for y in img.get_height():
		for x in img.get_width():
			var p := img.get_pixel(x, y)
			var c: Color
			if standard:
				# skin padrão: A = quanto a cor do jogador entra
				c = p.lerp(Color(p.r * base.r, p.g * base.g, p.b * base.b), clampf((p.a - 0.02) / 0.98, 0.0, 1.0))
			else:
				var rest := clampf(1.0 - p.r - p.g - p.b, 0.0, 1.0)
				c = Color(base.r * p.r + secondary.r * p.g + accent.r * p.b + dark.r * rest,
					base.g * p.r + secondary.g * p.g + accent.g * p.b + dark.g * rest,
					base.b * p.r + secondary.b * p.g + accent.b * p.b + dark.b * rest)
			c.a = 1.0
			img.set_pixel(x, y, c)
	var out := ImageTexture.create_from_image(img)
	_thumbs[key] = out
	return out


## Opção da tela do piloto: a miniatura do desenho, ou um ícone do formato de capacete / do piloto.
class LookTile extends StudioPanel.OptionTile:
	var look_slot := ""
	var look_variant := ""
	## [capacete, macacão, cor 2, cor 3]
	var look_cols: Array = []
	var thumb: Texture2D

	func _draw() -> void:
		super._draw()
		var art := Rect2(6, 6, size.x - 12, size.y - 36)
		if thumb:
			var k := minf(art.size.x / thumb.get_width(), art.size.y / thumb.get_height())
			var sz := Vector2(thumb.get_width(), thumb.get_height()) * k
			draw_texture_rect(thumb, Rect2(art.get_center() - sz * 0.5, sz), false)
			return
		if look_cols.size() < 4:
			return
		var helmet: Color = look_cols[0]
		var suit: Color = look_cols[1]
		var accent: Color = look_cols[3]
		var bone := Color("efe6d0")
		var r := art.size.y * 0.27
		var c := art.get_center() + Vector2(0, r * 0.45)
		if look_slot == "driver":
			# Busto: ombros na cor do macacão e o capacete; a pilota com ombros mais estreitos
			var w := r * (1.25 if look_variant == "racer_girl" else 1.6)
			draw_colored_polygon(PackedVector2Array([c + Vector2(-w, r * 1.3), c + Vector2(-w * 0.8, r * 0.55),
				c + Vector2(w * 0.8, r * 0.55), c + Vector2(w, r * 1.3)]), suit)
			c -= Vector2(0, r * 0.35)
			r *= 0.8
		else:
			match look_variant:
				"cat_ears":
					for s: float in [-1.0, 1.0]:
						draw_colored_polygon(PackedVector2Array([c + Vector2(s * r * 0.95, -r * 0.35), c + Vector2(s * r * 0.75, -r * 1.55),
							c + Vector2(s * r * 0.15, -r * 0.95)]), helmet)
						draw_colored_polygon(PackedVector2Array([c + Vector2(s * r * 0.78, -r * 0.6), c + Vector2(s * r * 0.7, -r * 1.25),
							c + Vector2(s * r * 0.38, -r * 0.92)]), accent)
				"bunny_ears":
					for s: float in [-1.0, 1.0]:
						draw_colored_polygon(PackedVector2Array([c + Vector2(s * r * 0.15, -r * 0.9), c + Vector2(s * r * 0.3, -r * 2.2),
							c + Vector2(s * r * 0.62, -r * 2.25), c + Vector2(s * r * 0.7, -r * 0.8)]), helmet)
						draw_line(c + Vector2(s * r * 0.44, -r * 1.1), c + Vector2(s * r * 0.47, -r * 2.0), accent, 2.0)
				"horns":
					for s: float in [-1.0, 1.0]:
						draw_colored_polygon(PackedVector2Array([c + Vector2(s * r * 0.5, -r * 0.8), c + Vector2(s * r * 1.15, -r * 0.95),
							c + Vector2(s * r * 0.95, -r * 1.8), c + Vector2(s * r * 0.85, -r * 1.1)]), accent)
				"viking":
					for s: float in [-1.0, 1.0]:
						draw_colored_polygon(PackedVector2Array([c + Vector2(s * r * 0.9, -r * 0.1), c + Vector2(s * r * 1.75, -r * 0.5),
							c + Vector2(s * r * 1.7, -r * 1.6), c + Vector2(s * r * 1.35, -r * 0.7), c + Vector2(s * r * 0.9, -r * 0.45)]), bone)
				"gladiator":
					draw_arc(c, r * 1.3, deg_to_rad(-150.0), deg_to_rad(-30.0), 16, accent, r * 0.5)
				"mohawk":
					for k in 5:
						var a := deg_to_rad(-150.0 + 30.0 * k)
						var d := Vector2(cos(a), sin(a))
						var n := Vector2(-d.y, d.x)
						draw_colored_polygon(PackedVector2Array([c + d * r * 0.95 + n * r * 0.2, c + d * r * 1.65, c + d * r * 0.95 - n * r * 0.2]), accent)
				"unicorn":
					draw_colored_polygon(PackedVector2Array([c + Vector2(-r * 0.2, -r * 0.9), c + Vector2(r * 0.25, -r * 2.2),
						c + Vector2(r * 0.25, -r * 0.9)]), bone)
				"halo":
					draw_set_transform(c + Vector2(0, -r * 1.55), 0.0, Vector2(1.0, 0.32))
					draw_arc(Vector2.ZERO, r * 0.75, 0, TAU, 24, accent, 3.0)
					draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
				"crown":
					draw_colored_polygon(PackedVector2Array([c + Vector2(-r * 0.75, -r * 0.7), c + Vector2(-r * 0.85, -r * 1.5),
						c + Vector2(-r * 0.4, -r * 1.05), c + Vector2(0, -r * 1.65), c + Vector2(r * 0.4, -r * 1.05),
						c + Vector2(r * 0.85, -r * 1.5), c + Vector2(r * 0.75, -r * 0.7)]), accent)
		draw_circle(c, r, helmet)
		draw_arc(c, r, 0, TAU, 28, Color(0, 0, 0, 0.45), 1.5)
		draw_rect(Rect2(c + Vector2(-r * 0.78, -r * 0.3), Vector2(r * 1.56, r * 0.55)), Color(0.07, 0.09, 0.16))
