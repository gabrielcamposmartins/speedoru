extends RefCounted
## Ícones das sprite sheets (assets/ui/icons/<folha>.png, montadas por tools/build_icons.py com
## arte gerada por IA). O índice de cada folha (posição de cada id) está em icon_sheets.gd, gerado
## pela mesma ferramenta.
##
## * draw_fit(ci, folha, id, rect, cor): o ícone inteiro, centrado no retângulo.
## * draw_cover(ci, folha, id, rect, cor, pan): preenche o retângulo recortando o que sobra
##   (banners); `pan` (0..1) escolhe que parte da largura aparece.
## * texture(folha, id): AtlasTexture para Button.icon / TextureRect.
##
## Todas devolvem false / null quando a folha não existe (ou ainda não foi importada) ou não tem o
## id: quem chama volta ao desenho em código de antes. As folhas têm mipmaps; o CanvasItem que
## desenha passa a filtrar com mipmaps (só se herdava o filtro), senão o ícone reduzido serrilha.
##
## Folhas: "perfil_icones" e "perfil_banners" (card de jogador, ids = "art" do ShopCatalog),
## "loja" (trail_<efeito>, signal_amber/police, boost e neon em cinza para tingir, roulette_<id>,
## ticket, credits) e "abas" (pictogramas brancos das abas do Estúdio e da Galeria).
## Sem class_name: quem usa carrega com preload.

const Sheets := preload("res://scripts/ui/icon_sheets.gd")

static var _tex := {}
static var _atlas := {}


static func _texture(sheet: String) -> Texture2D:
	if _tex.has(sheet):
		return _tex[sheet]
	var t: Texture2D = null
	var d: Dictionary = Sheets.DATA.get(sheet, {})
	if not d.is_empty() and ResourceLoader.exists(str(d["path"])):
		t = load(str(d["path"])) as Texture2D
	_tex[sheet] = t
	return t


## Retângulo do id na folha (vazio se não tiver).
static func region(sheet: String, id: String) -> Rect2:
	var d: Dictionary = Sheets.DATA.get(sheet, {})
	if d.is_empty():
		return Rect2()
	var k: int = (d["ids"] as Array).find(id)
	if k < 0:
		return Rect2()
	var cell: Vector2i = d["cell"]
	var cols: int = d["cols"]
	var g: int = Sheets.GAP
	return Rect2(g + (k % cols) * (cell.x + g), g + (k / cols) * (cell.y + g), cell.x, cell.y)


static func has(sheet: String, id: String) -> bool:
	return region(sheet, id).has_area() and _texture(sheet) != null


static func texture(sheet: String, id: String) -> Texture2D:
	var key := sheet + "/" + id
	if _atlas.has(key):
		return _atlas[key]
	var r := region(sheet, id)
	var tex := _texture(sheet)
	var at: AtlasTexture = null
	if tex != null and r.has_area():
		at = AtlasTexture.new()
		at.atlas = tex
		at.region = r
		at.filter_clip = true
	_atlas[key] = at
	return at


static func _prepare(ci: CanvasItem) -> void:
	if ci.texture_filter == CanvasItem.TEXTURE_FILTER_PARENT_NODE:
		ci.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS


static func draw_fit(ci: CanvasItem, sheet: String, id: String, rect: Rect2, modulate := Color.WHITE) -> bool:
	if rect.size.x < 1.0 or rect.size.y < 1.0:
		return false
	var r := region(sheet, id)
	var tex := _texture(sheet) if r.has_area() else null
	if tex == null:
		return false
	_prepare(ci)
	var s := minf(rect.size.x / r.size.x, rect.size.y / r.size.y)
	var sz := r.size * s
	ci.draw_texture_rect_region(tex, Rect2(rect.get_center() - sz * 0.5, sz), r, modulate, false, true)
	return true


static func draw_cover(ci: CanvasItem, sheet: String, id: String, rect: Rect2, modulate := Color.WHITE, pan := 0.5) -> bool:
	if rect.size.x < 1.0 or rect.size.y < 1.0:
		return false
	var r := region(sheet, id)
	var tex := _texture(sheet) if r.has_area() else null
	if tex == null:
		return false
	_prepare(ci)
	var want := rect.size.x / rect.size.y
	var src := r
	if want > r.size.x / r.size.y:
		var h := r.size.x / want
		src = Rect2(r.position.x, r.position.y + (r.size.y - h) * 0.5, r.size.x, h)
	else:
		var w := r.size.y * want
		src = Rect2(r.position.x + (r.size.x - w) * clampf(pan, 0.0, 1.0), r.position.y, w, r.size.y)
	ci.draw_texture_rect_region(tex, rect, src, modulate, false, true)
	return true
