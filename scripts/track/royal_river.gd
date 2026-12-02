class_name RoyalRiver
extends RefCounted
## Rio do Circuito Vale Real: a água (rio, poço da cachoeira e lago, uma malha só no nível da água; a
## calha é do terreno, RoyalWorld.shape_terrain), o paredão de rocha com a Cascata caindo no poço
## (lâminas d'água, névoa e espuma) e a Ponte da Cascata — ponte de pedra em três arcos com
## quebra-mares nos pilares, torreões nos quatro cantos, estandartes pendurados e tochas. O parapeito
## é a barreira da pista (muro com ameias); aqui vão o tabuleiro entre o asfalto e o parapeito (com
## colisão: embaixo dele o terreno está cavado) e o corpo da ponte.

## Malha da água: lado da célula (m).
const WATER_CELL := 4.0
## Ponte: encontros nas pontas, pilares e arcos (m ao longo da pista).
const ABUTMENT := 6.0
const PIER := 4.0
const ARCHES := 3
## Espessura mínima do tabuleiro no fecho do arco e altura da nascente sobre a água.
const CROWN := 1.3
const SPRING := 0.9
## Até onde a ponte desce abaixo da água (os pilares entram no leito).
const FOOT := 3.4
## Lateral do corpo da ponte além da face do parapeito.
const BODY_OUT := 0.95
const ROCK_A := Color(0.52, 0.47, 0.43)
const ROCK_B := Color(0.4, 0.37, 0.36)
const MOSS := Color(0.36, 0.52, 0.27)
const PAVING := Color(0.5, 0.49, 0.48)


static func build(track: RaceTrack, terrain: TrackTerrain, parent: Node3D) -> void:
	var world := RoyalWorld.of(track)
	if world == null:
		return
	var root := Node3D.new()
	root.name = "River"
	parent.add_child(root)
	_bridge(track, world, root)
	_footprints(track, world)
	if RaceTrack.server_mode:
		return
	_water(track, world, root)
	_cascade(world, terrain, root)


## Áreas sem árvores, arbustos e pinheiros: o rio, o lago e o poço com a margem.
static func _footprints(track: RaceTrack, world: RoyalWorld) -> void:
	var left := PackedVector2Array()
	var right := PackedVector2Array()
	var reach := world.river_half + 9.0
	for k in world.river.size():
		var a := world.river[maxi(k - 1, 0)]
		var b := world.river[mini(k + 1, world.river.size() - 1)]
		var n := (b - a).normalized().orthogonal()
		left.append(world.river[k] + n * reach)
		right.append(world.river[k] - n * reach)
	right.reverse()
	left.append_array(right)
	track.add_wide_footprint(left)
	var lake := PackedVector2Array()
	var pool := PackedVector2Array()
	for k in 32:
		var th := TAU * k / 32.0
		lake.append(world.lake_point(th, 1.0) + (world.lake_point(th, 1.0) - world.lake_center).normalized() * 10.0)
		pool.append(world.pool_center + Vector2(cos(th), sin(th)) * (world.pool_radius + 16.0))
	track.add_wide_footprint(lake)
	track.add_wide_footprint(pool)


# ---------------------------------------------------------------------------
# Água
# ---------------------------------------------------------------------------
## Uma malha só para o rio, o poço e o lago: grade de WATER_CELL m no nível da água, só nas células
## com água (passa um pouco da margem, por baixo do barranco). Cor do vértice: R = 0 na margem .. 1 no
## fundo, G = corrente (1 no rio, 0 no lago); UV.x = metros ao longo do rio.
static func _water(track: RaceTrack, world: RoyalWorld, root: Node3D) -> void:
	var rect := Rect2(world.pool_center, Vector2.ZERO)
	for pt in world.river:
		rect = rect.expand(pt)
	var reach := maxf(world.lake_rx, world.lake_rz) * 1.2
	rect = rect.expand(world.lake_center - Vector2(reach, reach)).expand(world.lake_center + Vector2(reach, reach))
	rect = rect.grow(world.pool_radius + 8.0)
	var nx := ceili(rect.size.x / WATER_CELL) + 1
	var nz := ceili(rect.size.y / WATER_CELL) + 1
	# Comprimento acumulado do rio (para a corrente)
	var along := PackedFloat32Array([0.0])
	for k in range(1, world.river.size()):
		along.append(along[k - 1] + world.river[k].distance_to(world.river[k - 1]))
	var sd := PackedFloat32Array()
	sd.resize(nx * nz)
	var verts := PackedVector3Array()
	var colors := PackedColorArray()
	var uvs := PackedVector2Array()
	var normals := PackedVector3Array()
	for z in nz:
		for x in nx:
			var p := rect.position + Vector2(x, z) * WATER_CELL
			var d := world.water_sd(p.x, p.y)
			sd[z * nx + x] = d
			var river_d := world.river_sd(p.x, p.y)
			var lake_d := world.lake_sd(p.x, p.y)
			var flow := clampf((4.0 - river_d) / 8.0, 0.0, 1.0) * (1.0 - clampf(-lake_d / 14.0, 0.0, 1.0))
			# Projeção no rio: distância ao longo dele
			var best := INF
			var u := 0.0
			for k in world.river.size() - 1:
				var a := world.river[k]
				var ab := world.river[k + 1] - a
				var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 1e-9), 0.0, 1.0)
				var dd := p.distance_squared_to(a + ab * t)
				if dd < best:
					best = dd
					u = lerpf(along[k], along[k + 1], t)
			verts.append(Vector3(p.x, world.water_level, p.y))
			colors.append(Color(clampf(-d / 7.0, 0.0, 1.0), flow, 0.0))
			uvs.append(Vector2(u, sqrt(best)))
			normals.append(Vector3.UP)
	var indices := PackedInt32Array()
	for z in nz - 1:
		for x in nx - 1:
			var i := z * nx + x
			if minf(minf(sd[i], sd[i + 1]), minf(sd[i + nx], sd[i + nx + 1])) > 2.5:
				continue
			indices.append_array([i, i + 1, i + nx, i + 1, i + nx + 1, i + nx])
	if indices.is_empty():
		return
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, RoyalLook.water())
	var mi := MeshInstance3D.new()
	mi.name = "Water"
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)
	# A grama 3D não nasce na água (RaceTrack._build_grass inclui estas malhas na máscara)
	track.grass_blockers.append(mi)


# ---------------------------------------------------------------------------
# Cascata: paredão de rocha em ferradura atrás do poço, lâminas d'água, névoa e espuma
# ---------------------------------------------------------------------------
static func _cascade(world: RoyalWorld, terrain: TrackTerrain, root: Node3D) -> void:
	var rock := MeshBuilder.new()
	var cap := MeshBuilder.new()
	var center := Vector3(world.pool_center.x, world.water_level, world.pool_center.y)
	var up := Vector3(world.upstream.x, 0.0, world.upstream.y)
	var side := up.cross(Vector3.UP)
	var cols := 34
	var rows := 9
	var spread := deg_to_rad(112.0)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4177
	var base_r := world.pool_radius + 1.5
	var grid: Array = []
	var tops := PackedFloat32Array()
	for c in cols + 1:
		var a := lerpf(-spread, spread, float(c) / cols)
		var dir := up * cos(a) + side * sin(a)
		# Altura do paredão: a do terreno logo atrás dele (o platô no meio, o barranco nas pontas)
		var top := world.water_level + 3.0
		for r: float in [8.0, 12.0, 16.0, 22.0]:
			var q := center + dir * (base_r + r)
			top = maxf(top, terrain.height_at(q.x, q.z) + 0.8)
		tops.append(top)
		var col: Array[Vector3] = []
		for r in rows + 1:
			var t := float(r) / rows
			var y := lerpf(world.water_level - 2.6, top, t)
			# Recua com a altura, em degraus irregulares, com bojos
			var back := 4.2 * t + 1.4 * floorf(t * 3.0) / 3.0
			var bulge := rng.randf_range(-1.1, 1.3) if r > 0 and r < rows else 0.0
			col.append(center + dir * (base_r + back + bulge) + Vector3.UP * (y - center.y))
		grid.append(col)
	for c in cols:
		var a := lerpf(-spread, spread, (c + 0.5) / cols)
		var out := -(up * cos(a) + side * sin(a))
		for r in rows:
			var p00: Vector3 = grid[c][r]
			var p10: Vector3 = grid[c + 1][r]
			var p11: Vector3 = grid[c + 1][r + 1]
			var p01: Vector3 = grid[c][r + 1]
			var tone := ROCK_A.lerp(ROCK_B, rng.randf()) * (0.86 + 0.2 * float(r % 3) / 2.0)
			# Faces deitadas (os degraus) com musgo
			var n := (p10 - p00).cross(p01 - p00).normalized()
			if absf(n.y) > 0.55 and rng.randf() < 0.7:
				tone = MOSS.darkened(rng.randf_range(0.0, 0.2))
			rock.tri(p00, p10, p11, tone, out)
			rock.tri(p00, p11, p01, tone.darkened(0.04), out)
		# Topo: do alto do paredão até o terreno atrás dele (grama, com o shader do terreno)
		var d0 := (grid[c][rows] as Vector3 - center)
		var d1 := (grid[c + 1][rows] as Vector3 - center)
		var o0 := center + Vector3(d0.x, 0.0, d0.z).normalized() * (base_r + 24.0)
		var o1 := center + Vector3(d1.x, 0.0, d1.z).normalized() * (base_r + 24.0)
		o0.y = terrain.height_at(o0.x, o0.z) - 0.25
		o1.y = terrain.height_at(o1.x, o1.z) - 0.25
		cap.quad(grid[c][rows], grid[c + 1][rows], o1, o0, Color.WHITE, Vector3.UP)
	var mi := MeshInstance3D.new()
	mi.name = "Cliff"
	mi.mesh = rock.commit(null, TrackMaterials.rock())
	root.add_child(mi)
	var top_mi := MeshInstance3D.new()
	top_mi.name = "CliffTop"
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/track/terrain.gdshader")
	mat.set_shader_parameter("use_heightmap", false)
	mat.set_shader_parameter("base_height", world.water_level)
	mat.set_shader_parameter("normal_tex", TrackMaterials.normal_texture("grass"))
	mat.set_shader_parameter("normal_strength", 0.9)
	top_mi.mesh = cap.commit(null, mat)
	root.add_child(top_mi)

	# Lâminas d'água: a principal no meio e duas menores de lado, caindo em arco para dentro do poço
	var falls := MeshBuilder.new()
	var mist := MeshBuilder.new()
	var foam := MeshBuilder.new()
	for f: Array in [[0.0, 11.0, 1.0], [-0.52, 4.2, 0.72], [0.58, 3.4, 0.62]]:
		var a: float = f[0]
		var width: float = f[1]
		var dir := up * cos(a) + side * sin(a)
		var across := dir.cross(Vector3.UP)
		var c := clampi(int(round((a + spread) / (2.0 * spread) * cols)), 0, cols)
		var top := lerpf(world.water_level, tops[c], f[2]) - 0.4
		var lip_r := base_r + 4.2 * ((top - world.water_level + 2.6) / maxf(tops[c] - world.water_level + 2.6, 1.0)) + 1.6
		var foot_r := world.pool_radius - 4.5
		var steps := 7
		var strips := 5
		for k in steps:
			var t0 := float(k) / steps
			var t1 := float(k + 1) / steps
			for q in strips:
				var x0 := (float(q) / strips - 0.5) * width
				var x1 := (float(q + 1) / strips - 0.5) * width
				# Trajetória: sai reta da borda e cai (a distância encurta com o quadrado de t)
				var p := func(t: float, x: float) -> Vector3:
					var r := lerpf(lip_r, foot_r, 1.0 - (1.0 - t) * (1.0 - t))
					return center + dir * r + across * x + Vector3.UP * lerpf(top - world.water_level, 0.1, t * t * 0.4 + t * 0.6)
				var edge := 1.0 - absf((q + 0.5) / strips - 0.5) * 1.5
				falls.quad(p.call(t0, x0), p.call(t0, x1), p.call(t1, x1), p.call(t1, x0), Color(clampf(edge, 0.0, 1.0), 0, 0), -dir,
					Vector2(x0, t0), Vector2(x1, t0), Vector2(x1, t1), Vector2(x0, t1))
		# Névoa e espuma no pé
		var foot := center + dir * foot_r
		var mw := width * 1.5 + 4.0
		var mh := 4.0 + width * 0.45
		mist.quad(foot - across * mw * 0.5, foot + across * mw * 0.5, foot + across * mw * 0.5 + Vector3.UP * mh,
			foot - across * mw * 0.5 + Vector3.UP * mh, Color(1, 1, 1, 0.85), -dir,
			Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1))
		var fr := width * 0.8 + 3.0
		var fc := foot - dir * 1.5 + Vector3.UP * 0.06
		foam.quad(fc - across * fr - dir * fr, fc + across * fr - dir * fr, fc + across * fr + dir * fr, fc - across * fr + dir * fr,
			Color.WHITE, Vector3.UP, Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1))
	var fall_mi := MeshInstance3D.new()
	fall_mi.name = "Falls"
	var mesh := falls.commit(null, RoyalLook.fall(3))
	mist.commit(mesh, RoyalLook.fall(4))
	foam.commit(mesh, RoyalLook.fall(1))
	fall_mi.mesh = mesh
	fall_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(fall_mi)


# ---------------------------------------------------------------------------
# Ponte da Cascata
# ---------------------------------------------------------------------------
## Altura (y) do intradorso do arco a u metros do começo da ponte (comprimento `length`), com o
## tabuleiro em deck_y; -INF nos encontros e pilares (maciços).
static func soffit(u: float, length: float, deck_y: float, water: float) -> float:
	var arch := (length - 2.0 * ABUTMENT - (ARCHES - 1) * PIER) / ARCHES
	var x := u - ABUTMENT
	if x <= 0.0 or u >= length - ABUTMENT:
		return -INF
	var cell := arch + PIER
	var r := x - floorf(x / cell) * cell
	if r >= arch:
		return -INF
	var t := (r - arch * 0.5) / (arch * 0.5)
	var spring := water + SPRING
	return spring + (deck_y - CROWN - spring) * sqrt(maxf(1.0 - t * t, 0.0))


static func _bridge(track: RaceTrack, world: RoyalWorld, root: Node3D) -> void:
	var p := track.path
	var span := world.span("bridge")
	var length := span.y - span.x
	var arch := (length - 2.0 * ABUTMENT - (ARCHES - 1) * PIER) / ARCHES
	var water := world.water_level
	var bed := water - FOOT
	var kit := RoyalLook.Kit.new()
	var mb := kit.stone
	# Tabuleiro: do asfalto até a face do parapeito, dos dois lados (com colisão), também nas chegadas
	var deck := MeshBuilder.new()
	for i in track.span_indices(span.x - 14.0, span.y + 14.0):
		var j := p.wrap_index(i + 1)
		for side: int in [1, -1]:
			var k := RaceTrack._si(side)
			var hw_i := p.half_width(i, side)
			var hw_j := p.half_width(j, side)
			TrackRoad._strip(deck, p, i, j, side * hw_i, side * hw_j, side * (hw_i + track.barrier[k][i] + 0.3),
				side * (hw_j + track.barrier[k][j] + 0.3), TrackRoad.ROAD_Y - 0.004, PAVING)
	TrackRoad._add_surface(root, "BridgeDeck", deck, TrackMaterials.structure(), TrackSurface.Type.RUNOFF)

	# Corpo: cortes ao longo da ponte (nas divisas entre encontro, arco e pilar, e a cada ~0,6 m)
	var cuts := PackedFloat32Array([0.0, ABUTMENT])
	for a in ARCHES:
		var u0 := ABUTMENT + a * (arch + PIER)
		var n := int(ceil(arch / 0.6))
		for k in range(1, n + 1):
			cuts.append(u0 + arch * k / n)
		if a < ARCHES - 1:
			cuts.append(u0 + arch + PIER)
	cuts.append(length)
	var i0 := p.index_at(span.x + length * 0.5)
	var out_l := p.half_width(i0, 1) + track.barrier[0][i0] + TrackBarriers.ROYAL_WALL_THICK + BODY_OUT
	var out_r := p.half_width(i0, -1) + track.barrier[1][i0] + TrackBarriers.ROYAL_WALL_THICK + BODY_OUT
	var at := func(u: float, lat: float, y: float) -> Vector3:
		var f := p.frame_at(span.x + u, lat, 0.0)
		return Vector3(f.origin.x, y, f.origin.z)
	var deck_at := func(u: float) -> float:
		return p.height_at(span.x + u)
	for c in cuts.size() - 1:
		var u0 := cuts[c]
		var u1 := cuts[c + 1]
		var um := (u0 + u1) * 0.5
		var d0: float = deck_at.call(u0)
		var d1: float = deck_at.call(u1)
		var s0 := soffit(um, length, (d0 + d1) * 0.5, water)
		var solid := s0 == -INF
		var b0 := bed if solid else soffit(u0 + 0.001, length, d0, water)
		var b1 := bed if solid else soffit(u1 - 0.001, length, d1, water)
		if b0 == -INF:
			b0 = water + SPRING
		if b1 == -INF:
			b1 = water + SPRING
		var f := p.frame_at(span.x + um)
		for side: int in [1, -1]:
			var lat: float = side * (out_l if side > 0 else out_r)
			var out: Vector3 = f.basis.x * side
			# Faixa clara no alto (cordão sob o parapeito) e o pano de pedra até o arco ou o leito
			mb.quad(at.call(u0, lat, d0 + 0.02), at.call(u1, lat, d1 + 0.02), at.call(u1, lat, d1 - 0.55), at.call(u0, lat, d0 - 0.55),
				RoyalLook.STONE_LIGHT, out)
			mb.quad(at.call(u0, lat, d0 - 0.55), at.call(u1, lat, d1 - 0.55), at.call(u1, lat, b1), at.call(u0, lat, b0),
				RoyalLook.STONE, out)
			# Topo do corpo além do parapeito
			var wall: float = lat - side * BODY_OUT
			mb.quad(at.call(u0, wall, d0 + 0.02), at.call(u1, wall, d1 + 0.02), at.call(u1, lat, d1 + 0.02), at.call(u0, lat, d0 + 0.02),
				RoyalLook.STONE_LIGHT, Vector3.UP)
		if not solid:
			# Intradorso do arco
			mb.quad(at.call(u0, -out_r, b0), at.call(u0, out_l, b0), at.call(u1, out_l, b1), at.call(u1, -out_r, b1),
				RoyalLook.STONE_DARK, Vector3.DOWN)
	# Faces dos pilares e encontros viradas para os vãos (da nascente ao leito)
	for a in ARCHES:
		var u0 := ABUTMENT + a * (arch + PIER)
		for e: Array in [[u0, 1.0], [u0 + arch, -1.0]]:
			var u: float = e[0]
			var f := p.frame_at(span.x + u)
			mb.quad(at.call(u, -out_r, water + SPRING), at.call(u, out_l, water + SPRING), at.call(u, out_l, bed), at.call(u, -out_r, bed),
				RoyalLook.STONE, f.basis.z * float(e[1]))
	# Quebra-mares: prisma em ponta nos dois lados de cada pilar, com o topo inclinado
	for a in ARCHES - 1:
		var uc := ABUTMENT + a * (arch + PIER) + arch + PIER * 0.5
		var top_y := water + SPRING + 1.6
		for side: int in [1, -1]:
			var lat: float = side * (out_l if side > 0 else out_r)
			var nose: float = lat + side * 3.0
			var a0: Vector3 = at.call(uc - PIER * 0.5, lat, bed)
			var a1: Vector3 = at.call(uc + PIER * 0.5, lat, bed)
			var tip: Vector3 = at.call(uc, nose, bed)
			var up0 := Vector3(a0.x, top_y, a0.z)
			var up1 := Vector3(a1.x, top_y, a1.z)
			var up_tip := Vector3(tip.x, top_y - 1.0, tip.z)
			var f := p.frame_at(span.x + uc)
			var out: Vector3 = f.basis.x * side
			mb.quad(a0, tip, up_tip, up0, RoyalLook.STONE, out - f.basis.z)
			mb.quad(tip, a1, up1, up_tip, RoyalLook.STONE, out + f.basis.z)
			mb.tri(up0, up_tip, up1, RoyalLook.STONE_LIGHT, Vector3.UP)
			# Estandarte pendurado na face de fora, acima do pilar
			var hang: Vector3 = at.call(uc, lat + side * 0.06, deck_at.call(uc) - 0.7)
			RoyalLook.hanging(kit.cloth, hang, Vector3.UP.cross(out), 1.5, 3.9)
	# Torreões nos quatro cantos, com tocha virada para a pista
	for u: float in [1.6, length - 1.6]:
		for side: int in [1, -1]:
			var lat: float = side * ((out_l if side > 0 else out_r) + 0.5)
			var base: Vector3 = at.call(u, lat, deck_at.call(u))
			RoyalLook.tower(kit, base, 1.75, 4.4, 3.4, RoyalLook.ROOF_RED, 10, 9.0, 0.6)
			var f := p.frame_at(span.x + u)
			var inward: Vector3 = -f.basis.x * side
			RoyalLook.torch(kit, base + inward * 1.8 + Vector3.UP * 2.6, inward, side > 0)
	kit.commit(root, "Bridge")
