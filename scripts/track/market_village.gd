class_name MarketVillage
extends RefCounted
## Vila do Mercado (Circuito Vale Real): a pista atravessa a rua da vila. Dos dois lados, atrás do
## muro de pedra:
## * a feira: barracas de toldo listrado com saia recortada, fundo de pano, balcão e mercadorias
##   (frutas e legumes, pães, panos, potes), coisas penduradas, lanterna, sacos e cestos; entre
##   elas, carroças, pilhas de barris e caixotes;
## * as casas, de quatro tipos sorteados, com recuos e alturas diferentes: a de enxaimel (reboco
##   claro com vigas escuras, andar de cima saliente sobre mísulas), a casa-torre (estreita, de
##   quatro andares, oitão para a rua), a de pedra (oitão em degraus) e a estalagem (com balcão,
##   tabuleta e bancos). Todas com janelas de caixilho, venezianas coloridas, floreiras, porta com
##   verga e degrau, águas-furtadas ou oitão com vigas, chaminé; algumas com um pano de brasão;
## * atrás delas, uma segunda fila esparsa de casebres, celeiros e hortas;
## * a Torre do Relógio, com o chafariz na pracinha ao lado; do outro lado da rua, mais adiante, o
##   poço coberto e a capela (torre do sino, rosácea, contrafortes, cemitério murado).
##
## Tudo acompanha a pista (posições por s e afastamento da barreira); nas curvas fechadas o lado de
## dentro fica sem casas (elas se atropelariam). A faixa entre as barracas e as casas é a rua dos
## pedestres (RoyalWorld.walk_lane): nada fica nela.

## Afastamento (m além da barreira) do meio das barracas, da frente das casas e da segunda fila.
const STALL_AT := 3.6
const HOUSE_FRONT := 9.5
const HOUSE_STEP := 13.0
const BACK_ROW := 23.5
const TIMBER := Color(0.25, 0.17, 0.12)
const DOOR := Color(0.36, 0.22, 0.13)
const PAVING := Color(0.55, 0.52, 0.48)
const SLATE := Color(0.38, 0.37, 0.45)
const GOODS := [Color(0.95, 0.5, 0.1), Color(0.85, 0.14, 0.12), Color(0.95, 0.8, 0.2), Color(0.45, 0.7, 0.2), Color(0.82, 0.62, 0.36),
	Color(0.55, 0.2, 0.55)]
const SHUTTERS := [Color(0.2, 0.42, 0.3), Color(0.56, 0.16, 0.14), Color(0.2, 0.32, 0.52), Color(0.44, 0.28, 0.15), Color(0.8, 0.62, 0.2)]
const FLOWERS := [Color(0.92, 0.2, 0.3), Color(0.98, 0.84, 0.2), Color(0.62, 0.3, 0.82), Color(0.97, 0.97, 0.97), Color(0.98, 0.5, 0.2)]
const CLOTHS := [Color(0.72, 0.1, 0.12), Color(0.4, 0.16, 0.6), Color(0.16, 0.36, 0.7), Color(0.9, 0.72, 0.2), Color(0.14, 0.5, 0.3), Color(0.93, 0.9, 0.82)]
const LEAF := Color(0.3, 0.52, 0.22)
const DETAILS := "res://scripts/track/royal_details.gd"


## Peças comuns do reino (carroça, cerca, casebre...): carregadas na hora (o script de lá usa esta
## classe; um preload aqui fecharia um ciclo).
static func _det() -> GDScript:
	return load(DETAILS) as GDScript


static func build(track: RaceTrack, terrain: TrackTerrain, parent: Node3D) -> void:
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
	var n := int(length / HOUSE_STEP)
	var step := length / n
	# Lugares marcados: a pracinha do chafariz (ao lado do relógio), o poço e a capela (do outro lado)
	var fountain_slot := clampi(int((clock_s + 25.0 - span.x) / step), 0, n - 1)
	var well_slot := clampi(int((clock_s + 92.0 - span.x) / step), 0, n - 1)
	var chapel_slot := clampi(int((clock_s + 188.0 - span.x) / step), 0, n - 2)
	for side: int in [1, -1]:
		var k := RaceTrack._si(side)
		for h in n:
			var s := span.x + (h + 0.5) * step
			var i := p.index_at(s)
			# Lado de dentro de curva fechada: sem construções
			var inner := p.curvature[i] * side
			var near_clock := side > 0 and absf(fposmod(s - clock_s + p.length * 0.5, p.length) - p.length * 0.5) < 13.0
			var straight := absf(p.curvature[i]) < 0.002
			if near_clock:
				continue
			if side > 0 and h == fountain_slot and straight:
				_fountain(kit, _frame(track, s, side, 12.6))
				for x: float in [-4.6, 4.6]:
					_bench(kit, _frame(track, s + x, side, 10.2), 0.0)
				continue
			if side < 0 and h == well_slot and straight:
				_well(kit, _frame(track, s, side, 11.6))
				_barrels(kit, _frame(track, s - 4.6, side, 12.4), rng)
				_bench(kit, _frame(track, s + 4.4, side, 10.6), 0.0)
				_stall(kit, _frame(track, s, side, STALL_AT), rng)
				continue
			if side < 0 and (h == chapel_slot or h == chapel_slot + 1) and straight:
				if h == chapel_slot:
					_chapel(kit, _frame(track, s + step * 0.5, side, 10.4), rng)
				_crates(kit, _frame(track, s + rng.randf_range(-3.0, 3.0), side, STALL_AT - 0.6), rng)
				continue
			if inner < 0.012:
				var roll := rng.randi() % 100
				var kind := 0 if roll < 52 else (1 if roll < 66 else (2 if roll < 82 else 3))
				_house(kit, _frame(track, s, side, HOUSE_FRONT + rng.randf_range(-0.2, 2.0)), rng, inner, kind)
				# Segunda fila: casebres, celeiros e hortas, só nos trechos retos
				if straight and rng.randf() < 0.55:
					_back_lot(kit, _frame(track, s + rng.randf_range(-2.5, 2.5), side, BACK_ROW + rng.randf_range(0.0, 2.5)), rng)
			if inner < 0.02:
				var pick := rng.randf()
				if pick < 0.74:
					_stall(kit, _frame(track, s + rng.randf_range(-1.5, 1.5), side, STALL_AT), rng)
				elif pick < 0.84:
					_crates(kit, _frame(track, s + rng.randf_range(-3.0, 3.0), side, STALL_AT - 0.6), rng)
				elif pick < 0.94:
					var cart_xf := _frame(track, s + rng.randf_range(-2.0, 2.0), side, STALL_AT - 0.2)
					_det().cart(kit, Transform3D(cart_xf.basis * Basis(Vector3.UP, rng.randf_range(-0.25, 0.25)), cart_xf.origin + Vector3.UP * 0.1), rng.randi() % 3)
				else:
					_barrels(kit, _frame(track, s + rng.randf_range(-2.0, 2.0), side, STALL_AT - 0.4), rng)
		# Calçamento de pedra do muro até o fundo das casas, em três faixas que acompanham o chão (um
		# plano só, na inclinação da pista, afundava no terreno de um lado e boiava do outro)
		var deep := HOUSE_FRONT + 13.0
		for i in track.span_indices(span.x - 4.0, span.y + 4.0):
			var j := p.wrap_index(i + 1)
			var e_i := p.half_width(i, side) + track.barrier[k][i] + 0.2
			var e_j := p.half_width(j, side) + track.barrier[k][j] + 0.2
			var col := PAVING if (i / 2) % 2 == 0 else PAVING.darkened(0.04)
			for q in 3:
				var d0 := deep * q / 3.0
				var d1 := deep * (q + 1) / 3.0
				paving.quad(_ground(track, terrain, i, side, e_i + d0), _ground(track, terrain, i, side, e_i + d1), _ground(track, terrain, j, side, e_j + d1),
					_ground(track, terrain, j, side, e_j + d0), col if q != 1 else col.darkened(0.03))
		# Sem árvores na faixa da vila
		var front := PackedVector2Array()
		var back := PackedVector2Array()
		for i in track.span_indices(span.x - 6.0, span.y + 6.0, 3):
			var a := track.edge_point(i, side, track.barrier[k][i])
			var b := track.edge_point(i, side, track.barrier[k][i] + RoyalWorld.VILLAGE_DEPTH + 6.0)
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


## Ponto do chão a `lat` m do eixo da pista no índice i, do lado `side` (um pouco acima do terreno).
static func _ground(track: RaceTrack, terrain: TrackTerrain, i: int, side: int, lat: float) -> Vector3:
	var p := track.path
	var q := p.points[i] + p.lefts[i] * (side * lat)
	if terrain != null:
		q.y = terrain.height_at(q.x, q.z) + 0.07
	return q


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


# ---------------------------------------------------------------------------
# Casas
# ---------------------------------------------------------------------------
## Janela na fachada (plano z do referencial): moldura de madeira, vidro aceso ou apagado,
## travessas, venezianas abertas dos lados e, com `flowers`, uma floreira embaixo.
static func _window(kit: RoyalLook.Kit, xf: Transform3D, c: Vector3, w: float, h: float, shutter: Color, lit: bool, flowers := false,
		rng: RandomNumberGenerator = null) -> void:
	var mb := kit.stone
	mb.box(xf * Transform3D(Basis(), c), Vector3(w + 0.22, h + 0.22, 0.1), TIMBER)
	kit.lights.box(xf * Transform3D(Basis(), c + Vector3(0.0, 0.0, -0.045)), Vector3(w, h, 0.06), Color(RoyalLook.WINDOW, 1.0 if lit else 0.0))
	mb.box(xf * Transform3D(Basis(), c + Vector3(0.0, 0.0, -0.08)), Vector3(0.07, h, 0.04), TIMBER)
	mb.box(xf * Transform3D(Basis(), c + Vector3(0.0, h * 0.12, -0.08)), Vector3(w, 0.07, 0.04), TIMBER)
	if shutter.a > 0.0:
		for sx: float in [-1.0, 1.0]:
			mb.posts().box(xf * Transform3D(Basis(), c + Vector3(sx * (w * 0.76 + 0.14), 0.0, -0.03)), Vector3(w * 0.48, h + 0.1, 0.06), shutter)
	if flowers and rng != null:
		mb.box(xf * Transform3D(Basis(), c + Vector3(0.0, -h * 0.5 - 0.24, -0.2)), Vector3(w + 0.3, 0.22, 0.32), DOOR)
		var col: Color = FLOWERS[rng.randi() % FLOWERS.size()]
		for q in 4:
			var at := xf * (c + Vector3(-w * 0.4 + q * w * 0.27, -h * 0.5 - 0.02, -0.22))
			mb.posts().blob(at, Vector3(0.2, 0.17, 0.18), col if q % 2 == 0 else LEAF, 5, 3)


## Porta com verga, degrau de pedra e puxador.
static func _door(kit: RoyalLook.Kit, xf: Transform3D, x: float, z: float, w := 1.2, h := 2.2, color := DOOR) -> void:
	var mb := kit.stone
	mb.box(xf * Transform3D(Basis(), Vector3(x, h * 0.5 + 0.1, z)), Vector3(w, h, 0.14), color)
	mb.box(xf * Transform3D(Basis(), Vector3(x, h + 0.22, z - 0.02)), Vector3(w + 0.5, 0.24, 0.22), TIMBER)
	for sx: float in [-1.0, 1.0]:
		mb.box(xf * Transform3D(Basis(), Vector3(x + sx * (w * 0.5 + 0.1), h * 0.5 + 0.1, z - 0.02)), Vector3(0.18, h, 0.2), TIMBER)
	mb.box(xf * Transform3D(Basis(), Vector3(x, 0.02, z - 0.34)), Vector3(w + 0.7, 0.24, 0.6), RoyalLook.STONE_LIGHT)
	kit.iron.box(xf * Transform3D(Basis(), Vector3(x + w * 0.3, h * 0.5, z - 0.09)), Vector3(0.08, 0.2, 0.05), RoyalLook.IRON)


## Trave inclinada no plano da fachada (z), de a até b (x, y).
static func _beam(mb: MeshBuilder, xf: Transform3D, a: Vector2, b: Vector2, z: float, thick := 0.18, color := TIMBER) -> void:
	var d := b - a
	var ang := atan2(d.y, d.x)
	mb.box(xf * Transform3D(Basis(Vector3.BACK, ang), Vector3((a.x + b.x) * 0.5, (a.y + b.y) * 0.5, z)), Vector3(d.length(), thick, 0.1), color)


## Casa da rua. kind: 0 = enxaimel, 1 = casa-torre (estreita e alta), 2 = de pedra (oitão em
## degraus), 3 = estalagem (larga, com balcão). `inner` > 0 = lado de dentro de uma curva (mais
## estreita). A frente fica em z = 0 do referencial, olhando para -Z.
static func _house(kit: RoyalLook.Kit, xf: Transform3D, rng: RandomNumberGenerator, inner: float, kind := 0) -> void:
	var narrow := 0.8 if inner > 0.004 else 1.0
	var w := rng.randf_range(8.5, 11.5) * narrow
	var d := rng.randf_range(7.5, 9.5)
	var floors := 2 if rng.randf() < 0.7 else 3
	var along := rng.randf() < 0.55
	var rise_k := 0.48
	var jut := 0.45
	match kind:
		1:
			w = rng.randf_range(6.2, 7.4) * narrow
			floors = 4
			along = false
			rise_k = 0.8
		2:
			w = rng.randf_range(8.0, 10.0) * narrow
			floors = 2 if rng.randf() < 0.5 else 3
			along = false
			rise_k = 0.62
			jut = 0.0
		3:
			w = rng.randf_range(10.8, 12.2) * narrow
			floors = 3
			along = true
	var ground_h := 3.4
	var upper_h := 2.9 * (floors - 1)
	var plaster := RoyalLook.PLASTER.darkened(rng.randf_range(0.0, 0.1))
	var tint := rng.randf()
	if tint < 0.22:
		plaster = Color(0.92, 0.8, 0.62)
	elif tint < 0.34:
		plaster = Color(0.86, 0.74, 0.66)
	elif tint < 0.42:
		plaster = Color(0.8, 0.84, 0.8)
	var shutter: Color = SHUTTERS[rng.randi() % SHUTTERS.size()]
	var mb := kit.stone
	var smooth := mb.posts()
	var stone_house := kind == 2
	var wall := RoyalLook.STONE_LIGHT.darkened(rng.randf_range(0.0, 0.08))
	# Térreo: pedra na base, reboco em cima (a casa de pedra é toda de cantaria)
	mb.box(xf * Transform3D(Basis(), Vector3(0.0, 0.35, d * 0.5)), Vector3(w, 2.7, d), RoyalLook.STONE)
	if stone_house:
		mb.box(xf * Transform3D(Basis(), Vector3(0.0, 1.7 + (ground_h - 1.7) * 0.5, d * 0.5)), Vector3(w - 0.06, ground_h - 1.7, d - 0.06), wall)
	else:
		smooth.box(xf * Transform3D(Basis(), Vector3(0.0, 1.7 + (ground_h - 1.7) * 0.5, d * 0.5)), Vector3(w - 0.1, ground_h - 1.7, d - 0.1), plaster)
	# Andares de cima, salientes
	var uw := w + jut * 2.0
	var ud := d + jut
	var z_front := -jut - 0.04
	if stone_house:
		mb.box(xf * Transform3D(Basis(), Vector3(0.0, ground_h + upper_h * 0.5, d * 0.5)), Vector3(uw, upper_h, ud), wall)
		mb.box(xf * Transform3D(Basis(), Vector3(0.0, ground_h, d * 0.5)), Vector3(uw + 0.2, 0.22, ud + 0.2), RoyalLook.STONE_DARK)
	else:
		smooth.box(xf * Transform3D(Basis(), Vector3(0.0, ground_h + upper_h * 0.5, d * 0.5 - jut * 0.5)), Vector3(uw, upper_h, ud), plaster)
		mb.box(xf * Transform3D(Basis(), Vector3(0.0, ground_h, d * 0.5 - jut * 0.5)), Vector3(uw + 0.12, 0.26, ud + 0.12), TIMBER)
	var panels := maxi(int(uw / 2.4), 2)
	if not stone_house:
		# Enxaimel na frente e nas laterais: esteios, travessas, uma diagonal por pano, mísulas
		for q in panels + 1:
			var x := -uw * 0.5 + uw * q / panels
			mb.box(xf * Transform3D(Basis(), Vector3(x, ground_h + upper_h * 0.5, z_front)), Vector3(0.2, upper_h, 0.1), TIMBER)
			mb.box(xf * Transform3D(Basis(Vector3.RIGHT, -0.7), Vector3(clampf(x, -w * 0.5 + 0.1, w * 0.5 - 0.1), ground_h - 0.3, -jut * 0.5)), Vector3(0.16, 0.16, 0.8), TIMBER)
		for sx: float in [-1.0, 1.0]:
			for q in 3:
				var z := -jut + ud * q / 2.0
				mb.box(xf * Transform3D(Basis(), Vector3(sx * (uw * 0.5 + 0.03), ground_h + upper_h * 0.5, z)), Vector3(0.1, upper_h, 0.2), TIMBER)
	for fl in floors - 1:
		var y0 := ground_h + 2.9 * fl
		if not stone_house:
			mb.box(xf * Transform3D(Basis(), Vector3(0.0, y0 + 2.8, z_front)), Vector3(uw, 0.2, 0.1), TIMBER)
		for q in panels:
			var x0 := -uw * 0.5 + uw * q / panels
			var x1 := -uw * 0.5 + uw * (q + 1) / panels
			if q % 2 == 0 or stone_house:
				_window(kit, xf, Vector3((x0 + x1) * 0.5, y0 + 1.6, z_front - 0.03), 1.0, 1.3, shutter, rng.randf() < 0.4, fl == 0 and rng.randf() < 0.45, rng)
				if stone_house:
					mb.box(xf * Transform3D(Basis(), Vector3((x0 + x1) * 0.5, y0 + 0.85, z_front - 0.08)), Vector3(1.5, 0.14, 0.24), RoyalLook.STONE_LIGHT)
			else:
				_beam(mb, xf, Vector2(x0 + 0.1, y0 + 0.25), Vector2(x1 - 0.1, y0 + 2.7), z_front)
	# Porta e janelas do térreo
	var door_x := -w * 0.22 if rng.randf() < 0.5 else w * 0.22
	_door(kit, xf, door_x, -0.06, 1.25, 2.25, DOOR.darkened(rng.randf_range(0.0, 0.2)))
	_window(kit, xf, Vector3(-door_x, 1.75, -0.07), 1.5, 1.15, shutter, rng.randf() < 0.5, rng.randf() < 0.5, rng)
	if w > 9.6:
		_window(kit, xf, Vector3(door_x * 2.05, 1.75, -0.07), 0.9, 1.15, Color(0, 0, 0, 0), rng.randf() < 0.4)
	# Telhado
	var roof := (RoyalLook.ROOF_TILE if rng.randf() < 0.6 else RoyalLook.ROOF_RED).darkened(rng.randf_range(0.0, 0.14))
	if stone_house or rng.randf() < 0.12:
		roof = SLATE.darkened(rng.randf_range(0.0, 0.1))
	var top := ground_h + upper_h
	var zc := d * 0.5 - jut * 0.5
	var rx := xf * Transform3D(Basis() if along else Basis(Vector3.UP, PI * 0.5), Vector3(0.0, top, zc))
	var rw := (uw if along else ud) + 1.0
	var rd := (ud if along else uw) + 1.0
	var rise := rd * rise_k
	RoyalCastle.gable(mb, rx, rw, rd, rise, roof, wall if stone_house else plaster)
	# Cumeeira
	if along:
		mb.box(xf * Transform3D(Basis(), Vector3(0.0, top + rise + 0.04, zc)), Vector3(rw + 0.1, 0.16, 0.22), roof.darkened(0.25))
	else:
		mb.box(xf * Transform3D(Basis(), Vector3(0.0, top + rise + 0.04, zc)), Vector3(0.22, 0.16, rw + 0.1), roof.darkened(0.25))
	var zg := zc - rw * 0.5 - 0.04
	if along:
		# Águas-furtadas na água da frente
		var dormers := 1 if w < 9.5 else 2
		for q in dormers:
			var x := (q - (dormers - 1) * 0.5) * w * 0.42
			var t := 0.34
			var zs := lerpf(zc - rd * 0.5, zc, t)
			var ys := top + rise * t
			smooth.box(xf * Transform3D(Basis(), Vector3(x, ys + 0.5, zs + 0.5)), Vector3(1.5, 1.5, 1.6), plaster)
			RoyalCastle.gable(mb, xf * Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(x, ys + 1.25, zs + 0.45)), 2.0, 1.9, 0.75, roof, plaster)
			_window(kit, xf, Vector3(x, ys + 0.62, zs - 0.32), 0.8, 0.8, Color(0, 0, 0, 0), rng.randf() < 0.5)
	elif stone_house:
		# Oitão em degraus (de pedra) com um óculo aceso
		var steps := 5
		for q in steps:
			var f0 := float(q) / steps
			for sx: float in [-1.0, 1.0]:
				var x := sx * rd * 0.5 * (1.0 - f0 - 0.5 / steps)
				mb.box(xf * Transform3D(Basis(), Vector3(x, top + rise * f0 + rise * 0.5 / steps + 0.3, zg + 0.16)), Vector3(rd * 0.5 / steps + 0.06, rise / steps + 0.9, 0.44), wall)
		mb.box(xf * Transform3D(Basis(), Vector3(0.0, top + rise + 0.5, zg + 0.16)), Vector3(0.9, 1.2, 0.44), wall)
		kit.lights.cylinder(xf * Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3(0.0, top + rise * 0.42, zg - 0.02)), 0.5, 0.5, 0.06, Color(RoyalLook.WINDOW, 1.0 if rng.randf() < 0.6 else 0.0), 10)
	else:
		# Oitão para a rua: tabeiras nas beiradas, pendural, linha e a janelinha do sótão
		var hx := rd * 0.5
		_beam(mb, xf, Vector2(-hx, top - 0.05), Vector2(0.0, top + rise - 0.05), zg, 0.26)
		_beam(mb, xf, Vector2(hx, top - 0.05), Vector2(0.0, top + rise - 0.05), zg, 0.26)
		mb.box(xf * Transform3D(Basis(), Vector3(0.0, top + rise * 0.5, zg)), Vector3(0.2, rise, 0.1), TIMBER)
		mb.box(xf * Transform3D(Basis(), Vector3(0.0, top + rise * 0.5, zg)), Vector3(rd * 0.5, 0.2, 0.1), TIMBER)
		mb.box(xf * Transform3D(Basis(), Vector3(0.0, top + 0.06, zg)), Vector3(rd, 0.22, 0.1), TIMBER)
		for sx: float in [-1.0, 1.0]:
			_beam(mb, xf, Vector2(sx * hx * 0.5, top + 0.1), Vector2(sx * hx * 0.1, top + rise * 0.48), zg, 0.16)
		_window(kit, xf, Vector3(0.0, top + rise * 0.24, zg - 0.03), 0.8, 0.9, Color(0, 0, 0, 0), rng.randf() < 0.5)
	# Chaminé com capelo
	if rng.randf() < 0.75:
		var cx := uw * 0.28 * (1.0 if rng.randf() < 0.5 else -1.0)
		var ch := (rise * 0.75 + 1.3) if along else (rise * 0.5 + 1.2)
		mb.box(xf * Transform3D(Basis(), Vector3(cx, top + ch * 0.5, d * 0.62)), Vector3(0.9, ch, 0.9), RoyalLook.STONE_DARK)
		mb.box(xf * Transform3D(Basis(), Vector3(cx, top + ch + 0.1, d * 0.62)), Vector3(1.15, 0.2, 1.15), RoyalLook.STONE_LIGHT)
	# Estalagem: balcão no primeiro andar, tabuleta grande, lanterna, bancos e barris
	if kind == 3:
		var by := ground_h + 0.16
		mb.box(xf * Transform3D(Basis(), Vector3(0.0, by, -jut - 0.6)), Vector3(uw - 1.0, 0.14, 1.1), RoyalLook.WOOD)
		mb.box(xf * Transform3D(Basis(), Vector3(0.0, by + 0.95, -jut - 1.1)), Vector3(uw - 1.0, 0.1, 0.1), RoyalLook.WOOD_DARK)
		var posts := int((uw - 1.0) / 0.7)
		for q in posts + 1:
			var x := -(uw - 1.0) * 0.5 + (uw - 1.0) * q / posts
			mb.box(xf * Transform3D(Basis(), Vector3(x, by + 0.5, -jut - 1.1)), Vector3(0.07, 0.9, 0.07), RoyalLook.WOOD_DARK)
		for sx: float in [-1.0, 1.0]:
			mb.box(xf * Transform3D(Basis(Vector3.RIGHT, -0.8), Vector3(sx * (uw * 0.5 - 0.8), by - 0.5, -jut - 0.5)), Vector3(0.14, 0.14, 1.3), TIMBER)
		_sign(kit, xf, Vector3(w * 0.5 - 0.6, 3.25, -jut - 0.75), true)
		_bench(kit, Transform3D(xf.basis, xf * Vector3(-door_x * 1.0, 0.1, -0.7)), 0.0)
		barrel(kit, xf * Vector3(w * 0.5 - 0.5, 0.1, -0.6))
		barrel(kit, xf * Vector3(w * 0.5 - 1.3, 0.1, -0.5), 0.85)
	elif rng.randf() < 0.45:
		_sign(kit, xf, Vector3(w * 0.42 * (1.0 if door_x < 0.0 else -1.0), 3.0, -jut - 0.6), false)
	# Um pano de brasão pendurado na fachada (algumas casas) e vasos na porta
	if kind != 3 and rng.randf() < 0.28:
		RoyalLook.hanging(kit.cloth, xf * Vector3(uw * 0.3 * (1.0 if door_x > 0.0 else -1.0), ground_h + minf(upper_h, 2.9) - 0.15, z_front - 0.14), xf.basis.x * -1.0, 1.0, 2.5,
			RoyalLook.RED if rng.randf() < 0.6 else RoyalLook.PURPLE)
	if rng.randf() < 0.4:
		for sx: float in [-1.0, 1.0]:
			var pot := xf * Vector3(door_x + sx * 1.15, 0.1, -0.5)
			smooth.cylinder(Transform3D(Basis(), pot), 0.2, 0.28, 0.42, Color(0.66, 0.36, 0.22), 7)
			smooth.blob(pot + Vector3.UP * 0.62, Vector3(0.32, 0.3, 0.32), LEAF if sx < 0.0 else FLOWERS[rng.randi() % FLOWERS.size()], 6, 4, 0.2)


## Tabuleta pendurada num braço de ferro, perpendicular à fachada (`big` = a da estalagem, com um
## emblema dourado e uma lanterna).
static func _sign(kit: RoyalLook.Kit, xf: Transform3D, at: Vector3, big: bool) -> void:
	var mb := kit.stone
	var arm := xf * at
	kit.iron.box(Transform3D(xf.basis, arm + xf.basis.z * 0.3), Vector3(0.06, 0.06, 1.2), RoyalLook.IRON)
	var sz := 1.2 if big else 0.9
	var hh := 0.9 if big else 0.7
	mb.box(Transform3D(xf.basis, arm - Vector3.UP * (hh * 0.5 + 0.2) - xf.basis.z * 0.12), Vector3(0.08, hh, sz), RoyalLook.WOOD)
	if big:
		for sx: float in [-1.0, 1.0]:
			kit.iron.cylinder(Transform3D(Basis(xf.basis.y, xf.basis.x * sx, xf.basis.z), arm - Vector3.UP * (hh * 0.5 + 0.2) - xf.basis.z * 0.12 + xf.basis.x * sx * 0.045),
				0.3, 0.3, 0.02, RoyalLook.GOLD, 8)
		kit.lights.box(Transform3D(xf.basis, arm - xf.basis.z * 0.55 - Vector3.UP * 0.26), Vector3(0.22, 0.3, 0.22), Color(1.0, 0.82, 0.5, 1.0))
		kit.iron.box(Transform3D(xf.basis, arm - xf.basis.z * 0.55 - Vector3.UP * 0.08), Vector3(0.28, 0.06, 0.28), RoyalLook.IRON)


## Banco de madeira (comprido no X do referencial).
static func _bench(kit: RoyalLook.Kit, xf: Transform3D, yaw: float) -> void:
	var b := Transform3D(xf.basis * Basis(Vector3.UP, yaw), xf.origin)
	kit.stone.box(b * Transform3D(Basis(), Vector3(0.0, 0.5, 0.0)), Vector3(1.9, 0.1, 0.46), RoyalLook.WOOD)
	for sx: float in [-0.75, 0.75]:
		kit.stone.box(b * Transform3D(Basis(), Vector3(sx, 0.24, 0.0)), Vector3(0.1, 0.46, 0.4), RoyalLook.WOOD_DARK)


## Segunda fila: um casebre, um celeiro ou um telheiro, às vezes com horta e cerca.
static func _back_lot(kit: RoyalLook.Kit, xf: Transform3D, rng: RandomNumberGenerator) -> void:
	var det := _det()
	var lot := Transform3D(xf.basis * Basis(Vector3.UP, rng.randf_range(-0.2, 0.2)), xf.origin)
	var roll := rng.randf()
	if roll < 0.55:
		det.cottage(kit, lot, rng.randf_range(6.0, 7.6), rng.randf_range(5.0, 6.0), rng.randf_range(2.7, 3.2), RoyalLook.PLASTER.darkened(rng.randf_range(0.0, 0.12)),
			(RoyalLook.ROOF_TILE if rng.randf() < 0.6 else RoyalLook.ROOF_RED).darkened(rng.randf_range(0.0, 0.15)), true, true, rng.randf() < 0.5, 3.0)
	elif roll < 0.85:
		det.cottage(kit, lot, rng.randf_range(7.0, 9.0), rng.randf_range(5.6, 6.6), rng.randf_range(3.2, 3.8), RoyalLook.WOOD.darkened(rng.randf_range(0.0, 0.15)),
			Color(0.74, 0.6, 0.3), false, false, false, 3.0)
	else:
		det.cottage(kit, lot, rng.randf_range(5.0, 6.0), rng.randf_range(4.4, 5.0), 2.6, RoyalLook.STONE_LIGHT, SLATE, false, true, rng.randf() < 0.5, 3.0)
	# Horta: canteiros de couve entre a casa da frente e esta
	if rng.randf() < 0.6:
		for row in 2:
			for q in 5:
				kit.stone.posts().blob(xf * Vector3(-3.2 + q * 1.0, 0.2, -2.0 - row * 1.1), Vector3(0.34, 0.24, 0.34), LEAF.lightened(0.1 * (q % 2)), 5, 3, 0.2)
	if rng.randf() < 0.5:
		det.fence(kit, [xf * Vector3(-5.0, 0.0, -0.8), xf * Vector3(-5.0, 0.0, -3.6), xf * Vector3(-1.5, 0.0, -3.9), xf * Vector3(2.0, 0.0, -3.9), xf * Vector3(5.0, 0.0, -3.6)], 1.0)


# ---------------------------------------------------------------------------
# Feira
# ---------------------------------------------------------------------------
## Barraca de feira: quatro esteios, toldo listrado inclinado para a rua com a saia recortada,
## fundo de pano, balcão com as mercadorias (sorteadas: frutas, pães, panos ou potes), coisas
## penduradas na trave da frente, lanterna e sacos ao lado.
static func _stall(kit: RoyalLook.Kit, xf: Transform3D, rng: RandomNumberGenerator) -> void:
	var w := rng.randf_range(3.6, 4.6)
	var d := 2.6
	var pal: Array = RoyalLook.AWNINGS[rng.randi() % RoyalLook.AWNINGS.size()]
	var mb := kit.stone
	var smooth := mb.posts()
	for x: float in [-w * 0.5, w * 0.5]:
		smooth.box(xf * Transform3D(Basis(), Vector3(x, 1.25, -d * 0.5)), Vector3(0.12, 2.5, 0.12), RoyalLook.WOOD_DARK)
		smooth.box(xf * Transform3D(Basis(), Vector3(x, 1.55, d * 0.5)), Vector3(0.12, 3.1, 0.12), RoyalLook.WOOD_DARK)
	smooth.box(xf * Transform3D(Basis(), Vector3(0.0, 2.44, -d * 0.5)), Vector3(w + 0.2, 0.1, 0.1), RoyalLook.WOOD_DARK)
	# Toldo em listras (mais alto atrás), com a saia em bicos na frente
	var stripes := 8
	for q in stripes:
		var x0 := -w * 0.5 - 0.3 + (w + 0.6) * q / stripes
		var x1 := -w * 0.5 - 0.3 + (w + 0.6) * (q + 1) / stripes
		var col: Color = pal[q % 2]
		kit.roof.quad(xf * Vector3(x0, 2.5, -d * 0.5 - 0.5), xf * Vector3(x1, 2.5, -d * 0.5 - 0.5), xf * Vector3(x1, 3.1, d * 0.5 + 0.2),
			xf * Vector3(x0, 3.1, d * 0.5 + 0.2), col, xf.basis * Vector3(0, 1, -0.2))
		kit.roof.quad(xf * Vector3(x0, 2.5, -d * 0.5 - 0.5), xf * Vector3(x1, 2.5, -d * 0.5 - 0.5), xf * Vector3(x1, 2.24, -d * 0.5 - 0.52),
			xf * Vector3(x0, 2.24, -d * 0.5 - 0.52), col.darkened(0.08), -xf.basis.z)
		kit.roof.tri(xf * Vector3(x0, 2.24, -d * 0.5 - 0.52), xf * Vector3(x1, 2.24, -d * 0.5 - 0.52), xf * Vector3((x0 + x1) * 0.5, 1.96, -d * 0.5 - 0.52),
			col.darkened(0.08), -xf.basis.z)
	# Fundo de pano
	kit.roof.quad(xf * Vector3(-w * 0.5, 0.9, d * 0.5), xf * Vector3(w * 0.5, 0.9, d * 0.5), xf * Vector3(w * 0.5, 3.05, d * 0.5), xf * Vector3(-w * 0.5, 3.05, d * 0.5),
		(pal[0] as Color).darkened(0.3), -xf.basis.z)
	# Balcão
	mb.box(xf * Transform3D(Basis(), Vector3(0.0, 0.5, -d * 0.25)), Vector3(w - 0.3, 1.0, 1.0), RoyalLook.WOOD)
	mb.box(xf * Transform3D(Basis(), Vector3(0.0, 1.04, -d * 0.25)), Vector3(w - 0.1, 0.08, 1.2), RoyalLook.WOOD_LIGHT)
	var kind := rng.randi() % 4
	var heaps := int(w / 0.9)
	for q in heaps:
		var x := -w * 0.5 + 0.6 + (w - 1.2) * q / maxi(heaps - 1, 1)
		match kind:
			0:
				# Frutas e legumes em cestos rasos
				var col: Color = GOODS[rng.randi() % GOODS.size()]
				mb.box(xf * Transform3D(Basis(), Vector3(x, 1.16, -d * 0.25)), Vector3(0.66, 0.16, 0.8), RoyalLook.STRAW.darkened(0.25))
				for g in 5:
					var o := Vector3(x + rng.randf_range(-0.2, 0.2), 1.3 + (0.12 if g == 4 else 0.0), -d * 0.25 + rng.randf_range(-0.24, 0.24))
					mb.blob(xf * o, Vector3(0.15, 0.14, 0.15), col, 6, 4, 0.2)
			1:
				# Pães: redondos e compridos
				for g in 3:
					var o := Vector3(x + rng.randf_range(-0.2, 0.2), 1.2 + 0.1 * g, -d * 0.25 + rng.randf_range(-0.25, 0.25))
					smooth.blob(xf * o, Vector3(0.3, 0.12, 0.16) if g % 2 == 0 else Vector3(0.2, 0.13, 0.2), Color(0.8, 0.56, 0.28).darkened(0.1 * g), 6, 4, 0.2)
			2:
				# Rolos de pano
				for g in 2:
					var col: Color = CLOTHS[rng.randi() % CLOTHS.size()]
					var c := xf * Vector3(x, 1.2 + g * 0.22, -d * 0.25 - 0.45)
					smooth.cylinder(Transform3D(Basis(xf.basis.x, xf.basis.z, -xf.basis.y), c), 0.13, 0.13, 0.9, col, 7)
			_:
				# Potes e jarros
				var jar := PackedVector2Array([Vector2(0.1, 0.0), Vector2(0.2, 0.12), Vector2(0.2, 0.26), Vector2(0.1, 0.4), Vector2(0.14, 0.46)])
				smooth.lathe(Transform3D(Basis(), xf * Vector3(x, 1.08, -d * 0.25 + rng.randf_range(-0.2, 0.2))), jar, Color(0.7, 0.38, 0.22).darkened(rng.randf_range(0.0, 0.3)), 7)
	# Penduradas na trave: réstias, linguiças, ervas (ou panos, na barraca de panos)
	for q in 5:
		var x := -w * 0.5 + 0.5 + (w - 1.0) * q / 4.0
		var hang := xf * Vector3(x, 2.36, -d * 0.5 - 0.02)
		if kind == 2:
			var col: Color = CLOTHS[(q + rng.randi() % 3) % CLOTHS.size()]
			kit.roof.quad(hang + xf.basis.x * -0.3, hang + xf.basis.x * 0.3, hang + xf.basis.x * 0.3 - Vector3.UP * 0.9, hang + xf.basis.x * -0.3 - Vector3.UP * 0.9, col, -xf.basis.z)
		elif q % 2 == 0:
			for g in 3:
				smooth.blob(hang - Vector3.UP * (0.14 + g * 0.18), Vector3(0.08, 0.1, 0.08), [Color(0.95, 0.93, 0.85), Color(0.6, 0.2, 0.14), LEAF][(q / 2 + kind) % 3], 5, 3)
	# Lanterna num dos esteios da frente
	var lamp := xf * Vector3(w * 0.5 + 0.02, 2.05, -d * 0.5 - 0.16)
	kit.lights.box(Transform3D(xf.basis, lamp), Vector3(0.2, 0.26, 0.2), Color(1.0, 0.82, 0.5, 1.0))
	kit.iron.box(Transform3D(xf.basis, lamp + Vector3.UP * 0.17), Vector3(0.26, 0.06, 0.26), RoyalLook.IRON)
	# No chão: abóboras, sacos, um cesto e um barril
	for g in rng.randi_range(1, 3):
		mb.blob(xf * Vector3(w * 0.5 + 0.5 + g * 0.5, 0.26, -d * 0.2 + rng.randf_range(-0.4, 0.4)), Vector3(0.34, 0.26, 0.34), GOODS[0], 8, 5, 0.25)
	for g in rng.randi_range(0, 2):
		smooth.blob(xf * Vector3(-w * 0.5 - 0.5 - g * 0.6, 0.32, -d * 0.4), Vector3(0.34, 0.32, 0.3), Color(0.9, 0.86, 0.74).darkened(0.06 * g), 6, 4, 0.22)
	if rng.randf() < 0.5:
		smooth.cylinder(Transform3D(Basis(), xf * Vector3(0.6, 0.0, -d * 0.5 - 0.5)), 0.32, 0.4, 0.4, RoyalLook.STRAW.darkened(0.3), 8)
		smooth.blob(xf * Vector3(0.6, 0.44, -d * 0.5 - 0.5), Vector3(0.34, 0.14, 0.34), GOODS[rng.randi() % GOODS.size()], 6, 3)
	barrel(kit, xf * Vector3(-w * 0.5 - 0.7, 0.0, 0.2))


static func barrel(kit: RoyalLook.Kit, at: Vector3, size := 1.0) -> void:
	var prof := PackedVector2Array([Vector2(0.3, 0.0), Vector2(0.38, 0.3), Vector2(0.4, 0.5), Vector2(0.38, 0.7), Vector2(0.3, 1.0)])
	for k in prof.size():
		prof[k] *= size
	kit.stone.posts().lathe(Transform3D(Basis(), at), prof, RoyalLook.WOOD, 10)
	kit.stone.posts().cylinder(Transform3D(Basis(), at + Vector3.UP * 0.96 * size), 0.3 * size, 0.3 * size, 0.04 * size, RoyalLook.WOOD_DARK, 10)
	for y: float in [0.2, 0.8]:
		kit.iron.cylinder(Transform3D(Basis(), at + Vector3.UP * y * size), 0.385 * size, 0.385 * size, 0.06 * size, RoyalLook.IRON, 10, false)


## Pilha de barris: três em pé e um em cima.
static func _barrels(kit: RoyalLook.Kit, xf: Transform3D, rng: RandomNumberGenerator) -> void:
	for q in 3:
		barrel(kit, xf * Vector3(-0.8 + q * 0.82, 0.1, 0.12 * (q % 2)), rng.randf_range(0.95, 1.1))
	barrel(kit, xf * Vector3(-0.4, 1.12, 0.06), 0.9)
	if rng.randf() < 0.6:
		kit.stone.posts().blob(xf * Vector3(1.9, 0.38, 0.1), Vector3(0.4, 0.34, 0.34), Color(0.9, 0.86, 0.74), 6, 4, 0.22)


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


# ---------------------------------------------------------------------------
# Praça: chafariz, poço e capela
# ---------------------------------------------------------------------------
## Chafariz da pracinha: tanque de pedra octogonal com água, coluna com duas bacias e o leão
## dourado no alto.
static func _fountain(kit: RoyalLook.Kit, xf: Transform3D) -> void:
	var mb := kit.stone
	var smooth := mb.posts()
	var det := _det()
	var base := Transform3D(xf.basis, xf.origin + Vector3.UP * 0.1)
	mb.cylinder(base.translated(Vector3.UP * -0.6), 3.5, 3.5, 0.75, RoyalLook.STONE_DARK, 8)
	det.ring(mb, base.translated(Vector3.UP * 0.15), 3.0, 2.6, 0.75, RoyalLook.STONE_LIGHT, 8)
	smooth.cylinder(base.translated(Vector3.UP * 0.15), 2.62, 2.62, 0.5, Color(0.3, 0.56, 0.78), 8)
	var col := PackedVector2Array([Vector2(0.5, 0.0), Vector2(0.42, 0.6), Vector2(0.3, 1.7), Vector2(1.25, 2.0), Vector2(1.3, 2.14), Vector2(0.3, 2.2), Vector2(0.22, 3.1),
		Vector2(0.7, 3.3), Vector2(0.74, 3.42), Vector2(0.2, 3.46), Vector2(0.16, 3.9)])
	smooth.lathe(base.translated(Vector3.UP * 0.4), col, RoyalLook.STONE_LIGHT, 10)
	# Fios d'água caindo das bacias (colunas finas e claras) e o leão dourado
	for q in 4:
		var a := q * PI * 0.5 + 0.4
		var dir := Vector3(cos(a), 0.0, sin(a))
		smooth.cylinder(Transform3D(Basis(), base.origin + dir * 1.24 + Vector3.UP * 0.6), 0.05, 0.05, 1.9, Color(0.75, 0.9, 0.98), 4, false)
	kit.iron.blob(base.origin + Vector3.UP * 4.5, Vector3(0.3, 0.36, 0.5), RoyalLook.GOLD, 7, 5)
	kit.iron.blob(base.origin + Vector3.UP * 4.86 - xf.basis.z * 0.42, Vector3(0.24, 0.24, 0.24), RoyalLook.GOLD.lightened(0.1), 7, 5)
	# Degrau em volta
	mb.cylinder(base.translated(Vector3.UP * -0.6), 4.2, 4.2, 0.62, RoyalLook.STONE, 8)


## Poço coberto: boca de pedra, dois esteios, telhadinho de duas águas, sarilho, corda e balde.
static func _well(kit: RoyalLook.Kit, xf: Transform3D) -> void:
	var mb := kit.stone
	var smooth := mb.posts()
	var det := _det()
	var base := Transform3D(xf.basis, xf.origin + Vector3.UP * 0.1)
	mb.cylinder(base.translated(Vector3.UP * -0.5), 2.0, 2.0, 0.56, RoyalLook.STONE, 10)
	det.ring(mb, base, 1.3, 0.95, 1.0, RoyalLook.STONE_LIGHT, 10)
	smooth.cylinder(base.translated(Vector3.UP * 0.2), 0.96, 0.96, 0.1, Color(0.08, 0.1, 0.14), 10)
	for sx: float in [-1.2, 1.2]:
		smooth.box(base * Transform3D(Basis(), Vector3(sx, 1.6, 0.0)), Vector3(0.16, 3.2, 0.16), RoyalLook.WOOD_DARK)
	RoyalCastle.gable(mb, base * Transform3D(Basis(), Vector3(0.0, 3.1, 0.0)), 3.4, 2.4, 1.0, RoyalLook.ROOF_TILE, RoyalLook.WOOD)
	det.rod(smooth, base * Vector3(-1.5, 2.3, 0.0), base * Vector3(1.3, 2.3, 0.0), 0.09, 0.09, RoyalLook.WOOD, 6)
	det.rod(smooth, base * Vector3(-1.5, 2.3, 0.0), base * Vector3(-1.5, 1.9, 0.3), 0.03, 0.03, RoyalLook.IRON, 4)
	det.rod(smooth, base * Vector3(0.2, 2.3, 0.0), base * Vector3(0.2, 1.3, 0.0), 0.02, 0.02, Color(0.62, 0.5, 0.32), 4, false)
	smooth.cylinder(base * Transform3D(Basis(), Vector3(0.2, 1.0, 0.0)), 0.18, 0.22, 0.34, RoyalLook.WOOD, 7)


## Capela da vila: nave de pedra com o oitão para a rua (porta em arco, rosácea, cruz), janelas
## altas e contrafortes dos lados, a torre do sino com flecha de ardósia, e o cemitério murado.
static func _chapel(kit: RoyalLook.Kit, xf: Transform3D, rng: RandomNumberGenerator) -> void:
	var mb := kit.stone
	var w := 9.4
	var d := 16.0
	var h := 7.4
	var wall := RoyalLook.STONE_LIGHT
	mb.box(xf * Transform3D(Basis(), Vector3(0.0, h * 0.5 - 1.5, d * 0.5)), Vector3(w, h + 3.0, d), wall)
	mb.box(xf * Transform3D(Basis(), Vector3(0.0, 0.2, d * 0.5)), Vector3(w + 0.5, 1.4, d + 0.5), RoyalLook.STONE_DARK)
	var rise := 5.6
	RoyalCastle.gable(mb, xf * Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(0.0, h, d * 0.5)), d + 1.0, w + 1.0, rise, SLATE, wall)
	# Fachada: porta em arco com aduelas, rosácea e a cruz no alto do oitão
	mb.box(xf * Transform3D(Basis(), Vector3(0.0, 1.9, -0.52)), Vector3(3.0, 3.8, 0.2), RoyalLook.STONE_DARK)
	mb.box(xf * Transform3D(Basis(), Vector3(0.0, 1.75, -0.6)), Vector3(2.2, 3.5, 0.14), DOOR)
	mb.cylinder(xf * Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3(0.0, 3.5, -0.5)), 1.5, 1.5, 0.2, RoyalLook.STONE_DARK, 12)
	mb.cylinder(xf * Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3(0.0, 3.5, -0.62)), 1.1, 1.1, 0.12, DOOR, 12)
	mb.box(xf * Transform3D(Basis(), Vector3(0.0, 0.04, -1.0)), Vector3(3.6, 0.3, 1.0), RoyalLook.STONE_LIGHT)
	kit.iron.cylinder(xf * Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3(0.0, 7.3, -0.5)), 1.5, 1.5, 0.1, RoyalLook.GOLD.darkened(0.3), 12)
	kit.lights.cylinder(xf * Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3(0.0, 7.3, -0.6)), 1.25, 1.25, 0.06, Color(0.95, 0.75, 0.5, 1.0), 12)
	for q in 4:
		kit.iron.box(xf * Transform3D(Basis(Vector3.BACK, q * PI * 0.25), Vector3(0.0, 7.3, -0.68)), Vector3(2.5, 0.08, 0.04), RoyalLook.GOLD.darkened(0.3))
	kit.iron.box(xf * Transform3D(Basis(), Vector3(0.0, h + rise + 0.9, -0.3)), Vector3(0.14, 1.8, 0.14), RoyalLook.GOLD)
	kit.iron.box(xf * Transform3D(Basis(), Vector3(0.0, h + rise + 1.2, -0.3)), Vector3(0.9, 0.14, 0.14), RoyalLook.GOLD)
	# Lados: janelas altas e contrafortes
	for sx: float in [-1.0, 1.0]:
		for q in 4:
			var z := 2.2 + q * 3.8
			if q < 3:
				kit.lights.box(xf * Transform3D(Basis(), Vector3(sx * (w * 0.5 + 0.03), 4.2, z + 1.9)), Vector3(0.08, 3.0, 0.9), Color(0.95, 0.75, 0.5, 1.0 if (q + int(sx)) % 2 == 0 else 0.0))
				mb.box(xf * Transform3D(Basis(), Vector3(sx * (w * 0.5 + 0.03), 2.6, z + 1.9)), Vector3(0.2, 0.16, 1.2), RoyalLook.STONE_DARK)
			mb.box(xf * Transform3D(Basis(), Vector3(sx * (w * 0.5 + 0.55), 2.0, z)), Vector3(1.1, 7.0, 0.9), RoyalLook.STONE)
			mb.box(xf * Transform3D(Basis(Vector3.BACK, sx * 0.5), Vector3(sx * (w * 0.5 + 0.45), 5.9, z)), Vector3(1.3, 0.5, 0.92), RoyalLook.STONE_DARK)
	# Torre do sino no canto da frente
	var tw := 4.4
	var th := 16.0
	var tc := xf * Vector3(-w * 0.5 - tw * 0.5 + 0.6, 0.0, tw * 0.5 - 0.4)
	mb.box(Transform3D(xf.basis, tc + Vector3.UP * (th * 0.5 - 1.5)), Vector3(tw, th + 3.0, tw), wall, RoyalLook.STONE_LIGHT)
	for y: float in [th * 0.6, th]:
		mb.box(Transform3D(xf.basis, tc + Vector3.UP * y), Vector3(tw + 0.6, 0.5, tw + 0.6), RoyalLook.STONE_DARK)
	for q in 4:
		var b := xf.basis * Basis(Vector3.UP, q * PI * 0.5)
		var n := -b.z
		mb.box(Transform3D(b, tc + n * (tw * 0.5 + 0.02) + Vector3.UP * (th * 0.8)), Vector3(1.3, 2.6, 0.1), Color(0.09, 0.08, 0.09))
		kit.lights.box(Transform3D(b, tc + n * (tw * 0.5 + 0.03) + Vector3.UP * (th * 0.36)), Vector3(0.5, 1.6, 0.08), Color(RoyalLook.WINDOW, 1.0 if q % 2 == 0 else 0.0))
	kit.iron.blob(tc + Vector3.UP * (th * 0.8), Vector3(0.7, 0.8, 0.7), RoyalLook.GOLD.darkened(0.25), 8, 5)
	mb.cylinder(Transform3D(xf.basis * Basis(Vector3.UP, PI * 0.25), tc + Vector3.UP * (th + 0.25)), tw * 0.8, 0.0, 8.5, SLATE, 4)
	kit.iron.box(Transform3D(xf.basis, tc + Vector3.UP * (th + 9.3)), Vector3(0.12, 1.6, 0.12), RoyalLook.GOLD)
	kit.iron.box(Transform3D(xf.basis, tc + Vector3.UP * (th + 9.6)), Vector3(0.8, 0.12, 0.12), RoyalLook.GOLD)
	# Cemitério: muro baixo do outro lado, com lápides e cruzes
	var yard_x := w * 0.5 + 1.4
	for e: Array in [[Vector3(yard_x + 3.6, 0.5, 1.0), Vector3(7.2, 1.2, 0.5)], [Vector3(yard_x + 7.2, 0.5, 7.0), Vector3(0.5, 1.2, 12.5)]]:
		mb.box(xf * Transform3D(Basis(), e[0]), e[1], RoyalLook.STONE)
	for q in 7:
		var at := xf * Vector3(yard_x + 1.2 + (q % 3) * 2.1 + rng.randf_range(-0.3, 0.3), 0.1, 3.4 + (q / 3) * 3.4 + rng.randf_range(-0.4, 0.4))
		if q % 3 == 1:
			mb.box(Transform3D(xf.basis, at + Vector3.UP * 0.7), Vector3(0.14, 1.4, 0.14), RoyalLook.STONE_LIGHT)
			mb.box(Transform3D(xf.basis, at + Vector3.UP * 1.0), Vector3(0.7, 0.14, 0.14), RoyalLook.STONE_LIGHT)
		else:
			mb.box(Transform3D(xf.basis * Basis(Vector3.RIGHT, rng.randf_range(-0.12, 0.12)), at + Vector3.UP * 0.45), Vector3(0.7, 0.9, 0.18), RoyalLook.STONE_DARK, RoyalLook.STONE_LIGHT)


## Torre do Relógio: torre de pedra quadrada com passagem em arco embaixo, quatro mostradores no
## alto, telhado pontudo vermelho e ponteira dourada; cordões de pedra, contrafortes nos cantos,
## o escudo do leão e panos de brasão na frente.
static func _clock_tower(kit: RoyalLook.Kit, xf: Transform3D) -> void:
	var mb := kit.stone
	var w := 7.0
	var h := 24.0
	var c := xf * Vector3(0.0, 0.0, w * 0.5)
	mb.box(Transform3D(xf.basis, c + Vector3.UP * (h * 0.5 - 2.0)), Vector3(w, h + 4.0, w), RoyalLook.STONE, RoyalLook.STONE_LIGHT)
	mb.box(Transform3D(xf.basis, c + Vector3.UP * 1.0), Vector3(w + 0.8, 2.0, w + 0.8), RoyalLook.STONE_DARK)
	# Cornijas
	for y: float in [h * 0.3, h * 0.62, h]:
		mb.box(Transform3D(xf.basis, c + Vector3.UP * y), Vector3(w + 0.9, 0.7 if y > h * 0.5 else 0.4, w + 0.9), RoyalLook.STONE_LIGHT)
	# Contrafortes nos quatro cantos, até o primeiro cordão
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			mb.box(Transform3D(xf.basis, c + xf.basis.x * sx * w * 0.5 + xf.basis.z * sz * w * 0.5 + Vector3.UP * (h * 0.15)), Vector3(1.3, h * 0.3 + 2.0, 1.3), RoyalLook.STONE_DARK)
	# Porta em arco (escura) na frente, o escudo, panos e janelas
	var front := c - xf.basis.z * (w * 0.5 + 0.02)
	mb.box(Transform3D(xf.basis, front + Vector3.UP * 1.9), Vector3(2.2, 3.4, 0.12), MarketVillage.DOOR)
	mb.cylinder(Transform3D(xf.basis * Basis(Vector3.RIGHT, -PI * 0.5), front + Vector3.UP * 3.6 + xf.basis.z * 0.04), 1.1, 1.1, 0.12, MarketVillage.DOOR, 12)
	RoyalLook.shield(kit, front + Vector3.UP * 6.2 - xf.basis.z * 0.1, -xf.basis.z, Vector3.UP, 1.5)
	for sx: float in [-1.0, 1.0]:
		RoyalLook.hanging(kit.cloth, front + xf.basis.x * sx * 2.3 + Vector3.UP * 13.6 - xf.basis.z * 0.08, xf.basis.x * -1.0, 1.3, 3.4, RoyalLook.PURPLE if sx < 0.0 else RoyalLook.RED)
		RoyalLook.torch(kit, front + xf.basis.x * sx * 1.9 + Vector3.UP * 3.0, -xf.basis.z, false)
	for y: float in [9.6, 13.0]:
		kit.lights.box(Transform3D(xf.basis, front - xf.basis.z * 0.02 + Vector3.UP * y), Vector3(1.0, 2.2, 0.08), Color(RoyalLook.WINDOW, 1.0))
		mb.box(Transform3D(xf.basis, front - xf.basis.z * 0.06 + Vector3.UP * (y - 1.2)), Vector3(1.5, 0.16, 0.24), RoyalLook.STONE_LIGHT)
	# Mostradores nos quatro lados: disco claro, aro dourado, ponteiros e as marcas das horas
	for q in 4:
		var b := xf.basis * Basis(Vector3.UP, q * PI * 0.5)
		var n := -b.z
		var face := c + n * (w * 0.5 + 0.06) + Vector3.UP * (h * 0.82)
		var disc := Transform3D(Basis(b.x, n, b.x.cross(n)), face)
		kit.iron.cylinder(disc, 2.4, 2.4, 0.12, RoyalLook.GOLD.darkened(0.15), 20)
		kit.lights.cylinder(disc.translated(n * 0.1), 2.1, 2.1, 0.06, Color(1.0, 0.96, 0.84, 1.0), 20)
		for m in 12:
			var mark := b * Basis(Vector3.BACK, m * TAU / 12.0)
			kit.iron.box(Transform3D(mark, face + n * 0.2 + mark.y * 1.8), Vector3(0.1, 0.34 if m % 3 == 0 else 0.2, 0.04), RoyalLook.IRON)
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
