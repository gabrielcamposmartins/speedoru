class_name TrackPines
extends RefCounted
## Pinheiros de preenchimento (modelo Tree_Pine_Light, de edit-assets-workspace/tree/tree_pine):
## uma faixa densa logo atrás das cercas e mais fileiras atrás dela, para fechar a vista do
## horizonte e encher os arredores da pista. Cor do ambiente (shaders/track/pine_fill.gdshader).
## Níveis de detalhe (LODS), por bloco de CHUNK m, pela distância da câmera ao meio do bloco:
##  * bem perto: o modelo de agulhas inteiro (~46 mil triângulos: 17 mil agulhas de 1,4 cm de largura);
##  * depois, três níveis do mesmo modelo com menos agulhas, mais largas e compridas (a copa continua
##    cheia e com a mesma silhueta; a agulha fina já era menor que um pixel) e o tronco simplificado
##    (~23 mil, ~10 mil e ~3 mil triângulos);
##  * além de LOD_DISTANCE: uma versão estilizada com a mesma silhueta (~130 triângulos), na mesma
##    cor, em blocos maiores (FAR_CHUNK; os níveis de perto só aparecem com ela escondida:
##    visibility_parent).
## Antes o modelo inteiro valia até 400 m: eram centenas de pinheiros de 46 mil triângulos na tela,
## 6–8 ms de GPU por quadro em Monza e Suzuka (mais da metade do quadro; tests/perf_probe.gd).
## Sombra: calculada com a versão estilizada (só sombra, mesma silhueta) até LOD_DISTANCE — o modelo
## de agulhas desenhado de novo nas cascatas de sombra custava ~7 ms de GPU por quadro (Suzuka).

const MODEL := "res://assets/track/trees/tree_pine_light.glb"
const CHUNK := 64.0
## Blocos da versão distante e da sombra: 3 × 3 blocos de perto.
const FAR_CHUNK := CHUNK * 3.0
const LOD_DISTANCE := 400.0
## Níveis de perto: [até que distância (m; 0 = sem fim), fração das agulhas que fica, quanto alarga,
## quanto alonga, nível do tronco no LOD automático do modelo (-1 = inteiro)]. O meio do bloco fica
## a até 45 m de um pinheiro dele, então um pinheiro bem perto da câmera pode já estar no 2º nível
## (metade das agulhas, com 1,8× a largura: de 2–4 cm para 3–6 cm, ainda agulhas); o 3º nível só
## aparece a mais de 40 m e o 4º a mais de 100 m.
const LODS := [[45.0, 1.0, 1.0, 1.0, -1], [85.0, 0.5, 1.8, 1.1, 0], [150.0, 0.25, 3.0, 1.25, 1], [0.0, 0.08, 7.0, 1.6, 2]]

## Fileiras: [afastamento mínimo e máximo depois da cerca/arquibancada (m), espaçamento ao longo
## da pista (m), chance de existir].
const ROWS := [[1.0, 3.5, 7.0, 0.85], [7.0, 14.0, 9.0, 0.8], [16.0, 30.0, 11.0, 0.7], [32.0, 60.0, 14.0, 0.6]]

static var _far_mesh: ArrayMesh
static var _leaf_material: ShaderMaterial
## Malhas dos níveis de perto (LODS), montadas uma vez.
static var _lod_meshes: Array[ArrayMesh] = []


static func build(track: RaceTrack, terrain: TrackTerrain, parent: Node3D) -> void:
	var source := _load_model()
	if source == null:
		return
	var p := track.path
	var lay := track.layout
	var rng := RandomNumberGenerator.new()
	rng.seed = track.tree_seed + 5150
	var chunks := {}
	var leaf_positions: Array[Vector2] = []
	if track.leaves:
		for c in track.leaves.tree_positions:
			leaf_positions.append(Vector2(c.x, c.z))
	for r in ROWS.size():
		var row: Array = ROWS[r]
		var spacing: float = row[2]
		var step := maxi(int(spacing / p.spacing), 1)
		for side in [1, -1]:
			for i in range(0, p.size(), step):
				if rng.randf() > float(row[3]):
					continue
				if lay.has_pit and side == lay.pit_side and track.pit_width[i] > 0.0:
					continue
				var j := p.index_at(p.s_at(i) + rng.randf_range(-0.4, 0.4) * spacing)
				var d := track.outer_distance(j, side) + TrackProps._stand_clearance(track, p.s_at(j), side)
				d += rng.randf_range(float(row[0]), float(row[1]))
				var pos := track.edge_point(j, side, d)
				if not _free_spot(track, pos, leaf_positions):
					continue
				if terrain.slope_at(pos.x, pos.z) > 0.35:
					continue
				pos.y = terrain.height_at(pos.x, pos.z) - 0.05
				var scale := rng.randf_range(1.2, 2.0) * (1.0 + 0.25 * r)
				var basis := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(scale, scale * rng.randf_range(0.9, 1.15), scale))
				var key := Vector2i(floori(pos.x / CHUNK), floori(pos.z / CHUNK))
				if not chunks.has(key):
					chunks[key] = [[] as Array[Transform3D], [] as Array[Color]]
				chunks[key][0].append(Transform3D(basis, pos))
				chunks[key][1].append(Color(rng.randf(), rng.randf(), rng.randf(), TrackTerrain.dark_zone(pos.x, pos.z) * 0.6))

	var root := Node3D.new()
	root.name = "Pines"
	parent.add_child(root)
	if _leaf_material == null:
		_leaf_material = ShaderMaterial.new()
		_leaf_material.shader = load("res://shaders/track/pine_fill.gdshader")
	var meshes := _near_meshes(source, _leaf_material)
	var far := _far()
	# Blocos grandes: versão distante e a sombra dos de perto (versão estilizada, só sombra)
	var far_chunks := {}
	for key: Vector2i in chunks:
		var fkey := Vector2i(floori(float(key.x) / 3.0), floori(float(key.y) / 3.0))
		if not far_chunks.has(fkey):
			far_chunks[fkey] = [[] as Array[Transform3D], [] as Array[Color]]
		far_chunks[fkey][0].append_array(chunks[key][0])
		far_chunks[fkey][1].append_array(chunks[key][1])
	for fkey: Vector2i in far_chunks:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		mm.mesh = far
		mm.instance_count = (far_chunks[fkey][0] as Array).size()
		mm.buffer = Grandstands.pack_buffer(far_chunks[fkey][0], far_chunks[fkey][1])
		for kind: String in ["far", "shadow"]:
			var mmi := MultiMeshInstance3D.new()
			mmi.name = "Pines_%d_%d_%s" % [fkey.x, fkey.y, kind]
			mmi.multimesh = mm
			mmi.material_override = _leaf_material
			if kind == "far":
				mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				mmi.visibility_range_begin = LOD_DISTANCE
				mmi.visibility_range_begin_margin = 15.0
			else:
				mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
				mmi.visibility_range_end = LOD_DISTANCE
				mmi.visibility_range_end_margin = 15.0
			root.add_child(mmi)
	# Blocos pequenos: os níveis de perto, só enquanto a versão distante do bloco grande está escondida
	var count := 0
	for key: Vector2i in chunks:
		var transforms: Array[Transform3D] = chunks[key][0]
		var buffer := Grandstands.pack_buffer(transforms, chunks[key][1])
		count += transforms.size()
		var fkey := Vector2i(floori(float(key.x) / 3.0), floori(float(key.y) / 3.0))
		var begin := 0.0
		for lod in LODS.size():
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.use_custom_data = true
			mm.mesh = meshes[lod]
			mm.instance_count = transforms.size()
			mm.buffer = buffer
			var mmi := MultiMeshInstance3D.new()
			mmi.name = "Pines_%d_%d_lod%d" % [key.x, key.y, lod]
			mmi.multimesh = mm
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mmi.visibility_range_begin = begin
			mmi.visibility_range_begin_margin = 6.0 if begin > 0.0 else 0.0
			mmi.visibility_range_end = float(LODS[lod][0])
			mmi.visibility_range_end_margin = 6.0 if float(LODS[lod][0]) > 0.0 else 0.0
			mmi.visibility_parent = NodePath("../Pines_%d_%d_far" % [fkey.x, fkey.y])
			root.add_child(mmi)
			begin = float(LODS[lod][0])
	root.set_meta("count", count)


## Ponto livre: longe de qualquer trecho da pista (curvas fechadas), fora de prédios e
## arquibancadas e sem encostar nas árvores folhosas.
static func _free_spot(track: RaceTrack, pos: Vector3, leaf_positions: Array[Vector2]) -> bool:
	var p := track.path
	var pr := p.project(pos, false)
	if pr.x >= 0.0:
		var k := p.index_at(pr.x)
		var side := 1 if pr.y > 0.0 else -1
		if absf(pr.y) < p.half_width(k, side) + track.outer_distance(k, side):
			return false
	var p2 := Vector2(pos.x, pos.z)
	for poly in track.footprints:
		if Geometry2D.is_point_in_polygon(p2, poly):
			return false
	for lp in leaf_positions:
		if lp.distance_squared_to(p2) < 9.0:
			return false
	return true


static func _load_model() -> ArrayMesh:
	if not ResourceLoader.exists(MODEL):
		push_warning("TrackPines: modelo %s não encontrado." % MODEL)
		return null
	var scene := (load(MODEL) as PackedScene).instantiate()
	var mi := scene.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
	var mesh := mi.mesh as ArrayMesh
	scene.free()
	return mesh


## Malhas dos níveis de perto (LODS): tronco com o material original (toon) e agulhas com o shader
## do ambiente. O 1º nível é o modelo; os outros, o modelo com menos agulhas e o tronco simplificado.
static func _near_meshes(source: ArrayMesh, leaf_mat: Material) -> Array[ArrayMesh]:
	if _lod_meshes.size() == LODS.size():
		return _lod_meshes
	_lod_meshes.clear()
	var full := source.duplicate() as ArrayMesh
	var trunk_mat: Material
	var trunk_surface := -1
	var leaf_surface := -1
	for s in full.get_surface_count():
		var mat := full.surface_get_material(s)
		if mat and mat.resource_name == "Pine_Leaf":
			full.surface_set_material(s, leaf_mat)
			leaf_surface = s
		elif mat is StandardMaterial3D:
			var trunk := (mat as StandardMaterial3D).duplicate() as StandardMaterial3D
			trunk.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
			trunk.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
			trunk.roughness = 0.0  # sem contorno anime
			full.surface_set_material(s, trunk)
			trunk_mat = trunk
			trunk_surface = s
	_lod_meshes.append(full)
	for lod in range(1, LODS.size()):
		var level: Array = LODS[lod]
		if leaf_surface < 0:
			_lod_meshes.append(full)
			continue
		var mesh := ArrayMesh.new()
		if trunk_surface >= 0:
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, _trunk_lod(source, trunk_surface, int(level[4])))
			mesh.surface_set_material(mesh.get_surface_count() - 1, trunk_mat)
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,
			_thin_leaves(source.surface_get_arrays(leaf_surface), float(level[1]), float(level[2]), float(level[3])))
		mesh.surface_set_material(mesh.get_surface_count() - 1, leaf_mat)
		_lod_meshes.append(mesh)
	return _lod_meshes


## Tronco simplificado: os vértices do modelo com os índices do nível `lod` do LOD automático da
## importação (0 = o primeiro nível simplificado). Sem esse nível, o tronco inteiro.
static func _trunk_lod(source: ArrayMesh, surface: int, lod: int) -> Array:
	var arrays := source.surface_get_arrays(surface)
	var lods: Array = RenderingServer.mesh_get_surface(source.get_rid(), surface).get("lods", [])
	if lod < 0 or lods.is_empty():
		return arrays
	var bytes: PackedByteArray = lods[mini(lod, lods.size() - 1)]["index_data"]
	var index := PackedInt32Array()
	if (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() > 65535:
		index = bytes.to_int32_array()
	else:
		index.resize(bytes.size() / 2)
		for i in index.size():
			index[i] = bytes.decode_u16(i * 2)
	arrays[Mesh.ARRAY_INDEX] = index
	return arrays


## Agulhas para longe: fica uma fração `keep` das agulhas (cada uma são 4 vértices seguidos e 6
## índices seguidos no modelo), `widen` vezes mais largas e `lengthen` vezes mais compridas, para a
## copa continuar cheia. O sorteio é o mesmo em todos os níveis: as do nível mais ralo estão no outro.
static func _thin_leaves(arrays: Array, keep: float, widen: float, lengthen: float) -> Array:
	var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var total: int = (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
	var rng := RandomNumberGenerator.new()
	rng.seed = 7717
	var kept := PackedInt32Array()
	for q in index.size() / 6:
		if rng.randf() < keep:
			kept.append(q)
	var out := []
	out.resize(Mesh.ARRAY_MAX)
	var new_index := PackedInt32Array()
	new_index.resize(kept.size() * 6)
	var first := PackedInt32Array()
	first.resize(kept.size())
	for k in kept.size():
		var t := kept[k] * 6
		var lo := index[t]
		for e in range(1, 6):
			lo = mini(lo, index[t + e])
		first[k] = lo
		for e in 6:
			new_index[k * 6 + e] = index[t + e] - lo + k * 4
	out[Mesh.ARRAY_INDEX] = new_index
	for kind in Mesh.ARRAY_MAX:
		var src: Variant = arrays[kind]
		if src == null or kind == Mesh.ARRAY_INDEX:
			continue
		if src is PackedVector3Array:
			var v3 := PackedVector3Array()
			v3.resize(kept.size() * 4)
			for k in kept.size():
				for e in 4:
					v3[k * 4 + e] = src[first[k] + e]
			out[kind] = v3
		elif src is PackedVector2Array:
			var v2 := PackedVector2Array()
			v2.resize(kept.size() * 4)
			for k in kept.size():
				for e in 4:
					v2[k * 4 + e] = src[first[k] + e]
			out[kind] = v2
		elif src is PackedColorArray:
			var col := PackedColorArray()
			col.resize(kept.size() * 4)
			for k in kept.size():
				for e in 4:
					col[k * 4 + e] = src[first[k] + e]
			out[kind] = col
		elif src is PackedFloat32Array:
			# tangentes: 4 números por vértice
			var per: int = (src as PackedFloat32Array).size() / total
			var fl := PackedFloat32Array()
			fl.resize(kept.size() * 4 * per)
			for k in kept.size():
				for e in 4 * per:
					fl[k * 4 * per + e] = src[first[k] * per + e]
			out[kind] = fl
	# Alarga e alonga cada agulha em volta do meio dela: os dois vértices mais próximos um do outro
	# são uma ponta; os outros dois, a outra
	var v: PackedVector3Array = out[Mesh.ARRAY_VERTEX]
	for k in kept.size():
		var o := k * 4
		var mate := 1
		for e: int in [2, 3]:
			if v[o].distance_squared_to(v[o + e]) < v[o].distance_squared_to(v[o + mate]):
				mate = e
		var a: Array[int] = [o, o + mate]
		var b: Array[int] = []
		for e: int in [1, 2, 3]:
			if e != mate:
				b.append(o + e)
		var mid_a := (v[a[0]] + v[a[1]]) * 0.5
		var mid_b := (v[b[0]] + v[b[1]]) * 0.5
		var center := (mid_a + mid_b) * 0.5
		for i: int in a:
			v[i] = center + (mid_a - center) * lengthen + (v[i] - mid_a) * widen
		for i: int in b:
			v[i] = center + (mid_b - center) * lengthen + (v[i] - mid_b) * widen
	out[Mesh.ARRAY_VERTEX] = v
	return out


## Versão distante: tronco + 7 camadas de "saias" irregulares, mesma silhueta larga embaixo.
## COLOR.g guarda a variação claro/escuro (mesma escala do modelo) para o shader.
static func _far() -> ArrayMesh:
	if _far_mesh:
		return _far_mesh
	var mb := MeshBuilder.new()
	mb.cylinder(Transform3D(), 0.14, 0.05, 4.8, Color(0.0, 0.02, 0.0), 5, false)
	var rng := RandomNumberGenerator.new()
	rng.seed = 31
	for k in 7:
		var y := 0.7 + k * 0.62
		var radius := lerpf(2.05, 0.35, float(k) / 6.0)
		var sides := 9
		for n in sides:
			var a0 := TAU * n / sides + k * 0.4
			var a1 := TAU * (n + 1) / sides + k * 0.4
			var r0 := radius * rng.randf_range(0.8, 1.1)
			var r1 := radius * rng.randf_range(0.8, 1.1)
			var top := Vector3(0, y + 0.75, 0)
			var p0 := Vector3(cos(a0) * r0, y - 0.15 * r0, sin(a0) * r0)
			var p1 := Vector3(cos(a1) * r1, y - 0.15 * r1, sin(a1) * r1)
			var shade := Color(0, 0.0235 * rng.randf_range(0.55, 1.0), 0)
			var nrm := (((p0 + p1) * 0.5 - top).normalized() + Vector3.UP * 0.8).normalized()
			mb.tri_smooth(top, p0, p1, Vector3.UP, nrm, nrm, shade)
	_far_mesh = mb.commit()
	return _far_mesh
