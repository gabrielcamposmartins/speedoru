@tool
class_name RaceTrack
extends Node3D
## Gera um circuito completo a partir de um TrackLayout: pista com zebras e faixas, caixas de
## brita, barreiras com alambrado, boxes, arquibancadas com público, anúncios, postes,
## pórticos, placas e árvores. Também cria o chão (grama) e as colisões com tipo de piso
## (TrackSurface), lidas pelo modelo de pneu do F1Car.
##
## Tudo é gerado em tempo de execução (e no editor, se build_in_editor) dentro do filho
## "Generated", que não é salvo na cena. Edite o layout (.tres) para mudar o circuito.

signal built
## Falso enquanto a pista está sendo gerada (a geração em etapas leva vários quadros).
var is_built := false

enum Barrier { ARMCO, CONCRETE, NONE }

@export var layout: TrackLayout:
	set(value):
		layout = value
		_queue_rebuild()
@export var build_in_editor := true:
	set(value):
		build_in_editor = value
		_queue_rebuild()
@export_tool_button("Reconstruir pista", "Reload") var rebuild_action := rebuild

@export_group("Cenário")
@export var tree_count := 24000
@export var tree_seed := 11
## Fração dos lugares ocupados nas arquibancadas.
@export_range(0.0, 1.0) var crowd_density := 0.97
## Distância máxima em que o público é desenhado (além disso só a cor das arquibancadas).
@export var crowd_visibility := 520.0
@export var lamp_energy := 2.5
@export var terrain_seed := 7
## Grama 3D em volta da câmera (raio em m; 0 desliga).
@export var grass_radius := 52.0
## Pinheiros de preenchimento (modelo de agulhas) em fileiras logo atrás das cercas.
@export var pines := true
## Rochas, vilarejos, turbinas, balões e dirigível.
@export var scenery := true

var path: TrackPath
## Perfil por amostra da pista; índice 0 = lado esquerdo, 1 = lado direito.
var kerb: Array[PackedFloat32Array] = []
var gravel: Array[PackedFloat32Array] = []
## Distância da borda da pista até a face da barreira.
var barrier: Array[PackedFloat32Array] = []
var barrier_kind: Array[PackedInt32Array] = []
## Largura da área dos boxes a partir da borda (só do lado dos boxes).
var pit_width := PackedFloat32Array()
## Áreas sem árvores (polígonos no plano XZ).
var footprints: Array[PackedVector2Array] = []
## Áreas sem árvores longe da pista (o lago, o rio, o castelo; as de `footprints` só valem a menos de
## 30 m dela): [caixa (Rect2), polígono].
var wide_footprints: Array = []
## Malhas (além dos pisos) em que a grama 3D não nasce: a água do rio e do lago, o chão da mina e o
## calçamento da vila (pista medieval).
var grass_blockers: Array[MeshInstance3D] = []
var start_lights: StartLights
## Servidor dedicado: só gera o que tem colisão (pista, barreiras, boxes, objetos, terreno),
## em etapas de um quadro cada. Cada pista é gerada UMA vez (na subida do servidor, prewarm) e
## guardada em _server_cache; cada sala copia os nós (duplicate, ~20 ms: os shapes de colisão são
## compartilhados, cada sala tem os próprios corpos no seu mundo de física) em vez de gerar de novo
## (3 a 5 s com a thread principal presa, o que congelava as corridas das outras salas).
static var server_mode := false
## Servidor: chave da pista -> {root (cópia fora da árvore), dados calculados, caminho das luzes}.
static var _server_cache := {}
## Pistas sendo geradas para o cache agora (as salas que pedem a mesma pista esperam).
static var _warming := {}
## Esta instância é a que gera a pista para o cache (não espera por ela mesma).
var _for_cache := false
const SERVER_SKIP := ["arquibancadas", "atrações", "árvores", "folhas", "pinheiros", "cenário", "grama", "prédios", "túnel", "porto",
	"castelo", "vila", "reino",
	"jardins", "entorno", "navios", "detalhes", "vitrine", "marcos", "neon", "plataforma", "mar e nuvens", "base aérea",
	"leito", "aqueduto", "tubo", "cânion", "ruínas", "vulcões", "relíquias", "portão", "recifes", "oceano", "vida marinha",
	"almofadas", "ilhas", "castelo", "arcos", "pelúcias", "doces", "céu"]

var terrain: TrackTerrain
## Circuito de rua: dados da cidade (layout.city); nulo nos circuitos de campo.
var city: TrackCity
var leaves: TrackLeaves

var _root: Node3D
var _rebuild_queued := false

const PIT_WALL_STRIP := 3.0
## Luzes da largada já dosadas (NightLightBalance) desde a última geração.
var _light_dim_done := false


func _ready() -> void:
	if Engine.is_editor_hint() and not build_in_editor:
		return
	# Com a tela de carregamento ativa gera em etapas, redesenhando a barra entre elas
	rebuild(not Engine.is_editor_hint() and LoadingScreen.is_loading())


func _queue_rebuild() -> void:
	if not is_inside_tree() or _rebuild_queued:
		return
	_rebuild_queued = true
	(func():
		_rebuild_queued = false
		if not Engine.is_editor_hint() or build_in_editor:
			rebuild()
		elif _root:
			_root.queue_free()
			_root = null).call_deferred()


## Gera a pista inteira. Com [param staged] cada etapa espera um quadro ser desenhado antes
## (a tela de carregamento mostra a etapa e a porcentagem) e a árvore fica pausada até o fim
## para os carros não caírem antes de o chão existir.
func rebuild(staged := false) -> void:
	is_built = false
	_light_dim_done = false
	if _root:
		remove_child(_root)
		_root.queue_free()
		_root = null
	if layout == null or layout.centerline.is_empty():
		return
	if server_mode and not Engine.is_editor_hint():
		var key := _cache_key()
		while _warming.has(key) and not _for_cache:
			await get_tree().process_frame
		if _server_cache.has(key):
			_from_cache(_server_cache[key])
			return
		_warming[key] = true
	var t0 := Time.get_ticks_msec()
	path = TrackPath.from_csv(layout.centerline, 2.0, layout.width_scale, layout.min_half_width, layout.start_offset)
	if path == null:
		_warming.erase(_cache_key())
		return
	_root = Node3D.new()
	_root.name = "Generated"
	add_child(_root)
	footprints.clear()
	wide_footprints.clear()
	grass_blockers.clear()
	terrain = null
	leaves = null
	city = TrackCity.load_city(layout.city) if layout.city != "" else null
	TrackMaterials.metal = layout.sky
	TrackMaterials.marble = layout.undersea and not layout.sky
	TrackMaterials.candy = layout.clouds and not layout.sky and not layout.undersea
	TrackMaterials.neon = city != null and city.modern()
	TrackMaterials.stone = layout.medieval and city == null and not layout.sky and not layout.undersea and not layout.clouds
	TrackMaterials.shine = "sky" if layout.sky else ("neon" if TrackMaterials.neon else ("riviera" if city != null else "circuit"))
	if TrackMaterials.stone:
		TrackMaterials.shine = "royal"
	# Desgaste do tempo nos shaders do cenário (shaders/track/weathering.gdshaderinc): nas pistas
	# reais e na Vale Real; as de fantasia (céu, fundo do mar, nuvens) continuam com o desenho limpo
	RenderingServer.global_shader_parameter_set(&"weathering", 0.0 if layout.sky or layout.undersea or layout.clouds else 1.0)
	_compute_profile()
	# [nome no log, texto na tela de carregamento, peso (≈ ms), etapa]
	var steps := [
		["chão e pista", "Asfalto e zebras", 90, func(): TrackRoad.build(self, _root)],
		["barreiras", "Barreiras e cercas", 380, func(): TrackBarriers.build(self, _root)],
		["boxes", "Boxes", 30, func(): PitComplex.build(self, _root)],
		["arquibancadas", "Arquibancadas e público", 700, func(): Grandstands.build(self, _root)],
		["objetos", "Placas, postes e bandeirolas", 90, func(): TrackProps.build(self, _root)],
	]
	if city:
		steps.append_array([
			["cidade", "Cidade, ruas e cais", 900, func(): TrackCity.build_ground(self, city, _root)],
			["prédios", "Prédios", 700, func(): TrackCity.build_buildings(self, city, _root)],
		])
		# Túnel, porto e navios só onde existem (Mônaco); marcos onde a cidade tem (Las Vegas)
		if city.has_tunnel():
			steps.append(["túnel", "Túnel", 60, func(): TrackTunnel.build(self, city.tunnel.x, city.tunnel.y, _root)])
		if city.has_sea():
			steps.append(["porto", "Mar, porto e barcos", 300, func(): TrackHarbour.build(self, city, _root)])
		if not (city.data.get("landmarks", []) as Array).is_empty():
			steps.append(["marcos", "Marcos da cidade", 120, func(): CityLandmarks.build(self, city, _root)])
		# Letreiros de neon dos cassinos e postes nas ruas (Las Vegas)
		if city.modern():
			steps.append(["neon", "Letreiros de neon e postes", 150, func(): CityNeon.build(self, city, _root)])
		steps.append_array([
			["jardins", "Palmeiras e jardins", 120, func(): TrackCity.build_trees(self, city, _root)],
			["detalhes", "Calçadas, cafés e árvores", 150, func(): CityProps.build(self, city, _root)],
			["entorno", "Morros e horizonte", 250, func(): TrackCity.build_backdrop(self, city, _root)],
		])
		if city.has_sea():
			steps.append(["navios", "Navios e balões", 80, func(): TrackOffshore.build(self, city, _root)])
	elif layout.sky:
		# Pista no céu: plataforma com motores a jato (com a borda que segura o carro), túnel, mar e
		# nuvens lá embaixo e a base aérea em volta; nada de chão
		steps.append(["plataforma", "Plataforma e motores a jato", 250, func(): SkyDeck.build(self, _root)])
		if has_tunnel():
			steps.append(["túnel", "Nave do túnel", 60, func(): SkyShip.build(self, layout.tunnel.x, layout.tunnel.y, _root)])
		steps.append_array([
			["mar e nuvens", "Mar e nuvens", 200, func(): SkyWorld.build(self, _root)],
			["base aérea", "Base aérea", 300, func(): SkyBase.build(self, _root)],
		])
	elif layout.clouds:
		# Pista fofa nas nuvens (Rainbow Raceway): almofadas de nuvem sob a pista (a laje de colisão é
		# do TrackRoad), o Túnel do Arco-Íris, as ilhas voadoras com cachoeiras, árvores de pirulito e
		# casinhas, o Castelo de Algodão-Doce, o Arco do Coração na largada e os arcos de arco-íris
		# sobre a pista, os ursinhos de pelúcia acenando, as placas, mirantes, caixas de presente e
		# doces na beira da pista e o céu pastel com o mar de nuvens, arco-íris e brilhos; nada de chão
		CloudWorld.reset()
		steps.append(["almofadas", "Almofadas de nuvem", 300, func(): CloudDeck.build(self, _root)])
		if has_tunnel():
			steps.append(["túnel", "Túnel do Arco-Íris", 80, func(): RainbowTunnel.build(self, layout.tunnel.x, layout.tunnel.y, _root)])
		steps.append_array([
			["ilhas", "Ilhas voadoras e cachoeiras", 500, func(): CloudIslands.build(self, _root)],
			["castelo", "Castelo de algodão-doce", 200, func(): CandyCastle.build(self, _root)],
			["arcos", "Arco do Coração e arco-íris", 150, func(): HeartArches.build(self, _root)],
			["pelúcias", "Ursinhos de pelúcia", 150, func(): PlushFriends.build(self, _root)],
			["doces", "Placas, mirantes e doces", 250, func(): CloudProps.build(self, _root)],
			["céu", "Céu, nuvens e arco-íris", 200, func(): CloudWorld.build(self, _root)],
		])
	elif layout.undersea:
		# Fundo do mar (Atlantis Abyss): leito com montanhas, laje e arcos de aqueduto sob a pista, o
		# tubo de vidro em volta dela (os carros correm no seco) e o túnel de cristal, as paredes do
		# cânion (montanhas no trecho emerso) com corais e luzes coloridas, ruínas de Atlântida,
		# vulcões de bolhas, naufrágios e praças afundadas nos trechos abertos, o Portão de Poseidon
		# (cachoeiras, cipós e árvores sobre a pista), a vida marinha, corais, algas e musgo
		# (no leito e nas construções) e a água (superfície espelhada com o céu, o sol e barcos, luz,
		# bolhas e a troca de ambiente na linha d'água); nada de campo
		AtlantisRuins.reset_halos()
		steps.append(["leito", "Leito do mar e montanhas", 600, func(): SeaFloor.build(self, _root)])
		steps.append(["aqueduto", "Aqueduto e pilares", 300, func(): SeaCauseway.build(self, _root)])
		steps.append(["tubo", "Tubo de vidro", 400, func(): SeaTube.build(self, _root)])
		if has_tunnel():
			steps.append(["túnel", "Túnel de cristal", 80, func(): GlassTunnel.build(self, layout.tunnel.x, layout.tunnel.y, _root)])
		steps.append(["cânion", "Cânion, montanhas e luzes", 500, func(): SeaCanyon.build(self, _root)])
		steps.append_array([
			["ruínas", "Templos, colunas e estátuas", 300, func(): AtlantisRuins.build(self, _root)],
			["vulcões", "Vulcões de bolhas", 60, func(): SeaVents.build(self, _root)],
			["relíquias", "Naufrágios, praças e relíquias", 250, func(): SeaRelics.build(self, _root)],
			["portão", "Portão de Poseidon e cachoeiras", 200, func(): PoseidonGate.build(self, _root)],
			["vida marinha", "Peixes, raias e baleias", 300, func(): SeaLife.build(self, _root)],
			["recifes", "Corais, algas e musgo", 400, func(): SeaReef.build(self, _root)],
			["oceano", "Água, luz, barcos e bolhas", 150, func(): SeaWorld.build(self, _root)],
		])
	else:
		steps.append_array([
			["terreno", "Terreno e montanhas", 550, func(): terrain = TrackTerrain.build(self, _root)],
			["ponte", "Ponte e corte", 40, func(): TrackBridge.build(self, terrain, _root)],
		])
		if layout.medieval:
			# Pista medieval (Vale Real): o rio com a Cascata e a Ponte da Cascata (o tabuleiro tem
			# colisão), o Túnel da Mina, o castelo no morro com o Portão do Castelo sobre a pista, a Vila
			# do Mercado e os estandartes, braseiros, estátuas dos cavaleiros, o Arco da Largada e o
			# moinho. Antes das árvores: cada um reserva o seu chão (footprints)
			steps.append(["rio", "Rio, cascata e ponte", 150, func(): RoyalRiver.build(self, terrain, _root)])
			if has_tunnel():
				steps.append(["túnel", "Túnel da Mina", 100, func(): MineTunnel.build(self, layout.tunnel.x, layout.tunnel.y, _root)])
			steps.append_array([
				["castelo", "Castelo e Portão", 250, func(): RoyalCastle.build(self, terrain, _root)],
				["vila", "Vila do Mercado", 200, func(): MarketVillage.build(self, terrain, _root)],
				["reino", "Estandartes, estátuas e braseiros", 150, func(): RoyalProps.build(self, terrain, _root)],
			])
		steps.append_array([
			["atrações", "Roda-gigante", 20, func(): TrackAttractions.build(self, terrain, _root)],
			["árvores", "Árvores", 420, func(): TrackTrees.build(self, terrain, _root)],
			["folhas", "Folhagem", 700, func(): leaves = TrackLeaves.build(self, terrain, _root)],
			["pinheiros", "Pinheiros", 400, func(): _build_pines()],
			["cenário", "Cenário e céu", 200, func(): _build_scenery()],
			["grama", "Grama", 30, func(): _build_grass()],
		])
	# Balões de personagem, outdoors e murais (depois do cenário: usa prédios, vilarejos e terreno)
	steps.append(["vitrine", "Balões, outdoors e murais", 150, func(): TrackShowcase.build(self, _root)])
	var tree := get_tree()
	var was_paused := false
	if staged:
		was_paused = tree.paused
		tree.paused = true
	var total := 0.0
	for st in steps:
		total += st[2]
	var done := 0.0
	var timings := []
	for st in steps:
		if server_mode:
			if st[0] in SERVER_SKIP:
				continue
			await tree.process_frame
		elif staged:
			LoadingScreen.report_progress(lerpf(LoadingScreen.SCENE_SHARE, 0.95, done / total), st[1])
			await RenderingServer.frame_post_draw
		var ts := Time.get_ticks_msec()
		st[3].call()
		timings.append("%s %d ms" % [st[0], Time.get_ticks_msec() - ts])
		done += st[2]
	print("RaceTrack: %.0f m gerados em %d ms (%s)" % [path.length, Time.get_ticks_msec() - t0, ", ".join(timings)])
	if server_mode and not Engine.is_editor_hint():
		_store_cache()
	if staged:
		LoadingScreen.report_progress(0.95, "Preparando")
		tree.paused = was_paused
	is_built = true
	built.emit()
	_apply_current_mood()


# ---------------------------------------------------------------------------
# Cache do servidor
# ---------------------------------------------------------------------------
func _cache_key() -> String:
	return "%s#%d" % [layout.resource_path, terrain_seed]


## Guarda a pista recém-gerada: uma cópia dos nós (fora da árvore) e os dados calculados.
func _store_cache() -> void:
	var key := _cache_key()
	_server_cache[key] = {
		"root": _root.duplicate(),
		"shapes": _api_shapes(_root),
		"shape_count": count_shapes(_root),
		"lights": _root.get_path_to(start_lights) if start_lights else NodePath(),
		"path": path, "kerb": kerb, "gravel": gravel, "barrier": barrier, "barrier_kind": barrier_kind,
		"pit_width": pit_width, "footprints": footprints, "terrain": terrain, "city": city,
	}
	_warming.erase(key)


## Shapes criados direto nos corpos (sem nó CollisionShape3D): [[caminho, [[transform, [shapes]]]]].
static func _api_shapes(root: Node) -> Array:
	var out := []
	for node in root.find_children("*", "CollisionObject3D", true, false):
		var body := node as CollisionObject3D
		var owners := []
		for id in body.get_shape_owners():
			if body.shape_owner_get_owner(id) != body:
				continue
			var shapes := []
			for k in body.shape_owner_get_shape_count(id):
				shapes.append(body.shape_owner_get_shape(id, k))
			owners.append([body.shape_owner_get_transform(id), shapes])
		if not owners.is_empty():
			out.append([root.get_path_to(body), owners])
	return out


## Quantos shapes de colisão a pista tem (todos os corpos, com e sem nó).
static func count_shapes(root: Node) -> int:
	var n := 0
	for node in root.find_children("*", "CollisionObject3D", true, false):
		var body := node as CollisionObject3D
		for id in body.get_shape_owners():
			n += body.shape_owner_get_shape_count(id)
	return n


## Monta a pista a partir do cache (servidor): copia os nós e reusa os dados (só leitura).
func _from_cache(c: Dictionary) -> void:
	var t0 := Time.get_ticks_usec()
	path = c["path"]
	kerb = c["kerb"]
	gravel = c["gravel"]
	barrier = c["barrier"]
	barrier_kind = c["barrier_kind"]
	pit_width = c["pit_width"]
	footprints = (c["footprints"] as Array[PackedVector2Array]).duplicate()
	terrain = c["terrain"]
	city = c["city"]
	leaves = null
	_root = (c["root"] as Node3D).duplicate()
	# Shapes criados direto no corpo (create_shape_owner: barreiras, muros do corte) não vão na
	# cópia; sem eles os muros não teriam colisão
	for entry: Array in c["shapes"]:
		var body := _root.get_node_or_null(entry[0]) as CollisionObject3D
		if body == null:
			continue
		for owner: Array in entry[1]:
			var id := body.create_shape_owner(body)
			body.shape_owner_set_transform(id, owner[0])
			for shape: Shape3D in owner[1]:
				body.shape_owner_add_shape(id, shape)
	add_child(_root)
	# As luzes de largada guardam as lâmpadas e os sons em variáveis (a cópia não leva): monta
	# outras no mesmo lugar
	start_lights = null
	var old := _root.get_node_or_null(c["lights"]) as Node3D if c["lights"] != NodePath() else null
	if old:
		var parent := old.get_parent()
		var xf := old.transform
		var node_name := old.name
		parent.remove_child(old)
		old.free()
		var lights := StartLights.new()
		lights.name = node_name
		parent.add_child(lights)
		lights.setup()
		lights.transform = xf
		start_lights = lights
	print("RaceTrack: %.0f m copiados do cache em %.1f ms" % [path.length, (Time.get_ticks_usec() - t0) / 1000.0])
	is_built = true
	built.emit()
	_apply_current_mood()


## Servidor: gera a versão de servidor de cada pista uma vez (na subida), antes das salas usarem.
## `host` é um nó na árvore (as pistas ficam penduradas nele enquanto são geradas).
static func prewarm_server(host: Node, scenes: Array) -> void:
	var t0 := Time.get_ticks_msec()
	for scene_path: String in scenes:
		var scene := (load(scene_path) as PackedScene).instantiate()
		var track: RaceTrack = null
		for t in scene.find_children("*", "RaceTrack", true, false):
			track = t
		if track == null or track.layout == null:
			scene.free()
			continue
		if _server_cache.has(track._cache_key()):
			scene.free()
			continue
		# Só a pista: sem a cena em volta (corrida, carros, câmera, HUD, céu)
		track.get_parent().remove_child(track)
		track.owner = null
		scene.free()
		track._for_cache = true
		_warming[track._cache_key()] = true
		var world := SubViewport.new()
		world.own_world_3d = true
		world.render_target_update_mode = SubViewport.UPDATE_DISABLED
		world.size = Vector2i(2, 2)
		host.add_child(world)
		world.add_child(track)
		if not track.is_built:
			await track.built
		world.queue_free()
		await host.get_tree().process_frame
	print("RaceTrack: pistas do servidor prontas em %d ms" % (Time.get_ticks_msec() - t0))


static func clear_server_cache() -> void:
	for c: Dictionary in _server_cache.values():
		if is_instance_valid(c["root"]):
			(c["root"] as Node).free()
	_server_cache.clear()


# ---------------------------------------------------------------------------
# API
# ---------------------------------------------------------------------------
## Posição de largada (0 = pole). O carro olha no sentido da pista.
func get_grid_transform(slot: int) -> Transform3D:
	var s := -6.0 - slot * layout.grid_spacing
	var lateral := layout.grid_lateral * (1.0 if slot % 2 == 0 else -1.0)
	return path.frame_at(s, lateral, 0.05)


## Vaga do carro em frente ao box `index` (0 .. garage_count-1).
func get_pit_box_transform(index: int) -> Transform3D:
	var s := garage_s(index)
	var lateral := pit_lateral(path.index_at(s), PIT_WALL_STRIP + layout.pit_lane_width * 0.72)
	return path.frame_at(s, lateral, 0.05)


## Centro (s) do box `index`.
func garage_s(index: int) -> float:
	return layout.garage_center_s + (index - (layout.garage_count - 1) * 0.5) * layout.garage_width


## Lateral (com sinal) de um ponto a `d` metros além da borda do lado dos boxes.
func pit_lateral(i: int, d: float) -> float:
	var side := layout.pit_side
	return side * (path.half_width(i, side) + d)


## Onde começa a reta final (s, m): andando para trás a partir da linha até a última curva.
func final_straight_s() -> float:
	var p := path
	var s := p.length - 5.0
	while s > p.length - 1500.0:
		var a := p.tangent_at(s - 30.0)
		var b := p.tangent_at(s + 30.0)
		if absf(Vector2(a.x, a.z).angle_to(Vector2(b.x, b.z))) > deg_to_rad(8.0):
			return s + 30.0
		s -= 10.0
	return s


## Se o índice i da pista está dentro de um túnel.
func in_tunnel(i: int) -> bool:
	if city:
		return city.in_tunnel(path.s_at(i))
	return has_tunnel() and in_span(path.s_at(i), layout.tunnel.x, layout.tunnel.y)


## Pista com túnel fora de cidade (layout.tunnel).
func has_tunnel() -> bool:
	return layout.tunnel.x != layout.tunnel.y


## Pista no céu: borda aberta (sem barreira, fora do prédio dos boxes) no índice i, do lado `side`.
func open_edge(i: int, side: int) -> bool:
	if barrier_kind[_si(side)][i] != Barrier.NONE:
		return false
	return not (layout.has_pit and side == layout.pit_side and pit_width[i] > 0.0)


## Pista no céu: distância da linha central até a borda da plataforma (onde começa o vazio).
## Na borda aberta é o fim da área de escape; nos boxes passa do prédio; no resto, um pouco atrás
## da barreira, das arquibancadas e dos postes.
func deck_edge(i: int, side: int) -> float:
	var hw := path.half_width(i, side)
	if open_edge(i, side):
		return hw + barrier[_si(side)][i]
	return structure_extent(i, side) - 2.0


## Ponto a `d` metros além da borda da pista, do lado `side` (+1 esquerda, -1 direita).
func edge_point(i: int, side: int, d: float, y := 0.0) -> Vector3:
	return path.points[i] + path.lefts[i] * (side * (path.half_width(i, side) + d)) + Vector3.UP * y


## Distância (m) da linha central até onde termina tudo o que foi construído daquele lado
## (barreira, arquibancadas, postes, boxes e paddock). Além disso o terreno pode subir.
func structure_extent(i: int, side: int) -> float:
	var hw := path.half_width(i, side)
	var e := hw + barrier[_si(side)][i] + 3.0
	var s := path.s_at(i)
	e = maxf(e, hw + outer_distance(i, side) + TrackProps._stand_clearance(self, s, side) + 3.0)
	if layout.medieval:
		var royal := RoyalWorld.extent(self, s, side)
		if royal > 0.0:
			e = maxf(e, hw + outer_distance(i, side) + royal)
	for f in layout.features:
		if f and f.kind == TrackFeature.Kind.FERRIS_WHEEL and side in f.sides():
			var r := TrackAttractions.half_extent(f)
			if in_span(s, f.s_start - r, f.s_start + r):
				e = maxf(e, TrackAttractions.lateral(self, f, i, side) + r)
	if layout.has_pit and side == layout.pit_side:
		var ds := fposmod(s - layout.garage_center_s + path.length * 0.5, path.length) - path.length * 0.5
		if absf(ds) < layout.pit_building_length * 0.5 + 40.0:
			e = maxf(e, hw + PIT_WALL_STRIP + layout.pit_lane_width + PitComplex.DEPTH + layout.paddock_depth + 8.0)
		elif pit_width[i] > 0.0:
			e = maxf(e, hw + pit_width[i] + 4.0)
	return e + 4.0


## Distância da borda até o lado de fora da barreira (onde começam as estruturas).
func outer_distance(i: int, side: int) -> float:
	return barrier[_si(side)][i] + 1.0


## Reserva uma área sem árvores que pode ficar longe da pista (vale também como `footprints`).
func add_wide_footprint(poly: PackedVector2Array) -> void:
	if poly.is_empty():
		return
	var rect := Rect2(poly[0], Vector2.ZERO)
	for pt in poly:
		rect = rect.expand(pt)
	wide_footprints.append([rect, poly])
	footprints.append(poly)


## Índices das amostras entre s0 e s1 (considera a volta).
func span_indices(s0: float, s1: float, step := 1) -> PackedInt32Array:
	var out := PackedInt32Array()
	var n := path.size()
	var i0 := path.index_at(s0)
	var count := int(round(fposmod(s1 - s0, path.length) / path.spacing))
	for k in range(0, count + 1, step):
		out.append((i0 + k) % n)
	return out


func in_span(s: float, s0: float, s1: float) -> bool:
	return fposmod(s - s0, path.length) <= fposmod(s1 - s0, path.length)


## Período do dia / ambiente (chamado pelo Daylight via grupo "mood_aware"): refletores dos
## postes e luzes dos boxes à noite (fracos no entardecer), lâmpadas mais fortes e folhas soltas.
func apply_mood(time_of_day: int, biome: int) -> void:
	var night := DaylightPresets.night_amount(time_of_day)
	var lights := get_tree().get_nodes_in_group("night_lights").filter(func(l: Node) -> bool: return is_ancestor_of(l))
	if is_built and not _light_dim_done and night > 0.05:
		_light_dim_done = true
		NightLightBalance.apply(self, lights)
	for light in lights:
		light.visible = night > 0.05
		light.light_energy = float(light.get_meta("base_energy", 8.0)) * float(light.get_meta("dim", 1.0)) * night
	var lamp := TrackMaterials.lamp(lamp_energy) as StandardMaterial3D
	lamp.emission_energy_multiplier = lamp_energy * (1.0 + 5.0 * night)
	if leaves:
		leaves.apply_mood(time_of_day, biome)
	if city and _root:
		TrackCity.set_night(night)
	if layout and layout.sky and _root:
		SkyWorld.apply_mood(self, time_of_day)
	if layout and layout.undersea and _root:
		SeaWorld.apply_mood(self, time_of_day)
	if layout and layout.clouds and _root:
		CloudWorld.apply_mood(self, time_of_day)


func _apply_current_mood() -> void:
	if not is_inside_tree():
		return
	if not is_in_group("mood_aware"):
		add_to_group("mood_aware")
	var daylight := get_tree().get_first_node_in_group("daylight") as Daylight
	if daylight:
		apply_mood(daylight.time_of_day, daylight.biome)
	else:
		apply_mood(DaylightPresets.TimeOfDay.DAY, DaylightPresets.Biome.SUMMER)


func _build_pines() -> void:
	if pines and terrain:
		TrackPines.build(self, terrain, _root)


func _build_scenery() -> void:
	if scenery and terrain:
		TrackScenery.build(self, terrain, _root)


## Grama 3D: máscara feita com as malhas de piso (asfalto, zebras, brita, boxes).
func _build_grass() -> void:
	if grass_radius <= 0.0 or terrain == null:
		return
	var surfaces: Array[MeshInstance3D] = []
	for body in _root.find_children("*", "StaticBody3D", true, false):
		var type := TrackSurface.of_body(body)
		if body.has_meta("surface") and type in [TrackSurface.Type.ASPHALT, TrackSurface.Type.KERB, TrackSurface.Type.GRAVEL]:
			for mi in body.find_children("*", "MeshInstance3D", false, false):
				surfaces.append(mi)
	for mi in grass_blockers:
		if is_instance_valid(mi):
			surfaces.append(mi)
	var grass := GrassField.new()
	grass.radius = grass_radius
	_root.add_child(grass)
	grass.setup(self, terrain, surfaces)


static func _si(side: int) -> int:
	return 0 if side > 0 else 1


# ---------------------------------------------------------------------------
# Perfil lateral: zebras, brita, barreiras e boxes ao longo da pista
# ---------------------------------------------------------------------------
func _compute_profile() -> void:
	var n := path.size()
	kerb = [PackedFloat32Array(), PackedFloat32Array()]
	gravel = [PackedFloat32Array(), PackedFloat32Array()]
	barrier = [PackedFloat32Array(), PackedFloat32Array()]
	barrier_kind = [PackedInt32Array(), PackedInt32Array()]
	for k in 2:
		kerb[k].resize(n)
		gravel[k].resize(n)
		barrier[k].resize(n)
		barrier_kind[k].resize(n)
		barrier[k].fill(layout.barrier_distance)
		barrier_kind[k].fill(Barrier.ARMCO)
	pit_width.resize(n)
	pit_width.fill(0.0)

	# Zebras: curvas com raio menor que kerb_max_radius (dos dois lados), estendidas ±10 m.
	if layout.auto_kerbs:
		for i in n:
			if absf(path.curvature[i]) > 1.0 / layout.kerb_max_radius:
				for k in 2:
					kerb[k][i] = 1.0
		for k in 2:
			kerb[k] = _smooth(_dilate(kerb[k], 5), 2)

	# Brita automática do lado de fora das curvas.
	if layout.auto_gravel:
		var limit := 1.0 / layout.gravel_max_radius
		var i := 0
		while i < n:
			if absf(path.curvature[i]) > limit:
				var start := i
				var peak := 0.0
				while i < n and absf(path.curvature[i]) > limit * 0.7:
					if absf(path.curvature[i]) > absf(peak):
						peak = path.curvature[i]
					i += 1
				var outside := -1 if peak > 0.0 else 1
				for idx in span_indices(path.s_at(start) - 40.0, path.s_at(i) + 50.0):
					gravel[_si(outside)][idx] = maxf(gravel[_si(outside)][idx], layout.gravel_width)
			i += 1

	# Elementos do layout que mudam o perfil
	for f in layout.features:
		if f == null:
			continue
		for side in f.sides():
			var k := _si(side)
			match f.kind:
				TrackFeature.Kind.GRAVEL:
					for idx in span_indices(f.s_start, f.s_end):
						gravel[k][idx] = maxf(gravel[k][idx], f.distance)
				TrackFeature.Kind.BARRIER:
					for idx in span_indices(f.s_start, f.s_end):
						barrier[k][idx] = f.distance
						barrier_kind[k][idx] = [Barrier.ARMCO, Barrier.CONCRETE, Barrier.NONE][clampi(f.variant, 0, 2)]
						# Muro colado na pista: sem caixa de brita automática
						if f.distance < 3.0:
							gravel[k][idx] = 0.0
				TrackFeature.Kind.GRANDSTAND:
					for idx in span_indices(f.s_start - 10.0, f.s_end + 10.0):
						barrier_kind[k][idx] = Barrier.CONCRETE

	for k in 2:
		gravel[k] = _smooth(gravel[k], 8)

	# Barreira: atrás da zebra + brita
	for k in 2:
		for i in n:
			if gravel[k][i] > 0.5:
				var need := layout.kerb_width * kerb[k][i] + 1.0 + gravel[k][i] + 2.0
				barrier[k][i] = maxf(barrier[k][i], need)

	# Boxes: a pista dos boxes ocupa a faixa entre a borda e a barreira daquele lado
	if layout.has_pit:
		var k := _si(layout.pit_side)
		var full := PIT_WALL_STRIP + layout.pit_lane_width
		var span := fposmod(layout.pit_exit_s - layout.pit_entry_s, path.length)
		var building_half := layout.pit_building_length * 0.5
		for idx in span_indices(layout.pit_entry_s, layout.pit_exit_s):
			var rel := fposmod(path.s_at(idx) - layout.pit_entry_s, path.length)
			var w := smoothstep(0.0, layout.pit_taper, rel) * (1.0 - smoothstep(span - layout.pit_taper, span, rel))
			pit_width[idx] = w * full
			gravel[k][idx] = 0.0
			kerb[k][idx] = 0.0
			barrier[k][idx] = maxf(barrier[k][idx], pit_width[idx] + 1.0)
			var ds := fposmod(path.s_at(idx) - layout.garage_center_s + path.length * 0.5, path.length) - path.length * 0.5
			if absf(ds) < building_half:
				barrier_kind[k][idx] = Barrier.NONE

	# Suaviza a barreira e impede que ela cruze o centro de curvas fechadas
	for k in 2:
		var side := 1 if k == 0 else -1
		var b := _smooth(_dilate(barrier[k], 5), 5)
		for pass_i in 2:
			for i in n:
				var c := path.curvature[i] * side
				if c > 1e-4:
					var limit := 0.85 / c - path.half_width(i, side)
					b[i] = clampf(b[i], 1.2, maxf(limit, 1.2))
			if pass_i == 0:
				b = _smooth(b, 2)
		barrier[k] = b
		for i in n:
			if pit_width[i] > 0.0 and k == _si(layout.pit_side):
				b[i] = maxf(b[i], pit_width[i] + 1.0)
			gravel[k][i] = minf(gravel[k][i], maxf(b[i] - layout.kerb_width * kerb[k][i] - 3.0, 0.0))
		barrier[k] = b


static func _dilate(a: PackedFloat32Array, radius: int) -> PackedFloat32Array:
	var n := a.size()
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n:
		var m := a[i]
		for d in range(-radius, radius + 1):
			m = maxf(m, a[(i + d + n) % n])
		out[i] = m
	return out


static func _smooth(a: PackedFloat32Array, radius: int) -> PackedFloat32Array:
	var n := a.size()
	var out := PackedFloat32Array()
	out.resize(n)
	# Média móvel com soma deslizante
	var sum := 0.0
	for d in range(-radius, radius + 1):
		sum += a[(d + n) % n]
	var w := 2 * radius + 1
	for i in n:
		out[i] = sum / w
		sum += a[(i + radius + 1) % n] - a[(i - radius + n) % n]
	return out
