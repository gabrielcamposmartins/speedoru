class_name RoyalProps
extends RefCounted
## Objetos do reino em volta do Circuito Vale Real: o Arco da Largada (de pedra, segura as luzes de
## largada), estandartes vermelhos com o leão ao longo da volta, as estátuas dos cavaleiros na Reta
## dos Cavaleiros (armadura, lança, escudo e capa, sobre pedestais, com braseiros), braseiros nas
## chegadas das curvas, o moinho de vento no Grampo do Moinho (as pás giram) e os fardos de feno na
## Reta da Colheita. Os lugares com a cara de cada trecho (lenhador, forja, fazenda, torneio, a
## Coroa...) ficam em royal_details.gd.

const RoyalDetails := preload("res://scripts/track/royal_details.gd")

## Estandartes: intervalo (m) ao longo da volta e afastamento além da barreira.
const BANNER_EVERY := 46.0
const BANNER_OUT := 1.7
## Estátuas: intervalo (m) na Reta dos Cavaleiros, afastamento além do muro e altura do cavaleiro.
const STATUE_EVERY := 58.0
const STATUE_OUT := 3.4
const KNIGHT := 6.6
const ARMOR := Color(0.34, 0.37, 0.44)
const ARMOR_DARK := Color(0.2, 0.22, 0.27)
const ARMOR_TRIM := Color(0.86, 0.68, 0.22)


## Pás do moinho girando.
class Sails:
	extends Node3D
	var speed := 0.35

	func _process(delta: float) -> void:
		rotate_object_local(Vector3.FORWARD, speed * delta)


static func build(track: RaceTrack, terrain: TrackTerrain, parent: Node3D) -> void:
	var world := RoyalWorld.of(track)
	if world == null:
		return
	var root := Node3D.new()
	root.name = "Royal"
	parent.add_child(root)
	var kit := RoyalLook.Kit.new()
	_start_arch(track, kit)
	_banners(track, world, kit)
	_statues(track, world, kit)
	_corner_braziers(track, world, kit)
	_hay(track, world, terrain, kit)
	kit.commit(root, "Props")
	_windmill(track, world, terrain, root)
	RoyalDetails.build(track, world, terrain, root)


## Lugar livre para um objeto logo atrás da barreira em s, do lado `side`: fora dos boxes, das
## arquibancadas, do túnel, da ponte, do portão e da vila.
static func _free(track: RaceTrack, world: RoyalWorld, s: float, side: int, village_ok := false) -> bool:
	var p := track.path
	var i := p.index_at(s)
	if track.barrier_kind[RaceTrack._si(side)][i] == RaceTrack.Barrier.NONE:
		return false
	if track.layout.has_pit and side == track.layout.pit_side and track.pit_width[i] > 0.1:
		return false
	if TrackProps._stand_clearance(track, s, side) > 0.0 or track.in_tunnel(i):
		return false
	var b := world.span("bridge")
	var t := world.span("tunnel")
	var v := world.span("village")
	var g := world.at("gate")
	if track.in_span(s, b.x - 10.0, b.y + 10.0) or track.in_span(s, t.x - 34.0, t.y + 34.0) or track.in_span(s, g - 22.0, g + 22.0):
		return false
	if not village_ok and track.in_span(s, v.x - 6.0, v.y + 6.0):
		return false
	return true


## Ponto no chão a `d` m além da barreira em s.
static func _behind(track: RaceTrack, s: float, side: int, d: float) -> Vector3:
	var p := track.path
	var i := p.index_at(s)
	var k := RaceTrack._si(side)
	var thick := TrackBarriers.ROYAL_WALL_THICK if track.barrier_kind[k][i] == RaceTrack.Barrier.CONCRETE else TrackBarriers.ROYAL_FENCE_THICK
	var f := p.frame_at(s, side * (p.half_width(i, side) + track.barrier[k][i] + thick + d), 0.0)
	return f.origin - Vector3.UP * 0.1


# ---------------------------------------------------------------------------
# Arco da Largada
# ---------------------------------------------------------------------------
## Arco de pedra sobre a linha de largada: torre do lado da arquibancada, pilar sobre o muro dos
## boxes e a viga com ameias na altura do pórtico (as luzes de largada, do TrackProps, ficam embaixo
## dela), com o escudo do leão e estandartes nas duas faces.
static func _start_arch(track: RaceTrack, kit: RoyalLook.Kit) -> void:
	var p := track.path
	var lay := track.layout
	var i := p.index_at(0.0)
	var f := p.frame_at(0.0)
	f.basis = Basis(f.basis.x, Vector3.UP, f.basis.x.cross(Vector3.UP).normalized())
	var mb := kit.stone
	var beam_y := TrackProps.START_BEAM
	var beam_h := 3.0
	var depth := 2.6
	var ends: Array[float] = []
	for side: int in [1, -1]:
		var pit := lay.has_pit and side == lay.pit_side and track.pit_width[i] > 0.0
		var w := 1.3 if pit else 4.2
		var d := p.half_width(i, side) + ((1.5 - w * 0.5) if pit else (track.outer_distance(i, side) + 0.4))
		var c := f.origin + f.basis.x * side * (d + w * 0.5)
		var h := beam_y + beam_h + (0.0 if pit else 3.4)
		mb.box(Transform3D(f.basis, c + Vector3.UP * (h * 0.5 - 1.5)), Vector3(w, h + 3.0, depth + (0.0 if pit else 1.6)), RoyalLook.STONE, RoyalLook.STONE_LIGHT)
		ends.append(side * d)
		if pit:
			continue
		# Torre: cornija, ameias, telhado em pirâmide e estandartes nas duas faces
		var top := c + Vector3.UP * h
		mb.box(Transform3D(f.basis, top - Vector3.UP * 0.35), Vector3(w + 0.8, 0.7, depth + 2.4), RoyalLook.STONE_DARK)
		for e: Array in [[1.0, 0.0], [-1.0, 0.0], [0.0, 1.0], [0.0, -1.0]]:
			var n: Vector3 = f.basis * Vector3(e[0], 0.0, e[1])
			var t := n.cross(Vector3.UP)
			var half := (w if e[0] != 0.0 else depth + 1.6) * 0.5 + 0.4
			var span := (depth + 1.6 if e[0] != 0.0 else w) + 0.8
			RoyalLook.merlons(mb, top + n * half - t * span * 0.5, top + n * half + t * span * 0.5, -n, 0.5, 0.9, 1.0)
		mb.cylinder(Transform3D(f.basis * Basis(Vector3.UP, PI * 0.25), top + Vector3.UP * 0.2), 2.5, 0.0, 3.4, RoyalLook.ROOF_RED, 4)
		RoyalLook.pennant(kit.flags, top + Vector3.UP * 5.6, 3.0, 1.2)
		mb.posts().cylinder(Transform3D(Basis(), top + Vector3.UP * 3.2), 0.07, 0.05, 2.6, RoyalLook.WOOD_DARK, 5)
		for face: float in [-1.0, 1.0]:
			var n := f.basis.z * face
			RoyalLook.hanging(kit.cloth, c + n * ((depth + 1.6) * 0.5 + 0.08) + Vector3.UP * (h - 1.4), Vector3.UP.cross(n), 1.9, 5.0)
			RoyalLook.torch(kit, c + n * ((depth + 1.6) * 0.5 + 0.05) - f.basis.x * side * (w * 0.5 - 0.5) + Vector3.UP * 3.2, n, face < 0.0)
	# Viga entre os dois apoios, com cordão claro, ameias e o escudo no meio
	var a := f.origin + f.basis.x * ends[0]
	var b := f.origin + f.basis.x * ends[1]
	var mid := (a + b) * 0.5 + Vector3.UP * (beam_y + beam_h * 0.5)
	var length := a.distance_to(b)
	mb.box(Transform3D(f.basis, mid), Vector3(length, beam_h, depth), RoyalLook.STONE, RoyalLook.STONE_LIGHT)
	mb.box(Transform3D(f.basis, mid - Vector3.UP * (beam_h * 0.5 - 0.2)), Vector3(length, 0.4, depth + 0.3), RoyalLook.STONE_LIGHT)
	var top_a := a + Vector3.UP * (beam_y + beam_h)
	var top_b := b + Vector3.UP * (beam_y + beam_h)
	for face: float in [-1.0, 1.0]:
		var n := f.basis.z * face
		RoyalLook.merlons(mb, top_b + n * depth * 0.5, top_a + n * depth * 0.5, -n, 0.5, 0.9, 1.0)
		RoyalLook.shield(kit, mid + n * (depth * 0.5 + 0.1) + Vector3.UP * 0.1, n, Vector3.UP, 2.1)
		# Panos roxos dos dois lados do escudo
		for x: float in [-0.3, 0.3]:
			var at := mid + f.basis.x * length * x + n * (depth * 0.5 + 0.06) + Vector3.UP * (beam_h * 0.5 - 0.5)
			RoyalLook.hanging(kit.cloth, at, Vector3.UP.cross(n), 1.0, 2.2, RoyalLook.PURPLE, true)


# ---------------------------------------------------------------------------
# Estandartes e braseiros
# ---------------------------------------------------------------------------
static func _banners(track: RaceTrack, world: RoyalWorld, kit: RoyalLook.Kit) -> void:
	var p := track.path
	var n := int(p.length / BANNER_EVERY)
	var statues := world.span("statues")
	for k in n:
		var s := (k + 0.5) * p.length / n
		# Na Reta dos Cavaleiros os estandartes ficam entre as estátuas (lá embaixo)
		if track.in_span(s, statues.x - 10.0, statues.y + 10.0):
			continue
		var side := 1 if k % 2 == 0 else -1
		if not _free(track, world, s, side):
			side = -side
			if not _free(track, world, s, side):
				continue
		var i := p.index_at(s)
		var base := _behind(track, s, side, BANNER_OUT)
		# De frente para quem chega, um pouco virado para a pista
		var face := (-p.tangents[i] * 0.85 - p.lefts[i] * side * 0.5).normalized()
		RoyalLook.banner(kit, base, face, 7.2, 1.5, RoyalLook.RED if (k / 2) % 3 != 2 else RoyalLook.PURPLE)


## Um par de braseiros na chegada das curvas mais fechadas (do lado de fora, atrás da barreira).
static func _corner_braziers(track: RaceTrack, world: RoyalWorld, kit: RoyalLook.Kit) -> void:
	var p := track.path
	for name: String in ["Esses da Floresta (1)", "Curva da Muralha", "Grampo do Castelo", "Curva do Ferreiro", "Grampo do Moinho",
			"Curva da Coroa"]:
		var span := world.span(name)
		if span.x == span.y:
			continue
		var i := p.index_at((span.x + span.y) * 0.5)
		var outside := -1 if p.curvature[i] > 0.0 else 1
		for s: float in [span.x - 6.0, span.y + 6.0]:
			if _free(track, world, s, outside):
				RoyalLook.brazier(kit, _behind(track, s, outside, 1.4), 1.5, 1.0, true)


# ---------------------------------------------------------------------------
# Estátuas dos cavaleiros
# ---------------------------------------------------------------------------
static func _statues(track: RaceTrack, world: RoyalWorld, kit: RoyalLook.Kit) -> void:
	var p := track.path
	var span := world.span("statues")
	var length := fposmod(span.y - span.x, p.length)
	var n := maxi(int(length / STATUE_EVERY), 1)
	# Sem árvores nem pinheiros na faixa das estátuas (elas somem no meio deles)
	for side: int in [1, -1]:
		var si := RaceTrack._si(side)
		var strip := PackedVector2Array()
		var back := PackedVector2Array()
		for i in track.span_indices(span.x - 12.0, span.y + 12.0, 3):
			var a := track.edge_point(i, side, track.barrier[si][i])
			var b := track.edge_point(i, side, track.barrier[si][i] + RoyalWorld.STATUE_DEPTH + 6.0)
			strip.append(Vector2(a.x, a.z))
			back.append(Vector2(b.x, b.z))
		back.reverse()
		strip.append_array(back)
		track.footprints.append(strip)
	for k in n + 1:
		var s := span.x + length * k / n
		var i := p.index_at(s)
		for side: int in [1, -1]:
			if not _free(track, world, s, side, true):
				continue
			var base := _behind(track, s, side, STATUE_OUT)
			var to_track := -p.lefts[i] * side
			# Olhando para a pista, um pouco virado para quem chega
			var face := (to_track * 0.8 - p.tangents[i] * 0.6).normalized()
			_knight(kit, base, face, side)
			# Braseiro e estandarte entre uma estátua e a próxima
			var mid := s + STATUE_EVERY * 0.5
			if k < n and _free(track, world, mid, side, true):
				RoyalLook.brazier(kit, _behind(track, mid, side, 1.5), 1.6, 1.1, k % 2 == 0)
				var j := p.index_at(mid)
				RoyalLook.banner(kit, _behind(track, mid + 7.0, side, 2.2), (-p.tangents[j] * 0.85 - p.lefts[j] * side * 0.5).normalized(), 8.4, 1.8)


## Estátua de cavaleiro sobre um pedestal de pedra: armadura de aço escuro com frisos dourados, elmo
## com penacho vermelho, capa, lança numa das mãos (a de fora) e o escudo do leão na outra.
static func _knight(kit: RoyalLook.Kit, base: Vector3, face: Vector3, side: int) -> void:
	face = Vector3(face.x, 0.0, face.z).normalized()
	var right := Vector3.UP.cross(face).normalized()
	var basis := Basis(right, Vector3.UP, face)
	var mb := kit.stone
	var iron := kit.iron
	# Pedestal em três degraus
	mb.box(Transform3D(basis, base + Vector3.UP * 0.3), Vector3(3.6, 0.6, 3.6), RoyalLook.STONE_DARK)
	mb.box(Transform3D(basis, base + Vector3.UP * 1.45), Vector3(2.8, 1.7, 2.8), RoyalLook.STONE)
	mb.box(Transform3D(basis, base + Vector3.UP * 2.45), Vector3(3.2, 0.3, 3.2), RoyalLook.STONE_LIGHT)
	RoyalLook.shield(kit, base + face * 1.42 + Vector3.UP * 1.5, face, Vector3.UP, 0.95)
	var k := KNIGHT / 6.6
	var o := base + Vector3.UP * 2.6
	var xf := Transform3D(basis, o)
	# Pernas e botas
	for x: float in [-0.48, 0.48]:
		iron.box(xf * Transform3D(Basis(), Vector3(x, 0.22, 0.12) * k), Vector3(0.52, 0.44, 0.9) * k, ARMOR_DARK)
		iron.cylinder(xf * Transform3D(Basis(), Vector3(x, 0.4, 0.0) * k), 0.3 * k, 0.36 * k, 1.5 * k, ARMOR, 8, false)
		iron.blob(xf * (Vector3(x, 1.95, 0.06) * k), Vector3(0.36, 0.3, 0.38) * k, ARMOR_TRIM, 8, 5)
		iron.cylinder(xf * Transform3D(Basis(), Vector3(x, 2.0, 0.0) * k), 0.37 * k, 0.42 * k, 1.1 * k, ARMOR, 8, false)
	# Saiote, couraça e gola
	var skirt := PackedVector2Array([Vector2(1.0, 0.0), Vector2(0.92, 0.5), Vector2(0.72, 0.95)])
	var torso := PackedVector2Array([Vector2(0.7, 0.0), Vector2(0.84, 0.55), Vector2(0.98, 1.2), Vector2(0.9, 1.65), Vector2(0.42, 1.92)])
	for q in skirt.size():
		skirt[q] *= k
	for q in torso.size():
		torso[q] *= k
	iron.lathe(xf * Transform3D(Basis.from_scale(Vector3(1.0, 1.0, 0.72)), Vector3(0, 2.75, 0) * k), skirt, ARMOR_DARK, 12)
	iron.lathe(xf * Transform3D(Basis.from_scale(Vector3(1.0, 1.0, 0.7)), Vector3(0, 3.6, 0) * k), torso, ARMOR, 12)
	iron.cylinder(xf * Transform3D(Basis.from_scale(Vector3(1.0, 1.0, 0.72)), Vector3(0, 3.55, 0) * k), 0.76 * k, 0.72 * k, 0.16 * k, ARMOR_TRIM, 12, false)
	# Ombreiras, braços e manoplas: a mão da lança (do lado de fora da pista) e a do escudo
	var spear_side := 1.0 if side > 0 else -1.0
	for x: float in [-1.0, 1.0]:
		iron.blob(xf * (Vector3(x * 1.08, 5.1, 0.0) * k), Vector3(0.5, 0.4, 0.5) * k, ARMOR_TRIM if x == spear_side else ARMOR, 8, 5)
		var shoulder := xf * (Vector3(x * 1.12, 4.95, 0.0) * k)
		var hand := xf * (Vector3(x * 1.42, 3.5, 0.5) * k)
		var dir := (hand - shoulder).normalized()
		var bx := dir.cross(face).normalized()
		iron.cylinder(Transform3D(Basis(bx, dir, bx.cross(dir)), shoulder), 0.26 * k, 0.22 * k, shoulder.distance_to(hand), ARMOR, 8, false)
		iron.blob(hand, Vector3(0.27, 0.27, 0.27) * k, ARMOR_DARK, 7, 4)
		if x == spear_side:
			# Lança: haste de madeira com ponta de aço e uma flâmula
			var foot := xf * (Vector3(x * 1.5, 0.0, 0.62) * k)
			var tall := KNIGHT * 1.42
			mb.posts().cylinder(Transform3D(Basis(), foot), 0.07 * k, 0.06 * k, tall, RoyalLook.WOOD_DARK, 6)
			iron.cylinder(Transform3D(Basis(), foot + Vector3.UP * tall), 0.16 * k, 0.0, 0.95 * k, RoyalLook.STEEL.lightened(0.25), 6)
			RoyalLook.pennant(kit.flags, foot + Vector3.UP * (tall - 0.2), 1.9, 0.8)
		else:
			RoyalLook.shield(kit, hand + face * 0.36 * k - Vector3.UP * 0.5 * k + right * x * 0.1, (face + right * x * 0.25).normalized(), Vector3.UP, 1.55 * k)
	# Elmo com viseira, friso e penacho vermelho
	var helm := PackedVector2Array([Vector2(0.4, 0.0), Vector2(0.5, 0.28), Vector2(0.52, 0.6), Vector2(0.4, 0.92), Vector2(0.0, 1.06)])
	for q in helm.size():
		helm[q] *= k
	iron.lathe(xf * Transform3D(Basis(), Vector3(0, 5.42, 0) * k), helm, ARMOR, 12)
	iron.box(xf * Transform3D(Basis(), Vector3(0, 5.98, 0.44) * k), Vector3(0.62, 0.1, 0.2) * k, Color(0.05, 0.05, 0.07))
	iron.box(xf * Transform3D(Basis(), Vector3(0, 5.84, 0.5) * k), Vector3(0.08, 0.5, 0.12) * k, ARMOR_TRIM)
	for q in 5:
		var t := q / 4.0
		iron.blob(xf * (Vector3(0, 6.5 + sin(t * PI) * 0.34, 0.2 - t * 0.9) * k), Vector3(0.14, 0.3 - t * 0.1, 0.24) * k, RoyalLook.RED, 6, 4)
	# Capa vermelha nas costas, até a panturrilha
	var cl := xf * (Vector3(-0.92, 5.05, -0.5) * k)
	var cr := xf * (Vector3(0.92, 5.05, -0.5) * k)
	var bl := xf * (Vector3(-1.1, 0.9, -1.05) * k)
	var br := xf * (Vector3(1.1, 0.9, -1.05) * k)
	kit.roof.quad(cl, cr, br, bl, RoyalLook.RED.darkened(0.08), -face)


# ---------------------------------------------------------------------------
# Moinho e feno
# ---------------------------------------------------------------------------
## Moinho de vento do lado de fora do Grampo do Moinho (atrás da arquibancada): torre de pedra
## afinando, cúpula de madeira e quatro pás de treliça com pano, girando.
static func _windmill(track: RaceTrack, world: RoyalWorld, terrain: TrackTerrain, root: Node3D) -> void:
	var p := track.path
	# Antes do grampo, do lado de fora da Subida do Moinho: fica bem à frente de quem sobe a reta
	var sub := world.span("Subida do Moinho")
	var s := lerpf(sub.x, sub.y, 0.55) if sub.x != sub.y else world.at("mill")
	var i := p.index_at(s)
	var hair := p.index_at(world.at("mill"))
	var outside := -1 if p.curvature[hair] > 0.0 else 1
	var d := track.structure_extent(i, outside) + 14.0
	var base := p.points[i] + p.lefts[i] * outside * d
	base.y = terrain.height_at(base.x, base.z)
	var to_track := (p.points[i] - base)
	to_track = Vector3(to_track.x, 0.0, to_track.z).normalized()
	var kit := RoyalLook.Kit.new()
	var body := PackedVector2Array([Vector2(5.6, -5.0), Vector2(5.2, 0.0), Vector2(4.2, 8.0), Vector2(3.6, 15.0), Vector2(3.9, 15.6)])
	kit.stone.lathe(Transform3D(Basis(), base), body, RoyalLook.STONE_LIGHT, 14)
	var cap := PackedVector2Array([Vector2(4.2, 0.0), Vector2(3.4, 1.8), Vector2(1.8, 3.4), Vector2(0.0, 4.2)])
	kit.stone.lathe(Transform3D(Basis(), base + Vector3.UP * 15.6), cap, RoyalLook.WOOD, 14)
	for y: float in [3.0, 8.5]:
		kit.lights.box(Transform3D(Basis(Vector3.UP.cross(to_track), Vector3.UP, to_track), base + to_track * (5.0 - y * 0.12) + Vector3.UP * y),
			Vector3(0.9, 1.5, 0.12), Color(RoyalLook.WINDOW, 1.0))
	kit.stone.box(Transform3D(Basis(Vector3.UP.cross(to_track), Vector3.UP, to_track), base + to_track * 5.25 + Vector3.UP * 1.2),
		Vector3(1.5, 2.4, 0.2), MarketVillage.DOOR)
	var hub := base + Vector3.UP * 16.4 + to_track * 4.6
	kit.stone.posts().cylinder(Transform3D(Basis(Vector3.UP.cross(to_track), to_track, Vector3.UP), hub - to_track * 2.2), 0.35, 0.3, 2.4, RoyalLook.WOOD_DARK, 8)
	var node := kit.commit(root, "Windmill")
	track.add_wide_footprint(PackedVector2Array([Vector2(base.x - 11, base.z - 11), Vector2(base.x + 11, base.z - 11),
		Vector2(base.x + 11, base.z + 11), Vector2(base.x - 11, base.z + 11)]))
	if RaceTrack.server_mode:
		return
	# Pás: no plano XY local, com o eixo (Z) apontado para a pista
	var sails := Sails.new()
	sails.name = "Sails"
	var wood := MeshBuilder.new()
	var canvas := MeshBuilder.new()
	for q in 4:
		var b := Basis(Vector3.BACK, q * PI * 0.5)
		wood.box(Transform3D(b, b * Vector3(0.0, 5.6, 0.0)), Vector3(0.22, 11.2, 0.22), RoyalLook.WOOD_DARK)
		for r in 6:
			wood.box(Transform3D(b, b * Vector3(0.95, 2.4 + r * 1.6, 0.05)), Vector3(1.9, 0.1, 0.1), RoyalLook.WOOD)
		wood.box(Transform3D(b, b * Vector3(1.9, 6.4, 0.05)), Vector3(0.1, 8.2, 0.1), RoyalLook.WOOD)
		canvas.quad(b * Vector3(0.14, 2.4, 0.0), b * Vector3(1.84, 2.4, 0.0), b * Vector3(1.84, 10.4, 0.0), b * Vector3(0.14, 10.4, 0.0),
			Color(0.95, 0.92, 0.84), Vector3.BACK)
	var mi := MeshInstance3D.new()
	var mesh := wood.commit(null, TrackMaterials.plain())
	canvas.commit(mesh, TrackMaterials.structure_two_sided())
	mi.mesh = mesh
	sails.add_child(mi)
	node.add_child(sails)
	sails.global_transform = Transform3D(Basis(Vector3.UP.cross(to_track), Vector3.UP, to_track), hub + to_track * 0.3)


## Fardos de feno e medas no campo ao lado da Reta da Colheita (do lado de fora).
static func _hay(track: RaceTrack, world: RoyalWorld, terrain: TrackTerrain, kit: RoyalLook.Kit) -> void:
	var p := track.path
	var span := world.span("Reta da Colheita")
	if span.x == span.y:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = 2207
	var mb := kit.stone.posts()
	for k in 26:
		var s := rng.randf_range(span.x - 60.0, span.y + 20.0)
		var i := p.index_at(s)
		var side := 1
		if TrackProps._stand_clearance(track, s, side) > 0.0:
			continue
		var d := track.structure_extent(i, side) + rng.randf_range(-6.0, 22.0)
		var at := p.points[i] + p.lefts[i] * side * d
		at.y = terrain.height_at(at.x, at.z)
		if k % 4 == 0:
			# Meda: monte alto com a ponta arredondada
			var prof := PackedVector2Array([Vector2(1.9, -0.4), Vector2(2.0, 0.8), Vector2(1.5, 2.2), Vector2(0.6, 3.0), Vector2(0.0, 3.2)])
			mb.lathe(Transform3D(Basis(), at), prof, RoyalLook.STRAW.darkened(rng.randf_range(0.0, 0.12)), 10)
		else:
			# Fardo redondo deitado
			var b := Basis(Vector3.UP, rng.randf() * TAU) * Basis(Vector3.RIGHT, PI * 0.5)
			mb.cylinder(Transform3D(b, at + Vector3.UP * 0.75 - b.y * 0.7), 0.78, 0.78, 1.4, RoyalLook.STRAW.darkened(rng.randf_range(0.0, 0.15)), 10)
