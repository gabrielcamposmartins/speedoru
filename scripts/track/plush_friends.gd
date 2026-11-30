class_name PlushFriends
extends RefCounted
## Bichos de pelúcia da Rainbow Raceway (modelos de blender/cloud_plush.py, plush.gdshader):
##   * na beira da pista, sentados em montes de nuvem logo atrás das barreiras e virados para quem
##     vem — grandes (3,6 a 5,2 m, um bem maior de vez em quando), acenando, comemorando com os dois
##     braços, abraçando um coração ou dormindo de bruços, em grupinhos de um a três;
##   * os dois ursões ao lado do Arco do Coração (o cor-de-rosa do arco-íris acenando e o lilás do
##     coração comemorando) com um amarelinho numa nuvem;
##   * o Ursinho gigante na ilha da Curva do Ursinho, acenando para a pista;
##   * o piquenique na Ilha dos Ursinhos: toalha xadrez, um bolo de cupcake no meio e a turma em volta;
##   * um ou dois nas ilhotas maiores (as do CloudIslands).
## Pelos em tons pastel sorteados, um emblema na barriga (arco-íris, coração, estrela, flor, sol ou
## lua) e laço e coração numa cor de destaque. Nada tem colisão.

const MODELS := "res://assets/track/rainbow_raceway/models/"
const KINDS := ["bear_wave", "bear_hug", "bunny_wave", "bear_cheer", "bear_sleep"]
## Ombro do braço que acena de cada modelo (espaço do modelo no Godot; impresso por build_clouds.py).
const PIVOTS := {"bear_wave": Vector3(-0.23, 0.511, 0.02), "bear_hug": Vector3(0.0, 0.471, 0.05), "bunny_wave": Vector3(-0.2, 0.482, 0.02),
	"bear_cheer": Vector3(-0.23, 0.511, 0.02), "bear_sleep": Vector3(0.0, 0.194, 0.0)}
## Movimento de cada modelo no plush.gdshader: [modo, amplitude, frequência].
const MOTION := {"bear_wave": [0, 0.5, 3.2], "bear_hug": [1, 0.42, 2.0], "bunny_wave": [0, 0.42, 3.2], "bear_cheer": [2, 0.4, 4.0],
	"bear_sleep": [3, 0.0, 1.6]}
## Emblemas da barriga desenhados no shader (arco-íris, coração, estrela, flor, sol, lua).
const EMBLEMS := 6
const FURS := [Color(1.0, 0.62, 0.76), Color(0.74, 0.62, 1.0), Color(1.0, 0.86, 0.42), Color(0.58, 0.78, 1.0), Color(0.58, 0.92, 0.74),
	Color(1.0, 0.74, 0.56), Color(0.98, 0.96, 0.94), Color(0.78, 0.56, 0.44)]
## Beira da pista: intervalo (m) entre os grupinhos e a altura de cada bicho (m).
const TRACKSIDE_SPACING := 70.0
const TRACKSIDE_SIZE := Vector2(3.6, 5.2)
## Um grupo a cada BIG_EVERY é um bicho só, bem maior.
const BIG_EVERY := 4
const BIG_SIZE := Vector2(7.0, 9.0)
## Altura do monte de nuvem em que eles sentam (aparecem inteiros por cima da barreira).
const CUSHION := 1.05
const TRACKSIDE_RANGE := 520.0
## Os ursões do Arco do Coração.
const HERO_SIZE := 10.0
## Pedaços da pista (m) com um MultiMesh por modelo (recorte).
const CHUNK := 600.0
const GIANT_SIZE := 22.0

static var _materials := {}
## Jardins colados na pista ([s, lado, raio], do CloudIslands): os bichos da beira não sentam neles.
static var _gardens: Array = []


static func material(multi: bool) -> ShaderMaterial:
	if not _materials.has(multi):
		var mat := ShaderMaterial.new()
		mat.shader = load("res://shaders/track/plush.gdshader")
		mat.set_shader_parameter("use_custom", multi)
		_materials[multi] = mat
	return _materials[multi]


## Malha do modelo `kind` (a primeira do .glb), ou nulo se não existir.
static func mesh(kind: String) -> Mesh:
	var path := MODELS + kind + ".glb"
	if not ResourceLoader.exists(path):
		return null
	var scene := (load(path) as PackedScene).instantiate()
	var found: Mesh = null
	for mi: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		found = mi.mesh
		break
	scene.free()
	return found


static func build(track: RaceTrack, parent: Node3D) -> void:
	var root := Node3D.new()
	root.name = "PlushFriends"
	parent.add_child(root)
	var meshes := {}
	for kind: String in KINDS:
		var m := mesh(kind)
		if m:
			meshes[kind] = m
	if meshes.size() < KINDS.size():
		push_warning("PlushFriends: modelos faltando em %s" % MODELS)
		return
	var isles := parent.get_node_or_null("CloudIslands")
	_gardens = isles.get_meta("gardens", []) if isles else []
	var rng := RandomNumberGenerator.new()
	rng.seed = 8086
	var placed := _trackside(track, root, meshes, rng)
	var cushions: Array[Transform3D] = placed[1]
	var count: int = placed[0]
	count += _heroes(track, parent, root, meshes, cushions)
	count += _giant(track, root, meshes)
	count += _picnic(track, root, meshes, rng)
	count += _islands(parent, root, meshes, rng, cushions)
	CloudLook.add_multimesh(root, "Cushions", CloudLook.puff_mesh(4, 9, true, 1), cushions, CloudLook.cloud_material(), 1200.0)
	root.set_meta("count", count)


## Grupinhos na beira da pista: [quantos, almofadas].
static func _trackside(track: RaceTrack, root: Node3D, meshes: Dictionary, rng: RandomNumberGenerator) -> Array:
	var p := track.path
	var chunks := {}
	var cushions: Array[Transform3D] = []
	var count := 0
	var n := int(p.length / TRACKSIDE_SPACING)
	for k in n:
		var s := (k + 0.3) * p.length / n + rng.randf_range(-12.0, 12.0)
		var side := 1 if k % 2 == 0 else -1
		var i := p.index_at(s)
		if not _free_spot(track, s, side):
			side = -side
			if not _free_spot(track, s, side):
				continue
		var kidx := RaceTrack._si(side)
		var back := p.half_width(i, side) + track.barrier[kidx][i] + TrackBarriers.CLOUD_THICK
		var big := k % BIG_EVERY == BIG_EVERY - 1
		var group := 1 if big else rng.randi_range(1, 3)
		var along := 0.0
		for g in group:
			var size := rng.randf_range(BIG_SIZE.x, BIG_SIZE.y) if big else rng.randf_range(TRACKSIDE_SIZE.x, TRACKSIDE_SIZE.y)
			var kind: String = KINDS[rng.randi() % KINDS.size()] if g > 0 else (["bear_wave", "bear_wave", "bear_cheer", "bunny_wave"][rng.randi() % 4])
			# Os pés logo atrás da barreira (a pelúcia tem ~0,83 de fundo; o que dorme é mais comprido)
			var depth := 0.72 if kind == "bear_sleep" else 0.5
			var lat := side * (back + size * depth + rng.randf_range(0.2, 0.6))
			var at := p.frame_at(s + along, lat, 0.0).origin
			along += size * 0.95
			# Virado para a pista, um pouco para quem vem
			var to_road := -p.lefts[i] * side
			var face := (to_road * 0.8 - p.tangents[i] * 0.5)
			face.y = 0.0
			face = face.normalized()
			var xf := Transform3D(_facing(face).scaled(Vector3.ONE * size), at + Vector3.UP * CUSHION)
			_add(chunks, int(s / CHUNK), kind, xf, rng)
			# Monte de nuvem embaixo, alinhado com o bicho e um pouco para fora (não sobe na barreira)
			cushions.append(Transform3D(_facing(face).scaled(Vector3(size * 0.5, size * 0.5, size * 0.42)),
				at - to_road * size * 0.12 + Vector3.UP * (CUSHION + 0.15 - size * 0.4)))
			count += 1
	_commit(root, "Trackside", chunks, meshes, TRACKSIDE_RANGE)
	return [count, cushions]


## Lugar livre para um grupinho em s, do lado `side`: atrás da barreira cabe (a plataforma vai além),
## sem arquibancada, prédio dos boxes, túnel, cruzamento nem pé de arco por perto.
static func _free_spot(track: RaceTrack, s: float, side: int) -> bool:
	var p := track.path
	var i := p.index_at(s)
	if track.in_tunnel(i) or track.open_edge(i, side):
		return false
	if track.layout.has_pit and side == track.layout.pit_side and track.pit_width[i] > 0.0:
		return false
	if TrackProps._stand_clearance(track, s, side) > 0.0:
		return false
	for g: Vector3 in _gardens:
		if int(g.y) == side and absf(fposmod(s - g.x + p.length * 0.5, p.length) - p.length * 0.5) < g.z + 9.0:
			return false
	for c in p.crossings:
		if track.in_span(s, c.x - 70.0, c.x + 70.0) or track.in_span(s, c.y - 70.0, c.y + 70.0):
			return false
	for a: float in HeartArches.RAINBOWS + HeartArches.GARLANDS:
		if absf(fposmod(s - a + p.length * 0.5, p.length) - p.length * 0.5) < 14.0:
			return false
	var back := p.half_width(i, side) + track.barrier[RaceTrack._si(side)][i] + TrackBarriers.CLOUD_THICK
	return track.deck_edge(i, side) - back > 1.2


static func _facing(face: Vector3) -> Basis:
	return Basis(Vector3.UP.cross(face).normalized(), Vector3.UP, face)


## Guarda um bicho no pedaço `chunk`: [transformações, dados (pelo, destaque + fase)].
static func _add(chunks: Dictionary, chunk: int, kind: String, xf: Transform3D, rng: RandomNumberGenerator) -> void:
	var key := "%s#%d" % [kind, chunk]
	if not chunks.has(key):
		chunks[key] = [[] as Array[Transform3D], [] as Array[Color]]
	var c: Array = chunks[key]
	(c[0] as Array[Transform3D]).append(xf)
	# (a cor da instância vai crua para o shader: converte para linear, como a dos nós soltos)
	var fur: Color = (FURS[rng.randi() % FURS.size()] as Color).srgb_to_linear()
	# a = cor de destaque (0 a 4) + 5 × emblema da barriga, mais a fase na fração
	(c[1] as Array[Color]).append(Color(fur.r, fur.g, fur.b, float(rng.randi() % 5 + 5 * (rng.randi() % EMBLEMS)) + rng.randf() * 0.99))


static func _commit(root: Node3D, prefix: String, chunks: Dictionary, meshes: Dictionary, range_end: float) -> void:
	for key: String in chunks:
		var kind := key.get_slice("#", 0)
		var c: Array = chunks[key]
		var xfs: Array[Transform3D] = c[0]
		var data: Array[Color] = c[1]
		var pts := PackedVector3Array()
		for xf in xfs:
			pts.append(xf.origin)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		mm.mesh = meshes[kind]
		mm.instance_count = xfs.size()
		for k in xfs.size():
			mm.set_instance_transform(k, xfs[k])
			mm.set_instance_custom_data(k, data[k])
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "%s_%s_%s" % [prefix, kind, key.get_slice("#", 1)]
		mmi.multimesh = mm
		mmi.set_meta("points", pts)
		mmi.material_override = material(true)
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if range_end > 0.0:
			mmi.visibility_range_end = range_end
			mmi.visibility_range_end_margin = range_end * 0.1
		root.add_child(mmi)
		_set_motion(mmi, kind)


static func _set_motion(node: GeometryInstance3D, kind: String) -> void:
	var motion: Array = MOTION[kind]
	node.set_instance_shader_parameter("pivot", PIVOTS[kind])
	node.set_instance_shader_parameter("mode", motion[0])
	node.set_instance_shader_parameter("amp", motion[1])
	node.set_instance_shader_parameter("freq", motion[2])


## Um bicho solto (nó com as cores nos instance uniforms).
static func single(root: Node3D, meshes: Dictionary, kind: String, xf: Transform3D, fur: Color, accent: Color, phase: float,
		node_name: String, range_end := 0.0, emblem := 0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = meshes[kind]
	mi.material_override = material(false)
	mi.transform = xf
	root.add_child(mi)
	_set_motion(mi, kind)
	mi.set_instance_shader_parameter("fur_color", fur)
	mi.set_instance_shader_parameter("accent_color", accent)
	mi.set_instance_shader_parameter("phase", phase)
	mi.set_instance_shader_parameter("emblem", emblem)
	if range_end > 0.0:
		mi.visibility_range_end = range_end
	return mi


## Os ursões do Arco do Coração: um de cada lado, por fora dos pés do arco, em montes de nuvem e
## virados para o grid — o cor-de-rosa do arco-íris acenando e o lilás do coração comemorando —, mais
## um amarelinho numa nuvem ao lado.
static func _heroes(track: RaceTrack, parent: Node3D, root: Node3D, meshes: Dictionary, cushions: Array[Transform3D]) -> int:
	var arches := parent.get_node_or_null("HeartArches")
	if arches == null or not arches.has_meta("start_feet"):
		return 0
	var feet: Array = arches.get_meta("start_feet")
	var s: float = arches.get_meta("start_s")
	var p := track.path
	var f := p.frame_at(s)
	var back := -Vector3(f.basis.z.x, 0.0, f.basis.z.z).normalized()
	var count := 0
	var spots := PackedVector3Array()
	for k in feet.size():
		var foot: Vector3 = feet[k]
		var out := foot - f.origin
		out.y = 0.0
		out = out.normalized()
		var at := foot + out * (HeartArches.START_TUBE + HERO_SIZE * 0.42) + back * 2.0 + Vector3.UP * 2.6
		# Virado para o grid, um pouco para o meio da pista
		var face := (back * 0.85 - out * 0.5).normalized()
		var kind := "bear_wave" if k == 0 else "bear_cheer"
		var fur := Color(1.0, 0.56, 0.74) if k == 0 else Color(0.68, 0.56, 1.0)
		var mi := single(root, meshes, kind, Transform3D(_facing(face).scaled(Vector3.ONE * HERO_SIZE), at), fur,
			CloudLook.HOT_PINK, k * 1.3, "Hero%d" % k, 0.0, 0 if k == 0 else 1)
		mi.set_instance_shader_parameter("freq", 2.2)
		cushions.append(Transform3D(_facing(face).scaled(Vector3(HERO_SIZE * 0.55, HERO_SIZE * 0.5, HERO_SIZE * 0.5)), at + Vector3.DOWN * HERO_SIZE * 0.4))
		spots.append(at)
		count += 1
		if k == 1:
			var small := at + out * HERO_SIZE * 0.85 - back * 3.0 + Vector3.UP * 3.0
			single(root, meshes, "bear_hug", Transform3D(_facing(face).scaled(Vector3.ONE * 4.2), small), Color(1.0, 0.86, 0.4),
				CloudLook.HOT_PINK, 2.0, "HeroSmall", 0.0, 4)
			cushions.append(Transform3D(_facing(face).scaled(Vector3(2.4, 2.2, 2.2)), small + Vector3.DOWN * 1.75))
			count += 1
	root.set_meta("heroes", spots)
	return count


## O Ursinho gigante da Curva do Ursinho (sentado na ilha, acenando para a pista).
static func _giant(track: RaceTrack, root: Node3D, meshes: Dictionary) -> int:
	var lm := CloudIslands.landmark(track, "bear_corner")
	var pos: Vector3 = lm.pos
	pos.y = CloudIslands.top_y(lm.pos, lm.radius, 0.0) - 0.3
	var target := track.path.position_at(420.0)
	var face := target - pos
	face.y = 0.0
	var xf := Transform3D(_facing(face.normalized()).scaled(Vector3.ONE * GIANT_SIZE), pos)
	var mi := single(root, meshes, "bear_wave", xf, Color(1.0, 0.6, 0.76), Color(0.6, 0.42, 1.0), 0.0, "GiantBear", 0.0, 0)
	mi.set_instance_shader_parameter("freq", 1.6)
	mi.set_meta("at", pos)
	return 1


## Piquenique na Ilha dos Ursinhos: toalha xadrez, o bolo no meio e a turma em roda.
static func _picnic(track: RaceTrack, root: Node3D, meshes: Dictionary, rng: RandomNumberGenerator) -> int:
	var lm := CloudIslands.landmark(track, "bears")
	var r: float = lm.radius
	var center: Vector3 = lm.pos
	center.y = CloudIslands.top_y(lm.pos, r, 0.0)
	var mb := MeshBuilder.new()
	var blanket := r * 0.42
	var cells := 8
	var cell := blanket * 2.0 / cells
	for x in cells:
		for z in cells:
			var col := Color(1.0, 0.45, 0.62) if (x + z) % 2 == 0 else Color.WHITE
			var c := center + Vector3(-blanket + (x + 0.5) * cell, 0.06, -blanket + (z + 0.5) * cell)
			mb.quad(c + Vector3(-cell, 0, -cell) * 0.5, c + Vector3(cell, 0, -cell) * 0.5, c + Vector3(cell, 0, cell) * 0.5,
				c + Vector3(-cell, 0, cell) * 0.5, col, Vector3.UP)
	CandyDecor.cupcake_house(mb, Transform3D(Basis(), center), 3.2, CloudLook.LILAC, CloudLook.PINK, rng)
	CloudLook.add_mesh(root, "Picnic", mb.commit(null, CandyDecor.material()))
	var n := 7
	var to_track := track.path.position_at(track.path.project(center, true, false).x) - center
	to_track.y = 0.0
	var count := 0
	for k in n:
		var a := TAU * k / n + 0.3
		var at := center + Vector3(cos(a), 0.0, sin(a)) * blanket * 0.85
		var face := (center - at).normalized()
		var kind: String = KINDS[k % KINDS.size()]
		# Um de costas para a roda, acenando para a pista
		if k == 0:
			face = to_track.normalized()
			kind = "bear_wave"
		var size := rng.randf_range(5.5, 7.5)
		var fur: Color = FURS[k % FURS.size()]
		single(root, meshes, kind, Transform3D(_facing(face).scaled(Vector3.ONE * size), at + Vector3.UP * 0.05), fur,
			CloudLook.pick(rng, [CloudLook.HOT_PINK, CloudLook.LILAC, CloudLook.BABY_BLUE]), rng.randf() * TAU, "Picnic%d" % k, 2500.0, k % EMBLEMS)
		count += 1
	return count


## Um ou dois bichos nas ilhotas maiores, sentados numa almofada perto da beirada.
static func _islands(parent: Node3D, root: Node3D, meshes: Dictionary, rng: RandomNumberGenerator, cushions: Array[Transform3D]) -> int:
	var islands := parent.get_node_or_null("CloudIslands")
	if islands == null:
		return 0
	var pts: Array = islands.get_meta("points", [])
	var radii: Array = islands.get_meta("radii", [])
	var chunks := {}
	var count := 0
	for k in pts.size():
		var r: float = radii[k]
		if r < 16.0 or r > 40.0 or rng.randf() < 0.45:
			continue
		var pos: Vector3 = pts[k]
		for g in rng.randi_range(1, 2):
			var a := rng.randf() * TAU
			var at := pos + Vector3(cos(a), 0.0, sin(a)) * r * 0.6
			at.y = CloudIslands.top_y(pos, r, 0.6) + 0.2
			var size := rng.randf_range(3.0, 4.6)
			var face := Vector3(cos(a), 0.0, sin(a))
			_add(chunks, k, KINDS[rng.randi() % KINDS.size()], Transform3D(_facing(face).scaled(Vector3.ONE * size), at), rng)
			cushions.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(size * 0.75, size * 0.3, size * 0.65)), at + Vector3.DOWN * 0.3))
			count += 1
	_commit(root, "Islands", chunks, meshes, 1600.0)
	return count
