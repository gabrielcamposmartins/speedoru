extends RefCounted
## Detalhes do tema ao longo do Circuito Vale Real (pista medieval): cada trecho da volta ganha um
## lugar com a cara do nome dele, atrás da barreira e sem colisão (só cenário):
## * Esses da Floresta e Curva do Lenhador: pilhas de toras, tocos com machado, cavalete de serrar,
##   a cabana e o acampamento do lenhador, uma capelinha de beira de estrada e torres de vigia;
## * Descida do Vale e Esses do Vale: círculo de pedras erguidas, ovelhas num cercado com o abrigo
##   do pastor, a ruína de uma torre antiga;
## * Curva da Muralha: os restos da muralha velha (panos quebrados, torre em ruína, blocos caídos);
## * Grampo do Castelo: o acampamento do cerco (trabuco, tendas da guarda, fogueira, armas);
## * Descida da Mina: o garimpo (guincho, trilhos com vagonetes de minério e cristais, madeira);
## * Reta da Colheita: a fazenda (celeiro, trigais, espantalhos, carroça de feno);
## * Curva do Ferreiro: a forja (telheiro, fornalha com brasa, bigorna, rebolo, armas prontas);
## * Subida do Moinho: a casa do moleiro, sacos de farinha e a carroça;
## * Reta das Bandeiras: o campo do torneio (fileira de mastros com bandeiras, pavilhões listrados,
##   a liça, o camarote, estafermo, cavaletes de lanças e escudos);
## * Curva da Coroa: a Coroa do Reino, dourada, num pedestal de pedra no fim da reta.
##
## Tudo feito de peças simples no estilo do resto (RoyalLook.Kit / MeshBuilder), fundido em poucas
## malhas (um Kit para tudo). Cada lugar reserva o chão dele contra as árvores
## (track.add_wide_footprint). Sem class_name: quem usa carrega com preload (RoyalProps).

const CANVAS := Color(0.9, 0.86, 0.74)
const THATCH := Color(0.74, 0.6, 0.3)
const WHEAT := Color(0.93, 0.74, 0.2)
const SLATE := Color(0.38, 0.37, 0.45)
const ROCK := Color(0.57, 0.56, 0.54)
const ROPE := Color(0.62, 0.5, 0.32)
const WOOL := Color(0.95, 0.94, 0.9)
const LEAF := Color(0.3, 0.52, 0.22)
const TENT_COLORS := [[Color(0.76, 0.12, 0.13), Color(0.96, 0.93, 0.85)], [Color(0.42, 0.18, 0.62), Color(0.97, 0.82, 0.3)],
	[Color(0.16, 0.36, 0.7), Color(0.96, 0.93, 0.85)], [Color(0.78, 0.13, 0.13), Color(0.97, 0.82, 0.3)],
	[Color(0.14, 0.5, 0.3), Color(0.97, 0.82, 0.3)], [Color(0.42, 0.18, 0.62), Color(0.96, 0.93, 0.85)]]
const FLAG_COLORS := [Color(0.78, 0.1, 0.12), Color(0.98, 0.78, 0.2), Color(0.42, 0.16, 0.62), Color(0.16, 0.38, 0.72), Color(0.95, 0.93, 0.88)]

## Quanto a Coroa do Reino é maior que o desenho-base dela (o pedestal com a coroa fica com ~18 m).
const CROWN_SCALE := 1.6

## Lugares: [nome, s (m), lado (+1 = esquerda, -1 = direita), afastamento (m além do que já está
## construído naquele ponto)]. A ordem é a da volta.
const SITES := [
	["lenha", 305.0, 1, 5.0],
	["cabana", 588.0, -1, 7.0],
	["capelinha", 618.0, 1, 4.5],
	["vigia_floresta", 772.0, -1, 5.0],
	["vigia_vale", 932.0, 1, 5.0],
	["pedras", 958.0, -1, 13.0],
	["lenhador", 1078.0, 1, 6.0],
	["muralha_velha", 1375.0, 1, 8.0],
	["cerco", 1640.0, 1, 3.0],
	["garimpo", 1838.0, 1, 6.0],
	["ovelhas", 3032.0, 1, 6.0],
	["ruina", 3048.0, -1, 12.0],
	["capelinha_vale", 3200.0, -1, 4.5],
	["fazenda", 3330.0, -1, 6.0],
	["trigal", 3470.0, -1, 4.0],
	["forja", 3674.0, -1, 6.0],
	["moleiro", 3780.0, 1, 7.0],
	["vigia_moinho", 3950.0, -1, 5.0],
	["torneio", 4250.0, -1, 5.0],
	["coroa", 4472.0, 1, 8.0],
]

static var _track: RaceTrack
static var _t: TrackTerrain


static func build(track: RaceTrack, _world: RoyalWorld, terrain: TrackTerrain, root: Node3D) -> void:
	_track = track
	_t = terrain
	var kit := RoyalLook.Kit.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 90417
	for e: Array in SITES:
		var s: float = e[1]
		var side: int = e[2]
		var d: float = e[3]
		match str(e[0]):
			"lenha":
				_lumber_stack(kit, s, side, d, rng)
			"cabana":
				_woodcutter_hut(kit, s, side, d, rng)
			"capelinha", "capelinha_vale":
				_wayside(kit, s, side, d)
			"vigia_floresta", "vigia_vale", "vigia_moinho":
				_watch_post(kit, s, side, d)
			"pedras":
				_stone_circle(kit, s, side, d, rng)
			"lenhador":
				_lumber_camp(kit, s, side, d, rng)
			"muralha_velha":
				_old_wall(kit, s, side, d, rng)
			"cerco":
				_siege_camp(kit, s, side, d, rng)
			"garimpo":
				_diggings(kit, s, side, d, rng)
			"ovelhas":
				_sheep_fold(kit, s, side, d, rng)
			"ruina":
				_ruin(kit, s, side, d, rng)
			"fazenda":
				_farm(kit, s, side, d, rng)
			"trigal":
				_wheat_fields(kit, s, side, d, rng)
			"forja":
				_forge(kit, s, side, d, rng)
			"moleiro":
				_miller(kit, s, side, d, rng)
			"torneio":
				_tourney(kit, s, side, d, rng)
			"coroa":
				_crown(kit, s, side, d)
	kit.commit(root, "Details")
	_track = null
	_t = null


# ---------------------------------------------------------------------------
# Referenciais
# ---------------------------------------------------------------------------
## Referencial de um lugar a `d` m além de tudo o que está construído em s, do lado `side`: origem
## no chão (altura do terreno), +Z para longe da pista (a frente das coisas olha para -Z, para a
## pista), +Y para cima e +X ao longo da pista.
static func _site(s: float, side: int, d: float, yaw := 0.0, scale := 1.0) -> Transform3D:
	var p := _track.path
	var i := p.index_at(s)
	var out := p.lefts[i] * float(side)
	out = Vector3(out.x, 0.0, out.z).normalized()
	var o := p.points[i] + out * (_track.structure_extent(i, side) + d)
	o.y = _t.height_at(o.x, o.z)
	var along := Vector3.UP.cross(out).normalized()
	return Transform3D((Basis(along, Vector3.UP, out) * Basis(Vector3.UP, yaw)).scaled(Vector3.ONE * scale), o)


## Referencial no chão em (x, z) do referencial `xf` (a altura é a do terreno ali), girado de `yaw`
## e ampliado de `scale` (as peças feitas nele saem maiores).
static func _at(xf: Transform3D, x: float, z: float, yaw := 0.0, scale := 1.0) -> Transform3D:
	var q := xf * Vector3(x, 0.0, z)
	q.y = _t.height_at(q.x, q.z)
	return Transform3D((xf.basis * Basis(Vector3.UP, yaw)).scaled(Vector3.ONE * scale), q)


## Ponto no chão em (x, z) do referencial `xf`.
static func _gp(xf: Transform3D, x: float, z: float) -> Vector3:
	var q := xf * Vector3(x, 0.0, z)
	q.y = _t.height_at(q.x, q.z)
	return q


## Reserva contra as árvores a faixa da pista de s0 a s1 do lado `side`, da barreira até `depth` m
## além do que está construído (a linha de árvores junto da cerca esconderia o lugar).
static func _clear(s0: float, s1: float, side: int, depth: float) -> void:
	var p := _track.path
	var k := RaceTrack._si(side)
	var front := PackedVector2Array()
	var back := PackedVector2Array()
	for i in _track.span_indices(s0, s1, 2):
		var a := _track.edge_point(i, side, _track.barrier[k][i])
		var b := p.points[i] + p.lefts[i] * (side * (_track.structure_extent(i, side) + depth))
		front.append(Vector2(a.x, a.z))
		back.append(Vector2(b.x, b.z))
	back.reverse()
	front.append_array(back)
	_track.add_wide_footprint(front)


# ---------------------------------------------------------------------------
# Peças
# ---------------------------------------------------------------------------
## Vara/tronco de a até b (raio r0 em a, r1 em b; a tampa fica em b).
static func rod(mb: MeshBuilder, a: Vector3, b: Vector3, r0: float, r1: float, color: Color, sides := 6, caps := true) -> void:
	var d := b - a
	var length := d.length()
	if length < 0.001:
		return
	var y := d / length
	var x := y.cross(Vector3.UP)
	if x.length_squared() < 1e-6:
		x = Vector3.RIGHT
	x = x.normalized()
	mb.cylinder(Transform3D(Basis(x, y, x.cross(y)), a), r0, r1, length, color, sides, caps)


## Tora deitada de a até b, com as duas pontas fechadas (claras, como madeira cortada).
static func log_piece(mb: MeshBuilder, a: Vector3, b: Vector3, r: float, color: Color, sides := 7) -> void:
	var dir := (b - a).normalized()
	rod(mb, a, b, r, r, color, sides, false)
	rod(mb, b - dir * 0.02, b + dir * 0.02, r, r * 0.98, RoyalLook.WOOD_LIGHT.lightened(0.15), sides)
	rod(mb, a + dir * 0.02, a - dir * 0.02, r, r * 0.98, RoyalLook.WOOD_LIGHT.lightened(0.15), sides)


## Pilha de toras em pirâmide (deitadas ao longo do X de `xf`), com estacas dos lados.
static func log_pile(kit: RoyalLook.Kit, xf: Transform3D, rows := 3, length := 4.0, r := 0.3) -> void:
	var mb := kit.stone.posts()
	for row in rows:
		var n := rows - row
		for k in n:
			var c := xf * Vector3(0.0, r + row * r * 1.74, (k - (n - 1) * 0.5) * r * 2.02)
			var shade := fposmod(sin(k * 3.7 + row * 1.9 + xf.origin.x) * 9.1, 1.0)
			var jut := (shade - 0.5) * 0.3
			log_piece(mb, c - xf.basis.x * (length * 0.5 - jut), c + xf.basis.x * (length * 0.5 + jut), r, RoyalLook.WOOD.darkened(0.18 * shade))
	for sz: float in [-1.0, 1.0]:
		for sx: float in [-0.3, 0.3]:
			var base := xf * Vector3(sx * length, 0.0, sz * (rows * r * 1.02 + 0.1))
			rod(mb, base - Vector3.UP * 0.4, base + Vector3.UP * (rows * r * 1.1 + 0.3), 0.07, 0.06, RoyalLook.WOOD_DARK, 5)


## Toco de árvore; com `axe`, um machado cravado nele.
static func stump(kit: RoyalLook.Kit, at: Vector3, r := 0.45, h := 0.6, axe := false) -> void:
	var mb := kit.stone.posts()
	mb.cylinder(Transform3D(Basis(), at - Vector3.UP * 0.3), r * 1.15, r, h + 0.3, RoyalLook.WOOD_DARK, 8, false)
	mb.cylinder(Transform3D(Basis(), at + Vector3.UP * h), r, r, 0.02, RoyalLook.WOOD_LIGHT.lightened(0.1), 8)
	if axe:
		var head := at + Vector3(0.05, h + 0.12, 0.0)
		rod(mb, head, head + Vector3(0.55, 0.62, 0.1), 0.035, 0.03, RoyalLook.WOOD, 5)
		kit.iron.box(Transform3D(Basis(Vector3.BACK, -0.7), head + Vector3(-0.04, 0.02, 0.0)), Vector3(0.1, 0.34, 0.06), RoyalLook.STEEL)


## Cavalete de serrar com uma tora em cima.
static func sawhorse(kit: RoyalLook.Kit, xf: Transform3D) -> void:
	var mb := kit.stone.posts()
	for sx: float in [-0.8, 0.8]:
		for sz: float in [-1.0, 1.0]:
			rod(mb, xf * Vector3(sx, 0.0, sz * 0.5), xf * Vector3(sx, 1.05, -sz * 0.16), 0.06, 0.05, RoyalLook.WOOD_DARK, 5)
	rod(mb, xf * Vector3(-0.8, 0.62, 0.0), xf * Vector3(0.8, 0.62, 0.0), 0.04, 0.04, RoyalLook.WOOD_DARK, 5)
	log_piece(mb, xf * Vector3(-1.5, 1.08, 0.0), xf * Vector3(1.3, 1.08, 0.0), 0.2, RoyalLook.WOOD)
	# Serra: lâmina com dois cabos
	kit.iron.box(xf * Transform3D(Basis(Vector3.RIGHT, 0.5), Vector3(0.3, 1.5, 0.12)), Vector3(1.5, 0.02, 0.16), RoyalLook.STEEL.lightened(0.2))


## Cerca rústica de mourões e duas varas, de ponto em ponto (no chão).
static func fence(kit: RoyalLook.Kit, pts: Array, h := 1.1) -> void:
	var mb := kit.stone.posts()
	for k in pts.size():
		var a: Vector3 = pts[k]
		rod(mb, a - Vector3.UP * 0.3, a + Vector3.UP * (h + 0.12), 0.08, 0.07, RoyalLook.WOOD_DARK, 5)
		if k + 1 < pts.size():
			var b: Vector3 = pts[k + 1]
			for y: float in [h * 0.5, h * 0.92]:
				rod(mb, a + Vector3.UP * y, b + Vector3.UP * y, 0.045, 0.045, RoyalLook.WOOD, 4, false)


## Casebre: paredes (de pedra, de tábuas ou, com `smooth`, de reboco), telhado de duas águas com
## beiral (cumeeira ao longo do X), porta e janela na frente (-Z), chaminé opcional. A fundação
## desce `sink` m (terreno inclinado). Devolve a altura da cumeeira.
static func cottage(kit: RoyalLook.Kit, xf: Transform3D, w: float, d: float, wall_h: float, wall: Color, roof: Color,
		smooth := false, chimney := true, lit := true, sink := 2.5) -> float:
	var mb := kit.stone
	var body := mb.posts() if smooth else mb
	body.box(xf * Transform3D(Basis(), Vector3(0.0, (wall_h - sink) * 0.5, d * 0.5)), Vector3(w, wall_h + sink, d), wall)
	if smooth:
		# Embasamento de pedra e cunhais de madeira
		mb.box(xf * Transform3D(Basis(), Vector3(0.0, 0.3 - sink * 0.5, d * 0.5)), Vector3(w + 0.16, 0.9 + sink, d + 0.16), RoyalLook.STONE)
		for sx: float in [-1.0, 1.0]:
			for z: float in [0.0, d]:
				mb.box(xf * Transform3D(Basis(), Vector3(sx * w * 0.5, wall_h * 0.5 + 0.4, z)), Vector3(0.2, wall_h - 0.8, 0.2), MarketVillage.TIMBER)
		mb.box(xf * Transform3D(Basis(), Vector3(0.0, wall_h - 0.1, -0.02)), Vector3(w, 0.2, 0.14), MarketVillage.TIMBER)
	var rise := d * 0.52
	RoyalCastle.gable(mb, xf * Transform3D(Basis(), Vector3(0.0, wall_h, d * 0.5)), w + 0.9, d + 1.0, rise, roof, wall)
	# Porta com verga e janela com caixilho
	mb.box(xf * Transform3D(Basis(), Vector3(-w * 0.2, 1.0, -0.05)), Vector3(1.05, 2.0, 0.14), MarketVillage.DOOR)
	mb.box(xf * Transform3D(Basis(), Vector3(-w * 0.2, 2.08, -0.06)), Vector3(1.4, 0.18, 0.18), MarketVillage.TIMBER)
	var wc := xf * Vector3(w * 0.22, 1.55, -0.05)
	mb.box(Transform3D(xf.basis, wc), Vector3(1.2, 1.1, 0.1), MarketVillage.TIMBER)
	kit.lights.box(Transform3D(xf.basis, wc - xf.basis.z * 0.04), Vector3(0.96, 0.86, 0.06), Color(RoyalLook.WINDOW, 1.0 if lit else 0.0))
	mb.box(Transform3D(xf.basis, wc - xf.basis.z * 0.07), Vector3(0.07, 0.86, 0.04), MarketVillage.TIMBER)
	if chimney:
		mb.box(xf * Transform3D(Basis(), Vector3(w * 0.3, wall_h + rise * 0.6, d * 0.62)), Vector3(0.8, rise + 1.3, 0.8), RoyalLook.STONE_DARK)
	return wall_h + rise


## Carroça de duas rodas (comprida no X de `xf`), com os varais apoiados no chão. load: 0 = feno,
## 1 = barris, 2 = sacos, 3 = toras, 4 = vazia.
static func cart(kit: RoyalLook.Kit, xf: Transform3D, load := 0) -> void:
	var mb := kit.stone
	var smooth := mb.posts()
	mb.box(xf * Transform3D(Basis(), Vector3(0.0, 0.92, 0.0)), Vector3(2.6, 0.12, 1.4), RoyalLook.WOOD)
	for sz: float in [-1.0, 1.0]:
		mb.box(xf * Transform3D(Basis(), Vector3(0.0, 1.22, sz * 0.68)), Vector3(2.6, 0.5, 0.07), RoyalLook.WOOD_LIGHT)
		# Roda: aro, cubo e raios
		var c := xf * Vector3(0.1, 0.62, sz * 0.86)
		var ax := xf.basis.z * sz
		rod(smooth, c - ax * 0.05, c + ax * 0.05, 0.62, 0.62, RoyalLook.WOOD_DARK, 12)
		rod(smooth, c + ax * 0.04, c + ax * 0.14, 0.14, 0.1, RoyalLook.IRON, 6)
		for q in 4:
			var dir := xf.basis * Vector3(cos(q * PI * 0.25), sin(q * PI * 0.25), 0.0)
			rod(smooth, c + ax * 0.07 - dir * 0.56, c + ax * 0.07 + dir * 0.56, 0.035, 0.035, RoyalLook.WOOD_LIGHT, 4, false)
	for sx: float in [-1.3, 1.3]:
		mb.box(xf * Transform3D(Basis(), Vector3(sx, 1.22, 0.0)), Vector3(0.07, 0.5, 1.4), RoyalLook.WOOD_LIGHT)
	for sz: float in [-0.45, 0.45]:
		rod(smooth, xf * Vector3(1.3, 0.9, sz), xf * Vector3(3.3, 0.12, sz), 0.05, 0.045, RoyalLook.WOOD_DARK, 5)
	match load:
		0:
			smooth.blob(xf * Vector3(0.0, 1.55, 0.0), Vector3(1.45, 0.85, 0.85), RoyalLook.STRAW, 8, 5, 0.25)
			smooth.blob(xf * Vector3(-0.3, 2.05, 0.05), Vector3(0.9, 0.5, 0.6), RoyalLook.STRAW.lightened(0.08), 7, 4, 0.2)
		1:
			for q in 3:
				MarketVillage.barrel(kit, xf * Vector3(-0.8 + q * 0.8, 0.98, 0.0), 0.95)
		2:
			for q in 5:
				smooth.blob(xf * Vector3(-0.9 + q * 0.45, 1.25 + (0.3 if q % 2 == 1 else 0.0), 0.15 * (q % 3 - 1)), Vector3(0.36, 0.26, 0.42), CANVAS.darkened(0.06 * (q % 3)), 7, 4, 0.2)
		3:
			for q in 3:
				log_piece(smooth, xf * Vector3(-1.6, 1.2 + (0.36 if q == 2 else 0.0), (q - 0.5) * 0.44 if q < 2 else 0.0),
					xf * Vector3(1.6, 1.2 + (0.36 if q == 2 else 0.0), (q - 0.5) * 0.44 if q < 2 else 0.0), 0.21, RoyalLook.WOOD)


## Saco de pano no chão.
static func sack(kit: RoyalLook.Kit, at: Vector3, size := 1.0, color := CANVAS) -> void:
	kit.stone.posts().blob(at + Vector3.UP * 0.3 * size, Vector3(0.36, 0.34, 0.3) * size, color, 7, 4, 0.22)
	kit.stone.posts().blob(at + Vector3.UP * 0.66 * size, Vector3(0.12, 0.1, 0.12) * size, color.darkened(0.1), 5, 3)


## Tenda de torneio redonda, listrada: parede, teto em cone, saia recortada e flâmula.
static func pavilion(kit: RoyalLook.Kit, xf: Transform3D, r := 3.0, pal: Array = TENT_COLORS[0], sides := 12) -> void:
	var mb := kit.stone.posts()
	var wall_h := 2.3
	var top := xf * Vector3(0.0, wall_h + r * 0.95, 0.0)
	for k in sides:
		var a0 := TAU * k / sides
		var a1 := TAU * (k + 1) / sides
		var d0 := Vector3(cos(a0), 0.0, sin(a0))
		var d1 := Vector3(cos(a1), 0.0, sin(a1))
		var col: Color = pal[k % 2]
		var n := xf.basis * (d0 + d1)
		# (a porta fica virada para -Z: um pano escuro entreaberto)
		var door := (d0 + d1).normalized().z < -0.96
		mb.quad(xf * (d0 * r - Vector3.UP * 0.4), xf * (d1 * r - Vector3.UP * 0.4), xf * (d1 * r + Vector3.UP * wall_h), xf * (d0 * r + Vector3.UP * wall_h),
			Color(0.16, 0.1, 0.1) if door else col, n)
		var e0 := xf * (d0 * r * 1.1 + Vector3.UP * wall_h)
		var e1 := xf * (d1 * r * 1.1 + Vector3.UP * wall_h)
		mb.tri(e0, e1, top, col, n + xf.basis.y)
		# Saia: um triângulo pendurado por gomo, na outra cor
		mb.tri(e0, e1, (e0 + e1) * 0.5 - Vector3.UP * 0.5, pal[(k + 1) % 2], n)
	rod(mb, top - Vector3.UP * 0.3, top + Vector3.UP * 1.5, 0.05, 0.04, RoyalLook.WOOD_DARK, 5)
	mb.blob(top + Vector3.UP * 1.56, Vector3(0.14, 0.14, 0.14), RoyalLook.GOLD, 6, 4)
	RoyalLook.pennant(kit.flags, top + Vector3.UP * 1.4, 1.9, 0.7, pal[0])


## Barraca de campanha (duas águas até o chão), comprida no Z de `xf`, com a boca em -Z.
static func ridge_tent(kit: RoyalLook.Kit, xf: Transform3D, w := 2.6, l := 3.4, h := 2.0, color := CANVAS) -> void:
	var mb := kit.stone.posts()
	var a := xf * Vector3(-w * 0.5, -0.3, 0.0)
	var b := xf * Vector3(w * 0.5, -0.3, 0.0)
	var c := xf * Vector3(w * 0.5, -0.3, l)
	var e := xf * Vector3(-w * 0.5, -0.3, l)
	var r0 := xf * Vector3(0.0, h, 0.0)
	var r1 := xf * Vector3(0.0, h, l)
	mb.quad(a, e, r1, r0, color, xf.basis * Vector3(-1, 0.7, 0))
	mb.quad(b, c, r1, r0, color.darkened(0.07), xf.basis * Vector3(1, 0.7, 0))
	mb.tri(e, c, r1, color.darkened(0.12), xf.basis.z)
	# Boca: dois panos abertos e o escuro de dentro
	mb.tri(a, b, r0, Color(0.13, 0.1, 0.09), -xf.basis.z)
	mb.tri(a, xf * Vector3(-w * 0.16, -0.3, -0.05), r0 - xf.basis.z * 0.05, color.darkened(0.04), -xf.basis.z)
	mb.tri(b, xf * Vector3(w * 0.16, -0.3, -0.05), r0 - xf.basis.z * 0.05, color.darkened(0.04), -xf.basis.z)
	rod(mb, r0 - xf.basis.z * 0.1 - Vector3.UP * (h + 0.3), r0 - xf.basis.z * 0.1 + Vector3.UP * 0.35, 0.045, 0.04, RoyalLook.WOOD_DARK, 5)


## Mastro com bandeira comprida tremulando e ponteira dourada (base no chão).
static func flag_mast(kit: RoyalLook.Kit, base: Vector3, h := 9.0, color := RoyalLook.RED, flag := 4.2) -> void:
	var mb := kit.stone.posts()
	mb.cylinder(Transform3D(Basis(), base - Vector3.UP * 0.4), 0.15, 0.09, h + 0.4, RoyalLook.WOOD_DARK, 6)
	mb.blob(base + Vector3.UP * (h + 0.14), Vector3(0.22, 0.22, 0.22), RoyalLook.GOLD, 6, 4)
	RoyalLook.pennant(kit.flags, base + Vector3.UP * (h - 0.1), flag, flag * 0.42, color)


## Fogueira: pedras em roda, lenha, brasa e chama (com `light`, uma luz de fogo à noite).
static func campfire(kit: RoyalLook.Kit, at: Vector3, light := false) -> void:
	var mb := kit.stone.posts()
	for k in 7:
		var a := TAU * k / 7.0
		mb.blob(at + Vector3(cos(a) * 0.62, 0.1, sin(a) * 0.62), Vector3(0.2, 0.15, 0.2), ROCK.darkened(0.1 * (k % 3)), 6, 4)
	for k in 3:
		var a := TAU * k / 3.0 + 0.4
		log_piece(mb, at + Vector3(cos(a) * 0.5, 0.1, sin(a) * 0.5), at + Vector3(-cos(a) * 0.2, 0.42, -sin(a) * 0.2), 0.08, RoyalLook.WOOD_DARK, 5)
	kit.embers.cylinder(Transform3D(Basis(), at + Vector3.UP * 0.06), 0.42, 0.42, 0.05, Color(1.0, 0.42, 0.08), 8)
	RoyalLook.flame(kit.flames, at + Vector3.UP * 0.1, 0.85, 1.1, at.x)
	if light:
		kit.fires.append([at + Vector3.UP * 1.0, 2.2, 15.0])


## Torre de vigia de madeira: quatro pernas abertas com travas em X, plataforma com guarda-corpo,
## telhadinho, escada de mão e uma flâmula.
static func watchtower(kit: RoyalLook.Kit, xf: Transform3D, h := 8.5) -> void:
	var mb := kit.stone
	var smooth := mb.posts()
	var foot := 1.9
	var head := 1.3
	var corners := [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]
	for k in 4:
		var c: Vector2 = corners[k]
		var n: Vector2 = corners[(k + 1) % 4]
		var b0 := xf * Vector3(c.x * foot, -0.6, c.y * foot)
		var t0 := xf * Vector3(c.x * head, h, c.y * head)
		var b1 := xf * Vector3(n.x * foot, 0.3, n.y * foot)
		var t1 := xf * Vector3(n.x * head, h - 0.3, n.y * head)
		rod(smooth, b0, t0, 0.2, 0.15, RoyalLook.WOOD_DARK, 6)
		# Travas: um X em cada face, em dois lances
		var m0 := b0.lerp(t0, 0.5)
		var m1 := b1.lerp(t1, 0.5)
		rod(smooth, b0 + Vector3.UP * 0.9, m1, 0.08, 0.08, RoyalLook.WOOD, 4, false)
		rod(smooth, m0, t1, 0.08, 0.08, RoyalLook.WOOD, 4, false)
		rod(smooth, m0, m1, 0.08, 0.08, RoyalLook.WOOD, 4, false)
		# Guarda-corpo e esteios do telhado
		var p0 := xf * Vector3(c.x * (head + 0.35), h + 0.12, c.y * (head + 0.35))
		var p1 := xf * Vector3(n.x * (head + 0.35), h + 0.12, n.y * (head + 0.35))
		rod(smooth, p0, p0 + Vector3.UP * 2.2, 0.07, 0.07, RoyalLook.WOOD_DARK, 5)
		rod(smooth, p0 + Vector3.UP * 1.0, p1 + Vector3.UP * 1.0, 0.05, 0.05, RoyalLook.WOOD, 4, false)
		mb.box(Transform3D(xf.basis * Basis(Vector3.UP, -k * PI * 0.5), (p0 + p1) * 0.5 + Vector3.UP * 0.5), Vector3(p0.distance_to(p1), 0.8, 0.05), RoyalLook.WOOD_LIGHT)
	mb.box(xf * Transform3D(Basis(), Vector3(0.0, h, 0.0)), Vector3(head * 2.0 + 0.9, 0.16, head * 2.0 + 0.9), RoyalLook.WOOD)
	mb.cylinder(xf * Transform3D(Basis(Vector3.UP, PI * 0.25), Vector3(0.0, h + 2.3, 0.0)), (head + 0.8) * 1.42, 0.0, 1.7, RoyalLook.ROOF_RED, 4)
	rod(smooth, xf * Vector3(0.0, h + 3.9, 0.0), xf * Vector3(0.0, h + 5.6, 0.0), 0.04, 0.03, RoyalLook.WOOD_DARK, 5)
	RoyalLook.pennant(kit.flags, xf * Vector3(0.0, h + 5.5, 0.0), 1.8, 0.7, RoyalLook.GOLD)
	# Escada de mão nas costas
	for sx: float in [-0.28, 0.28]:
		rod(smooth, xf * Vector3(sx, -0.3, foot + 0.9), xf * Vector3(sx, h + 0.3, head + 0.5), 0.045, 0.045, RoyalLook.WOOD, 4)
	for q in 11:
		var t := (q + 1.0) / 12.0
		rod(smooth, (xf * Vector3(-0.28, -0.3, foot + 0.9)).lerp(xf * Vector3(-0.28, h + 0.3, head + 0.5), t),
			(xf * Vector3(0.28, -0.3, foot + 0.9)).lerp(xf * Vector3(0.28, h + 0.3, head + 0.5), t), 0.03, 0.03, RoyalLook.WOOD_LIGHT, 4, false)
	# Escudo do leão na frente da plataforma
	RoyalLook.shield(kit, xf * Vector3(0.0, h + 0.5, -(head + 0.42)), -xf.basis.z, Vector3.UP, 0.8)


## Anel de pedra ou metal com parede por fora, por dentro e a borda de cima (o cilindro do
## MeshBuilder só tem a face de fora).
static func ring(mb: MeshBuilder, xf: Transform3D, r_out: float, r_in: float, h: float, color: Color, sides := 12) -> void:
	for k in sides:
		var a0 := TAU * k / sides
		var a1 := TAU * (k + 1) / sides
		var d0 := Vector3(cos(a0), 0.0, sin(a0))
		var d1 := Vector3(cos(a1), 0.0, sin(a1))
		var n := xf.basis * (d0 + d1)
		var up := Vector3.UP * h
		mb.quad(xf * (d0 * r_out), xf * (d1 * r_out), xf * (d1 * r_out + up), xf * (d0 * r_out + up), color, n)
		mb.quad(xf * (d0 * r_in), xf * (d1 * r_in), xf * (d1 * r_in + up), xf * (d0 * r_in + up), color.darkened(0.12), -n)
		mb.quad(xf * (d0 * r_in + up), xf * (d1 * r_in + up), xf * (d1 * r_out + up), xf * (d0 * r_out + up), color.lightened(0.06), xf.basis.y)


## Cavalete de armas: duas forquilhas, uma travessa e lanças encostadas (com flâmula na ponta).
static func lance_rack(kit: RoyalLook.Kit, xf: Transform3D, n := 5) -> void:
	var smooth := kit.stone.posts()
	for sx: float in [-1.4, 1.4]:
		rod(smooth, xf * Vector3(sx, -0.3, -0.4), xf * Vector3(sx, 1.7, 0.1), 0.06, 0.05, RoyalLook.WOOD_DARK, 5)
		rod(smooth, xf * Vector3(sx, -0.3, 0.5), xf * Vector3(sx, 1.7, 0.0), 0.06, 0.05, RoyalLook.WOOD_DARK, 5)
	rod(smooth, xf * Vector3(-1.6, 1.62, 0.05), xf * Vector3(1.6, 1.62, 0.05), 0.05, 0.05, RoyalLook.WOOD, 5)
	for q in n:
		var x := -1.2 + 2.4 * q / maxf(n - 1, 1.0)
		var col: Color = FLAG_COLORS[q % FLAG_COLORS.size()]
		var foot := xf * Vector3(x, 0.0, -0.75)
		var tip := xf * Vector3(x, 3.7, 0.72)
		rod(smooth, foot, tip, 0.045, 0.03, col, 5)
		rod(kit.iron, tip, tip + (tip - foot).normalized() * 0.4, 0.05, 0.0, RoyalLook.STEEL.lightened(0.2), 4)


## Cavalete de escudos: uma trave com escudos de cores diferentes pendurados.
static func shield_rack(kit: RoyalLook.Kit, xf: Transform3D, n := 3) -> void:
	var smooth := kit.stone.posts()
	var w := n * 1.3
	for sx: float in [-w * 0.5, w * 0.5]:
		rod(smooth, xf * Vector3(sx, -0.3, 0.0), xf * Vector3(sx, 2.3, 0.0), 0.08, 0.07, RoyalLook.WOOD_DARK, 5)
	rod(smooth, xf * Vector3(-w * 0.5 - 0.2, 2.15, 0.0), xf * Vector3(w * 0.5 + 0.2, 2.15, 0.0), 0.06, 0.06, RoyalLook.WOOD, 5)
	var cols := [RoyalLook.RED, RoyalLook.PURPLE, Color(0.16, 0.38, 0.72), Color(0.14, 0.5, 0.3)]
	for q in n:
		var x := (q - (n - 1) * 0.5) * 1.25
		RoyalLook.shield(kit, xf * Vector3(x, 1.35, -0.1), -xf.basis.z, Vector3.UP, 0.95, cols[q % cols.size()])


# ---------------------------------------------------------------------------
# Floresta e lenhador
# ---------------------------------------------------------------------------
static func _lumber_stack(kit: RoyalLook.Kit, s: float, side: int, d: float, rng: RandomNumberGenerator) -> void:
	var xf := _site(s, side, d)
	_clear(s - 48.0, s + 28.0, side, d + 15.0)
	log_pile(kit, _at(xf, -6.0, 3.0, 0.1), 4, 6.8, 0.45)
	log_pile(kit, _at(xf, 2.5, 4.5, -0.2), 3, 5.4, 0.42)
	log_pile(kit, _at(xf, 9.5, 3.0, 0.3), 2, 4.6, 0.50)
	stump(kit, _gp(xf, -1.6, 1.6), 0.5, 0.6, true)
	stump(kit, _gp(xf, 6.0, 8.5), 0.6, 0.45)
	stump(kit, _gp(xf, -10.0, 8.0), 0.42, 0.5)
	stump(kit, _gp(xf, 12.5, 7.0), 0.5, 0.4)
	sawhorse(kit, _at(xf, 5.6, 1.4, rng.randf_range(-0.3, 0.3)))
	cart(kit, _at(xf, -11.5, 2.2, 0.25, 1.25), 3)


static func _woodcutter_hut(kit: RoyalLook.Kit, s: float, side: int, d: float, rng: RandomNumberGenerator) -> void:
	var xf := _site(s, side, d)
	_clear(s - 45.0, s + 25.0, side, d + 17.0)
	var hut := _at(xf, -4.0, 4.0, rng.randf_range(-0.12, 0.12), 1.3)
	cottage(kit, hut, 6.4, 5.0, 2.7, RoyalLook.WOOD, THATCH, false, true, true)
	# Telheiro de lenha encostado na cabana
	var mb := kit.stone
	for sz: float in [0.6, 4.4]:
		rod(mb.posts(), hut * Vector3(5.6, -0.3, sz), hut * Vector3(5.6, 2.0, sz), 0.08, 0.07, RoyalLook.WOOD_DARK, 5)
	kit.roof.quad(hut * Vector3(3.2, 2.7, 0.2), hut * Vector3(6.0, 1.95, 0.2), hut * Vector3(6.0, 1.95, 4.8), hut * Vector3(3.2, 2.7, 4.8), THATCH.darkened(0.1), Vector3.UP)
	for q in 3:
		log_pile(kit, Transform3D(hut.basis * Basis(Vector3.UP, PI * 0.5), hut * Vector3(4.5, 0.0, 1.2 + q * 1.3)), 3, 1.1, 0.16)
	stump(kit, _gp(xf, 3.6, 1.2), 0.5, 0.62, true)
	log_pile(kit, _at(xf, 8.0, 5.0, 0.2), 3, 5.9, 0.42)
	sawhorse(kit, _at(xf, -8.6, 2.0, 0.3))
	fence(kit, [_gp(xf, -11.5, 0.6), _gp(xf, -11.5, 4.0), _gp(xf, -11.5, 7.5), _gp(xf, -8.5, 9.8)])
	MarketVillage.barrel(kit, _gp(xf, -6.6, 3.4))


static func _lumber_camp(kit: RoyalLook.Kit, s: float, side: int, d: float, rng: RandomNumberGenerator) -> void:
	var xf := _site(s, side, d)
	_clear(s - 56.0, s + 36.0, side, d + 20.0)
	# A curva fecha para este lado: o acampamento acompanha a pista em três blocos
	var a := _site(s - 16.0, side, d)
	var b := _site(s + 16.0, side, d)
	log_pile(kit, _at(a, 0.0, 3.0, 0.05), 4, 8.1, 0.48)
	log_pile(kit, _at(a, 1.0, 7.4, -0.1), 3, 6.8, 0.42)
	cart(kit, _at(a, -6.5, 2.4, PI + 0.2, 1.25), 3)
	ridge_tent(kit, _at(xf, -3.2, 5.0, 0.2, 1.35), 2.8, 3.6, 2.1, CANVAS)
	ridge_tent(kit, _at(xf, 1.2, 6.2, -0.25, 1.35), 2.6, 3.4, 2.0, CANVAS.darkened(0.1))
	campfire(kit, _gp(xf, -0.6, 2.4), true)
	for k in 3:
		var ang := 0.6 + k * 1.3
		log_piece(kit.stone.posts(), _gp(xf, -0.6 + cos(ang) * 1.9, 2.4 + sin(ang) * 1.5) + Vector3.UP * 0.2,
			_gp(xf, -0.6 + cos(ang + 0.5) * 2.1, 2.4 + sin(ang + 0.5) * 1.7) + Vector3.UP * 0.2, 0.2, RoyalLook.WOOD)
	stump(kit, _gp(xf, 4.6, 2.0), 0.55, 0.6, true)
	sawhorse(kit, _at(xf, 7.6, 3.6, rng.randf_range(-0.4, 0.4)))
	for k in 5:
		stump(kit, _gp(b, -6.0 + k * 3.2 + rng.randf_range(-0.8, 0.8), 2.0 + rng.randf_range(0.0, 7.0)), rng.randf_range(0.35, 0.6), rng.randf_range(0.3, 0.6))
	# Um tronco derrubado, ainda inteiro
	log_piece(kit.stone.posts(), _gp(b, -4.0, 9.0) + Vector3.UP * 0.4, _gp(b, 5.5, 6.0) + Vector3.UP * 0.4, 0.4, RoyalLook.WOOD_DARK, 8)
	log_pile(kit, _at(b, 4.0, 2.6, -0.1), 2, 5.7, 0.50)


# ---------------------------------------------------------------------------
# Beira de estrada: capelinha, vigias, pedras e ruínas
# ---------------------------------------------------------------------------
## Capelinha de beira de estrada: nicho de pedra com telhadinho, cruz dourada, velas e flores.
static func _wayside(kit: RoyalLook.Kit, s: float, side: int, d: float) -> void:
	var xf := _site(s, side, d, 0.0, 1.7)
	_clear(s - 37.0, s + 17.0, side, d + 8.0)
	var mb := kit.stone
	mb.box(xf * Transform3D(Basis(), Vector3(0.0, 0.1, 1.2)), Vector3(2.6, 1.0, 2.2), RoyalLook.STONE_DARK)
	mb.box(xf * Transform3D(Basis(), Vector3(0.0, 0.5, 0.4)), Vector3(1.8, 0.3, 0.8), RoyalLook.STONE_LIGHT)
	mb.box(xf * Transform3D(Basis(), Vector3(0.0, 1.85, 1.3)), Vector3(1.9, 2.5, 1.5), RoyalLook.STONE)
	# Nicho escuro com a imagem (um vulto claro) e as velas
	mb.box(xf * Transform3D(Basis(), Vector3(0.0, 1.9, 0.56)), Vector3(1.1, 1.7, 0.1), Color(0.1, 0.09, 0.1))
	mb.posts().blob(xf * Vector3(0.0, 1.75, 0.5), Vector3(0.2, 0.5, 0.12), RoyalLook.STONE_LIGHT, 6, 4)
	mb.posts().blob(xf * Vector3(0.0, 2.36, 0.5), Vector3(0.13, 0.14, 0.12), RoyalLook.STONE_LIGHT, 6, 4)
	for x: float in [-0.36, 0.36]:
		kit.embers.box(xf * Transform3D(Basis(), Vector3(x, 1.18, 0.46)), Vector3(0.08, 0.2, 0.08), Color(1.0, 0.7, 0.3))
	RoyalCastle.gable(mb, xf * Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(0.0, 3.1, 1.3)), 2.0, 2.5, 1.2, RoyalLook.ROOF_RED, RoyalLook.STONE)
	kit.iron.box(xf * Transform3D(Basis(), Vector3(0.0, 4.75, 1.3)), Vector3(0.08, 0.9, 0.08), RoyalLook.GOLD)
	kit.iron.box(xf * Transform3D(Basis(), Vector3(0.0, 4.9, 1.3)), Vector3(0.5, 0.08, 0.08), RoyalLook.GOLD)
	# Flores ao pé e um banco de pedra
	for q in 7:
		var col: Color = [Color(0.9, 0.2, 0.3), Color(0.98, 0.82, 0.2), Color(0.6, 0.3, 0.8), Color(0.96, 0.96, 0.96)][q % 4]
		mb.posts().blob(_gp(xf, -1.5 + q * 0.5, -0.25 + 0.2 * (q % 2)) + Vector3.UP * 0.2, Vector3(0.2, 0.18, 0.2), col, 6, 4, 0.2)
		mb.posts().blob(_gp(xf, -1.5 + q * 0.5, -0.25 + 0.2 * (q % 2)) + Vector3.UP * 0.07, Vector3(0.26, 0.12, 0.26), LEAF, 6, 3)
	mb.box(Transform3D(xf.basis, _gp(xf, 3.0, 0.8) + Vector3.UP * 0.4), Vector3(1.6, 0.14, 0.5), RoyalLook.STONE_LIGHT)
	for x: float in [-0.6, 0.6]:
		mb.box(Transform3D(xf.basis, _gp(xf, 3.0 + x, 0.8) + Vector3.UP * 0.1), Vector3(0.24, 0.6, 0.44), RoyalLook.STONE_DARK)


static func _watch_post(kit: RoyalLook.Kit, s: float, side: int, d: float) -> void:
	var xf := _site(s, side, d)
	_clear(s - 38.0, s + 18.0, side, d + 11.0)
	watchtower(kit, _at(xf, 0.0, 4.0, 0.0, 1.35))
	MarketVillage.barrel(kit, _gp(xf, 4.4, 2.0), 1.3)
	lance_rack(kit, _at(xf, -5.2, 2.4, 0.25, 1.3), 3)


## Círculo de pedras erguidas num outeiro, com dois trílitos e a pedra do altar no meio.
static func _stone_circle(kit: RoyalLook.Kit, s: float, side: int, d: float, rng: RandomNumberGenerator) -> void:
	var xf := _site(s, side, d)
	_clear(s - 46.0, s + 26.0, side, d + 24.0)
	var mb := kit.stone.posts()
	var c := Vector2(0.0, 11.0)
	var n := 9
	var prev_top := Vector3.ZERO
	for k in n:
		var a := TAU * k / n + 0.2
		var hh := rng.randf_range(4.4, 6.4)
		var base := _gp(xf, c.x + cos(a) * 9.5, c.y + sin(a) * 9.5)
		var b := xf.basis * Basis(Vector3.UP, -a + PI * 0.5 + rng.randf_range(-0.2, 0.2)) * Basis(Vector3.RIGHT, rng.randf_range(-0.07, 0.07))
		mb.box(Transform3D(b, base + Vector3.UP * (hh * 0.5 - 0.5)), Vector3(rng.randf_range(1.8, 2.5), hh + 1.0, rng.randf_range(0.9, 1.3)), ROCK.darkened(rng.randf_range(0.0, 0.16)),
			ROCK.lightened(0.1))
		var top := base + Vector3.UP * hh
		# Lintel entre algumas pedras vizinhas (trílitos)
		if k in [1, 5] and prev_top != Vector3.ZERO:
			var mid := (top + prev_top) * 0.5
			mid.y = maxf(top.y, prev_top.y) + 0.3
			var dir := (top - prev_top)
			dir.y = 0.0
			var lb := Basis(dir.normalized(), Vector3.UP, dir.normalized().cross(Vector3.UP))
			mb.box(Transform3D(lb, mid), Vector3(dir.length() + 2.0, 0.9, 1.4), ROCK.darkened(0.08), ROCK.lightened(0.12))
		prev_top = top
	mb.box(Transform3D(xf.basis * Basis(Vector3.UP, 0.3), _gp(xf, c.x, c.y) + Vector3.UP * 0.5), Vector3(4.0, 1.0, 2.2), ROCK.darkened(0.1), ROCK.lightened(0.14))
	# Uma pedra caída e musgo
	mb.box(Transform3D(xf.basis * Basis(Vector3.UP, 1.1) * Basis(Vector3.BACK, 1.45), _gp(xf, c.x + 4.4, c.y - 3.6) + Vector3.UP * 0.4), Vector3(5.0, 2.0, 1.0), ROCK.darkened(0.14))
	for q in 6:
		mb.blob(_gp(xf, c.x + rng.randf_range(-9.5, 9.5), c.y + rng.randf_range(-9.5, 9.5)) + Vector3.UP * 0.15, Vector3(1.0, 0.3, 0.9), LEAF.darkened(0.1), 6, 3)


## Ruína de uma torre antiga: meio fuste redondo com o topo quebrado, um arco de porta em pé, um
## pano de muro baixo, blocos caídos e hera.
static func _ruin(kit: RoyalLook.Kit, s: float, side: int, d: float, rng: RandomNumberGenerator) -> void:
	var xf := _site(s, side, d)
	_clear(s - 45.0, s + 25.0, side, d + 18.0)
	var mb := kit.stone
	var c := _gp(xf, -4.0, 7.0)
	_broken_tower(kit, c, 4.8, 13.0, rng)
	# Pano de muro que desce em degraus até sumir
	var hts := [8.0, 6.6, 7.2, 5.0, 3.6, 3.9, 2.2, 1.0]
	for k in hts.size():
		var base := _gp(xf, 2.4 + k * 2.4, 7.4 + k * 0.3)
		var hh: float = hts[k]
		mb.box(Transform3D(xf.basis * Basis(Vector3.UP, -0.13), base + Vector3.UP * (hh * 0.5 - 0.6)), Vector3(2.44, hh + 1.2, 1.9), RoyalLook.STONE if k % 2 == 0 else RoyalLook.STONE_DARK,
			RoyalLook.STONE_LIGHT)
	_fallen_blocks(kit, xf, Vector2(5.0, 3.0), 12, 6.0, rng)
	_ivy(kit, c + xf.basis.z * -4.5 + Vector3.UP * 3.0, 6)
	_ivy(kit, _gp(xf, 6.0, 6.3) + Vector3.UP * 3.4, 5)


static func _broken_tower(kit: RoyalLook.Kit, base: Vector3, r: float, h: float, rng: RandomNumberGenerator, sides := 12) -> void:
	var mb := kit.stone
	# Fuste em gomos de alturas diferentes (o topo ficou quebrado) e uma brecha de um lado
	for k in sides:
		if k == 2 or k == 3:
			continue
		var a0 := TAU * k / sides
		var a1 := TAU * (k + 1) / sides
		var hh := h * (0.55 + 0.45 * absf(sin(k * 1.7 + 0.6))) + rng.randf_range(-0.4, 0.4)
		if k == 1 or k == 4:
			hh *= 0.5
		var am := (a0 + a1) * 0.5
		var dir := Vector3(cos(am), 0.0, sin(am))
		var w := 2.0 * r * sin(PI / sides) + 0.06
		mb.box(Transform3D(Basis(dir.cross(Vector3.UP), Vector3.UP, dir), base + dir * (r - 0.45) + Vector3.UP * (hh * 0.5 - 1.0)), Vector3(w, hh + 2.0, 0.9), RoyalLook.STONE,
			RoyalLook.STONE_LIGHT)
		if k % 3 == 0 and hh > 5.0:
			kit.lights.box(Transform3D(Basis(dir.cross(Vector3.UP), Vector3.UP, dir), base + dir * (r + 0.02) + Vector3.UP * (hh * 0.55)), Vector3(0.4, 1.3, 0.06), Color(0.05, 0.05, 0.06, 0.0))


static func _fallen_blocks(kit: RoyalLook.Kit, xf: Transform3D, c: Vector2, n: int, spread: float, rng: RandomNumberGenerator) -> void:
	for q in n:
		var size := Vector3(rng.randf_range(0.9, 1.9), rng.randf_range(0.6, 1.0), rng.randf_range(0.7, 1.3))
		var at := _gp(xf, c.x + rng.randf_range(-spread, spread), c.y + rng.randf_range(-spread * 0.6, spread * 0.6))
		var b := xf.basis * Basis(Vector3.UP, rng.randf() * TAU) * Basis(Vector3.RIGHT, rng.randf_range(-0.25, 0.25))
		kit.stone.box(Transform3D(b, at + Vector3.UP * size.y * 0.3), size, RoyalLook.STONE.darkened(rng.randf_range(0.0, 0.14)), RoyalLook.STONE_LIGHT)


static func _ivy(kit: RoyalLook.Kit, at: Vector3, n: int) -> void:
	for q in n:
		var o := Vector3(sin(q * 2.4) * 1.6, cos(q * 1.9) * 2.0, sin(q * 1.3) * 0.4)
		kit.stone.posts().blob(at + o, Vector3(1.3, 1.0, 0.5), LEAF.darkened(0.08 * (q % 3)), 6, 4, 0.2)


## Restos da muralha velha por fora da Curva da Muralha: panos de muro quebrados acompanhando a
## curva, uma torre em ruína, blocos caídos, hera e as tendas de uma guarda.
static func _old_wall(kit: RoyalLook.Kit, s: float, side: int, d: float, rng: RandomNumberGenerator) -> void:
	var mb := kit.stone
	_clear(s - 80.0, s + 62.0, side, d + 16.0)
	var n := 15
	for k in n:
		var sk := s - 42.0 + k * 6.0
		var xf := _site(sk, side, d + 2.0)
		# Brechas no muro
		if k in [3, 9, 10]:
			if k == 9:
				_fallen_blocks(kit, xf, Vector2(0.0, 0.0), 8, 3.4, rng)
			continue
		var hh := 4.6 + 5.2 * absf(sin(k * 1.3 + 0.5))
		if k in [2, 4, 8, 11]:
			hh *= 0.55
		mb.box(Transform3D(xf.basis, xf.origin + Vector3.UP * (hh * 0.5 - 1.0)), Vector3(6.3, hh + 2.0, 2.4), RoyalLook.STONE if k % 2 == 0 else RoyalLook.STONE_DARK,
			RoyalLook.STONE_LIGHT)
		# O que sobrou das ameias nos panos mais altos
		if hh > 7.0:
			for q in 3:
				if (q + k) % 3 != 0:
					mb.box(Transform3D(xf.basis, xf * Vector3(-2.1 + q * 2.1, hh + 0.6, -0.7)), Vector3(1.3, 1.2, 0.8), RoyalLook.STONE)
			_ivy(kit, xf * Vector3(rng.randf_range(-1.5, 1.5), hh * 0.5, -1.3), 5)
	_broken_tower(kit, _gp(_site(s + 12.0, side, d + 2.0), 0.0, 0.0), 5.2, 16.0, rng, 14)
	# A guarda acampada ao pé do muro
	var camp := _site(s - 14.0, side, d - 5.5)
	ridge_tent(kit, _at(camp, -2.0, 0.6, 0.15, 1.35), 2.6, 3.2, 2.0, RoyalLook.RED.darkened(0.1))
	ridge_tent(kit, _at(camp, 2.2, 0.9, -0.2, 1.35), 2.6, 3.2, 2.0, RoyalLook.PURPLE.darkened(0.05))
	lance_rack(kit, _at(camp, 7.4, 1.2, 0.2, 1.3), 4)
	flag_mast(kit, _gp(camp, -6.5, 1.0), 10.0, RoyalLook.RED, 5.0)


# ---------------------------------------------------------------------------
# Grampo do Castelo: o acampamento do cerco
# ---------------------------------------------------------------------------
## Trabuco: base de vigas, dois cavaletes em A, o braço com o contrapeso pendurado e a funda.
static func trebuchet(kit: RoyalLook.Kit, xf: Transform3D) -> void:
	var mb := kit.stone
	var smooth := mb.posts()
	for sz: float in [-1.3, 1.3]:
		mb.box(xf * Transform3D(Basis(), Vector3(0.0, 0.2, sz)), Vector3(8.0, 0.36, 0.36), RoyalLook.WOOD_DARK)
		rod(smooth, xf * Vector3(-2.4, 0.3, sz), xf * Vector3(0.0, 5.4, sz * 0.75), 0.16, 0.13, RoyalLook.WOOD, 6)
		rod(smooth, xf * Vector3(2.4, 0.3, sz), xf * Vector3(0.0, 5.4, sz * 0.75), 0.16, 0.13, RoyalLook.WOOD, 6)
		rod(smooth, xf * Vector3(-1.3, 2.7, sz * 0.88), xf * Vector3(1.3, 2.7, sz * 0.88), 0.09, 0.09, RoyalLook.WOOD_DARK, 5)
	for sx: float in [-3.6, 0.0, 3.6]:
		mb.box(xf * Transform3D(Basis(), Vector3(sx, 0.2, 0.0)), Vector3(0.34, 0.34, 3.0), RoyalLook.WOOD_DARK)
	rod(smooth, xf * Vector3(0.0, 5.4, -1.25), xf * Vector3(0.0, 5.4, 1.25), 0.12, 0.12, RoyalLook.IRON, 6)
	# Braço: a ponta comprida no alto, para trás; a curta desce com a caixa do contrapeso
	var pivot := xf * Vector3(0.0, 5.4, 0.0)
	var long_tip := xf * Vector3(-5.2, 10.6, 0.0)
	var short_tip := xf * Vector3(1.5, 3.9, 0.0)
	rod(smooth, short_tip, pivot, 0.2, 0.17, RoyalLook.WOOD_DARK, 6)
	rod(smooth, pivot, long_tip, 0.17, 0.09, RoyalLook.WOOD_DARK, 6)
	var box_c := short_tip - Vector3.UP * 1.5
	for sz: float in [-0.5, 0.5]:
		rod(smooth, short_tip, box_c + xf.basis.z * sz + Vector3.UP * 0.7, 0.04, 0.04, RoyalLook.IRON, 4, false)
	mb.box(Transform3D(xf.basis, box_c), Vector3(1.7, 1.5, 1.6), RoyalLook.WOOD)
	for y: float in [-0.5, 0.5]:
		kit.iron.box(Transform3D(xf.basis, box_c + Vector3.UP * y), Vector3(1.76, 0.12, 1.66), RoyalLook.IRON)
	# Funda pendurada na ponta, com a pedra
	var pouch := long_tip + xf.basis.x * -0.5 - Vector3.UP * 3.0
	for sz: float in [-0.25, 0.25]:
		rod(smooth, long_tip, pouch + xf.basis.z * sz, 0.025, 0.025, ROPE, 4, false)
	smooth.blob(pouch - Vector3.UP * 0.15, Vector3(0.42, 0.36, 0.42), ROCK, 7, 5, 0.2)
	# Rodas da base
	for sx: float in [-3.0, 3.0]:
		for sz: float in [-1.0, 1.0]:
			var c := xf * Vector3(sx, 0.5, sz * 1.6)
			rod(smooth, c - xf.basis.z * 0.07, c + xf.basis.z * 0.07, 0.55, 0.55, RoyalLook.WOOD_DARK, 10)
			rod(smooth, c + xf.basis.z * 0.07 * sz, c + xf.basis.z * 0.16 * sz, 0.12, 0.1, RoyalLook.IRON, 6)


static func _siege_camp(kit: RoyalLook.Kit, s: float, side: int, d: float, rng: RandomNumberGenerator) -> void:
	var xf := _site(s, side, d)
	_clear(s - 54.0, s + 34.0, side, d + 19.0)
	trebuchet(kit, _at(xf, 2.0, 10.0, PI * 0.5 + 0.15, 2.0))
	# Munição: pedras empilhadas
	var smooth := kit.stone.posts()
	for q in 9:
		var row := 0 if q < 5 else (1 if q < 8 else 2)
		var i := q if q < 5 else (q - 5 if q < 8 else 0)
		var w: int = [5, 3, 1][row]
		smooth.blob(_gp(xf, 7.6 + (i - (w - 1) * 0.5) * 1.1, 2.6) + Vector3.UP * (0.5 + row * 0.82), Vector3(0.56, 0.54, 0.56), ROCK.darkened(0.06 * (q % 3)), 7, 5, 0.2)
	# Tendas da guarda em volta da fogueira
	var camp := _site(s - 14.0, side, d)
	pavilion(kit, _at(camp, -1.0, 8.0, 0.3, 1.4), 2.8, TENT_COLORS[0], 10)
	ridge_tent(kit, _at(camp, -6.5, 3.0, 0.5, 1.35), 2.6, 3.4, 2.0, RoyalLook.RED.darkened(0.12))
	ridge_tent(kit, _at(camp, 4.2, 2.6, -0.4, 1.35), 2.6, 3.4, 2.0, RoyalLook.PURPLE.darkened(0.06))
	campfire(kit, _gp(camp, -1.0, 1.4), true)
	var arms := _site(s + 13.0, side, d)
	lance_rack(kit, _at(arms, 0.0, 2.0, 0.15, 1.3), 5)
	shield_rack(kit, _at(arms, 5.6, 2.6, -0.2, 1.4), 3)
	flag_mast(kit, _gp(arms, -3.8, 1.0), 12.0, RoyalLook.RED, 6.0)
	flag_mast(kit, _gp(camp, 9.0, 1.0), 12.0, RoyalLook.PURPLE, 6.0)
	MarketVillage.barrel(kit, _gp(arms, 7.4, 1.6))
	MarketVillage.barrel(kit, _gp(arms, 8.2, 2.0))
	# Estacas de defesa viradas para fora
	for q in 7:
		var base := _gp(arms, -5.0 + q * 1.5, 7.0 + rng.randf_range(-0.2, 0.2))
		rod(smooth, base - Vector3.UP * 0.3 - arms.basis.z * 0.5, base + arms.basis.z * 1.3 + Vector3.UP * 1.25, 0.09, 0.02, RoyalLook.WOOD_DARK, 5)


# ---------------------------------------------------------------------------
# Descida da Mina: o garimpo
# ---------------------------------------------------------------------------
## Vagonete de minério (caixa que abre para cima, quatro rodas) com pedras e cristais.
static func ore_cart(kit: RoyalLook.Kit, xf: Transform3D, crystals := true) -> void:
	var mb := kit.stone
	mb.box(xf * Transform3D(Basis(), Vector3(0.0, 0.62, 0.0)), Vector3(1.9, 0.6, 1.1), RoyalLook.WOOD_DARK)
	mb.box(xf * Transform3D(Basis(), Vector3(0.0, 1.0, 0.0)), Vector3(2.1, 0.22, 1.3), RoyalLook.WOOD)
	for sx: float in [-0.6, 0.6]:
		kit.iron.box(xf * Transform3D(Basis(), Vector3(sx, 0.75, 0.0)), Vector3(0.1, 0.72, 1.34), RoyalLook.IRON)
		for sz: float in [-1.0, 1.0]:
			var c := xf * Vector3(sx, 0.3, sz * 0.5)
			rod(kit.iron, c - xf.basis.z * 0.04, c + xf.basis.z * 0.04, 0.3, 0.3, RoyalLook.IRON, 8)
			rod(kit.iron, c + xf.basis.z * 0.04, c - xf.basis.z * 0.04, 0.3, 0.3, RoyalLook.IRON, 8)
	for q in 5:
		mb.posts().blob(xf * Vector3(-0.6 + q * 0.3, 1.16 + 0.1 * (q % 2), 0.12 * (q % 3 - 1)), Vector3(0.3, 0.22, 0.3), ROCK.darkened(0.08 * (q % 3)), 6, 4, 0.2)
	if crystals:
		crystal(kit, xf * Vector3(0.3, 1.2, 0.0), 0.6)


## Punhado de cristais azuis acesos.
static func crystal(kit: RoyalLook.Kit, at: Vector3, size := 1.0) -> void:
	for q in 4:
		var a := q * 1.7 + at.x
		var tip := at + Vector3(cos(a) * 0.5, 1.0 + 0.3 * (q % 2), sin(a) * 0.5) * size * (0.7 + 0.15 * q)
		rod(kit.lights, at + Vector3(cos(a), 0.0, sin(a)) * 0.12 * size, tip, 0.17 * size, 0.0, Color(RoyalLook.CRYSTAL, 1.0), 5)


static func _diggings(kit: RoyalLook.Kit, s: float, side: int, d: float, rng: RandomNumberGenerator) -> void:
	var xf := _site(s, side, d)
	_clear(s - 56.0, s + 36.0, side, d + 19.0)
	var mb := kit.stone
	var smooth := mb.posts()
	# Trilhos (dois lances retos acompanhando a pista) com dois vagonetes
	for k in 4:
		var a := _site(s - 18.0 + k * 9.0, side, d + 1.6)
		var b := _site(s - 9.0 + k * 9.0, side, d + 1.6)
		for sz: float in [-0.65, 0.65]:
			rod(kit.iron, a * Vector3(0.0, 0.2, sz), b * Vector3(0.0, 0.2, sz), 0.06, 0.06, RoyalLook.IRON, 4, false)
		for q in 9:
			var c := (a * Vector3(0.0, 0.08, 0.0)).lerp(b * Vector3(0.0, 0.08, 0.0), (q + 0.5) / 9.0)
			mb.box(Transform3D(a.basis, c), Vector3(0.24, 0.14, 2.0), RoyalLook.WOOD_DARK)
	ore_cart(kit, _site(s - 9.0, side, d + 1.6, 0.0, 1.3))
	ore_cart(kit, _site(s - 5.8, side, d + 1.6, 0.0, 1.3), false)
	ore_cart(kit, _site(s + 12.0, side, d + 1.6, 0.0, 1.3))
	# Guincho: tripé com roldana, corda e a caçamba sobre o poço
	var hoist := _at(xf, 3.0, 9.0, 0.0, 1.5)
	ring(mb, hoist, 1.7, 1.3, 0.8, RoyalLook.STONE, 10)
	mb.cylinder(hoist * Transform3D(Basis(), Vector3(0.0, 0.1, 0.0)), 1.3, 1.3, 0.02, Color(0.06, 0.05, 0.06), 10)
	var apex := hoist * Vector3(0.0, 5.4, 0.0)
	for k in 3:
		var a := TAU * k / 3.0 + 0.5
		rod(smooth, hoist * Vector3(cos(a) * 2.6, -0.3, sin(a) * 2.6), apex, 0.13, 0.09, RoyalLook.WOOD_DARK, 6)
	rod(smooth, apex - Vector3.UP * 0.4, apex - Vector3.UP * 3.4, 0.03, 0.03, ROPE, 4, false)
	smooth.cylinder(Transform3D(Basis(), apex - Vector3.UP * 4.0), 0.3, 0.38, 0.6, RoyalLook.WOOD, 8)
	rod(kit.iron, apex - Vector3.UP * 0.5 - hoist.basis.x * 0.2, apex - Vector3.UP * 0.5 + hoist.basis.x * 0.2, 0.26, 0.26, RoyalLook.IRON, 8)
	# Monte de minério com cristais, escoras empilhadas, caixotes e ferramentas
	for q in 9:
		smooth.blob(_gp(xf, -6.0 + rng.randf_range(-2.0, 2.0), 7.0 + rng.randf_range(-1.6, 1.6)) + Vector3.UP * rng.randf_range(0.2, 0.9),
			Vector3(rng.randf_range(0.9, 1.6), rng.randf_range(0.6, 1.1), rng.randf_range(0.9, 1.5)), ROCK.darkened(rng.randf_range(0.0, 0.2)), 6, 4, 0.2)
	crystal(kit, _gp(xf, -6.6, 6.0) + Vector3.UP * 0.5, 2.2)
	crystal(kit, _gp(xf, -4.4, 7.6) + Vector3.UP * 0.6, 1.6)
	crystal(kit, _gp(xf, -8.0, 8.0) + Vector3.UP * 0.4, 1.4)
	log_pile(kit, _at(xf, 10.5, 6.0, 0.1), 3, 4.6, 0.2)
	for q in 3:
		mb.box(Transform3D(xf.basis * Basis(Vector3.UP, rng.randf_range(-0.3, 0.3)), _gp(xf, 15.0 + q * 1.1, 5.0 + 0.4 * (q % 2)) + Vector3.UP * 0.45), Vector3(0.9, 0.9, 0.9),
			RoyalLook.WOOD_LIGHT.darkened(0.1 * q))
	crystal(kit, _gp(xf, 15.6, 5.2) + Vector3.UP * 0.9, 0.9)
	MarketVillage.barrel(kit, _gp(xf, 13.4, 8.0))
	# Picaretas cruzadas num cavalete (o emblema da mina) e a tenda dos mineiros
	var sign := _at(xf, -13.0, 3.0, 0.2, 1.5)
	for sx: float in [-0.9, 0.9]:
		rod(smooth, sign * Vector3(sx, -0.3, 0.0), sign * Vector3(sx, 2.6, 0.0), 0.08, 0.07, RoyalLook.WOOD_DARK, 5)
	mb.box(sign * Transform3D(Basis(), Vector3(0.0, 2.1, 0.0)), Vector3(2.2, 1.2, 0.1), RoyalLook.WOOD)
	for sg: float in [-1.0, 1.0]:
		var h0 := sign * Vector3(-0.6 * sg, 1.7, -0.1)
		var h1 := sign * Vector3(0.6 * sg, 2.5, -0.1)
		rod(smooth, h0, h1, 0.035, 0.035, RoyalLook.WOOD_LIGHT, 4)
		kit.iron.box(Transform3D(sign.basis * Basis(Vector3.BACK, -sg * 0.6), h1), Vector3(0.7, 0.08, 0.06), RoyalLook.STEEL)
	ridge_tent(kit, _at(xf, -14.0, 7.0, 0.3, 1.35), 3.0, 3.8, 2.2, CANVAS.darkened(0.12))
	campfire(kit, _gp(xf, -10.0, 3.6), false)


# ---------------------------------------------------------------------------
# Esses do Vale: ovelhas
# ---------------------------------------------------------------------------
static func sheep(kit: RoyalLook.Kit, at: Vector3, yaw: float, size := 1.0) -> void:
	var smooth := kit.stone.posts()
	var b := Basis(Vector3.UP, yaw)
	smooth.blob(at + Vector3.UP * 0.58 * size, b * Vector3(0.52, 0.36, 0.34) * size, WOOL, 7, 4, 0.2)
	smooth.blob(at + (b * Vector3(0.52, 0.72, 0.0)) * size, Vector3(0.17, 0.16, 0.14) * size, Color(0.2, 0.17, 0.16), 6, 4)
	for sx: float in [-0.28, 0.28]:
		for sz: float in [-0.14, 0.14]:
			smooth.box(Transform3D(b, at + (b * Vector3(sx, 0.16, sz)) * size), Vector3(0.07, 0.34, 0.07) * size, Color(0.2, 0.17, 0.16))


static func _sheep_fold(kit: RoyalLook.Kit, s: float, side: int, d: float, rng: RandomNumberGenerator) -> void:
	var xf := _site(s, side, d)
	_clear(s - 52.0, s + 32.0, side, d + 22.0)
	# Cercado, com a porteira aberta para o lado
	var pts := []
	for c: Vector2 in [Vector2(-12, 1.5), Vector2(-8, 1.5), Vector2(-4, 1.5), Vector2(0, 1.5), Vector2(4, 1.5), Vector2(8, 1.5), Vector2(12, 1.5), Vector2(12, 6), Vector2(12, 10.5),
			Vector2(12, 15), Vector2(8, 15), Vector2(4, 15), Vector2(0, 15), Vector2(-4, 15), Vector2(-8, 15), Vector2(-12, 15), Vector2(-12, 10.5), Vector2(-12, 7.5)]:
		pts.append(_gp(xf, c.x, c.y))
	fence(kit, pts, 1.15)
	for q in 11:
		var at := _gp(xf, rng.randf_range(-10.0, 10.0), rng.randf_range(3.0, 13.5))
		sheep(kit, at, rng.randf() * TAU, rng.randf_range(1.2, 1.5))
	for q in 3:
		sheep(kit, _gp(xf, -15.0 - q * 1.6, 4.0 + q * 1.1), 0.4 + q * 0.5, 0.95)
	# Abrigo do pastor, cocho e fardos
	var hut := _at(xf, 17.0, 10.0, -PI * 0.5, 1.3)
	cottage(kit, hut, 4.4, 3.6, 2.2, RoyalLook.WOOD, THATCH, false, false, false)
	kit.stone.box(Transform3D(xf.basis, _gp(xf, 3.0, 4.0) + Vector3.UP * 0.35), Vector3(2.4, 0.4, 0.6), RoyalLook.WOOD_DARK)
	kit.stone.posts().box(Transform3D(xf.basis, _gp(xf, 3.0, 4.0) + Vector3.UP * 0.52), Vector3(2.2, 0.08, 0.44), RoyalLook.STRAW)
	for q in 2:
		kit.stone.posts().cylinder(Transform3D(xf.basis * Basis(Vector3.RIGHT, PI * 0.5), _gp(xf, -9.0 + q * 1.8, 13.4) + Vector3.UP * 0.7 - xf.basis.z * 0.6), 0.7, 0.7, 1.2, RoyalLook.STRAW, 9)
	# O cajado do pastor encostado e o cão (um vulto escuro deitado)
	rod(kit.stone.posts(), _gp(xf, 13.4, 6.6), _gp(xf, 13.7, 6.9) + Vector3.UP * 1.9, 0.035, 0.03, RoyalLook.WOOD_DARK, 5)
	kit.stone.posts().blob(_gp(xf, 12.9, 4.4) + Vector3.UP * 0.25, Vector3(0.5, 0.24, 0.26), Color(0.18, 0.14, 0.12), 6, 4, 0.2)
	kit.stone.posts().blob(_gp(xf, 13.42, 4.4) + Vector3.UP * 0.36, Vector3(0.16, 0.15, 0.14), Color(0.18, 0.14, 0.12), 6, 4)


# ---------------------------------------------------------------------------
# Reta da Colheita: a fazenda
# ---------------------------------------------------------------------------
static func scarecrow(kit: RoyalLook.Kit, at: Vector3, yaw: float) -> void:
	var smooth := kit.stone.posts()
	var b := Basis(Vector3.UP, yaw)
	rod(smooth, at - Vector3.UP * 0.3, at + Vector3.UP * 2.3, 0.05, 0.045, RoyalLook.WOOD_DARK, 5)
	rod(smooth, at + b * Vector3(-0.95, 1.7, 0.0), at + b * Vector3(0.95, 1.7, 0.0), 0.045, 0.045, RoyalLook.WOOD_DARK, 5)
	kit.roof.quad(at + b * Vector3(-0.8, 1.82, 0.0), at + b * Vector3(0.8, 1.82, 0.0), at + b * Vector3(0.42, 0.95, 0.0), at + b * Vector3(-0.42, 0.95, 0.0),
		Color(0.55, 0.2, 0.16), b.z)
	smooth.blob(at + Vector3.UP * 2.12, Vector3(0.22, 0.24, 0.22), RoyalLook.STRAW.lightened(0.1), 6, 4)
	smooth.cylinder(Transform3D(Basis(), at + Vector3.UP * 2.24), 0.42, 0.0, 0.5, Color(0.36, 0.26, 0.16), 7)
	for sx: float in [-0.95, 0.95]:
		smooth.blob(at + b * Vector3(sx, 1.66, 0.0), Vector3(0.13, 0.2, 0.1), RoyalLook.STRAW, 5, 3)


## Trigal: leiras douradas em cunha (uma face ao sol, outra na sombra) acompanhando o chão, de x0 a
## x1 e z0 a z1 do referencial.
static func wheat(kit: RoyalLook.Kit, xf: Transform3D, x0: float, x1: float, z0: float, z1: float) -> void:
	var smooth := kit.stone.posts()
	var rows := int((z1 - z0) / 1.3)
	var segs := maxi(int((x1 - x0) / 5.0), 1)
	var pitch := (z1 - z0) / rows
	for r in rows:
		var z := z0 + (r + 0.5) * pitch
		for q in segs:
			var xa := lerpf(x0, x1, float(q) / segs)
			var xb := lerpf(x0, x1, float(q + 1) / segs)
			var shade := fposmod(sin(r * 2.3 + q * 4.1) * 7.7, 1.0)
			var hh := 0.95 + 0.2 * shade
			var a0 := _gp(xf, xa, z - pitch * 0.5) - Vector3.UP * 0.1
			var b0 := _gp(xf, xb, z - pitch * 0.5) - Vector3.UP * 0.1
			var a1 := _gp(xf, xa, z + pitch * 0.5) - Vector3.UP * 0.1
			var b1 := _gp(xf, xb, z + pitch * 0.5) - Vector3.UP * 0.1
			var ra := _gp(xf, xa, z) + Vector3.UP * hh
			var rb := _gp(xf, xb, z) + Vector3.UP * hh
			smooth.quad(a0, b0, rb, ra, WHEAT.lightened(0.08 * shade), xf.basis * Vector3(0, 1, -1))
			smooth.quad(a1, b1, rb, ra, WHEAT.darkened(0.3 + 0.06 * shade), xf.basis * Vector3(0, 1, 1))
	# Pontas das leiras fechadas
	for r in rows:
		var z := z0 + (r + 0.5) * pitch
		for x: float in [x0, x1]:
			smooth.tri(_gp(xf, x, z - pitch * 0.5) - Vector3.UP * 0.1, _gp(xf, x, z + pitch * 0.5) - Vector3.UP * 0.1, _gp(xf, x, z) + Vector3.UP * 1.0, WHEAT.darkened(0.2),
				xf.basis.x * (1.0 if x == x1 else -1.0))


static func _farm(kit: RoyalLook.Kit, s: float, side: int, d: float, rng: RandomNumberGenerator) -> void:
	var xf := _site(s, side, d)
	_clear(s - 58.0, s + 38.0, side, d + 26.0)
	var mb := kit.stone
	var smooth := mb.posts()
	# Celeiro: tábuas, telhado alto de palha, portão duplo com trave em X e a janela do paiol
	var barn := _at(xf, 2.0, 7.0, 0.0, 1.3)
	var w := 13.0
	var dd := 9.0
	var hh := 4.6
	mb.box(barn * Transform3D(Basis(), Vector3(0.0, hh * 0.5 - 1.2, dd * 0.5)), Vector3(w, hh + 2.4, dd), RoyalLook.WOOD)
	mb.box(barn * Transform3D(Basis(), Vector3(0.0, 0.2, dd * 0.5)), Vector3(w + 0.2, 1.2, dd + 0.2), RoyalLook.STONE)
	RoyalCastle.gable(smooth, barn * Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(0.0, hh, dd * 0.5)), dd + 1.4, w + 1.2, 5.2, THATCH, RoyalLook.WOOD)
	for sx: float in [-1.0, 1.0]:
		var door := barn * Vector3(sx * 1.25, 1.75, -0.06)
		mb.box(Transform3D(barn.basis, door), Vector3(2.4, 3.3, 0.12), RoyalLook.WOOD_DARK)
		for sg: float in [-1.0, 1.0]:
			mb.box(Transform3D(barn.basis * Basis(Vector3.BACK, sg * 0.94), door - barn.basis.z * 0.07), Vector3(0.16, 3.9, 0.06), RoyalLook.WOOD_LIGHT)
	mb.box(barn * Transform3D(Basis(), Vector3(0.0, 3.55, -0.08)), Vector3(5.4, 0.26, 0.2), RoyalLook.WOOD_LIGHT)
	mb.box(barn * Transform3D(Basis(), Vector3(0.0, 6.4, -0.75)), Vector3(1.5, 1.5, 0.1), Color(0.1, 0.08, 0.07))
	smooth.blob(barn * Vector3(0.0, 5.9, -0.7), Vector3(0.8, 0.5, 0.4), RoyalLook.STRAW, 7, 4, 0.2)
	rod(smooth, barn * Vector3(0.0, 8.1, -0.6), barn * Vector3(0.0, 8.1, -1.9), 0.08, 0.08, RoyalLook.WOOD_DARK, 5)
	# Pátio: carroça de feno, medas, cocho, cerca e galinheiro
	cart(kit, _at(xf, -8.5, 4.0, 0.3, 1.25), 0)
	for q in 3:
		var prof := PackedVector2Array([Vector2(1.7, -0.4), Vector2(1.8, 0.7), Vector2(1.3, 2.0), Vector2(0.5, 2.7), Vector2(0.0, 2.9)])
		smooth.lathe(Transform3D(Basis(), _gp(xf, -14.0 - q * 3.6, 8.0 + (q % 2) * 2.6)), prof, RoyalLook.STRAW.darkened(0.06 * q), 9)
	var coop := _at(xf, 13.0, 4.0, -0.3)
	cottage(kit, coop, 3.0, 2.4, 1.5, RoyalLook.WOOD_LIGHT, RoyalLook.ROOF_TILE, false, false, false, 1.5)
	for q in 5:
		var at := _gp(xf, 11.0 + rng.randf_range(-2.0, 3.0), 1.6 + rng.randf_range(0.0, 1.8))
		smooth.blob(at + Vector3.UP * 0.2, Vector3(0.18, 0.16, 0.14), Color(0.92, 0.9, 0.86) if q % 2 == 0 else Color(0.6, 0.34, 0.18), 5, 3)
		smooth.blob(at + Vector3(0.14, 0.34, 0.0), Vector3(0.07, 0.08, 0.07), Color(0.8, 0.15, 0.12), 4, 3)
	fence(kit, [_gp(xf, -22.0, 1.0), _gp(xf, -18.0, 1.0), _gp(xf, -14.0, 1.0), _gp(xf, -11.5, 1.0)])
	fence(kit, [_gp(xf, 16.5, 1.0), _gp(xf, 20.0, 1.0), _gp(xf, 24.0, 1.0)])
	for q in 3:
		sack(kit, _gp(xf, -3.6 - q * 0.7, 6.4 + 0.2 * (q % 2)), 1.0, CANVAS.darkened(0.05 * q))
	MarketVillage.barrel(kit, _gp(xf, 9.4, 6.6))
	# Forcado e ancinho encostados no celeiro
	for q in 2:
		var foot := barn * Vector3(4.6 + q * 0.5, 0.0, -0.6)
		rod(smooth, foot, barn * Vector3(4.6 + q * 0.5, 2.6, -0.1), 0.035, 0.03, RoyalLook.WOOD_LIGHT, 4)
		kit.iron.box(Transform3D(barn.basis, barn * Vector3(4.6 + q * 0.5, 2.7, -0.08)), Vector3(0.36, 0.3 if q == 0 else 0.08, 0.04), RoyalLook.STEEL)


static func _wheat_fields(kit: RoyalLook.Kit, s: float, side: int, d: float, _rng: RandomNumberGenerator) -> void:
	_clear(s - 122.0, s + 102.0, side, d + 24.0)
	# Dois talhões ao longo da reta, com um caminho no meio, espantalhos e fardos já colhidos
	for k in 2:
		var xf := _site(s - 46.0 + k * 92.0, side, d)
		wheat(kit, xf, -38.0, 38.0, 1.5, 19.0)
		scarecrow(kit, _gp(xf, -14.0 + k * 22.0, 9.0), 0.4 * (1.0 - 2.0 * k))
		fence(kit, [_gp(xf, -40.0, 0.4), _gp(xf, -36.0, 0.4), _gp(xf, -32.0, 0.4)])
	var mid := _site(s, side, d)
	cart(kit, _at(mid, 0.0, 6.0, PI * 0.5, 1.25), 0)
	for q in 4:
		var b := mid.basis * Basis(Vector3.UP, 0.3 * q) * Basis(Vector3.RIGHT, PI * 0.5)
		kit.stone.posts().cylinder(Transform3D(b, _gp(mid, -3.0 + q * 2.0, 12.0 + (q % 2) * 2.4) + Vector3.UP * 0.75 - b.y * 0.7), 0.78, 0.78, 1.4, RoyalLook.STRAW.darkened(0.05 * q), 10)


# ---------------------------------------------------------------------------
# Curva do Ferreiro: a forja
# ---------------------------------------------------------------------------
static func _forge(kit: RoyalLook.Kit, s: float, side: int, d: float, rng: RandomNumberGenerator) -> void:
	var xf := _site(s, side, d)
	_clear(s - 47.0, s + 27.0, side, d + 18.0)
	var mb := kit.stone
	var smooth := mb.posts()
	var f := _at(xf, 0.0, 2.0, 0.0, 1.35)
	var w := 8.0
	var dd := 6.0
	# Telheiro aberto: seis esteios, vigas e telhado de telha
	for sx: float in [-w * 0.5, 0.0, w * 0.5]:
		for sz: float in [0.0, dd]:
			rod(smooth, f * Vector3(sx, -0.4, sz), f * Vector3(sx, 3.3, sz), 0.13, 0.12, RoyalLook.WOOD_DARK, 6)
	for sz: float in [0.0, dd]:
		mb.box(f * Transform3D(Basis(), Vector3(0.0, 3.3, sz)), Vector3(w + 0.6, 0.24, 0.24), RoyalLook.WOOD_DARK)
	RoyalCastle.gable(kit.roof, f * Transform3D(Basis(), Vector3(0.0, 3.4, dd * 0.5)), w + 1.6, dd + 1.8, 2.5, RoyalLook.ROOF_TILE, RoyalLook.WOOD)
	# Fornalha de pedra no fundo, com a chaminé atravessando o telhado e a boca acesa
	mb.box(f * Transform3D(Basis(), Vector3(-1.4, 0.7, dd - 1.2)), Vector3(3.2, 2.6, 2.2), RoyalLook.STONE)
	mb.box(f * Transform3D(Basis(), Vector3(-1.4, 2.1, dd - 1.2)), Vector3(3.5, 0.3, 2.5), RoyalLook.STONE_LIGHT)
	mb.box(f * Transform3D(Basis(), Vector3(-1.4, 4.9, dd - 0.9)), Vector3(1.4, 5.6, 1.4), RoyalLook.STONE_DARK)
	mb.box(f * Transform3D(Basis(), Vector3(-1.4, 7.8, dd - 0.9)), Vector3(1.7, 0.3, 1.7), RoyalLook.STONE_LIGHT)
	mb.box(f * Transform3D(Basis(), Vector3(-1.4, 1.2, dd - 2.34)), Vector3(1.5, 1.0, 0.1), Color(0.08, 0.05, 0.04))
	kit.embers.box(f * Transform3D(Basis(), Vector3(-1.4, 0.92, dd - 2.42)), Vector3(1.3, 0.34, 0.1), Color(1.0, 0.4, 0.08))
	RoyalLook.flame(kit.flames, f * Vector3(-1.4, 1.0, dd - 2.5), 0.9, 0.8, 3.0)
	kit.fires.append([f * Vector3(-1.4, 1.8, dd - 3.6), 2.6, 17.0])
	# Fole ao lado da fornalha
	smooth.blob(f * Vector3(1.0, 1.1, dd - 1.4), Vector3(0.7, 0.34, 0.5), Color(0.42, 0.26, 0.16), 7, 4, 0.2)
	rod(smooth, f * Vector3(1.0, 1.1, dd - 1.4), f * Vector3(-0.1, 1.1, dd - 1.6), 0.07, 0.04, RoyalLook.IRON, 5)
	# Bigorna num toco, com o martelo; tina d'água; rebolo
	var anvil := f * Vector3(-0.6, 0.0, 2.2)
	stump(kit, anvil, 0.5, 0.62)
	kit.iron.box(Transform3D(f.basis, anvil + Vector3.UP * 0.74), Vector3(0.6, 0.22, 0.36), RoyalLook.IRON)
	kit.iron.box(Transform3D(f.basis, anvil + Vector3.UP * 0.95), Vector3(0.9, 0.2, 0.34), RoyalLook.STEEL.darkened(0.2))
	rod(kit.iron, anvil + Vector3.UP * 0.95 + f.basis.x * 0.45, anvil + Vector3.UP * 0.97 + f.basis.x * 0.95, 0.14, 0.02, RoyalLook.STEEL.darkened(0.2), 6)
	rod(smooth, anvil + Vector3.UP * 1.08 + f.basis.z * 0.1, anvil + Vector3.UP * 1.12 - f.basis.x * 0.6 + f.basis.z * 0.2, 0.03, 0.03, RoyalLook.WOOD, 4)
	kit.iron.box(Transform3D(f.basis, anvil + Vector3.UP * 1.1 + f.basis.z * 0.1), Vector3(0.14, 0.14, 0.3), RoyalLook.IRON)
	MarketVillage.barrel(kit, f * Vector3(2.4, 0.0, 2.4), 1.2)
	var gs := f * Vector3(3.0, 0.9, 4.6)
	rod(smooth, gs - f.basis.z * 0.1, gs + f.basis.z * 0.1, 0.55, 0.55, ROCK.lightened(0.1), 12)
	rod(smooth, gs + f.basis.z * 0.1, gs - f.basis.z * 0.1, 0.55, 0.55, ROCK.lightened(0.1), 12)
	for sz: float in [-0.3, 0.3]:
		rod(smooth, f * Vector3(3.0, -0.3, 4.6 + sz), gs + f.basis.z * sz, 0.06, 0.06, RoyalLook.WOOD_DARK, 5)
	# Obra pronta: espadas num cavalete, escudos, ferraduras na viga e uma armadura
	var rack := f * Vector3(-3.2, 0.0, 0.3)
	for sx: float in [-0.7, 0.7]:
		rod(smooth, rack + f.basis.x * sx - Vector3.UP * 0.3, rack + f.basis.x * sx + Vector3.UP * 1.5, 0.06, 0.06, RoyalLook.WOOD_DARK, 5)
	rod(smooth, rack - f.basis.x * 0.8 + Vector3.UP * 1.4, rack + f.basis.x * 0.8 + Vector3.UP * 1.4, 0.05, 0.05, RoyalLook.WOOD, 5)
	for q in 4:
		var hilt := rack + f.basis.x * (-0.5 + q * 0.33) + Vector3.UP * 1.46
		kit.iron.box(Transform3D(f.basis, hilt - Vector3.UP * 0.62), Vector3(0.08, 1.1, 0.03), RoyalLook.STEEL.lightened(0.25))
		kit.iron.box(Transform3D(f.basis, hilt - Vector3.UP * 0.06), Vector3(0.3, 0.05, 0.05), RoyalLook.GOLD.darkened(0.2))
	RoyalLook.shield(kit, f * Vector3(w * 0.5 + 0.1, 2.2, 0.0) - f.basis.z * 0.14, -f.basis.z, Vector3.UP, 0.9, RoyalLook.PURPLE)
	RoyalLook.shield(kit, f * Vector3(-w * 0.5 - 0.1, 2.2, 0.0) - f.basis.z * 0.14, -f.basis.z, Vector3.UP, 0.9)
	for q in 5:
		ring(kit.iron, Transform3D(f.basis * Basis(Vector3.RIGHT, PI * 0.5), f * Vector3(1.0 + q * 0.5, 2.9, -0.16)), 0.17, 0.11, 0.04, RoyalLook.IRON, 8)
	# Tabuleta: a bigorna dourada num braço de ferro
	rod(kit.iron, f * Vector3(w * 0.5, 3.0, 0.0), f * Vector3(w * 0.5 + 1.5, 3.0, 0.0), 0.04, 0.04, RoyalLook.IRON, 4)
	mb.box(f * Transform3D(Basis(), Vector3(w * 0.5 + 0.9, 2.4, 0.0)), Vector3(1.0, 0.9, 0.08), RoyalLook.WOOD)
	kit.iron.box(f * Transform3D(Basis(), Vector3(w * 0.5 + 0.9, 2.45, -0.06)), Vector3(0.6, 0.16, 0.04), RoyalLook.GOLD)
	kit.iron.box(f * Transform3D(Basis(), Vector3(w * 0.5 + 0.9, 2.25, -0.06)), Vector3(0.3, 0.3, 0.04), RoyalLook.GOLD)
	# Carvão, lenha e a casa do ferreiro ao lado
	for q in 7:
		smooth.blob(_gp(xf, 6.4 + rng.randf_range(-0.9, 0.9), 6.0 + rng.randf_range(-0.7, 0.7)) + Vector3.UP * rng.randf_range(0.15, 0.6), Vector3(0.5, 0.36, 0.5),
			Color(0.1, 0.1, 0.11), 6, 4, 0.15)
	log_pile(kit, _at(xf, 7.6, 2.2, 0.1), 3, 2.2, 0.18)
	var house := _at(xf, -13.0, 4.0, 0.12, 1.3)
	cottage(kit, house, 6.0, 5.0, 2.8, RoyalLook.PLASTER, RoyalLook.ROOF_TILE, true, true, true)
	cart(kit, _at(xf, 11.5, 3.6, 0.5, 1.25), 4)


# ---------------------------------------------------------------------------
# Subida do Moinho: o moleiro
# ---------------------------------------------------------------------------
static func _miller(kit: RoyalLook.Kit, s: float, side: int, d: float, _rng: RandomNumberGenerator) -> void:
	var xf := _site(s, side, d)
	_clear(s - 46.0, s + 26.0, side, d + 18.0)
	var house := _at(xf, -3.0, 4.0, 0.08, 1.3)
	cottage(kit, house, 7.0, 5.6, 2.9, RoyalLook.PLASTER, RoyalLook.ROOF_RED, true, true, true)
	# Sacos de farinha empilhados e a carroça carregada
	for q in 8:
		var row := q / 4
		sack(kit, _gp(xf, 3.4 + (q % 4) * 0.68 + row * 0.3, 3.0) + Vector3.UP * row * 0.5, 1.0, Color(0.95, 0.93, 0.88).darkened(0.04 * (q % 3)))
	cart(kit, _at(xf, 8.6, 3.4, 0.35, 1.25), 2)
	fence(kit, [_gp(xf, -12.0, 1.0), _gp(xf, -8.5, 1.0), _gp(xf, -6.0, 1.0)])
	MarketVillage.barrel(kit, _gp(xf, 2.4, 4.6))
	# Mó encostada na parede
	var ms := house * Vector3(4.2, 0.75, -0.2)
	rod(kit.stone.posts(), ms - house.basis.z * 0.12, ms + house.basis.z * 0.12, 0.75, 0.75, ROCK.lightened(0.14), 12)
	rod(kit.stone.posts(), ms + house.basis.z * 0.12, ms - house.basis.z * 0.12, 0.75, 0.75, ROCK.lightened(0.14), 12)


# ---------------------------------------------------------------------------
# Reta das Bandeiras: o campo do torneio
# ---------------------------------------------------------------------------
## A liça: barreira de tábuas com um pano listrado, um mastro em cada ponta.
static func _tilt(kit: RoyalLook.Kit, s0: float, s1: float, side: int, d: float) -> void:
	var smooth := kit.stone.posts()
	var n := int((s1 - s0) / 4.0)
	for k in n + 1:
		var a := _site(s0 + k * 4.0, side, d)
		rod(smooth, a * Vector3(0.0, -0.3, 0.0), a * Vector3(0.0, 1.5, 0.0), 0.08, 0.08, RoyalLook.WOOD_DARK, 5)
		if k < n:
			var b := _site(s0 + (k + 1) * 4.0, side, d)
			var top_a := a * Vector3(0.0, 1.42, 0.0)
			var top_b := b * Vector3(0.0, 1.42, 0.0)
			rod(smooth, top_a, top_b, 0.07, 0.07, RoyalLook.WOOD, 5, false)
			var col: Color = RoyalLook.RED if k % 2 == 0 else RoyalLook.GOLD
			for sg: float in [-1.0, 1.0]:
				smooth.quad(top_a + a.basis.z * 0.08 * sg, top_b + b.basis.z * 0.08 * sg, top_b + b.basis.z * 0.08 * sg - Vector3.UP * 0.95, top_a + a.basis.z * 0.08 * sg - Vector3.UP * 0.95,
					col, a.basis.z * sg)
	for s: float in [s0 - 1.5, s1 + 1.5]:
		flag_mast(kit, _site(s, side, d).origin, 7.5, RoyalLook.PURPLE, 3.2)


## Estafermo: poste com uma trave que gira, o escudo de um lado e o saco do outro.
static func quintain(kit: RoyalLook.Kit, xf: Transform3D) -> void:
	var smooth := kit.stone.posts()
	rod(smooth, xf * Vector3(0.0, -0.4, 0.0), xf * Vector3(0.0, 3.0, 0.0), 0.12, 0.1, RoyalLook.WOOD_DARK, 6)
	rod(smooth, xf * Vector3(-1.5, 2.8, 0.0), xf * Vector3(1.5, 2.8, 0.0), 0.06, 0.06, RoyalLook.WOOD, 5)
	RoyalLook.shield(kit, xf * Vector3(-1.5, 2.3, -0.08), -xf.basis.z, Vector3.UP, 0.8, RoyalLook.PURPLE)
	rod(smooth, xf * Vector3(1.5, 2.8, 0.0), xf * Vector3(1.5, 2.0, 0.0), 0.02, 0.02, ROPE, 4, false)
	smooth.blob(xf * Vector3(1.5, 1.7, 0.0), Vector3(0.26, 0.36, 0.26), CANVAS.darkened(0.1), 6, 4, 0.2)


## Camarote do torneio: tablado com degraus, fundo de pano roxo, toldo listrado e dois tronos.
static func royal_box(kit: RoyalLook.Kit, xf: Transform3D) -> void:
	var mb := kit.stone
	var smooth := mb.posts()
	var w := 8.0
	var dd := 4.0
	mb.box(xf * Transform3D(Basis(), Vector3(0.0, 0.3, dd * 0.5)), Vector3(w, 1.8, dd), RoyalLook.WOOD)
	for q in 3:
		mb.box(xf * Transform3D(Basis(), Vector3(0.0, 0.2 + q * 0.3 - 0.5, -0.4 - (2 - q) * 0.4)), Vector3(2.4, 1.0, 0.44), RoyalLook.WOOD_LIGHT)
	for sx: float in [-w * 0.5, w * 0.5]:
		for sz: float in [0.1, dd - 0.1]:
			rod(smooth, xf * Vector3(sx, 1.2, sz), xf * Vector3(sx, 4.6 if sz > 1.0 else 4.0, sz), 0.09, 0.08, RoyalLook.WOOD_DARK, 5)
	# Fundo e laterais de pano, guarda-corpo com pano de brasão
	smooth.quad(xf * Vector3(-w * 0.5, 1.2, dd - 0.1), xf * Vector3(w * 0.5, 1.2, dd - 0.1), xf * Vector3(w * 0.5, 4.6, dd - 0.1), xf * Vector3(-w * 0.5, 4.6, dd - 0.1),
		RoyalLook.PURPLE, -xf.basis.z)
	smooth.quad(xf * Vector3(-w * 0.5, 1.2, dd - 0.06), xf * Vector3(w * 0.5, 1.2, dd - 0.06), xf * Vector3(w * 0.5, 4.6, dd - 0.06), xf * Vector3(-w * 0.5, 4.6, dd - 0.06),
		RoyalLook.PURPLE.darkened(0.2), xf.basis.z)
	mb.box(xf * Transform3D(Basis(), Vector3(0.0, 1.7, 0.08)), Vector3(w, 0.9, 0.1), RoyalLook.WOOD_DARK)
	for x: float in [-2.6, 0.0, 2.6]:
		RoyalLook.hanging(kit.cloth, xf * Vector3(x, 2.1, -0.02), xf.basis.x * -1.0, 1.3, 1.5, RoyalLook.RED if x == 0.0 else RoyalLook.PURPLE, false)
	# Toldo listrado inclinado para a frente, com saia
	var stripes := 8
	for q in stripes:
		var x0 := -w * 0.5 - 0.4 + (w + 0.8) * q / stripes
		var x1 := -w * 0.5 - 0.4 + (w + 0.8) * (q + 1) / stripes
		var col: Color = RoyalLook.RED if q % 2 == 0 else RoyalLook.GOLD
		kit.roof.quad(xf * Vector3(x0, 4.0, -0.5), xf * Vector3(x1, 4.0, -0.5), xf * Vector3(x1, 4.7, dd + 0.3), xf * Vector3(x0, 4.7, dd + 0.3), col, Vector3.UP)
		kit.roof.tri(xf * Vector3(x0, 4.0, -0.5), xf * Vector3(x1, 4.0, -0.5), xf * Vector3((x0 + x1) * 0.5, 3.5, -0.52), col.darkened(0.1), -xf.basis.z)
	# Tronos
	for x: float in [-1.0, 1.0]:
		mb.box(xf * Transform3D(Basis(), Vector3(x, 1.55, 2.3)), Vector3(0.9, 0.7, 0.8), RoyalLook.WOOD_DARK)
		mb.box(xf * Transform3D(Basis(), Vector3(x, 2.5, 2.66)), Vector3(0.9, 1.7, 0.12), RoyalLook.WOOD_DARK)
		smooth.box(xf * Transform3D(Basis(), Vector3(x, 1.94, 2.26)), Vector3(0.76, 0.1, 0.66), RoyalLook.RED)
		kit.iron.box(xf * Transform3D(Basis(), Vector3(x, 3.42, 2.66)), Vector3(0.5, 0.16, 0.14), RoyalLook.GOLD)
	for sx: float in [-w * 0.5, w * 0.5]:
		RoyalLook.pennant(kit.flags, xf * Vector3(sx, 5.6, dd - 0.1), 2.0, 0.8, RoyalLook.GOLD)
		rod(smooth, xf * Vector3(sx, 4.6, dd - 0.1), xf * Vector3(sx, 5.7, dd - 0.1), 0.04, 0.03, RoyalLook.WOOD_DARK, 5)


static func _tourney(kit: RoyalLook.Kit, s: float, side: int, d: float, rng: RandomNumberGenerator) -> void:
	# Fileira de mastros com bandeiras logo atrás da cerca, a reta inteira deste lado
	var world := RoyalWorld.of(_track)
	var span := world.span("Reta das Bandeiras")
	var n := int((span.y - span.x - 40.0) / 15.0)
	for k in n + 1:
		var sk := span.x + 20.0 + k * 15.0
		var base := _site(sk, side, -1.6).origin
		flag_mast(kit, base, 11.5 + 1.5 * (k % 2), FLAG_COLORS[k % FLAG_COLORS.size()], 6.0)
	_clear(span.x + 10.0, span.y - 10.0, side, d + 30.0)
	# A liça, paralela à pista, com o estafermo numa ponta e as armas na outra
	_tilt(kit, s - 34.0, s + 34.0, side, d + 2.5)
	quintain(kit, _site(s - 44.0, side, d + 3.0, 0.0, 1.4))
	lance_rack(kit, _site(s + 43.0, side, d + 3.5, 0.15, 1.4), 5)
	shield_rack(kit, _site(s + 51.0, side, d + 3.0, -0.1, 1.5), 4)
	lance_rack(kit, _site(s - 53.0, side, d + 4.0, -0.2, 1.4), 4)
	# Camarote de frente para a liça (de costas para o campo) e as tendas dos cavaleiros
	royal_box(kit, _site(s, side, d + 10.0, 0.0, 1.35))
	var k := 0
	for off: float in [-106.0, -88.0, -70.0, -22.0, 24.0, 70.0, 90.0, 110.0]:
		var deep := d + 13.0 + 6.0 * (k % 2)
		var xf := _site(s + off, side, deep, rng.randf_range(-0.4, 0.4), 1.45)
		pavilion(kit, xf, 3.0 + 0.5 * (k % 3), TENT_COLORS[k % TENT_COLORS.size()], 12)
		# Escudo do dono e um banco na porta
		RoyalLook.shield(kit, xf * Vector3(2.2, 1.5, -3.4), -xf.basis.z, Vector3.UP, 0.75, TENT_COLORS[k % TENT_COLORS.size()][0])
		rod(kit.stone.posts(), xf * Vector3(2.2, -0.3, -3.3), xf * Vector3(2.2, 2.0, -3.3), 0.05, 0.05, RoyalLook.WOOD_DARK, 5)
		k += 1
	for off: float in [-98.0, -40.0, 46.0, 100.0]:
		ridge_tent(kit, _site(s + off, side, d + 6.0, rng.randf_range(-0.3, 0.3), 1.35), 2.8, 3.6, 2.1, CANVAS.darkened(rng.randf_range(0.0, 0.12)))
	campfire(kit, _site(s - 79.0, side, d + 6.0).origin, true)
	campfire(kit, _site(s + 80.0, side, d + 6.0).origin, false)
	cart(kit, _site(s + 60.0, side, d + 5.0, 0.4), 1)
	cart(kit, _site(s - 60.0, side, d + 5.5, PI - 0.3), 2)
	for q in 4:
		MarketVillage.barrel(kit, _site(s + 31.0 + q * 0.9, side, d + 9.0 + 0.5 * (q % 2)).origin)


# ---------------------------------------------------------------------------
# Curva da Coroa
# ---------------------------------------------------------------------------
## A Coroa do Reino: coroa dourada de quatro arcos, com pedras, sobre um pedestal de pedra em
## degraus com os escudos do leão; em volta, braseiros e estandartes.
static func _crown(kit: RoyalLook.Kit, s: float, side: int, d: float) -> void:
	var xf := _site(s, side, d)
	_clear(s - 46.0, s + 18.0, side, d + 22.0)
	var mb := kit.stone
	var k := CROWN_SCALE
	var c := _at(xf, 0.0, 6.0)
	c.origin.y -= 0.2
	# Degraus octogonais e o pedestal
	var turn := Basis(Vector3.UP, PI / 8.0)
	var base := Transform3D(c.basis * turn, c.origin)
	mb.cylinder(base.translated(Vector3.UP * -1.5), 5.6 * k, 5.6 * k, 1.5 + 0.6 * k, RoyalLook.STONE_DARK, 8)
	mb.cylinder(base.translated(Vector3.UP * 0.6 * k), 4.6 * k, 4.6 * k, 0.6 * k, RoyalLook.STONE, 8)
	mb.cylinder(base.translated(Vector3.UP * 1.2 * k), 3.7 * k, 3.7 * k, 0.6 * k, RoyalLook.STONE_LIGHT, 8)
	mb.cylinder(base.translated(Vector3.UP * 1.8 * k), 2.7 * k, 2.4 * k, 3.6 * k, RoyalLook.STONE, 8)
	mb.cylinder(base.translated(Vector3.UP * 5.4 * k), 2.4 * k, 3.0 * k, 0.5 * k, RoyalLook.STONE_DARK, 8)
	mb.cylinder(base.translated(Vector3.UP * 5.9 * k), 3.0 * k, 3.0 * k, 0.4 * k, RoyalLook.STONE_LIGHT, 8)
	for q in 4:
		var n := c.basis * Basis(Vector3.UP, q * PI * 0.5) * Vector3.FORWARD
		RoyalLook.shield(kit, c.origin + n * 2.52 * k + Vector3.UP * 3.7 * k, n, Vector3.UP, 1.5 * k, RoyalLook.RED if q % 2 == 0 else RoyalLook.PURPLE)
	# A coroa
	var gold := RoyalLook.GOLD
	var iron := kit.iron
	var o := c.origin + Vector3.UP * 6.3 * k
	var cx := Transform3D(c.basis.scaled(Vector3.ONE * k), o)
	var r := 2.3
	ring(iron, cx, r, r - 0.16, 1.5, gold, 16)
	ring(iron, cx, r + 0.12, r - 0.2, 0.26, gold.lightened(0.1), 16)
	ring(iron, cx.translated_local(Vector3.UP * 1.3), r + 0.12, r - 0.2, 0.26, gold.lightened(0.1), 16)
	# Forro de veludo vermelho
	kit.stone.posts().blob(o + Vector3.UP * 1.5 * k, Vector3(r - 0.3, 1.25, r - 0.3) * k, RoyalLook.RED.darkened(0.1), 12, 6, 0.15)
	var jewels := [RoyalLook.RED, Color(0.2, 0.4, 0.85), RoyalLook.PURPLE, Color(0.15, 0.6, 0.35)]
	for q in 8:
		var a := TAU * q / 8.0
		var dir := c.basis * Vector3(cos(a), 0.0, sin(a))
		# Pedras na faixa
		iron.blob(o + dir * (r + 0.04) * k + Vector3.UP * 0.78 * k, Vector3(0.26, 0.3, 0.26) * k, jewels[q % 4], 6, 4)
		# Pontas: flor-de-lis nas quatro principais, cruzetas menores entre elas
		var tall := q % 2 == 0
		var foot := o + dir * (r - 0.06) * k + Vector3.UP * 1.5 * k
		var hh := (1.5 if tall else 0.9) * k
		rod(iron, foot, foot + Vector3.UP * hh, (0.3 if tall else 0.2) * k, 0.05 * k, gold, 4)
		iron.blob(foot + Vector3.UP * (hh + 0.12 * k), (Vector3(0.2, 0.2, 0.2) if tall else Vector3(0.14, 0.14, 0.14)) * k, gold.lightened(0.15), 6, 4)
		if tall:
			var t := dir.cross(Vector3.UP)
			for sg: float in [-1.0, 1.0]:
				rod(iron, foot + Vector3.UP * 0.5 * k, foot + (Vector3.UP * 1.05 + t * sg * 0.5) * k, 0.14 * k, 0.03 * k, gold, 4)
			# Arcos que sobem das pontas principais e se encontram no alto
			var prev := foot + Vector3.UP * 0.7 * k
			for seg in 6:
				var u := (seg + 1) / 6.0
				var pt := o + (dir * (r - 0.06) * cos(u * PI * 0.5) + Vector3.UP * (2.2 + 2.2 * sin(u * PI * 0.5))) * k
				rod(iron, prev, pt, 0.13 * k, 0.13 * k, gold, 5, false)
				if seg % 2 == 1 and seg < 5:
					iron.blob(pt + dir * 0.06 * k, Vector3(0.15, 0.15, 0.15) * k, Color(0.96, 0.95, 0.9), 5, 3)
				prev = pt
	# Orbe e cruz no alto
	var apex := o + Vector3.UP * 4.5 * k
	iron.blob(apex, Vector3(0.5, 0.5, 0.5) * k, gold.lightened(0.1), 8, 6)
	iron.box(Transform3D(c.basis, apex + Vector3.UP * 0.95 * k), Vector3(0.16, 1.1, 0.16) * k, gold)
	iron.box(Transform3D(c.basis, apex + Vector3.UP * 1.1 * k), Vector3(0.7, 0.16, 0.16) * k, gold)
	# Braseiros nos cantos da praça e estandartes roxos atrás
	for q in 4:
		var a := PI * 0.25 + q * PI * 0.5
		var at := _gp(xf, cos(a) * 7.6 * k, 6.0 + sin(a) * 7.6 * k)
		RoyalLook.brazier(kit, at, 2.2, 1.6, q == 0)
	for x: float in [-9.5, 9.5]:
		RoyalLook.banner(kit, _gp(xf, x * k, 6.0 + 7.0 * k), -xf.basis.z, 12.0, 2.6, RoyalLook.PURPLE)
	# Calçamento em volta do pedestal
	mb.cylinder(Transform3D(c.basis * turn, c.origin + Vector3.UP * -1.2), 9.0 * k, 9.0 * k, 1.42, MarketVillage.PAVING, 8)
