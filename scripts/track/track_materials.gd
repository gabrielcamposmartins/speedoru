class_name TrackMaterials
extends RefCounted
## Materiais compartilhados do cenário (criados uma vez e reaproveitados).
## Quase toda a geometria usa cor de vértice, então poucos materiais cobrem o circuito inteiro.

static var _cache := {}
static var _textures := {}
## Pista no céu (Sky Aerobase): as construções (building() e tudo o que passa por ele: barreiras,
## boxes, arquibancadas, estruturas, túnel) viram placas de metal escuro com parafusos. O RaceTrack
## liga/desliga ao gerar cada pista.
static var metal := false
## Pista no fundo do mar (Atlantis Abyss): as construções viram pedra de Atlântida (mármore com
## musgo, coral e a cáustica da água, sea_stone.gdshader). O RaceTrack liga/desliga ao gerar.
static var marble := false
## Pista fofa nas nuvens (Rainbow Raceway): as construções viram plástico pastel de brinquedo (cinzas
## viram lilás, rosa e creme; candy.gdshader). O RaceTrack liga/desliga ao gerar.
static var candy := false
## Pista medieval (Circuito Vale Real): as construções viram pedra de castelo e madeira (cinzas viram
## cantaria, marrons viram tábuas, telhados ganham telhas; castle_stone.gdshader) e os anúncios viram
## panos de brasão (RoyalLook.heraldry_atlas). O RaceTrack liga/desliga ao gerar.
static var stone := false
## Pista na cidade do neon (Las Vegas): asfalto novo e escuro (TrackRoad.NEON_ASPHALT). O RaceTrack
## liga/desliga ao gerar.
static var neon := false
## Asfalto que reflete quando molha (track_surface_neon*.gdshader): fosco de dia e seco; na chuva,
## em qualquer horário, molhado com poças refletindo o céu e as luzes em volta em riscos de cor;
## numa noite seca, metade desse reflexo. Cada lugar tem as suas luzes (chave de SHINE); o
## RaceTrack escolhe ao gerar. A Rainbow Raceway (verniz) e a Atlantis (placas de vidro) têm o
## reflexo delas em shaders próprios (e não têm chuva).
static var shine := "circuit"
## Por lugar: acabamento seco de dia (rugosidade, reflexo: fosco), quanto o asfalto escurece
## molhado, o brilho de molhado (rugosidade, reflexo), a força dos riscos de luz e as 8 cores
## sorteadas para eles (lineares; repetir uma cor a deixa mais comum).
const SHINE := {
	# Autódromos (Monza, Suzuka): refletores brancos e as placas de anúncio
	"circuit": {"day_roughness": 0.9, "day_specular": 0.2, "neon_dark": 0.7, "neon_roughness": 0.26,
		"neon_specular": 0.5, "neon_reflect": 0.2,
		"tones": [Vector3(0.85, 0.92, 1.0), Vector3(1.0, 0.9, 0.72), Vector3(0.85, 0.92, 1.0), Vector3(1.0, 0.9, 0.72),
			Vector3(0.9, 0.95, 1.0), Vector3(1.0, 0.6, 0.15), Vector3(1.0, 0.15, 0.15), Vector3(0.1, 0.7, 1.0)]},
	# Mônaco: luz de sódio das ruas, janelas, os iates
	"riviera": {"day_roughness": 0.9, "day_specular": 0.2, "neon_dark": 0.62, "neon_roughness": 0.24,
		"neon_specular": 0.52, "neon_reflect": 0.3,
		"tones": [Vector3(1.0, 0.62, 0.22), Vector3(1.0, 0.85, 0.6), Vector3(1.0, 0.62, 0.22), Vector3(1.0, 0.85, 0.6),
			Vector3(1.0, 0.75, 0.3), Vector3(0.2, 0.85, 0.9), Vector3(1.0, 0.4, 0.6), Vector3(0.9, 0.95, 1.0)]},
	# Las Vegas: o neon dos cassinos e o branco quente das janelas
	"neon": {"day_roughness": 0.9, "day_specular": 0.2, "neon_dark": 0.32, "neon_roughness": 0.22,
		"neon_specular": 0.55, "neon_reflect": 0.5,
		"tones": [Vector3(1.0, 0.08, 0.7), Vector3(0.05, 0.8, 1.0), Vector3(1.0, 0.62, 0.1), Vector3(0.55, 0.2, 1.0),
			Vector3(1.0, 0.12, 0.16), Vector3(0.25, 1.0, 0.3), Vector3(1.0, 0.82, 0.55), Vector3(1.0, 0.82, 0.55)]},
	# Sky Aerobase: os LEDs da base
	"sky": {"day_roughness": 0.9, "day_specular": 0.2, "neon_dark": 0.8, "neon_roughness": 0.22,
		"neon_specular": 0.55, "neon_reflect": 0.34,
		"tones": [Vector3(0.1, 0.85, 1.0), Vector3(0.2, 0.4, 1.0), Vector3(0.6, 0.3, 1.0), Vector3(0.2, 1.0, 0.5),
			Vector3(0.1, 0.85, 1.0), Vector3(0.8, 0.9, 1.0), Vector3(1.0, 0.55, 0.15), Vector3(0.2, 0.4, 1.0)]},
	# Vale Real: o fogo das tochas e dos braseiros, as lanternas e as janelas do castelo
	"royal": {"day_roughness": 0.9, "day_specular": 0.2, "neon_dark": 0.66, "neon_roughness": 0.26,
		"neon_specular": 0.5, "neon_reflect": 0.3,
		"tones": [Vector3(1.0, 0.5, 0.12), Vector3(1.0, 0.72, 0.3), Vector3(1.0, 0.5, 0.12), Vector3(1.0, 0.72, 0.3),
			Vector3(1.0, 0.38, 0.08), Vector3(1.0, 0.85, 0.55), Vector3(1.0, 0.6, 0.2), Vector3(0.75, 0.4, 1.0)]},
}
## Materiais com a cáustica da água (pedra, leito, pista): o SeaWorld troca os parâmetros conforme
## o período do dia (set_sea) em todos de uma vez.
static var _sea: Array[ShaderMaterial] = []
static var _sea_params := {}


static func _cached(key: String, maker: Callable) -> Material:
	if not _cache.has(key) or _cache[key] == null:
		_cache[key] = maker.call()
	return _cache[key]


## Piso (asfalto, zebra, cascalho, pintura): cor de vértice + granulação.
## Na pista no céu (metal) sem o sombreamento toon; na pista fofa nas nuvens (candy), com verniz; no
## fundo do mar (marble), o asfalto em placas hexagonais de vidro com as juntas acesas; nas outras, o
## asfalto com reflexo do lugar (`shine`, veja SHINE).
static func surface(kind: String) -> Material:
	var smooth := metal
	var gloss := candy and not metal
	var hex := marble and not metal and kind == "asphalt"
	var wet := (shine if SHINE.has(shine) else "circuit") if kind in ["asphalt", "concrete"] and not gloss and not hex else ""
	return _cached("surface_%s_%s_%s_%s_%s" % [kind, smooth, gloss, hex, wet], func() -> Material:
		var mat := ShaderMaterial.new()
		var shader := "res://shaders/track/track_surface_smooth.gdshader" if smooth else "res://shaders/track/track_surface.gdshader"
		if gloss:
			shader = "res://shaders/track/track_surface_gloss.gdshader"
		elif hex:
			shader = "res://shaders/track/track_surface_hex.gdshader"
		elif wet != "":
			shader = "res://shaders/track/track_surface_neon_smooth.gdshader" if smooth else "res://shaders/track/track_surface_neon.gdshader"
		mat.shader = load(shader)
		if wet != "":
			var look: Dictionary = SHINE[wet]
			for param: String in look:
				if param != "tones":
					mat.set_shader_parameter(param, look[param])
			mat.set_shader_parameter("neon_tones", PackedVector3Array(look["tones"]))
		# Tipo de piso para o desgaste (track_surface_common.gdshaderinc, surface_wear)
		mat.set_shader_parameter("wear_kind", float(["asphalt", "kerb", "gravel", "paint", "concrete"].find(kind)) if kind != "asphalt" else 0.0)
		match kind:
			"asphalt":
				mat.set_shader_parameter("grain_strength", 0.07)
				mat.set_shader_parameter("patch_strength", 0.06)
			"kerb":
				mat.set_shader_parameter("grain_strength", 0.03)
				mat.set_shader_parameter("patch_strength", 0.02)
			"gravel":
				mat.set_shader_parameter("grain_scale", 9.0)
				mat.set_shader_parameter("grain_strength", 0.12)
				mat.set_shader_parameter("patch_strength", 0.08)
				mat.set_shader_parameter("pebble_strength", 0.6)
				mat.set_shader_parameter("normal_tex", normal_texture("gravel"))
				mat.set_shader_parameter("normal_strength", 1.4)
				mat.set_shader_parameter("normal_scale", 0.5)
			"paint":
				mat.set_shader_parameter("grain_strength", 0.03)
				mat.set_shader_parameter("patch_strength", 0.0)
				mat.render_priority = 1
			"concrete":
				# Cimento polido da área de trabalho dos boxes: liso, com um brilho acetinado
				mat.set_shader_parameter("grain_strength", 0.035)
				mat.set_shader_parameter("patch_strength", 0.05)
				mat.set_shader_parameter("day_roughness", 0.26)
				mat.set_shader_parameter("day_specular", 0.55)
		return mat)


## Normal maps procedurais (NoiseTexture2D, sem emenda):
##  "gravel" = pedrinhas (ruído celular), "grass" = chão de grama irregular (fractal).
static func normal_texture(kind: String) -> Texture2D:
	if _textures.has(kind):
		return _textures[kind]
	var noise := FastNoiseLite.new()
	var tex := NoiseTexture2D.new()
	tex.width = 512
	tex.height = 512
	tex.seamless = true
	tex.as_normal_map = true
	tex.generate_mipmaps = true
	match kind:
		"gravel":
			noise.noise_type = FastNoiseLite.TYPE_CELLULAR
			noise.frequency = 0.045
			noise.cellular_return_type = FastNoiseLite.RETURN_DISTANCE2_ADD
			noise.cellular_jitter = 1.0
			tex.bump_strength = 10.0
		_:
			noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
			noise.frequency = 0.02
			noise.fractal_octaves = 4
			noise.fractal_gain = 0.6
			tex.bump_strength = 6.0
	tex.noise = noise
	_textures[kind] = tex
	return tex


const TEXTURE_DIR := "res://assets/track/textures/"


## Material texturizado das construções (shaders/track/building*.gdshader): cor de vértice +
## grão do material, manchas/escorridos e normal map de deformidades. `params` ajusta o shader.
## Regra de estilo (README, "Estilo do cenário"): em nenhuma pista o cenário leva o contorno anime
## — ele é dos carros e dos balões de personagem —, então nenhum destes materiais tem a opção.
static func building(key: String, two_sided := false, params := {}) -> Material:
	if metal:
		return metal_plate(key, two_sided)
	if marble:
		return sea_stone(key, two_sided, params)
	if candy:
		return candy_plastic(key, two_sided, params.get("panel_size", 0.0))
	if stone:
		return castle_stone(key, two_sided, params)
	return _cached("building_" + key, func() -> Material:
		var mat := ShaderMaterial.new()
		mat.shader = load("res://shaders/track/building_two_sided.gdshader" if two_sided else "res://shaders/track/building.gdshader")
		mat.set_shader_parameter("detail_tex", load(TEXTURE_DIR + "material_detail.png"))
		mat.set_shader_parameter("grime_tex", load(TEXTURE_DIR + "grime.png"))
		mat.set_shader_parameter("normal_tex", load(TEXTURE_DIR + "deform_normal.png"))
		for k in params:
			mat.set_shader_parameter(k, params[k])
		return mat)


## Pedra de castelo e madeira da pista medieval (shaders/track/castle_stone*.gdshader): as texturas e
## `params` do building(); a cor de vértice cinza vira cantaria, os marrons viram tábuas. A chave
## "plain" (postes, pilares, mastros) fica sem as juntas dos blocos.
static func castle_stone(key: String, two_sided := false, params := {}) -> Material:
	return _cached("castle_%s_%s" % [key, two_sided], func() -> Material:
		var mat := ShaderMaterial.new()
		mat.shader = load("res://shaders/track/castle_stone_two_sided.gdshader" if two_sided else "res://shaders/track/castle_stone.gdshader")
		mat.set_shader_parameter("detail_tex", load(TEXTURE_DIR + "material_detail.png"))
		mat.set_shader_parameter("grime_tex", load(TEXTURE_DIR + "grime.png"))
		mat.set_shader_parameter("normal_tex", load(TEXTURE_DIR + "deform_normal.png"))
		for k in params:
			if k != "panel_size":
				mat.set_shader_parameter(k, params[k])
		if key == "plain" or key == "rock":
			mat.set_shader_parameter("masonry", 0.0)
		return mat)


## Pedra de Atlântida (shaders/track/sea_stone*.gdshader): as texturas e `params` do building() mais
## o mármore, o musgo, o coral e a cáustica. A cor de vértice cinza vira mármore; cores fortes ficam.
static func sea_stone(key: String, two_sided := false, params := {}) -> Material:
	return _cached("sea_stone_%s_%s" % [key, two_sided], func() -> Material:
		var mat := ShaderMaterial.new()
		mat.shader = load("res://shaders/track/sea_stone_two_sided.gdshader" if two_sided else "res://shaders/track/sea_stone.gdshader")
		mat.set_shader_parameter("detail_tex", load(TEXTURE_DIR + "material_detail.png"))
		mat.set_shader_parameter("grime_tex", load(TEXTURE_DIR + "grime.png"))
		mat.set_shader_parameter("normal_tex", load(TEXTURE_DIR + "deform_normal.png"))
		mat.set_shader_parameter("ground_dirt", 0.0)
		for k in params:
			mat.set_shader_parameter(k, params[k])
		register_sea(mat)
		return mat)


## Plástico pastel da Rainbow Raceway (shaders/track/candy*.gdshader): cinzas e brancos da cor de vértice
## viram lilás, rosa e creme; cores fortes ficam (clareadas). `params` ajusta o shader (dark_tint,
## mid_tint, light_tint, pastel, sparkle, rim_amount).
static func candy_plastic(key: String, two_sided := false, panel_size := 0.0, params := {}) -> Material:
	return _cached("candy_%s_%s" % [key, two_sided], func() -> Material:
		var mat := ShaderMaterial.new()
		mat.shader = load("res://shaders/track/candy_two_sided.gdshader" if two_sided else "res://shaders/track/candy.gdshader")
		mat.set_shader_parameter("panel_size", panel_size)
		for k in params:
			mat.set_shader_parameter(k, params[k])
		return mat)


## Bronze de Atlântida (shaders/track/sea_bronze.gdshader): a cor de vértice é o metal (bronze, ouro),
## com pátina, frisos gravados, brilho de borda e a cáustica da água.
static func sea_bronze(key: String, params := {}) -> Material:
	return _cached("sea_bronze_%s" % key, func() -> Material:
		var mat := ShaderMaterial.new()
		mat.shader = load("res://shaders/track/sea_bronze.gdshader")
		for k in params:
			mat.set_shader_parameter(k, params[k])
		register_sea(mat)
		return mat)


## Inclui um material com a cáustica (caustics.gdshaderinc) nos ajustes do SeaWorld, já com os
## valores atuais.
static func register_sea(mat: ShaderMaterial) -> void:
	if mat in _sea:
		return
	_sea.append(mat)
	for k in _sea_params:
		mat.set_shader_parameter(k, _sea_params[k])


## Troca um parâmetro da água (caustic_strength, caustic_color, water_level...) em todos os materiais
## registrados (e nos que forem criados depois).
static func set_sea(param: String, value: Variant) -> void:
	_sea_params[param] = value
	for mat in _sea:
		if mat:
			mat.set_shader_parameter(param, value)


## Placas de metal escuro com parafusos (shaders/track/metal_plate*.gdshader). A cor de vértice
## cinza/branca vira metal; cores fortes ficam (escurecidas).
static func metal_plate(key: String, two_sided := false) -> Material:
	return _cached("metal_%s_%s" % [key, two_sided], func() -> Material:
		var mat := ShaderMaterial.new()
		mat.shader = load("res://shaders/track/metal_plate_two_sided.gdshader" if two_sided else "res://shaders/track/metal_plate.gdshader")
		mat.set_shader_parameter("grime_tex", load(TEXTURE_DIR + "grime.png"))
		return mat)


## Estruturas em geral (barreiras, objetos, casas): concreto/pintura com juntas a cada 4 m.
static func structure() -> Material:
	return building("structure", false, {"panel_size": 4.0})


## Igual a structure(), mas visível dos dois lados (telhados finos, bandeiras, placas).
static func structure_two_sided() -> Material:
	return building("structure2", true, {"panel_size": 4.0})


## Postes, pilares e mastros: liso, sem juntas de painel.
static func plain() -> Material:
	return building("plain", false, {"detail_strength": 0.15, "grime_strength": 0.3})


## Barreiras e muretas (guard-rail, muro, blocos de proteção, muro dos boxes).
static func barrier() -> Material:
	return building("barrier", false, {"panel_size": 4.0})


## Prédio dos boxes: painéis de fachada de 3 m.
static func pit() -> Material:
	return building("pit", false, {"panel_size": 3.0, "grime_strength": 0.35})


## Arquibancadas: concreto mais sujo, grão mais fino.
static func stand(two_sided: bool) -> Material:
	return building("stand2" if two_sided else "stand", two_sided,
		{"detail_scale": 0.9, "grime_strength": 0.55, "panel_size": 6.0, "detail_strength": 0.26})


## Rochas: mais relevo e grão, sem sujeira de chão.
static func rock() -> Material:
	return building("rock", false, {"detail_scale": 1.2, "detail_strength": 0.35, "normal_strength": 1.1,
		"normal_scale": 0.6, "ground_dirt": 0.0, "rim_amount": 0.1, "grime_scale": 0.2})


## Vidro estilo anime (reflexo, faixas diagonais).
static func glass() -> Material:
	return _cached("glass", func() -> Material:
		var mat := ShaderMaterial.new()
		mat.shader = load("res://shaders/track/glass.gdshader")
		mat.set_shader_parameter("grime_tex", load(TEXTURE_DIR + "grime.png"))
		return mat)


## Vidro transparente da pista no fundo do mar (barreiras, túnel de cristal, tubo): sea_glass.gdshader.
## panel_length: comprimento de cada painel ao longo de UV.x (bordas mais visíveis).
## `params` ajusta o shader (base_alpha, rim_alpha, glow...).
static func sea_glass(panel_length := 8.0, params := {}) -> Material:
	return _cached("sea_glass_%.1f_%s" % [panel_length, str(params)], func() -> Material:
		var mat := ShaderMaterial.new()
		mat.shader = load("res://shaders/track/sea_glass.gdshader")
		mat.set_shader_parameter("panel_length", panel_length)
		for k in params:
			mat.set_shader_parameter(k, params[k])
		return mat)


## Lâmpadas: emissivo com a cor de vértice.
static func lamp(energy: float) -> Material:
	return _cached("lamp_%.2f" % energy, func() -> Material:
		var mat := StandardMaterial3D.new()
		mat.vertex_color_use_as_albedo = true
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.emission_enabled = true
		mat.emission = Color(1.0, 0.95, 0.8)
		mat.emission_energy_multiplier = energy
		return mat)


static func fence() -> Material:
	return _cached("fence", func() -> Material:
		var mat := ShaderMaterial.new()
		mat.shader = load("res://shaders/track/fence.gdshader")
		return mat)


static func crowd() -> Material:
	return _cached("crowd", func() -> Material:
		var mat := ShaderMaterial.new()
		mat.shader = load("res://shaders/track/crowd.gdshader")
		return mat)


static func tree() -> Material:
	return _cached("tree", func() -> Material:
		var mat := ShaderMaterial.new()
		mat.shader = load("res://shaders/track/tree.gdshader")
		return mat)


## Anúncios: textura do atlas (UV) multiplicada pela cor de vértice. Sem contorno anime (rugosidade
## 0): a placa é cenário, como a barreira em que está presa.
static func ads() -> Material:
	# Pista no céu: todos os anúncios em holograma (fundo transparente, letras flutuando)
	if metal:
		return TrackAds.holo_material(false)
	# Pista medieval: o mesmo atlas com panos de brasão no lugar das marcas (RoyalLook)
	var royal := stone
	# (shaders/track/ad_board.gdshader: o atlas × cor de vértice com um pouco de brilho próprio e o
	# desgaste das pistas reais)
	return _cached("ads_royal" if royal else "ads", func() -> Material:
		var mat := ShaderMaterial.new()
		mat.shader = load("res://shaders/track/ad_board.gdshader")
		mat.set_shader_parameter("atlas", RoyalLook.heraldry_atlas() if royal else TrackAds.load_atlas())
		return mat)

static func grass() -> Material:
	return _cached("grass", func() -> Material:
		var mat := ShaderMaterial.new()
		mat.shader = load("res://shaders/ground_grass.gdshader")
		mat.set_shader_parameter("grid_color", Color(0.46, 0.75, 0.37))
		mat.set_shader_parameter("stripe_width", 9.0)
		return mat)
