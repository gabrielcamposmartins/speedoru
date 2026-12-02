class_name MarketVillage
extends RefCounted
## Vila do Mercado (Circuito Vale Real): a pista atravessa a rua da vila. Dos dois lados, atrás do
## muro de pedra: barracas de feira com toldo listrado, balcão e mercadorias (frutas, pães, abóboras),
## caixotes e barris, e as casas de enxaimel (reboco claro com vigas escuras, andar de cima saliente,
## telhado de duas águas, janelas acesas à noite). No meio, a Torre do Relógio.
##
## Tudo acompanha a pista (posições por s e afastamento da barreira); nas curvas fechadas o lado de
## dentro fica sem casas (elas se atropelariam).

## Afastamento (m além da barreira) do meio das barracas e da frente das casas.
const STALL_AT := 3.6
const HOUSE_FRONT := 9.5
const HOUSE_STEP := 13.0
const TIMBER := Color(0.25, 0.17, 0.12)
const DOOR := Color(0.36, 0.22, 0.13)
const PAVING := Color(0.55, 0.52, 0.48)
const GOODS := [Color(0.95, 0.5, 0.1), Color(0.85, 0.14, 0.12), Color(0.95, 0.8, 0.2), Color(0.45, 0.7, 0.2), Color(0.82, 0.62, 0.36),
	Color(0.55, 0.2, 0.55)]


static func build(track: RaceTrack, _terrain: TrackTerrain, parent: Node3D) -> void:
	var world := RoyalWorld.of(track)
	if world == null:
		return
	var p := track.path
	var span := world.span("village")
	var kit := RoyalLook.Kit.new()
	var paving := MeshBuilder.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 5531
	var length := fposmod(span.y - span.x, p.length)
	var clock_s := world.at("clock")
	for side: int in [1, -1]:
		var k := RaceTrack._si(side)
		var n := int(length / HOUSE_STEP)
		for h in n:
			var s := span.x + (h + 0.5) * length / n
			var i := p.index_at(s)
			# Lado de dentro de curva fechada: sem construções
			var inner := p.curvature[i] * side
			var f := _frame(track, s, side, 0.0)
			var near_clock := side > 0 and absf(fposmod(s - clock_s + p.length * 0.5, p.length) - p.length * 0.5) < 13.0
			if inner < 0.012 and not near_clock:
				_house(kit, _frame(track, s, side, HOUSE_FRONT), rng, inner)
			if inner < 0.02 and h % 2 == (0 if side > 0 else 1) and not near_clock:
				_stall(kit, _frame(track, s + rng.randf_range(-1.5, 1.5), side, STALL_AT), rng)
			elif inner < 0.02 and rng.randf() < 0.6 and not near_clock:
				_crates(kit, _frame(track, s + rng.randf_range(-3.0, 3.0), side, STALL_AT - 0.6), rng)
		# Calçamento de pedra do muro até o fundo das casas
		for i in track.span_indices(span.x - 4.0, span.y + 4.0):
			var j := p.wrap_index(i + 1)
			var e_i := p.half_width(i, side) + track.barrier[k][i] + 0.2
			var e_j := p.half_width(j, side) + track.barrier[k][j] + 0.2
			TrackRoad._strip(paving, p, i, j, side * e_i, side * e_j, side * (e_i + HOUSE_FRONT + 13.0), side * (e_j + HOUSE_FRONT + 13.0),
				-0.035, PAVING if (i / 2) % 2 == 0 else PAVING.darkened(0.04))
		# Sem árvores na faixa da vila
		var front := PackedVector2Array()
		var back := PackedVector2Array()
		for i in track.span_indices(span.x - 6.0, span.y + 6.0, 3):
			var a := track.edge_point(i, side, track.barrier[k][i])
			var b := track.edge_point(i, side, track.barrier[k][i] + RoyalWorld.VILLAGE_DEPTH)
			front.append(Vector2(a.x, a.z))
			back.append(Vector2(b.x, b.z))
		back.reverse()
		front.append_array(back)
		track.footprints.append(front)
	_clock_tower(kit, _frame(track, clock_s, 1, 8.0))
	var node := kit.commit(parent, "Village")
	if not RaceTrack.server_mode and not paving.is_empty():
		var pave := MeshInstance3D.new()
		pave.name = "Paving"
		pave.mesh = paving.commit(null, TrackMaterials.structure())
		pave.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.add_child(pave)
		track.grass_blockers.append(pave)


## Referencial em s do lado `side`, a `d` m além da barreira: +X ao longo da pista, +Y cima, +Z
## para longe da pista (a frente das construções olha para -Z).
static func _frame(track: RaceTrack, s: float, side: int, d: float) -> Transform3D:
	var p := track.path
	var i := p.index_at(s)
	var k := RaceTrack._si(side)
	var f := p.frame_at(s, side * (p.half_width(i, side) + track.barrier[k][i] + TrackBarriers.ROYAL_WALL_THICK + d), 0.0)
	var out := (f.basis.x * side)
	out = Vector3(out.x, 0.0, out.z).normalized()
	var along := Vector3.UP.cross(out).normalized()
	return Transform3D(Basis(along, Vector3.UP, out), f.origin - Vector3.UP * 0.2)


## Casa de enxaimel: térreo, andar de cima um pouco saliente e telhado de duas águas (cumeeira ao
## longo da rua ou de frente para ela). `inner` > 0 = lado de dentro de uma curva (casa mais estreita).
static func _house(kit: RoyalLook.Kit, xf: Transform3D, rng: RandomNumberGenerator, inner: float) -> void:
	var w := rng.randf_range(8.5, 11.5) * (0.8 if inner > 0.004 else 1.0)
	var d := rng.randf_range(7.5, 9.5)
	var floors := 2 if rng.randf() < 0.7 else 3
	var ground_h := 3.4
	var upper_h := 2.9 * (floors - 1)
	var jut := 0.45
	var plaster := RoyalLook.PLASTER.darkened(rng.randf_range(0.0, 0.1))
	if rng.randf() < 0.25:
		plaster = Color(0.92, 0.8, 0.62)
	var mb := kit.stone
	var smooth := mb.posts()
	# Térreo: pedra na base, reboco em cima
	mb.box(xf * Transform3D(Basis(), Vector3(0.0, 0.35, d * 0.5)), Vector3(w, 2.7, d), RoyalLook.STONE)
	smooth.box(xf * Transform3D(Basis(), Vector3(0.0, 1.7 + (ground_h - 1.7) * 0.5, d * 0.5)), Vector3(w - 0.1, ground_h - 1.7, d - 0.1), plaster)
	# Andares de cima, salientes
	var uw := w + jut * 2.0
	var ud := d + jut
	smooth.box(xf * Transform3D(Basis(), Vector3(0.0, ground_h + upper_h * 0.5, d * 0.5 - jut * 0.5)), Vector3(uw, upper_h, ud), plaster)
	mb.box(xf * Transform3D(Basis(), Vector3(0.0, ground_h, d * 0.5 - jut * 0.5)), Vector3(uw + 0.12, 0.26, ud + 0.12), TIMBER)
	# Enxaimel na frente e nas laterais do andar de cima: esteios, travessas e uma diagonal por pano
	var z_front := -jut - 0.04
	var panels := maxi(int(uw / 2.4), 2)
	for q in panels + 1:
		var x := -uw * 0.5 + uw * q / panels
		mb.box(xf * Transform3D(Basis(), Vector3(x, ground_h + upper_h * 0.5, z_front)), Vector3(0.2, upper_h, 0.1), TIMBER)
	for fl in floors - 1:
		mb.box(xf * Transform3D(Basis(), Vector3(0.0, ground_h + 2.9 * (fl + 1) - 0.1, z_front)), Vector3(uw, 0.2, 0.1), TIMBER)
		for q in panels:
			var x0 := -uw * 0.5 + uw * q / panels
			var x1 := -uw * 0.5 + uw * (q + 1) / panels
			var y0 := ground_h + 2.9 * fl
			if q % 2 == 0:
				# Janela com caixilho
				var wc := xf * Vector3((x0 + x1) * 0.5, y0 + 1.6, z_front - 0.02)
				kit.lights.box(Transform3D(xf.basis, wc), Vector3(1.0, 1.25, 0.06), Color(RoyalLook.WINDOW, 1.0 if rng.randf() < 0.4 else 0.0))
				mb.box(Transform3D(xf.basis, wc - xf.basis.z * 0.0), Vector3(1.24, 0.1, 0.12), TIMBER)
				mb.box(xf * Transform3D(Basis(), Vector3((x0 + x1) * 0.5, y0 + 0.9, z_front - 0.06)), Vector3(1.3, 0.12, 0.22), TIMBER)
			else:
				var a := Vector3(x0 + 0.1, y0 + 0.25, z_front)
				var b := Vector3(x1 - 0.1, y0 + 2.7, z_front)
				var dir := (b - a).normalized()
				mb.box(xf * Transform3D(Basis(Vector3.BACK.cross(dir).normalized() * -1.0, dir, Vector3.BACK), (a + b) * 0.5),
					Vector3(0.18, a.distance_to(b), 0.1), TIMBER)
	for sx: float in [-1.0, 1.0]:
		for q in 3:
			var z := -jut + ud * q / 2.0
			mb.box(xf * Transform3D(Basis(), Vector3(sx * (uw * 0.5 + 0.03), ground_h + upper_h * 0.5, z)), Vector3(0.1, upper_h, 0.2), TIMBER)
	# Porta e janelas do térreo
	mb.box(xf * Transform3D(Basis(), Vector3(-w * 0.22, 1.1, -0.06)), Vector3(1.2, 2.2, 0.14), DOOR)
	kit.lights.box(xf * Transform3D(Basis(), Vector3(w * 0.2, 1.7, -0.06)), Vector3(1.5, 1.1, 0.06), Color(RoyalLook.WINDOW, 1.0 if rng.randf() < 0.5 else 0.0))
	mb.box(xf * Transform3D(Basis(), Vector3(w * 0.2, 1.7, -0.08)), Vector3(0.1, 1.2, 0.1), TIMBER)
	# Telhado
	var roof := (RoyalLook.ROOF_TILE if rng.randf() < 0.65 else RoyalLook.ROOF_RED).darkened(rng.randf_range(0.0, 0.14))
	var top := ground_h + upper_h
	var along := rng.randf() < 0.6
	var rx := xf * Transform3D(Basis() if along else Basis(Vector3.UP, PI * 0.5), Vector3(0.0, top, d * 0.5 - jut * 0.5))
	var rw := (uw if along else ud) + 1.0
	var rd := (ud if along else uw) + 1.0
	RoyalCastle.gable(mb, rx, rw, rd, rd * 0.48, roof, plaster)
	# Chaminé
	if rng.randf() < 0.7:
		mb.box(xf * Transform3D(Basis(), Vector3(uw * 0.28, top + rd * 0.3, d * 0.6)), Vector3(0.9, rd * 0.5 + 1.2, 0.9), RoyalLook.STONE_DARK)
	# Tabuleta pendurada num braço de ferro
	if rng.randf() < 0.5:
		var arm := xf * Vector3(w * 0.42, 3.0, -jut - 0.6)
		kit.iron.box(Transform3D(xf.basis, arm + xf.basis.z * 0.3), Vector3(0.06, 0.06, 1.1), RoyalLook.IRON)
		mb.box(Transform3D(xf.basis, arm - Vector3.UP * 0.55 - xf.basis.z * 0.15), Vector3(0.08, 0.7, 0.9), RoyalLook.WOOD)


## Barraca de feira: quatro esteios, toldo listrado inclinado para a rua, balcão e mercadorias.
static func _stall(kit: RoyalLook.Kit, xf: Transform3D, rng: RandomNumberGenerator) -> void:
	var w := rng.randf_range(3.6, 4.6)
	var d := 2.6
	var pal: Array = RoyalLook.AWNINGS[rng.randi() % RoyalLook.AWNINGS.size()]
	var mb := kit.stone
	for x: float in [-w * 0.5, w * 0.5]:
		mb.posts().box(xf * Transform3D(Basis(), Vector3(x, 1.25, -d * 0.5)), Vector3(0.12, 2.5, 0.12), RoyalLook.WOOD_DARK)
		mb.posts().box(xf * Transform3D(Basis(), Vector3(x, 1.55, d * 0.5)), Vector3(0.12, 3.1, 0.12), RoyalLook.WOOD_DARK)
	# Toldo em listras (mais alto atrás), com a saia na frente
	var stripes := 8
	for q in stripes:
		var x0 := -w * 0.5 - 0.3 + (w + 0.6) * q / stripes
		var x1 := -w * 0.5 - 0.3 + (w + 0.6) * (q + 1) / stripes
		var col: Color = pal[q % 2]
		kit.roof.quad(xf * Vector3(x0, 2.5, -d * 0.5 - 0.5), xf * Vector3(x1, 2.5, -d * 0.5 - 0.5), xf * Vector3(x1, 3.1, d * 0.5 + 0.2),
			xf * Vector3(x0, 3.1, d * 0.5 + 0.2), col, xf.basis * Vector3(0, 1, -0.2))
		kit.roof.quad(xf * Vector3(x0, 2.5, -d * 0.5 - 0.5), xf * Vector3(x1, 2.5, -d * 0.5 - 0.5), xf * Vector3(x1, 2.12, -d * 0.5 - 0.52),
			xf * Vector3(x0, 2.12, -d * 0.5 - 0.52), col.darkened(0.08), -xf.basis.z)
	# Balcão com as mercadorias em cestos
	mb.box(xf * Transform3D(Basis(), Vector3(0.0, 0.5, -d * 0.25)), Vector3(w - 0.3, 1.0, 1.0), RoyalLook.WOOD)
	mb.box(xf * Transform3D(Basis(), Vector3(0.0, 1.04, -d * 0.25)), Vector3(w - 0.1, 0.08, 1.2), RoyalLook.WOOD_LIGHT)
	var heaps := int(w / 0.9)
	for q in heaps:
		var x := -w * 0.5 + 0.6 + (w - 1.2) * q / maxi(heaps - 1, 1)
		var col: Color = GOODS[rng.randi() % GOODS.size()]
		mb.box(xf * Transform3D(Basis(), Vector3(x, 1.16, -d * 0.25)), Vector3(0.66, 0.16, 0.8), RoyalLook.STRAW.darkened(0.25))
		for g in 5:
			var o := Vector3(x + rng.randf_range(-0.2, 0.2), 1.3 + (0.12 if g == 4 else 0.0), -d * 0.25 + rng.randf_range(-0.24, 0.24))
			mb.blob(xf * o, Vector3(0.15, 0.14, 0.15), col, 6, 4, 0.2)
	# Abóboras e um barril no chão
	for g in rng.randi_range(1, 3):
		mb.blob(xf * Vector3(w * 0.5 + 0.5 + g * 0.5, 0.26, -d * 0.2 + rng.randf_range(-0.4, 0.4)), Vector3(0.34, 0.26, 0.34), GOODS[0], 8, 5, 0.25)
	barrel(kit, xf * Vector3(-w * 0.5 - 0.7, 0.0, 0.2))


static func barrel(kit: RoyalLook.Kit, at: Vector3, size := 1.0) -> void:
	var prof := PackedVector2Array([Vector2(0.3, 0.0), Vector2(0.38, 0.3), Vector2(0.4, 0.5), Vector2(0.38, 0.7), Vector2(0.3, 1.0)])
	for k in prof.size():
		prof[k] *= size
	kit.stone.posts().lathe(Transform3D(Basis(), at), prof, RoyalLook.WOOD, 10)
	kit.stone.posts().cylinder(Transform3D(Basis(), at + Vector3.UP * 0.96 * size), 0.3 * size, 0.3 * size, 0.04 * size, RoyalLook.WOOD_DARK, 10)
	for y: float in [0.2, 0.8]:
		kit.iron.cylinder(Transform3D(Basis(), at + Vector3.UP * y * size), 0.385 * size, 0.385 * size, 0.06 * size, RoyalLook.IRON, 10, false)


## Caixotes empilhados, sacos e um barril.
static func _crates(kit: RoyalLook.Kit, xf: Transform3D, rng: RandomNumberGenerator) -> void:
	var n := rng.randi_range(2, 4)
	for q in n:
		var size := rng.randf_range(0.7, 1.0)
		var o := Vector3(q * 0.95 - n * 0.4, size * 0.5, rng.randf_range(-0.3, 0.3))
		kit.stone.box(xf * Transform3D(Basis(Vector3.UP, rng.randf_range(-0.3, 0.3)), o), Vector3(size, size, size), RoyalLook.WOOD_LIGHT.darkened(rng.randf_range(0.0, 0.2)))
		if q == 0 and rng.randf() < 0.6:
			kit.stone.box(xf * Transform3D(Basis(Vector3.UP, 0.4), o + Vector3.UP * (size * 0.5 + 0.3)), Vector3(0.6, 0.6, 0.6), RoyalLook.WOOD)
	if rng.randf() < 0.6:
		barrel(kit, xf * Vector3(n * 0.6 + 0.4, 0.0, 0.3))
	if rng.randf() < 0.5:
		kit.stone.posts().blob(xf * Vector3(-n * 0.5 - 0.7, 0.3, 0.0), Vector3(0.42, 0.32, 0.36), RoyalLook.STRAW.darkened(0.1), 7, 4, 0.25)


## Torre do Relógio: torre de pedra quadrada com passagem em arco embaixo, quatro mostradores no
## alto, telhado pontudo vermelho e ponteira dourada.
static func _clock_tower(kit: RoyalLook.Kit, xf: Transform3D) -> void:
	var mb := kit.stone
	var w := 7.0
	var h := 24.0
	var c := xf * Vector3(0.0, 0.0, w * 0.5)
	mb.box(Transform3D(xf.basis, c + Vector3.UP * (h * 0.5 - 2.0)), Vector3(w, h + 4.0, w), RoyalLook.STONE, RoyalLook.STONE_LIGHT)
	mb.box(Transform3D(xf.basis, c + Vector3.UP * 1.0), Vector3(w + 0.8, 2.0, w + 0.8), RoyalLook.STONE_DARK)
	# Cornijas
	for y: float in [h * 0.62, h]:
		mb.box(Transform3D(xf.basis, c + Vector3.UP * y), Vector3(w + 0.9, 0.7, w + 0.9), RoyalLook.STONE_LIGHT)
	# Porta em arco (escura) na frente e janelas
	mb.box(Transform3D(xf.basis, c - xf.basis.z * (w * 0.5 + 0.02) + Vector3.UP * 1.9), Vector3(2.2, 3.4, 0.12), MarketVillage.DOOR)
	for y: float in [8.0, 12.5]:
		kit.lights.box(Transform3D(xf.basis, c - xf.basis.z * (w * 0.5 + 0.04) + Vector3.UP * y), Vector3(1.0, 2.2, 0.08), Color(RoyalLook.WINDOW, 1.0))
	# Mostradores nos quatro lados: disco claro, aro dourado, ponteiros
	for q in 4:
		var b := xf.basis * Basis(Vector3.UP, q * PI * 0.5)
		var n := -b.z
		var face := c + n * (w * 0.5 + 0.06) + Vector3.UP * (h * 0.82)
		var disc := Transform3D(Basis(b.x, n, b.x.cross(n)), face)
		kit.iron.cylinder(disc, 2.4, 2.4, 0.12, RoyalLook.GOLD.darkened(0.15), 20)
		kit.lights.cylinder(disc.translated(n * 0.1), 2.1, 2.1, 0.06, Color(1.0, 0.96, 0.84, 1.0), 20)
		kit.iron.box(Transform3D(b * Basis(Vector3.BACK, 0.5), face + n * 0.22 + (b * Basis(Vector3.BACK, 0.5)).y * 0.6), Vector3(0.16, 1.5, 0.05), RoyalLook.IRON)
		kit.iron.box(Transform3D(b * Basis(Vector3.BACK, -1.9), face + n * 0.24 + (b * Basis(Vector3.BACK, -1.9)).y * 0.85), Vector3(0.11, 2.0, 0.05), RoyalLook.IRON)
	# Telhado em pirâmide alta, com quatro torreõezinhos nos cantos
	mb.cylinder(Transform3D(xf.basis * Basis(Vector3.UP, PI * 0.25), c + Vector3.UP * (h + 0.35)), w * 0.78, 0.0, 9.5, RoyalLook.ROOF_RED, 4)
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			var t := c + xf.basis.x * sx * w * 0.5 + xf.basis.z * sz * w * 0.5 + Vector3.UP * (h - 1.0)
			mb.cylinder(Transform3D(Basis(), t), 0.7, 0.7, 2.6, RoyalLook.STONE, 8, false)
			mb.cylinder(Transform3D(Basis(), t + Vector3.UP * 2.6), 0.95, 0.0, 2.6, RoyalLook.ROOF_RED, 8)
	mb.posts().cylinder(Transform3D(Basis(), c + Vector3.UP * (h + 9.5)), 0.08, 0.05, 2.6, RoyalLook.WOOD_DARK, 5)
	mb.posts().box(Transform3D(Basis(), c + Vector3.UP * (h + 12.2)), Vector3(0.36, 0.36, 0.36), RoyalLook.GOLD)
	RoyalLook.pennant(kit.flags, c + Vector3.UP * (h + 12.0), 3.0, 1.2)
	kit.fires.append([c - xf.basis.z * (w * 0.5 + 3.0) + Vector3.UP * 4.0, 2.2, 16.0])
