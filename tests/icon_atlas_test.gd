extends SceneTree
## Sprite sheets de ícones (tools/build_icons.py → assets/ui/icons, scripts/ui/icon_sheets.gd):
## todo ícone e banner do card, toda aura, efeito extra, som do pedir passagem, roleta e aba do Estúdio/Galeria
## tem a sua imagem; as folhas carregam, as regiões cabem na textura e têm mipmaps; desenhar não
## quebra (e sem a folha volta ao desenho em código).
##   godot --headless --path . -s res://tests/icon_atlas_test.gd

const IconAtlas := preload("res://scripts/ui/icon_atlas.gd")
const Sheets := preload("res://scripts/ui/icon_sheets.gd")
const CardArt := preload("res://scripts/ui/card_art.gd")

var _fails := 0


func _ok(cond: bool, what: String) -> void:
	print(("ok    " if cond else "FALHA ") + what)
	if not cond:
		_fails += 1


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	# Folhas: carregam, têm mipmaps e cada região cabe na textura
	for sheet: String in Sheets.DATA:
		var d: Dictionary = Sheets.DATA[sheet]
		var tex := load(str(d["path"])) as Texture2D
		_ok(tex != null, "folha %s carrega" % sheet)
		if tex == null:
			continue
		var imp := ConfigFile.new()
		imp.load(str(d["path"]) + ".import")
		_ok(bool(imp.get_value("params", "mipmaps/generate", false)), "folha %s importada com mipmaps" % sheet)
		var inside := true
		for id: String in d["ids"]:
			var r := IconAtlas.region(sheet, id)
			if not Rect2(Vector2.ZERO, Vector2(tex.get_size())).encloses(r):
				inside = false
		_ok(inside, "folha %s: %d regiões dentro da textura" % [sheet, (d["ids"] as Array).size()])
	# Card de jogador: todos os "art" de ícones e banners do catálogo
	var missing: Array[String] = []
	var all_items := ShopCatalog.ITEMS.duplicate()
	all_items.merge(ShopCatalog.FREE)
	for id: String in all_items:
		var it: Dictionary = all_items[id]
		match str(it.get("type", "")):
			"icon":
				if not IconAtlas.has("perfil_icones", str(it["art"])):
					missing.append(id)
			"banner":
				if not IconAtlas.has("perfil_banners", str(it["art"])):
					missing.append(id)
			"trail", "fx":
				if not IconAtlas.has("loja", "trail_" + str(it["effect"])):
					missing.append(id)
			"signal":
				if not IconAtlas.has("loja", "signal_" + str(it["signal"])):
					missing.append(id)
	_ok(missing.is_empty(), "todo ícone, banner, aura, efeito extra e som do catálogo tem imagem %s" % [missing])
	_ok(IconAtlas.has("loja", "signal_amber"), "som padrão do pedir passagem (o pisca âmbar) tem imagem")
	_ok(IconAtlas.has("abas", "sound") and IconAtlas.has("abas", "fx"), "abas Sons (alto-falante) e Efeitos extras têm pictograma")
	for rid: String in ShopCatalog.ROULETTES:
		_ok(IconAtlas.has("loja", "roulette_" + rid), "emblema da roleta %s" % rid)
	for id in ["ticket", "credits", "boost", "neon"]:
		_ok(IconAtlas.has("loja", id), "loja: %s" % id)
	# Abas do Estúdio e da Galeria
	var tabs_missing: Array[String] = []
	for cat: Array in StudioPanel.CATEGORIES:
		var kind: String = "paint" if cat[0] in ["primary", "secondary", "accent"] else cat[0]
		if not IconAtlas.has("abas", kind):
			tabs_missing.append(kind)
	for kind: String in GalleryPanel.TYPE_ICONS.values():
		# (as de GalleryPanel.CODE_ICONS são desenhadas no código)
		if not kind in GalleryPanel.CODE_ICONS and not IconAtlas.has("abas", kind):
			tabs_missing.append(kind)
	_ok(tabs_missing.is_empty(), "toda aba do Estúdio e da Galeria tem pictograma %s" % [tabs_missing])
	# AtlasTexture para botões
	var at := IconAtlas.texture("loja", "ticket")
	_ok(at is AtlasTexture and at.get_size() == Vector2(Sheets.DATA["loja"]["cell"]), "AtlasTexture do ticket no tamanho da célula")
	_ok(IconAtlas.texture("loja", "nao_existe") == null and not IconAtlas.has("abas", "nao_existe"), "id que não existe = null / false")
	# Desenhar: num Control de verdade (com e sem imagem) sem erro
	var c := Control.new()
	c.size = Vector2(300, 100)
	root.add_child(c)
	var drew := [false, false, false]
	c.draw.connect(func() -> void:
		drew[0] = IconAtlas.draw_fit(c, "perfil_icones", "gem", Rect2(4, 4, 80, 80))
		drew[1] = IconAtlas.draw_cover(c, "perfil_banners", "aurora", Rect2(0, 0, 300, 100), Color.WHITE, 0.2)
		drew[2] = IconAtlas.draw_fit(c, "perfil_icones", "nao_existe", Rect2(4, 4, 80, 80))
		CardArt.icon(c, "nao_existe_mas_desenha", Rect2(4, 4, 80, 80))
		CardArt.banner(c, "waves", Rect2(0, 0, 300, 100), 1.0, 3.0))
	c.queue_redraw()
	for i in 4:
		await process_frame
	_ok(drew[0] and drew[1] and not drew[2], "draw_fit / draw_cover desenham; id ausente devolve false")
	_ok(c.texture_filter == CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS, "quem desenha passa a filtrar com mipmaps")
	print("Falhas: %d" % _fails)
	quit(1 if _fails > 0 else 0)
