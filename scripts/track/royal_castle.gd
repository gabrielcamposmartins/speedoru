class_name RoyalCastle
extends RefCounted
## Castelo Real do Circuito Vale Real, no alto do morro atrás do Grampo do Castelo (aparece por cima
## das árvores desde a Reta Real): muralha em volta com torres redondas de telhado vermelho, a torre
## de menagem com torreões nos cantos, a grande torre, o salão e torres finas de alturas diferentes,
## janelas acesas e flâmulas nas pontas. Dele desce uma muralha com torres de vigia até o Portão do
## Castelo, por onde a pista passa: duas torres quadradas, o arco com a grade de ferro levantada, o
## escudo do leão, estandartes, tochas e braseiros.

const WALL_RADIUS := 54.0
const WALL_H := 13.0
const WALL_THICK := 3.0
## Portão sobre a pista: torres (largura x comprimento ao longo da pista x altura), o vão e o arco.
const GATE_TOWER := Vector3(6.4, 8.0, 17.0)
const GATE_DEPTH := 5.0
const GATE_SPRING := 5.2
const GATE_CROWN := 8.4
const GATE_TOP := 13.5
## Folga entre a barreira e a torre do portão.
const GATE_GAP := 0.5


static func build(track: RaceTrack, terrain: TrackTerrain, parent: Node3D) -> void:
	var world := RoyalWorld.of(track)
	if world == null:
		return
	var root := Node3D.new()
	root.name = "Castle"
	parent.add_child(root)
	var kit := RoyalLook.Kit.new()
	var center := Vector3(world.castle_center.x, world.castle_base, world.castle_center.y)
	_castle(kit, terrain, center, track)
	var gate_kit := RoyalLook.Kit.new()
	var anchor := _gate(track, world, terrain, gate_kit)
	_great_wall(gate_kit, terrain, anchor, center)
	kit.commit(root, "Keep")
	gate_kit.commit(root, "Gate")
	# Sem árvores dentro da muralha
	var poly := PackedVector2Array()
	for k in 24:
		var a := TAU * k / 24.0
		poly.append(world.castle_center + Vector2(cos(a), sin(a)) * (WALL_RADIUS + 12.0))
	track.add_wide_footprint(poly)
	# Nem em volta das torres do portão
	var s := world.at("gate")
	for side: int in [1, -1]:
		var k := RaceTrack._si(side)
		var strip := PackedVector2Array()
		var back := PackedVector2Array()
		for i in track.span_indices(s - 16.0, s + 16.0, 2):
			var a := track.edge_point(i, side, track.barrier[k][i])
			var b := track.edge_point(i, side, track.barrier[k][i] + (34.0 if side < 0 else 14.0))
			strip.append(Vector2(a.x, a.z))
			back.append(Vector2(b.x, b.z))
		back.reverse()
		strip.append_array(back)
		track.footprints.append(strip)


## Pano de muralha de a até b (centros no chão): pedra com passadiço e ameias dos dois lados; desce
## `sink` m abaixo do chão (o terreno pode variar).
static func wall(kit: RoyalLook.Kit, a: Vector3, b: Vector3, height: float, thick: float, sink := 6.0) -> void:
	var dir := b - a
	var length := Vector2(dir.x, dir.z).length()
	if length < 0.5:
		return
	var flat := Vector3(dir.x, 0.0, dir.z).normalized()
	var out := flat.cross(Vector3.UP).normalized()
	var basis := Basis(flat, Vector3.UP, flat.cross(Vector3.UP).normalized())
	var base_y := minf(a.y, b.y)
	var top_y := maxf(a.y, b.y) + height
	var mid := Vector3((a.x + b.x) * 0.5, (base_y - sink + top_y) * 0.5, (a.z + b.z) * 0.5)
	kit.stone.box(Transform3D(basis, mid), Vector3(length, top_y - base_y + sink, thick), RoyalLook.STONE, RoyalLook.STONE_LIGHT)
	var ta := Vector3(a.x, top_y, a.z)
	var tb := Vector3(b.x, top_y, b.z)
	RoyalLook.merlons(kit.stone, ta - out * thick * 0.5, tb - out * thick * 0.5, out, 0.5, 1.2, 1.0)
	RoyalLook.merlons(kit.stone, ta + out * thick * 0.5, tb + out * thick * 0.5, -out, 0.5, 1.2, 1.0)


## Flâmula numa haste no alto de uma torre.
static func _tip_flag(kit: RoyalLook.Kit, at: Vector3, k: int) -> void:
	RoyalLook.pennant(kit.flags, at, 4.6, 1.8, RoyalLook.RED if k % 2 == 0 else RoyalLook.GOLD)


static func _castle(kit: RoyalLook.Kit, terrain: TrackTerrain, center: Vector3, track: RaceTrack) -> void:
	# Muralha de 10 lados com uma torre redonda em cada canto; o chão de cada canto é o do terreno
	var corners: Array[Vector3] = []
	var sides := 10
	for k in sides:
		var a := TAU * k / sides + 0.2
		var c := center + Vector3(cos(a), 0.0, sin(a)) * WALL_RADIUS
		c.y = minf(terrain.height_at(c.x, c.z), center.y) - 0.5
		corners.append(c)
	for k in sides:
		var a := corners[k]
		var b := corners[(k + 1) % sides]
		wall(kit, a, b, WALL_H + (center.y - minf(a.y, b.y)) * 0.5, WALL_THICK, 10.0)
		var top := RoyalLook.tower(kit, a, 5.2, 21.0 + (k % 3) * 3.5 + (center.y - a.y), 9.0, RoyalLook.ROOF_RED, 14, 12.0)
		if k % 2 == 0:
			_tip_flag(kit, top + Vector3.UP * 14.0, k)
	# Torre de menagem: bloco alto com ameias e quatro torreões nos cantos
	var keep := Vector3(30.0, 40.0, 24.0)
	var kb := Basis(Vector3.UP, 0.35)
	var kc := center + kb * Vector3(4.0, 0.0, -2.0)
	kit.stone.box(Transform3D(kb, kc + Vector3.UP * (keep.y * 0.5 - 3.0)), Vector3(keep.x, keep.y + 6.0, keep.z), RoyalLook.STONE, RoyalLook.STONE_LIGHT)
	for e: Array in [[1, 0, keep.z], [-1, 0, keep.z], [0, 1, keep.x], [0, -1, keep.x]]:
		var n: Vector3 = kb * Vector3(e[0], 0.0, e[1])
		var t := n.cross(Vector3.UP)
		var half: float = (keep.x if e[0] != 0 else keep.z) * 0.5
		var w: float = e[2]
		var top := kc + n * half + Vector3.UP * keep.y
		RoyalLook.merlons(kit.stone, top - t * w * 0.5, top + t * w * 0.5, -n, 0.8, 1.6, 1.5)
		# Janelas altas em fileiras
		for row in 4:
			for col in int(w / 5.0):
				var c := kc + n * (half + 0.05) + t * ((col + 0.5) * 5.0 - int(w / 5.0) * 2.5) + Vector3.UP * (8.0 + row * 7.6)
				var on := fposmod(sin(col * 3.1 + row * 1.7 + e[0] * 5.0 + e[1] * 9.0) * 91.3, 1.0) < 0.55
				kit.lights.box(Transform3D(Basis(t, Vector3.UP, n), c), Vector3(1.1, 2.8, 0.1), Color(RoyalLook.WINDOW, 1.0 if on else 0.0))
	var k := 0
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			var c := kc + kb * Vector3(x * keep.x * 0.5, 0.0, z * keep.z * 0.5)
			var top := RoyalLook.tower(kit, c, 3.8, keep.y + 7.0 + k * 2.5, 9.5, RoyalLook.ROOF_RED, 12, 4.0)
			_tip_flag(kit, top + Vector3.UP * 14.4, k)
			k += 1
	# Grande torre (a mais alta) e torres finas em volta
	var great := kc + kb * Vector3(-3.0, 0.0, 2.0) + Vector3.UP * keep.y
	var great_top := RoyalLook.tower(kit, great, 7.0, 22.0, 17.0, RoyalLook.ROOF_RED, 16, 6.0, 0.7)
	_tip_flag(kit, great_top + Vector3.UP * 22.0, 0)
	var slender := [[Vector3(-26.0, 0.0, 16.0), 3.4, 46.0], [Vector3(28.0, 0.0, 22.0), 3.0, 38.0], [Vector3(30.0, 0.0, -24.0), 3.6, 52.0],
		[Vector3(-22.0, 0.0, -26.0), 3.0, 34.0]]
	for e: Array in slender:
		var o: Vector3 = e[0]
		var top := RoyalLook.tower(kit, center + o, e[1], e[2], 11.0, RoyalLook.ROOF_RED, 12, 6.0, 0.6)
		_tip_flag(kit, top + Vector3.UP * 16.0, k)
		k += 1
	# Salão: bloco comprido com telhado de duas águas
	var hb := Basis(Vector3.UP, -0.5)
	var hc := center + Vector3(-12.0, 0.0, 30.0)
	var hall := Vector3(26.0, 15.0, 13.0)
	kit.stone.box(Transform3D(hb, hc + Vector3.UP * (hall.y * 0.5 - 3.0)), Vector3(hall.x, hall.y + 6.0, hall.z), RoyalLook.STONE)
	gable(kit.stone, Transform3D(hb, hc + Vector3.UP * hall.y), hall.x + 1.6, hall.z + 1.6, 7.5, RoyalLook.ROOF_RED, RoyalLook.STONE)
	for col in 5:
		for sgn: float in [-1.0, 1.0]:
			var c := hc + hb * Vector3((col - 2.0) * 4.6, 8.0, sgn * (hall.z * 0.5 + 0.05))
			kit.lights.box(Transform3D(hb, c), Vector3(1.4, 4.6, 0.1), Color(RoyalLook.WINDOW, 1.0 if (col + int(sgn)) % 2 == 0 else 0.0))


## Telhado de duas águas sobre um retângulo w x d (cumeeira ao longo de X local), com os oitões.
static func gable(mb: MeshBuilder, xf: Transform3D, w: float, d: float, rise: float, roof: Color, wall_color: Color) -> void:
	var a := xf * Vector3(-w * 0.5, 0, -d * 0.5)
	var b := xf * Vector3(w * 0.5, 0, -d * 0.5)
	var c := xf * Vector3(w * 0.5, 0, d * 0.5)
	var e := xf * Vector3(-w * 0.5, 0, d * 0.5)
	var r0 := xf * Vector3(-w * 0.5, rise, 0)
	var r1 := xf * Vector3(w * 0.5, rise, 0)
	mb.quad(a, b, r1, r0, roof, xf.basis * Vector3(0, 1, -1))
	mb.quad(e, c, r1, r0, roof.darkened(0.08), xf.basis * Vector3(0, 1, 1))
	mb.tri(a, e, r0, wall_color, xf.basis * Vector3(-1, 0, 0))
	mb.tri(b, c, r1, wall_color, xf.basis * Vector3(1, 0, 0))


# ---------------------------------------------------------------------------
# Portão do Castelo (sobre a pista)
# ---------------------------------------------------------------------------
## Devolve o ponto (no chão) de onde a muralha sobe para o castelo: atrás da torre do lado dele.
static func _gate(track: RaceTrack, world: RoyalWorld, terrain: TrackTerrain, kit: RoyalLook.Kit) -> Vector3:
	var p := track.path
	var s := world.at("gate")
	var i := p.index_at(s)
	var f := p.frame_at(s)
	f.basis = Basis(f.basis.x, Vector3.UP, f.basis.x.cross(Vector3.UP).normalized())
	var mb := kit.stone
	var inner_l := p.half_width(i, 1) + track.barrier[0][i] + TrackBarriers.ROYAL_WALL_THICK + GATE_GAP
	var inner_r := p.half_width(i, -1) + track.barrier[1][i] + TrackBarriers.ROYAL_WALL_THICK + GATE_GAP
	var ground := f.origin.y - 0.3
	var tower_centers: Array[Vector3] = []
	for side: int in [1, -1]:
		var inner: float = inner_l if side > 0 else inner_r
		var c := f.origin + f.basis.x * side * (inner + GATE_TOWER.x * 0.5)
		c.y = ground
		tower_centers.append(c)
		var h := GATE_TOWER.z
		mb.box(Transform3D(f.basis, c + Vector3.UP * (h * 0.5 - 3.0)), Vector3(GATE_TOWER.x, h + 6.0, GATE_TOWER.y), RoyalLook.STONE, RoyalLook.STONE_LIGHT)
		# Cornija saliente e ameias nos quatro lados
		var top := c + Vector3.UP * h
		mb.box(Transform3D(f.basis, top - Vector3.UP * 0.4), Vector3(GATE_TOWER.x + 0.9, 0.8, GATE_TOWER.y + 0.9), RoyalLook.STONE_DARK)
		for e: Array in [[1.0, 0.0], [-1.0, 0.0], [0.0, 1.0], [0.0, -1.0]]:
			var n: Vector3 = f.basis * Vector3(e[0], 0.0, e[1])
			var t := n.cross(Vector3.UP)
			var half := (GATE_TOWER.x if e[0] != 0.0 else GATE_TOWER.y) * 0.5 + 0.45
			var w := (GATE_TOWER.y if e[0] != 0.0 else GATE_TOWER.x) + 0.9
			RoyalLook.merlons(mb, top + n * half - t * w * 0.5, top + n * half + t * w * 0.5, -n, 0.6, 1.0, 1.2)
		# Nas duas frentes (chegada e saída): estandarte, seteiras acesas e tocha; braseiro no pé
		for face_dir: float in [-1.0, 1.0]:
			var n := f.basis.z * face_dir
			var front := c + n * (GATE_TOWER.y * 0.5 + 0.08)
			RoyalLook.hanging(kit.cloth, front + Vector3.UP * (h - 2.2), Vector3.UP.cross(n), 2.3, 6.0)
			for y: float in [5.0, 9.0]:
				for x: float in [-2.2, 2.2]:
					kit.lights.box(Transform3D(Basis(f.basis.x, Vector3.UP, n), front + f.basis.x * x + Vector3.UP * y),
						Vector3(0.5, 1.6, 0.08), Color(RoyalLook.WINDOW, 1.0 if y > 6.0 else 0.0))
			RoyalLook.torch(kit, front + f.basis.x * (-side * (GATE_TOWER.x * 0.5 - 0.5)) + Vector3.UP * 3.4, n, face_dir < 0.0)
			RoyalLook.brazier(kit, c + n * (GATE_TOWER.y * 0.5 + 2.6) + f.basis.x * side * 0.6, 1.5, 1.0, false)
		# Telhado baixo em pirâmide e a flâmula
		mb.cylinder(Transform3D(f.basis * Basis(Vector3.UP, PI * 0.25), top + Vector3.UP * 0.2), 3.6, 0.0, 4.4, RoyalLook.ROOF_RED, 4)
		kit.stone.posts().cylinder(Transform3D(Basis(), top + Vector3.UP * 4.2), 0.08, 0.05, 3.6, RoyalLook.WOOD_DARK, 5)
		_tip_flag(kit, top + Vector3.UP * 7.7, side)

	# Arco entre as torres: fatias ao longo da largura, cada uma do intradorso até o alto
	var span_l := inner_l
	var span_r := inner_r
	var steps := 28
	var lat_at := func(t: float) -> float:
		return lerpf(-span_r, span_l, t)
	var soffit := func(t: float) -> float:
		var x := t * 2.0 - 1.0
		return ground + GATE_SPRING + (GATE_CROWN - GATE_SPRING) * sqrt(maxf(1.0 - x * x, 0.0))
	var top_y := ground + GATE_TOP
	var half_d := GATE_DEPTH * 0.5
	for k in steps:
		var t0 := float(k) / steps
		var t1 := float(k + 1) / steps
		var x0 := f.origin + f.basis.x * (lat_at.call(t0) as float)
		var x1 := f.origin + f.basis.x * (lat_at.call(t1) as float)
		var y0: float = soffit.call(t0)
		var y1: float = soffit.call(t1)
		for face_dir: float in [-1.0, 1.0]:
			var n := f.basis.z * face_dir
			var o := n * half_d
			mb.quad(Vector3(x0.x, y0, x0.z) + o, Vector3(x1.x, y1, x1.z) + o, Vector3(x1.x, top_y, x1.z) + o, Vector3(x0.x, top_y, x0.z) + o,
				RoyalLook.STONE, n)
			# Aduelas: friso mais claro acompanhando o arco
			mb.quad(Vector3(x0.x, y0, x0.z) + o * 1.03, Vector3(x1.x, y1, x1.z) + o * 1.03, Vector3(x1.x, y1 + 0.6, x1.z) + o * 1.03,
				Vector3(x0.x, y0 + 0.6, x0.z) + o * 1.03, RoyalLook.STONE_LIGHT, n)
		mb.quad(Vector3(x0.x, y0, x0.z) - f.basis.z * half_d, Vector3(x0.x, y0, x0.z) + f.basis.z * half_d,
			Vector3(x1.x, y1, x1.z) + f.basis.z * half_d, Vector3(x1.x, y1, x1.z) - f.basis.z * half_d, RoyalLook.STONE_DARK, Vector3.DOWN)
		mb.quad(Vector3(x0.x, top_y, x0.z) - f.basis.z * half_d, Vector3(x0.x, top_y, x0.z) + f.basis.z * half_d,
			Vector3(x1.x, top_y, x1.z) + f.basis.z * half_d, Vector3(x1.x, top_y, x1.z) - f.basis.z * half_d, RoyalLook.STONE_LIGHT, Vector3.UP)
	var beam_a := f.origin + f.basis.x * span_l
	var beam_b := f.origin - f.basis.x * span_r
	beam_a.y = top_y
	beam_b.y = top_y
	for face_dir: float in [-1.0, 1.0]:
		var n := f.basis.z * face_dir
		RoyalLook.merlons(mb, beam_b + n * half_d, beam_a + n * half_d, -n, 0.6, 1.0, 1.2)
		# Escudo do leão no meio do arco
		var mid := f.origin + f.basis.x * (span_l - span_r) * 0.5
		mid.y = ground + GATE_CROWN + (GATE_TOP - GATE_CROWN) * 0.52
		RoyalLook.shield(kit, mid + n * (half_d + 0.1), n, Vector3.UP, 3.0)
	# Grade de ferro levantada: só as pontas aparecem dentro do arco (acima de 6,3 m)
	var bars := 13
	for k in bars:
		var t := (k + 0.5) / bars
		var x := f.origin + f.basis.x * (lat_at.call(lerpf(0.2, 0.8, t)) as float)
		var y_top: float = soffit.call(lerpf(0.2, 0.8, t))
		var y_bot := ground + 6.5
		if y_top - y_bot > 0.3:
			kit.iron.box(Transform3D(f.basis, Vector3(x.x, (y_top + y_bot) * 0.5, x.z)), Vector3(0.12, y_top - y_bot, 0.12), RoyalLook.IRON)
			kit.iron.cylinder(Transform3D(f.basis * Basis(Vector3.RIGHT, PI), Vector3(x.x, y_bot, x.z)), 0.1, 0.0, 0.5, RoyalLook.IRON, 4)
	var bar_y := ground + 7.3
	var bl := f.origin + f.basis.x * (lat_at.call(0.2) as float)
	var br := f.origin + f.basis.x * (lat_at.call(0.8) as float)
	kit.iron.box(Transform3D(f.basis, Vector3((bl.x + br.x) * 0.5, bar_y, (bl.z + br.z) * 0.5)), Vector3(bl.distance_to(br), 0.12, 0.14), RoyalLook.IRON)
	kit.fires.append([f.origin + Vector3.UP * 6.0 - f.basis.z * 6.0, 2.6, 22.0])
	kit.fires.append([f.origin + Vector3.UP * 6.0 + f.basis.z * 6.0, 2.6, 22.0])

	# Do lado de dentro do circuito (direita) a muralha segue um trecho e fecha numa torre redonda
	var right_c := tower_centers[1]
	var end := right_c - f.basis.x * 26.0
	end.y = terrain.height_at(end.x, end.z)
	wall(kit, right_c - f.basis.x * GATE_TOWER.x * 0.5, end, 8.5, 2.2, 6.0)
	var end_top := RoyalLook.tower(kit, end, 3.6, 13.0, 6.5, RoyalLook.ROOF_RED, 12, 6.0)
	_tip_flag(kit, end_top + Vector3.UP * 11.0, 1)
	return tower_centers[0] + f.basis.x * GATE_TOWER.x * 0.5


## Muralha do portão até o castelo, subindo o morro: panos de ~12 m acompanhando o terreno e uma
## torre de vigia a cada quatro; para na muralha do castelo.
static func _great_wall(kit: RoyalLook.Kit, terrain: TrackTerrain, from: Vector3, castle: Vector3) -> void:
	var to := Vector3(castle.x, 0.0, castle.z)
	var start := Vector3(from.x, 0.0, from.z)
	var total := start.distance_to(to) - WALL_RADIUS - 2.0
	if total < 20.0:
		return
	var dir := (to - start).normalized()
	var n := maxi(int(total / 12.0), 2)
	var prev := Vector3(from.x, terrain.height_at(from.x, from.z), from.z)
	for k in range(1, n + 1):
		var q := start + dir * (total * k / n)
		q.y = terrain.height_at(q.x, q.z)
		wall(kit, prev, q, 8.0, 2.2, 7.0)
		if k % 4 == 0 and k < n:
			var top := RoyalLook.tower(kit, q, 3.4, 13.0, 6.5, RoyalLook.ROOF_RED, 12, 8.0)
			_tip_flag(kit, top + Vector3.UP * 11.0, k)
		prev = q
