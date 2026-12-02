class_name MineTunnel
extends RefCounted
## Túnel da Mina (Circuito Vale Real): uma galeria de mina escavada num morro de rocha. Por dentro,
## paredes e teto de rocha irregular, pórticos de madeira (dois esteios, travessa e mãos-francesas) a
## cada 8 m, lanternas penduradas com luz quente, e, na galeria atrás da cerca de troncos (a barreira
## da pista), cristais azuis acesos, barris e trilhos com vagonetes de minério. Por fora, o morro
## (grama no alto e rocha nas encostas, o shader do terreno) com a boca da mina em cada ponta: frente
## de rocha, pórtico de madeira reforçado, tochas e o corte de rocha na chegada.
##
## O terreno debaixo do morro é plano (RoyalWorld.extent reserva a faixa); o morro é uma malha.
## Sondas de reflexo com ambiente escuro deixam o interior na penumbra mesmo de dia.

## Parede de rocha: quanto fica além da cerca (a galeria) e as alturas do teto.
const GALLERY := 3.1
const WALL_H := 5.0
const ROOF_H := 7.2
const FRAME_EVERY := 4  # amostras (8 m)
const LIGHT_SPACING := 26.0
## Morro: altura sobre a pista no meio, meia-largura além da parede e o comprimento do corte na chegada.
const HILL_H := 12.5
const HILL_REACH := 25.0
const APPROACH := 26.0
const ROCK := Color(0.38, 0.35, 0.34)
const ROCK_DARK := Color(0.27, 0.25, 0.26)
const ROCK_WARM := Color(0.46, 0.4, 0.35)
const SHADE := Color(0.14, 0.11, 0.09)
## Rocha das frentes das bocas e dos cortes (ao sol, mais clara) e o chão de terra batida.
const FACE_A := Color(0.62, 0.56, 0.5)
const FACE_B := Color(0.5, 0.46, 0.43)
const FLOOR := Color(0.36, 0.31, 0.27)


## Meia-largura da parede de rocha (lateral a partir do eixo) na amostra i, do lado `side`.
static func wall_lateral(track: RaceTrack, i: int, side: int) -> float:
	return track.path.half_width(i, side) + track.barrier[RaceTrack._si(side)][i] + TrackBarriers.ROYAL_FENCE_THICK + GALLERY


static func build(track: RaceTrack, s0: float, s1: float, parent: Node3D) -> void:
	var p := track.path
	var root := Node3D.new()
	root.name = "MineTunnel"
	parent.add_child(root)
	var rng := RandomNumberGenerator.new()
	rng.seed = 9321
	var kit := RoyalLook.Kit.new()
	var rock := MeshBuilder.new()
	var hill := MeshBuilder.new()
	var crystals := MeshBuilder.new()
	var idxs := track.span_indices(s0, s1)
	var length := fposmod(s1 - s0, p.length)

	# Perfil interno (da esquerda para a direita): pé da parede, meio da parede, ombro, quase o alto e
	# o alto, espelhado; cada amostra com os pontos um pouco fora do lugar (rocha escavada)
	var sections: Array = []
	for k in idxs.size():
		var i := idxs[k]
		var wl := wall_lateral(track, i, 1)
		var wr := wall_lateral(track, i, -1)
		var prof: Array[Vector3] = []
		var shape := [[1.0, 0.0], [1.03, 0.52], [0.86, 1.0], [0.46, 1.32], [0.0, 1.44]]
		for q in 9:
			var e: Array = shape[q] if q < 5 else shape[8 - q]
			var w: float = wl if q < 4 else wr
			var sgn := 1.0 if q < 4 else (-1.0 if q > 4 else 0.0)
			var lat: float = sgn * w * float(e[0])
			var y: float = WALL_H * float(e[1])
			if q != 0 and q != 8:
				lat += rng.randf_range(-0.38, 0.38)
				y += rng.randf_range(-0.3, 0.3)
			prof.append(p.frame_at(p.s_at(i), lat, y).origin)
		sections.append(prof)
	for k in sections.size() - 1:
		var a: Array[Vector3] = sections[k]
		var b: Array[Vector3] = sections[k + 1]
		var center := p.points[idxs[k]] + Vector3.UP * 2.5
		for q in 8:
			var tone := ROCK.lerp(ROCK_DARK, rng.randf()) if q != 0 and q != 7 else ROCK_WARM.lerp(ROCK, rng.randf())
			var mid: Vector3 = (a[q] + a[q + 1] + b[q] + b[q + 1]) * 0.25
			rock.tri(a[q], b[q], b[q + 1], tone, center - mid)
			rock.tri(a[q], b[q + 1], a[q + 1], tone.darkened(0.06), center - mid)

	# Chão de terra batida da borda do asfalto até a parede de rocha (a grama 3D não nasce nele)
	var floor_mb := MeshBuilder.new()
	for i in track.span_indices(s0 - 2.0, s1 + 2.0):
		var j := p.wrap_index(i + 1)
		for side: int in [1, -1]:
			TrackRoad._strip(floor_mb, p, i, j, side * p.half_width(i, side), side * p.half_width(j, side),
				side * (wall_lateral(track, i, side) + 0.5), side * (wall_lateral(track, j, side) + 0.5), TrackRoad.ROAD_Y - 0.006,
				FLOOR if (i / 3) % 2 == 0 else FLOOR.lightened(0.05))
	var floor_mi := MeshInstance3D.new()
	floor_mi.name = "Floor"
	floor_mi.mesh = floor_mb.commit(null, TrackMaterials.rock())
	floor_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(floor_mi)
	track.grass_blockers.append(floor_mi)

	# Pórticos de madeira, lanternas e o que há na galeria
	for k in range(1, idxs.size() - 1):
		var i := idxs[k]
		var s := p.s_at(i)
		var f := p.frame_at(s)
		if k % FRAME_EVERY == 0:
			_frame(kit, track, i, f, 0.42, WALL_H + 0.25)
			if (k / FRAME_EVERY) % 2 == 0:
				for lat: float in [p.half_width(i, 1) - 1.4, -(p.half_width(i, -1) - 1.4)]:
					_lantern(kit, f.origin + f.basis.x * lat + Vector3.UP * (WALL_H + 0.05), 1.5)
		if k % 9 == 4:
			var side := 1 if (k / 9) % 2 == 0 else -1
			var lat := side * (wall_lateral(track, i, side) - 1.25)
			_crystals(crystals, rock, f.origin + f.basis.x * lat, rng)
			if not RaceTrack.server_mode and (k / 9) % 3 == 0:
				var glow := OmniLight3D.new()
				glow.light_color = RoyalLook.CRYSTAL
				glow.light_energy = 1.1
				glow.omni_range = 9.0
				glow.omni_attenuation = 1.3
				glow.shadow_enabled = false
				root.add_child(glow)
				glow.global_position = f.origin + f.basis.x * (lat - side * 0.8) + Vector3.UP * 1.3
		if k % 14 == 9:
			var side := -1 if (k / 14) % 2 == 0 else 1
			_cart(kit, track, i, side, rng)
	_rails(kit, track, idxs)

	# Morro por fora e as duas bocas
	_hill(track, hill, rock, s0, s1, rng)
	_portal(track, kit, rock, crystals, rng, s0, 1.0, sections[0])
	_portal(track, kit, rock, crystals, rng, s1, -1.0, sections[sections.size() - 1])
	var rock_mi := MeshInstance3D.new()
	rock_mi.name = "Rock"
	rock_mi.mesh = rock.commit(null, TrackMaterials.rock())
	root.add_child(rock_mi)
	var hill_mi := MeshInstance3D.new()
	hill_mi.name = "Hill"
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/track/terrain.gdshader")
	mat.set_shader_parameter("use_heightmap", false)
	mat.set_shader_parameter("base_height", p.height_at(s0 + length * 0.5) - 40.0)
	mat.set_shader_parameter("normal_tex", TrackMaterials.normal_texture("grass"))
	mat.set_shader_parameter("normal_strength", 0.9)
	hill_mi.mesh = hill.commit(null, mat)
	root.add_child(hill_mi)
	if not crystals.is_empty():
		var cmi := MeshInstance3D.new()
		cmi.name = "Crystals"
		cmi.mesh = crystals.commit(null, RoyalLook.glow(1.5, 1.9, 0.0, 0.4))
		cmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(cmi)
	kit.commit(root, "Timber")
	_footprint(track, s0, s1)
	if RaceTrack.server_mode:
		return
	# Luz quente das lanternas (sem sombra) e penumbra
	var count := maxi(int(length / LIGHT_SPACING), 1)
	for n in count:
		var s := s0 + (n + 0.5) * length / count
		var light := OmniLight3D.new()
		light.light_color = RoyalLook.FIRE_LIGHT
		light.light_energy = 1.7
		light.omni_range = 21.0
		light.omni_attenuation = 1.2
		light.shadow_enabled = false
		root.add_child(light)
		light.global_position = p.frame_at(s, 0.0, WALL_H - 1.4).origin
	var seg := 60.0
	var probes := maxi(int(ceil(length / seg)), 1)
	for n in probes:
		var s := s0 + (n + 0.5) * length / probes
		var f := p.frame_at(s)
		var probe := ReflectionProbe.new()
		probe.name = "Shade%d" % n
		probe.interior = true
		probe.ambient_mode = ReflectionProbe.AMBIENT_COLOR
		probe.ambient_color = SHADE
		probe.ambient_color_energy = 1.0
		probe.intensity = 0.3
		probe.blend_distance = 6.0
		var i := p.index_at(s)
		var half_w := maxf(wall_lateral(track, i, 1), wall_lateral(track, i, -1)) + 1.0
		probe.size = Vector3(half_w * 2.0, ROOF_H + 1.5, length / probes + 8.0)
		probe.update_mode = ReflectionProbe.UPDATE_ONCE
		root.add_child(probe)
		probe.global_transform = Transform3D(f.basis, f.origin + f.basis.y * (ROOF_H * 0.5))


## Área sem árvores nem pinheiros: o morro inteiro e os cortes das chegadas.
static func _footprint(track: RaceTrack, s0: float, s1: float) -> void:
	var p := track.path
	var left := PackedVector2Array()
	var right := PackedVector2Array()
	for i in track.span_indices(s0 - APPROACH - 6.0, s1 + APPROACH + 6.0, 3):
		var a := p.points[i] + p.lefts[i] * (wall_lateral(track, i, 1) + HILL_REACH + 5.0)
		var b := p.points[i] - p.lefts[i] * (wall_lateral(track, i, -1) + HILL_REACH + 5.0)
		left.append(Vector2(a.x, a.z))
		right.append(Vector2(b.x, b.z))
	right.reverse()
	left.append_array(right)
	track.footprints.append(left)


## Pórtico de madeira em volta da pista na amostra i: esteios junto das paredes, travessa e mãos-francesas.
static func _frame(kit: RoyalLook.Kit, track: RaceTrack, i: int, f: Transform3D, beam: float, height: float) -> void:
	var mb := kit.stone
	var wl := wall_lateral(track, i, 1) - 0.55
	var wr := wall_lateral(track, i, -1) - 0.55
	for lat: float in [wl, -wr]:
		mb.box(Transform3D(f.basis, f.origin + f.basis.x * lat + Vector3.UP * height * 0.5), Vector3(beam, height, beam), RoyalLook.WOOD)
		mb.box(Transform3D(f.basis, f.origin + f.basis.x * lat + Vector3.UP * 0.25), Vector3(beam + 0.2, 0.5, beam + 0.2), RoyalLook.WOOD_DARK)
		# Mão-francesa
		var sgn := signf(lat)
		var a := f.origin + f.basis.x * (lat - sgn * 0.1) + Vector3.UP * (height - 1.7)
		var b := f.origin + f.basis.x * (lat - sgn * 1.9) + Vector3.UP * (height - 0.05)
		var dir := (b - a).normalized()
		var x := f.basis.z
		mb.box(Transform3D(Basis(x.cross(dir).normalized(), dir, x), (a + b) * 0.5), Vector3(beam * 0.7, a.distance_to(b), beam * 0.7),
			RoyalLook.WOOD_DARK)
	var mid := f.origin + f.basis.x * (wl - wr) * 0.5 + Vector3.UP * (height + beam * 0.5)
	mb.box(Transform3D(f.basis, mid), Vector3(wl + wr + beam * 2.0, beam * 1.1, beam * 1.1), RoyalLook.WOOD_LIGHT)


## Lanterna pendurada: corrente, tampa de ferro e os vidros acesos.
static func _lantern(kit: RoyalLook.Kit, top: Vector3, drop: float) -> void:
	kit.iron.cylinder(Transform3D(Basis(), top - Vector3.UP * drop), 0.02, 0.02, drop, RoyalLook.IRON, 4, false)
	var c := top - Vector3.UP * (drop + 0.25)
	kit.iron.cylinder(Transform3D(Basis(), c + Vector3.UP * 0.22), 0.26, 0.05, 0.16, RoyalLook.IRON, 6)
	kit.embers.box(Transform3D(Basis(), c), Vector3(0.3, 0.42, 0.3), Color(1.0, 0.72, 0.36))
	kit.iron.box(Transform3D(Basis(), c - Vector3.UP * 0.24), Vector3(0.36, 0.06, 0.36), RoyalLook.IRON)


## Tufo de cristais: prismas de seis lados com ponta, inclinados para fora de um pedaço de rocha.
static func _crystals(mb: MeshBuilder, rock: MeshBuilder, base: Vector3, rng: RandomNumberGenerator) -> void:
	rock.blob(base + Vector3.UP * 0.15, Vector3(1.1, 0.5, 0.9), ROCK_DARK, 7, 4)
	var n := rng.randi_range(4, 6)
	for k in n:
		var a := rng.randf() * TAU
		var tilt := rng.randf_range(0.05, 0.5)
		var axis := Vector3(sin(a) * sin(tilt), cos(tilt), cos(a) * sin(tilt)).normalized()
		var x := axis.cross(Vector3.FORWARD).normalized()
		var basis := Basis(x, axis, x.cross(axis))
		var h := rng.randf_range(0.7, 1.9) * (1.35 if k == 0 else 1.0)
		var r := h * rng.randf_range(0.13, 0.19)
		var at := base + Vector3(sin(a), 0.0, cos(a)) * rng.randf_range(0.0, 0.5) + Vector3.UP * 0.2
		var col := RoyalLook.CRYSTAL.lerp(Color(0.55, 0.95, 1.0), rng.randf()) * rng.randf_range(0.8, 1.05)
		col.a = 1.0
		mb.cylinder(Transform3D(basis, at), r, r * 0.85, h * 0.72, col, 6, false)
		mb.cylinder(Transform3D(basis, at + axis * h * 0.72), r * 0.85, 0.0, h * 0.28, col.lightened(0.25), 6, false)


## Trilhos de vagonete na galeria do lado direito (dois trilhos de ferro sobre dormentes).
static func _rails(kit: RoyalLook.Kit, track: RaceTrack, idxs: PackedInt32Array) -> void:
	var p := track.path
	for k in idxs.size() - 1:
		var i := idxs[k]
		var j := idxs[k + 1]
		var ci := -(wall_lateral(track, i, -1) - 1.55)
		var cj := -(wall_lateral(track, j, -1) - 1.55)
		for off: float in [-0.42, 0.42]:
			var a := p.frame_at(p.s_at(i), ci + off, 0.1).origin
			var b := p.frame_at(p.s_at(i) + p.spacing, cj + off, 0.1).origin
			var w := p.lefts[i] * 0.04
			kit.iron.quad(a - w, a + w, b + w, b - w, RoyalLook.STEEL.darkened(0.3), Vector3.UP)
		var tie := p.frame_at(p.s_at(i) + 1.0, ci, 0.04)
		kit.stone.box(tie, Vector3(1.3, 0.08, 0.22), RoyalLook.WOOD_DARK)


## Vagonete de minério (ou um par de barris) na galeria.
static func _cart(kit: RoyalLook.Kit, track: RaceTrack, i: int, side: int, rng: RandomNumberGenerator) -> void:
	var p := track.path
	var lat := side * (wall_lateral(track, i, side) - 1.55)
	var f := p.frame_at(p.s_at(i), lat, 0.0)
	if side < 0:
		# Vagonete nos trilhos: caixa de madeira com cintas de ferro, rodas e minério dentro
		kit.stone.box(f * Transform3D(Basis(), Vector3(0, 0.62, 0)), Vector3(1.0, 0.7, 1.7), RoyalLook.WOOD)
		for z: float in [-0.7, 0.0, 0.7]:
			kit.iron.box(f * Transform3D(Basis(), Vector3(0, 0.62, z)), Vector3(1.06, 0.74, 0.07), RoyalLook.IRON)
		for z: float in [-0.5, 0.5]:
			for x: float in [-0.42, 0.42]:
				kit.iron.cylinder(f * Transform3D(Basis(Vector3.FORWARD, PI * 0.5), Vector3(x + 0.04, 0.22, z)), 0.2, 0.2, 0.08, RoyalLook.IRON, 8)
		for k in 5:
			var o := Vector3(rng.randf_range(-0.3, 0.3), 1.0 + rng.randf_range(0.0, 0.12), rng.randf_range(-0.6, 0.6))
			kit.embers.blob(f * o, Vector3(0.2, 0.16, 0.2), Color(0.98, 0.75, 0.25) if k % 2 == 0 else Color(0.9, 0.55, 0.2), 6, 4)
	else:
		for k in 2:
			var o := f * Vector3(rng.randf_range(-0.35, 0.35), 0.0, k * 0.95 - 0.4)
			kit.stone.cylinder(Transform3D(Basis(), o), 0.36, 0.36, 0.95, RoyalLook.WOOD, 9)
			for y: float in [0.18, 0.76]:
				kit.iron.cylinder(Transform3D(Basis(), o + Vector3.UP * y), 0.375, 0.375, 0.07, RoyalLook.IRON, 9, false)


## Perfil externo do morro numa seção: [lateral, altura] da esquerda para a direita, com a altura
## multiplicada por `scale` (0 no começo do corte .. 1 sobre o túnel). wl/wr = paredes de rocha.
static func _hill_profile(wl: float, wr: float, scale: float, noise: float) -> Array:
	var top := (HILL_H + noise) * scale
	var out := []
	for e: Array in [[HILL_REACH, 0.0], [HILL_REACH * 0.66, 0.2], [HILL_REACH * 0.36, 0.56], [HILL_REACH * 0.14, 0.86], [0.8, 0.97]]:
		out.append([wl + float(e[0]), top * float(e[1])])
	out.append([0.0, top])
	for e: Array in [[0.8, 0.97], [HILL_REACH * 0.14, 0.86], [HILL_REACH * 0.36, 0.56], [HILL_REACH * 0.66, 0.2], [HILL_REACH, 0.0]]:
		out.append([-(wr + float(e[0])), top * float(e[1])])
	return out


## Morro: a casca por fora sobre o túnel e, nas chegadas (APPROACH m antes e depois), as duas
## encostas ao lado da pista com a face de rocha do corte virada para ela.
static func _hill(track: RaceTrack, hill: MeshBuilder, rock: MeshBuilder, s0: float, s1: float, rng: RandomNumberGenerator) -> void:
	var p := track.path
	var idxs := track.span_indices(s0 - APPROACH, s1 + APPROACH)
	var length := fposmod(s1 - s0, p.length)
	var prev: Array[Vector3] = []
	var prev_in := false
	for k in idxs.size():
		var i := idxs[k]
		var rel := fposmod(p.s_at(i) - (s0 - APPROACH), p.length)
		var scale := smoothstep(0.0, APPROACH, rel) * (1.0 - smoothstep(length + APPROACH, length + 2.0 * APPROACH, rel))
		scale = maxf(scale, 0.02)
		var inside := rel >= APPROACH - 0.01 and rel <= length + APPROACH + 0.01
		var noise := sin(rel * 0.045) * 1.6 + sin(rel * 0.13 + 1.7) * 0.9
		var prof := _hill_profile(wall_lateral(track, i, 1), wall_lateral(track, i, -1), scale, noise)
		var pts: Array[Vector3] = []
		for q in prof.size():
			var e: Array = prof[q]
			var jitter := rng.randf_range(-0.5, 0.5) if q > 0 and q < prof.size() - 1 else 0.0
			var pt := p.frame_at(p.s_at(i), float(e[0]) + jitter, 0.0).origin
			pts.append(Vector3(pt.x, p.points[i].y - 0.25 + float(e[1]) + (jitter * 0.6 if q != 5 else 0.0), pt.z))
		if not prev.is_empty():
			for q in pts.size() - 1:
				# Nas chegadas não há casca sobre a pista (entre os dois pontos junto das paredes)
				if not (inside and prev_in) and (q == 4 or q == 5):
					continue
				hill.tri(prev[q], pts[q], pts[q + 1], Color.WHITE, Vector3.UP)
				hill.tri(prev[q], pts[q + 1], prev[q + 1], Color.WHITE, Vector3.UP)
			if not (inside and prev_in):
				# Face de rocha do corte, virada para a pista, dos dois lados
				for q: int in [4, 6]:
					var side := 1.0 if q == 4 else -1.0
					var a0 := Vector3(prev[q].x, p.points[idxs[k - 1]].y - 0.3, prev[q].z)
					var b0 := Vector3(pts[q].x, p.points[i].y - 0.3, pts[q].z)
					var tone := FACE_A.lerp(FACE_B, rng.randf())
					rock.quad(a0, b0, pts[q], prev[q], tone, -p.lefts[i] * side)
		prev = pts
		prev_in = inside


## Boca da mina em s (dir = +1 na entrada, a frente olha para trás; -1 na saída): frente de rocha
## entre o perfil de dentro (`inner`) e o do morro, pórtico de madeira reforçado e tochas.
static func _portal(track: RaceTrack, kit: RoyalLook.Kit, rock: MeshBuilder, crystals: MeshBuilder, rng: RandomNumberGenerator,
		s: float, dir: float, inner: Array[Vector3]) -> void:
	var p := track.path
	var i := p.index_at(s)
	var f := p.frame_at(s)
	var face := -f.basis.z * dir
	var wl := wall_lateral(track, i, 1)
	var wr := wall_lateral(track, i, -1)
	# Frente: do perfil interno (9 pontos) até o perfil do morro logo acima (mesmos ângulos)
	var outer: Array[Vector3] = []
	var hill_prof := _hill_profile(wl, wr, 1.0, 0.0)
	var pick := [4, 4, 4, 5, 5, 5, 6, 6, 6]
	for q in 9:
		var e: Array = hill_prof[pick[q]]
		var o := p.frame_at(s, float(e[0]), 0.0).origin
		o.y = p.points[i].y - 0.25 + float(e[1])
		if q == 0 or q == 8:
			o.y = p.points[i].y - 0.3
		elif q == 1 or q == 7:
			o.y = lerpf(p.points[i].y, o.y, 0.5)
		# Os pontos do meio sobem do ombro até o alto do morro
		if q == 3 or q == 5:
			var top: Array = hill_prof[5]
			var t := p.frame_at(s, float(e[0]) * 0.5, 0.0).origin
			o = Vector3(t.x, p.points[i].y - 0.25 + lerpf(float(e[1]), float(top[1]), 0.6), t.z)
		outer.append(o)
	for q in 8:
		var tone := FACE_A.lerp(FACE_B, float(q % 3) / 2.0)
		rock.tri(inner[q], inner[q + 1], outer[q + 1], tone, face)
		rock.tri(inner[q], outer[q + 1], outer[q], tone.darkened(0.07), face)
	# Pedras grandes e cristais ao pé da boca, dos dois lados
	for side: int in [1, -1]:
		var w_side: float = wl if side > 0 else wr
		for k in 3:
			var at := f.origin + f.basis.x * side * (w_side + 1.8 + k * 2.4) + face * rng.randf_range(0.6, 2.2)
			var size := rng.randf_range(1.0, 1.9)
			rock.blob(at + Vector3.UP * size * 0.3, Vector3(size, size * 0.7, size * 0.9), FACE_A.lerp(FACE_B, rng.randf()), 7, 5, 0.2)
		_crystals(crystals, rock, f.origin + f.basis.x * side * (w_side + 0.9) + face * 1.6, rng)
	# Pórtico reforçado um pouco à frente da boca, com a placa de madeira e um cristal em cima
	var front := Transform3D(f.basis, f.origin + face * 0.7)
	_frame(kit, track, i, front, 0.62, WALL_H + 0.5)
	var lintel := front.origin + f.basis.x * (wl - wr) * 0.5 + Vector3.UP * (WALL_H + 1.55)
	kit.stone.box(Transform3D(f.basis, lintel), Vector3(7.0, 1.3, 0.3), RoyalLook.WOOD_DARK)
	kit.stone.box(Transform3D(f.basis, lintel + face * 0.1), Vector3(6.4, 0.9, 0.2), RoyalLook.WOOD_LIGHT)
	# Picaretas cruzadas na placa (ferro e cabo)
	for a: float in [-0.62, 0.62]:
		var b := f.basis * Basis(Vector3.BACK, a)
		kit.iron.box(Transform3D(b, lintel + face * 0.24), Vector3(0.09, 1.0, 0.06), RoyalLook.WOOD_DARK.lightened(0.2))
		kit.iron.box(Transform3D(b, lintel + face * 0.26 + b.y * 0.46), Vector3(0.62, 0.11, 0.08), RoyalLook.STEEL)
	for side: int in [1, -1]:
		var w: float = wl if side > 0 else wr
		var at := front.origin + f.basis.x * side * (w + 0.9) + Vector3.UP * 2.7 + face * 0.2
		RoyalLook.torch(kit, at, face, true)
