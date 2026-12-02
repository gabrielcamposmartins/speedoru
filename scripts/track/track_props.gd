class_name TrackProps
extends RefCounted
## Objetos ao redor da pista: postes de iluminação, painéis de anúncio, pórticos sobre a pista
## (anúncios e luzes de largada), placas de frenagem, setas nas curvas fechadas e placas dos boxes.
## Tudo vai para poucas malhas (estrutura, lâmpadas, anúncios) para gastar poucas draw calls.

const STEEL := Color(0.62, 0.65, 0.72)
const STEEL_DARK := Color(0.32, 0.34, 0.4)
const LAMP := Color(0.97, 0.98, 1.0)
## Postes mais juntos que o intervalo do layout (fração do `spacing` dos LIGHTS).
const LIGHT_DENSITY := 0.6
## Luz dos postes e refletores à noite: branca.
const LIGHT_COLOR := Color(0.96, 0.97, 1.0)
## Quanto a área iluminada por cada poste cresce (alcance e raio do cone).
const LIGHT_REACH := 1.3
## Mastros de refletores extras na linha de chegada: posições (s, m), altura e força da luz.
const FINISH_LIGHTS := [-70.0, -25.0, 20.0]
const FINISH_MAST := 20.0
const FINISH_ENERGY := 4.0
## Pista medieval (Vale Real): cor da luz das lanternas e dos mastros à noite.
const ROYAL_LIGHT := Color(1.0, 0.82, 0.6)
## Curvas com raio menor que isso recebem setas (chevrons) do lado de fora.
const CHEVRON_MAX_RADIUS := 45.0


static func build(track: RaceTrack, parent: Node3D) -> void:
	var structure := MeshBuilder.new()
	var lamps := MeshBuilder.new()
	var ads := MeshBuilder.new()
	var cloth := MeshBuilder.new()
	for f in track.layout.features:
		if f == null:
			continue
		match f.kind:
			TrackFeature.Kind.LIGHTS:
				_lights(track, f, structure, lamps, cloth, parent)
			TrackFeature.Kind.BILLBOARD:
				_billboards(track, f, structure, ads)
			TrackFeature.Kind.AD_BRIDGE:
				_bridge(track, f, structure, ads, parent, false)
			TrackFeature.Kind.START_GANTRY:
				_bridge(track, f, structure, ads, parent, true)
			TrackFeature.Kind.BUNTING:
				_bunting(track, f, structure, cloth)
			TrackFeature.Kind.BRAKE_MARKERS:
				for side in f.sides():
					for k in 4:
						var dist: float = [200.0, 150.0, 100.0, 50.0][k]
						var sign_id: int = [TrackAds.Sign.BRAKE_200, TrackAds.Sign.BRAKE_150, TrackAds.Sign.BRAKE_100, TrackAds.Sign.BRAKE_50][k]
						_sign(track, f.s_start - dist, side, 2.2, sign_id, structure, ads)
	_chevrons(track, structure, ads)
	_pit_signs(track, structure, ads)
	_finish_lights(track, structure, lamps, parent)

	var mi := MeshInstance3D.new()
	mi.name = "Props"
	var mesh := structure.commit(null, TrackMaterials.structure())
	lamps.commit(mesh, TrackMaterials.lamp(track.lamp_energy))
	ads.commit(mesh, TrackMaterials.ads())
	TrackFlags.commit_to(cloth, mesh)
	mi.mesh = mesh
	parent.add_child(mi)


## Linha de chegada: mastros de refletores extras dos dois lados (FINISH_LIGHTS, em s), atrás das
## arquibancadas e, do lado dos boxes, atrás do prédio; à noite iluminam bem o grid e a largada. Na
## pista no céu ficam na beira da plataforma (não há chão além dela).
static func _finish_lights(track: RaceTrack, mb: MeshBuilder, lamps: MeshBuilder, parent: Node3D) -> void:
	# No fundo do mar a pista corre dentro do tubo de vidro: mastros de 20 m o furariam
	if track.layout.undersea:
		return
	var p := track.path
	for side: int in [1, -1]:
		for s: float in FINISH_LIGHTS:
			var i := p.index_at(s)
			var d := track.outer_distance(i, side) + 2.0 + _stand_clearance(track, s, side)
			var height := FINISH_MAST
			if track.layout.has_pit and side == track.layout.pit_side and track.pit_width[i] > 0.5:
				d += PitComplex.DEPTH + 3.0
				height += 6.0
			if track.layout.sky or track.layout.undersea or track.layout.clouds:
				d = minf(d, track.deck_edge(i, side) - p.half_width(i, side) - 1.0)
			var base := track.edge_point(i, side, d)
			var to_track := -p.lefts[i] * side
			if TrackMaterials.stone:
				# Pista medieval: mastro de madeira com uma grande lanterna de ferro no alto
				mb.posts().cylinder(Transform3D(Basis(), base), 0.34, 0.2, height, RoyalLook.WOOD_DARK, 8)
				mb.posts().box(Transform3D(Basis(), base + Vector3.UP * 0.5), Vector3(1.1, 1.0, 1.1), RoyalLook.STONE_DARK)
				var top := base + Vector3.UP * height + to_track * 0.6
				mb.posts().box(Transform3D(Basis(p.tangents[i], Vector3.UP, to_track), top + Vector3.UP * 0.9), Vector3(1.9, 0.2, 1.9), RoyalLook.IRON)
				lamps.box(Transform3D(Basis(p.tangents[i], Vector3.UP, to_track), top), Vector3(1.4, 1.6, 1.4), Color(1.0, 0.8, 0.5))
				mb.posts().box(Transform3D(Basis(p.tangents[i], Vector3.UP, to_track), top - Vector3.UP * 0.9), Vector3(1.7, 0.2, 1.7), RoyalLook.IRON)
				night_light(parent, top + to_track * 0.8, p.points[i] - p.lefts[i] * side * 1.5, FINISH_ENERGY, 48.0)
				continue
			mb.posts().cylinder(Transform3D(Basis(), base), 0.4, 0.22, height, STEEL, 8)
			mb.posts().box(Transform3D(Basis(), base + Vector3.UP * 0.4), Vector3(1.0, 0.8, 1.0), STEEL_DARK)
			# Painel com 6 refletores voltado para a pista
			var head := base + Vector3.UP * height + to_track * 0.6
			var basis := Basis(p.tangents[i], Vector3.UP, to_track)
			var tilt := basis * Basis(Vector3.RIGHT, deg_to_rad(30.0))
			mb.box(Transform3D(tilt, head), Vector3(3.4, 2.2, 0.3), STEEL_DARK)
			for k in 6:
				var c := head + tilt.x * ((k % 3) - 1.0) * 1.05 + tilt.y * ((k / 3) - 0.5) * 0.95 + tilt.z * 0.17
				lamps.box(Transform3D(tilt, c), Vector3(0.85, 0.7, 0.02), LAMP)
			night_light(parent, head + to_track * 0.8, p.points[i] - p.lefts[i] * side * 1.5, FINISH_ENERGY, 48.0)


## Refletor (SpotLight3D) do grupo "night_lights", apontado de `pos` para `target`.
static func night_light(parent: Node3D, pos: Vector3, target: Vector3, energy := 5.5, angle := 52.0) -> SpotLight3D:
	var holder := parent.get_node_or_null("NightLights") as Node3D
	if holder == null:
		holder = Node3D.new()
		holder.name = "NightLights"
		parent.add_child(holder)
	var light := SpotLight3D.new()
	# Pista medieval: luz quente de lanterna e de fogo
	light.light_color = ROYAL_LIGHT if TrackMaterials.stone else LIGHT_COLOR
	light.light_energy = energy
	light.set_meta("base_energy", energy)
	light.spot_range = (pos.distance_to(target) * 1.8 + 10.0) * LIGHT_REACH
	light.spot_angle = minf(rad_to_deg(atan(tan(deg_to_rad(angle)) * LIGHT_REACH)), 85.0)
	light.spot_attenuation = 0.6
	light.shadow_enabled = false
	light.light_specular = 0.3
	light.visible = false
	light.add_to_group("night_lights")
	holder.add_child(light)
	light.global_transform = Transform3D(Basis.looking_at(target - pos), pos)
	return light


## Distância extra ocupada por arquibancadas naquele ponto/lado (para não plantar postes nelas).
static func _stand_clearance(track: RaceTrack, s: float, side: int) -> float:
	var extra := 0.0
	for f in track.layout.features:
		if f and (f.kind == TrackFeature.Kind.GRANDSTAND or f.kind == TrackFeature.Kind.SPECTATORS) \
				and side in f.sides() and track.in_span(s, f.s_start - 6.0, f.s_end + 6.0):
			var depth := Grandstands.ROW_DEPTH if f.kind == TrackFeature.Kind.GRANDSTAND else 1.0
			extra = maxf(extra, f.distance + f.rows * depth + 4.0)
	return extra


## Bandeirolas entre postes vizinhos quando estão a menos disso (m).
const BUNTING_MAX_SPAN := 75.0


static func _lights(track: RaceTrack, f: TrackFeature, mb: MeshBuilder, lamps: MeshBuilder, cloth: MeshBuilder,
		parent: Node3D) -> void:
	var p := track.path
	var step := maxi(int(f.spacing * LIGHT_DENSITY / p.spacing), 1)
	if f.variant == 1:
		_street_lamps(track, f, mb, lamps, parent, step)
		return
	for side in f.sides():
		var prev := Vector3.INF
		for i in track.span_indices(f.s_start, f.s_end, step):
			var s := p.s_at(i)
			var d := track.outer_distance(i, side) + 1.5 + f.distance + _stand_clearance(track, s, side)
			var base := track.edge_point(i, side, d)
			var to_track := -p.lefts[i] * side
			var height := 18.0
			if prev != Vector3.INF and prev.distance_to(base) < BUNTING_MAX_SPAN:
				TrackFlags.bunting(cloth, prev + Vector3.UP * 12.0, base + Vector3.UP * 12.0, 2.2, 0.9, i)
			prev = base
			mb.posts().cylinder(Transform3D(Basis(), base), 0.32, 0.18, height, STEEL, 8)
			mb.posts().box(Transform3D(Basis(), base + Vector3.UP * 0.4), Vector3(0.9, 0.8, 0.9), STEEL_DARK)
			# Braço com 4 refletores inclinados para a pista
			var head := base + Vector3.UP * height + to_track * 0.6
			var basis := Basis(p.tangents[i], Vector3.UP, to_track)
			mb.box(Transform3D(basis, head), Vector3(4.2, 0.25, 0.3), STEEL_DARK)
			var tilt := basis * Basis(Vector3.RIGHT, deg_to_rad(35.0))
			for k in 4:
				var c := head + p.tangents[i] * (k - 1.5) * 1.0 + to_track * 0.35 + Vector3.UP * 0.35
				mb.box(Transform3D(tilt, c), Vector3(0.8, 0.6, 0.25), STEEL_DARK)
				lamps.box(Transform3D(tilt, c + tilt.z * 0.13), Vector3(0.68, 0.48, 0.02), LAMP)
			# Luz de verdade para a noite (desligada de dia; RaceTrack.apply_mood liga)
			night_light(parent, head + to_track * 0.6, p.points[i] + to_track * 0.0 - p.lefts[i] * side * 2.0)


## Postes de rua (LIGHTS com variant 1, circuitos de rua): coluna fina logo atrás da barreira,
## braço curvo sobre a pista e uma luminária com luz quente à noite. Com "os dois lados", alternam.
static func _street_lamps(track: RaceTrack, f: TrackFeature, mb: MeshBuilder, lamps: MeshBuilder, parent: Node3D, step: int) -> void:
	var p := track.path
	var sides := f.sides()
	var n := 0
	for i in track.span_indices(f.s_start, f.s_end, step):
		var side: int = sides[n % sides.size()]
		n += 1
		if track.in_tunnel(i) or track.open_edge(i, side) \
				or (track.layout.has_pit and side == track.layout.pit_side and track.pit_width[i] > 0.5):
			continue
		var k := RaceTrack._si(side)
		var base := track.edge_point(i, side, track.barrier[k][i] + 0.75)
		var to_track := -p.lefts[i] * side
		if track.layout.sky:
			_sky_lamp(track, i, base, to_track, mb, lamps, parent)
			continue
		if track.layout.undersea:
			_sea_lamp(track, i, base, to_track, mb, lamps, parent)
			continue
		if track.layout.clouds:
			if _under_crossing(track, i):
				_cloud_low_lamp(track, i, base, to_track, mb, lamps, parent)
			else:
				_cloud_lamp(track, i, base, to_track, mb, lamps, parent)
			continue
		if TrackMaterials.stone:
			if not RoyalWorld.blocks_lamp(track, p.s_at(i)):
				_royal_lamp(track, i, base, to_track, mb, lamps, parent)
			continue
		var height := 9.0
		var dark := Color(0.16, 0.17, 0.2)
		mb.posts().cylinder(Transform3D(Basis(), base), 0.16, 0.1, height, dark, 7)
		mb.posts().box(Transform3D(Basis(), base + Vector3.UP * 0.5), Vector3(0.4, 1.0, 0.4), dark)
		# Braço em dois segmentos (sobe e avança sobre a pista)
		var top := base + Vector3.UP * height
		var mid := top + to_track * 1.3 + Vector3.UP * 0.5
		var tip := mid + to_track * 1.6
		for seg in [[top, mid], [mid, tip]]:
			var a: Vector3 = seg[0]
			var b: Vector3 = seg[1]
			var dir := (b - a).normalized()
			var x := dir.cross(Vector3.UP).normalized()
			var basis := Basis(x, dir, x.cross(dir))
			mb.posts().cylinder(Transform3D(basis, a), 0.07, 0.06, a.distance_to(b), dark, 5, false)
		var lamp_basis := Basis(p.tangents[i].normalized(), Vector3.UP, to_track).orthonormalized()
		mb.box(Transform3D(lamp_basis, tip + Vector3.DOWN * 0.12), Vector3(0.45, 0.22, 0.9), dark)
		lamps.box(Transform3D(lamp_basis, tip + Vector3.DOWN * 0.25), Vector3(0.36, 0.04, 0.75), LAMP)
		night_light(parent, tip + Vector3.DOWN * 0.3, p.points[i] + to_track * 0.5 + Vector3.UP * 0.1, 7.0, 64.0)


## Poste da pista no céu: coluna de metal afinando, anel de luz no meio, pescoço curvo (um quarto de
## volta) que leva até uma barra de LED comprida sobre a pista, e a luz branca à noite.
static func _sky_lamp(track: RaceTrack, i: int, base: Vector3, to_track: Vector3, mb: MeshBuilder, lamps: MeshBuilder,
		parent: Node3D) -> void:
	var p := track.path
	var metal := Color(0.4, 0.42, 0.47)
	var height := 8.0
	var bend := 2.2
	mb.posts().box(Transform3D(Basis(), base + Vector3.UP * 0.3), Vector3(0.7, 0.6, 0.7), metal * 0.8)
	mb.posts().cylinder(Transform3D(Basis(), base), 0.24, 0.13, height, metal, 10)
	lamps.cylinder(Transform3D(Basis(), base + Vector3.UP * height * 0.55), 0.2, 0.18, 0.18, LAMP, 10, false)
	# Pescoço: quarto de círculo saindo da vertical para a horizontal, por cima da pista
	var center := base + Vector3.UP * height + to_track * bend
	var prev := base + Vector3.UP * height
	var segs := 6
	for k in range(1, segs + 1):
		var a := PI * 0.5 * k / segs
		var q := center - to_track * bend * cos(a) + Vector3.UP * bend * sin(a)
		var dir := (q - prev).normalized()
		var x := dir.cross(Vector3.UP).normalized() if absf(dir.y) < 0.99 else p.tangents[i]
		mb.posts().cylinder(Transform3D(Basis(x, dir, x.cross(dir)).orthonormalized(), prev), 0.13, 0.11, prev.distance_to(q), metal, 8, false)
		prev = q
	# Barra de LED (comprida no sentido da pista), com a face de baixo acesa
	var tip := prev + to_track * 0.9
	var bar := Basis(p.tangents[i].normalized(), Vector3.UP, to_track).orthonormalized()
	mb.box(Transform3D(bar, tip), Vector3(2.6, 0.22, 0.5), metal * 0.7)
	lamps.box(Transform3D(bar, tip + Vector3.DOWN * 0.12), Vector3(2.4, 0.03, 0.36), LAMP)
	night_light(parent, tip + Vector3.DOWN * 0.3, p.points[i] + to_track * 0.5 + Vector3.UP * 0.1, 7.5, 70.0)


## Pista fofa nas nuvens: bengala de doce (listras brancas e cor-de-rosa) com o gancho curvado sobre a
## pista e uma estrela acesa pendurada na ponta; à noite, a luz branca de cima.
static func _cloud_lamp(track: RaceTrack, i: int, base: Vector3, to_track: Vector3, mb: MeshBuilder, lamps: MeshBuilder,
		parent: Node3D) -> void:
	var p := track.path
	var height := 7.0
	var hook := 1.0
	var stripe := 0.5
	var r := 0.16
	mb.posts().cylinder(Transform3D(Basis(), base), 0.42, 0.34, 0.3, CloudLook.CREAM, 10)
	var y := 0.3
	var k := 0
	while y < height:
		var h := minf(stripe, height - y)
		mb.posts().cylinder(Transform3D(Basis(), base + Vector3.UP * y), r, r, h, CloudLook.HOT_PINK if k % 2 == 0 else Color.WHITE, 10, false)
		y += h
		k += 1
	# Gancho: meia-volta saindo da vertical por cima da pista e descendo um pouco na ponta
	var center := base + Vector3.UP * height + to_track * hook
	var prev := base + Vector3.UP * height
	var segs := 9
	for n in range(1, segs + 1):
		var a := PI * n / segs
		var q := center - to_track * hook * cos(a) + Vector3.UP * hook * sin(a)
		var dir := (q - prev).normalized()
		var x := dir.cross(Vector3.UP).normalized() if absf(dir.y) < 0.99 else p.tangents[i]
		mb.posts().cylinder(Transform3D(Basis(x, dir, x.cross(dir)).orthonormalized(), prev), r, r, prev.distance_to(q) + 0.02,
			CloudLook.HOT_PINK if n % 2 == 0 else Color.WHITE, 10, false)
		prev = q
	# Estrela pendurada (de frente para quem vem) num cordão
	var tip := prev + Vector3.DOWN * 0.55
	mb.posts().cylinder(Transform3D(Basis(), tip), 0.02, 0.02, 0.55, CloudLook.CREAM, 4, false)
	var face := Basis(p.lefts[i], Vector3.UP, -p.tangents[i]).orthonormalized()
	CloudLook.slab(lamps, CloudLook.star(0.42, 0.48), Transform3D(face, tip + Vector3.DOWN * 0.3), 0.16, CloudLook.BUTTER)
	night_light(parent, tip + Vector3.DOWN * 0.5, p.points[i] + to_track * 0.5 + Vector3.UP * 0.1, 7.0, 68.0)


## Pista medieval: poste de madeira com um braço de ferro sobre a pista e uma lanterna pendurada
## (vidros acesos, mais fortes à noite) e a luz quente dela à noite.
static func _royal_lamp(track: RaceTrack, i: int, base: Vector3, to_track: Vector3, mb: MeshBuilder, lamps: MeshBuilder,
		parent: Node3D) -> void:
	var p := track.path
	var height := 6.4
	var reach := 1.9
	mb.posts().box(Transform3D(Basis(), base + Vector3.UP * 0.35), Vector3(0.6, 0.7, 0.6), RoyalLook.STONE_DARK)
	mb.posts().cylinder(Transform3D(Basis(), base), 0.15, 0.11, height, RoyalLook.WOOD_DARK, 7)
	# Braço de ferro com a mão-francesa
	var top := base + Vector3.UP * (height - 0.3)
	var tip := top + to_track * reach
	var x := to_track.cross(Vector3.UP).normalized()
	mb.posts().cylinder(Transform3D(Basis(x, to_track, x.cross(to_track)), top), 0.05, 0.04, reach, RoyalLook.IRON, 5, false)
	var brace := top - Vector3.UP * 1.1
	var dir := (tip - to_track * 0.5 - brace).normalized()
	var bx := dir.cross(Vector3.UP).normalized()
	mb.posts().cylinder(Transform3D(Basis(bx, dir, bx.cross(dir)), brace), 0.035, 0.035, brace.distance_to(tip - to_track * 0.5), RoyalLook.IRON, 5, false)
	# Lanterna: corrente, tampa, vidros acesos e fundo
	var basis := Basis(p.tangents[i].normalized(), Vector3.UP, to_track).orthonormalized()
	var lantern := tip - Vector3.UP * 0.75
	mb.posts().cylinder(Transform3D(Basis(), lantern + Vector3.UP * 0.32), 0.02, 0.02, 0.45, RoyalLook.IRON, 4, false)
	mb.posts().cylinder(Transform3D(Basis(), lantern + Vector3.UP * 0.2), 0.3, 0.06, 0.2, RoyalLook.IRON, 6)
	lamps.box(Transform3D(basis, lantern - Vector3.UP * 0.04), Vector3(0.36, 0.46, 0.36), Color(1.0, 0.78, 0.45))
	mb.posts().box(Transform3D(basis, lantern - Vector3.UP * 0.3), Vector3(0.42, 0.06, 0.42), RoyalLook.IRON)
	night_light(parent, lantern - Vector3.UP * 0.3, p.points[i] + to_track * 0.5 + Vector3.UP * 0.1, 7.0, 68.0)


## Debaixo de um cruzamento a bengala alta não cabe: uma estrela baixa numa haste, com a mesma luz
## (mais aberta, por estar perto do chão), para a pista não ficar com um trecho escuro à noite no
## meio de uma volta toda iluminada.
static func _cloud_low_lamp(track: RaceTrack, i: int, base: Vector3, to_track: Vector3, mb: MeshBuilder, lamps: MeshBuilder,
		parent: Node3D) -> void:
	var p := track.path
	var height := 2.2
	mb.posts().cylinder(Transform3D(Basis(), base), 0.3, 0.24, 0.25, CloudLook.CREAM, 10)
	mb.posts().cylinder(Transform3D(Basis(), base + Vector3.UP * 0.25), 0.07, 0.05, height - 0.25, CloudLook.HOT_PINK, 8, false)
	var top := base + Vector3.UP * (height + 0.35)
	var face := Basis(p.lefts[i], Vector3.UP, -p.tangents[i]).orthonormalized()
	CloudLook.slab(lamps, CloudLook.star(0.42, 0.48), Transform3D(face, top), 0.16, CloudLook.BUTTER)
	night_light(parent, top + to_track * 0.6, p.points[i] + to_track * 0.5 + Vector3.UP * 0.1, 3.2, 78.0)


## Amostra do trecho de baixo de um cruzamento, debaixo da pista de cima (postes altos ali furariam
## a almofada de nuvem da pista de cima).
static func _under_crossing(track: RaceTrack, i: int) -> bool:
	var p := track.path
	for c in p.crossings:
		if track.in_span(p.s_at(i), c.x - 45.0, c.x + 45.0):
			return true
	return false


## Pista no fundo do mar: coluna de pedra canelada com capitel e um braço de bronze curvo sobre a
## pista segurando uma lanterna redonda de luz fria (acesa também de dia, mais forte à noite).
static func _sea_lamp(track: RaceTrack, i: int, base: Vector3, to_track: Vector3, mb: MeshBuilder, lamps: MeshBuilder,
		parent: Node3D) -> void:
	var p := track.path
	var stone := Color(0.84, 0.82, 0.76)
	var bronze := Color(0.3, 0.5, 0.46)
	var height := 6.6
	var bend := 1.9
	mb.posts().box(Transform3D(Basis(), base + Vector3.UP * 0.35), Vector3(0.95, 0.7, 0.95), stone * 0.92)
	var shaft := PackedVector2Array()
	for k in 9:
		var t := k / 8.0
		shaft.append(Vector2(lerpf(0.3, 0.24, t) * (1.0 + 0.04 * sin(t * PI)), 0.7 + t * (height - 1.0)))
	mb.posts().lathe(Transform3D(Basis(), base), shaft, stone, 12)
	mb.posts().box(Transform3D(Basis(), base + Vector3.UP * (height - 0.2)), Vector3(0.78, 0.4, 0.78), stone)
	var center := base + Vector3.UP * height + to_track * bend
	var prev := base + Vector3.UP * height
	var segs := 6
	for k in range(1, segs + 1):
		var a := PI * 0.5 * k / segs
		var q := center - to_track * bend * cos(a) + Vector3.UP * bend * sin(a)
		var dir := (q - prev).normalized()
		var x := dir.cross(Vector3.UP).normalized() if absf(dir.y) < 0.99 else p.tangents[i]
		mb.posts().cylinder(Transform3D(Basis(x, dir, x.cross(dir)).orthonormalized(), prev), 0.1, 0.08, prev.distance_to(q), bronze, 8, false)
		prev = q
	var tip := prev + to_track * 0.5
	mb.posts().cylinder(Transform3D(Basis(), tip + Vector3.DOWN * 0.3), 0.06, 0.06, 0.3, bronze, 6, false)
	lamps.blob(tip + Vector3.DOWN * 0.62, Vector3(0.34, 0.36, 0.34), Color(0.7, 0.97, 1.0), 10, 6)
	night_light(parent, tip + Vector3.DOWN * 0.8, p.points[i] + to_track * 0.5 + Vector3.UP * 0.1, 7.0, 70.0)


static func _billboards(track: RaceTrack, f: TrackFeature, mb: MeshBuilder, ads: MeshBuilder) -> void:
	var p := track.path
	var step := maxi(int(f.spacing / p.spacing), 1)
	var n := 0
	for side in f.sides():
		for i in track.span_indices(f.s_start, f.s_end, step):
			var d := track.outer_distance(i, side) + 2.0 + f.distance
			var base := track.edge_point(i, side, d)
			var to_track := -p.lefts[i] * side
			# Virado para quem se aproxima, levemente para a pista
			var normal := (-p.tangents[i] * 0.75 + to_track * 0.66).normalized()
			_panel(base, normal, Vector2(10.0, 2.6), 2.2, f.variant + n * 5, mb, ads)
			n += 1


## Painel de anúncio sobre duas pernas: base no chão, normal = face com o anúncio.
static func _panel(base: Vector3, normal: Vector3, size: Vector2, lift: float, brand: int,
		mb: MeshBuilder, ads: MeshBuilder) -> void:
	var right := Vector3.UP.cross(normal).normalized()
	var center := base + Vector3.UP * (lift + size.y * 0.5)
	var basis := Basis(right, Vector3.UP, normal)
	mb.box(Transform3D(basis, center - normal * 0.12), Vector3(size.x + 0.3, size.y + 0.3, 0.2), STEEL_DARK)
	for x: float in [-0.32, 0.32]:
		mb.posts().box(Transform3D(basis, base + right * size.x * x + Vector3.UP * (lift * 0.5 + 0.3) - normal * 0.25),
			Vector3(0.25, lift + 0.6, 0.25), STEEL)
	var uv := TrackAds.ad_uv(brand)
	var hx := right * size.x * 0.5
	var hy := Vector3.UP * size.y * 0.5
	var c := center + normal * 0.0
	ads.quad(c - hx - hy, c + hx - hy, c + hx + hy, c - hx + hy, Color.WHITE, normal,
		Vector2(uv.position.x, uv.end.y), Vector2(uv.end.x, uv.end.y), Vector2(uv.end.x, uv.position.y), uv.position)


## Bandeirolas: cordões sobre o alambrado dos dois lados (a cada ~16 m) e, a cada `spacing`,
## mastros altos dos dois lados com cordões atravessando por cima da pista.
static func _bunting(track: RaceTrack, f: TrackFeature, mb: MeshBuilder, cloth: MeshBuilder) -> void:
	var p := track.path
	for side in [1, -1]:
		var k := RaceTrack._si(side)
		var prev := Vector3.INF
		for i in track.span_indices(f.s_start, f.s_end, 8):
			if track.barrier_kind[k][i] == RaceTrack.Barrier.NONE:
				prev = Vector3.INF
				continue
			var height := 1.25 if track.barrier_kind[k][i] == RaceTrack.Barrier.CONCRETE else 0.95
			var tie := track.edge_point(i, side, track.barrier[k][i] + 0.2, height + TrackBarriers.FENCE_HEIGHT + 0.1)
			if prev != Vector3.INF:
				TrackFlags.bunting(cloth, prev, tie, 0.6, 0.8, i)
			prev = tie
	var step := maxi(int(f.spacing / p.spacing), 1)
	for i in track.span_indices(f.s_start, f.s_end, step):
		if track.barrier_kind[0][i] == RaceTrack.Barrier.NONE or track.barrier_kind[1][i] == RaceTrack.Barrier.NONE:
			continue
		var tops: Array[Vector3] = []
		for side in [1, -1]:
			var base := track.edge_point(i, side, track.outer_distance(i, side) + 0.4)
			mb.posts().cylinder(Transform3D(Basis(), base), 0.14, 0.1, 11.0, TrackFlags.POLE, 6)
			tops.append(base + Vector3.UP * 10.8)
		# Dois cordões cruzando a pista, um pouco defasados
		TrackFlags.bunting(cloth, tops[0], tops[1], 1.6, 0.85, i)
		TrackFlags.bunting(cloth, tops[0] - Vector3.UP * 1.2, tops[1] - Vector3.UP * 1.2, 1.3, 0.85, i + 3)


## Pórtico sobre a pista (torres fora das barreiras). Com `start`, ganha as luzes de largada.
static func _bridge(track: RaceTrack, f: TrackFeature, mb: MeshBuilder, ads: MeshBuilder, parent: Node3D, start: bool) -> void:
	var p := track.path
	var s := f.s_start
	var i := p.index_at(s)
	var fwd := p.tangents[i]
	var left := p.lefts[i]
	# Pista fofa nas nuvens: a estrutura é o Arco do Coração (HeartArches), que segura a viga das
	# luzes na mesma altura; aqui só as luzes
	if track.layout.clouds:
		if start:
			_start_lights(track, parent, p.position_at(s), left, fwd, START_BEAM - 1.0)
		return
	# Pista medieval: a estrutura é o Arco da Largada (RoyalProps), de pedra, com a viga das luzes na
	# mesma altura; aqui só as luzes
	if TrackMaterials.stone:
		if start:
			_start_lights(track, parent, p.position_at(s), left, fwd, START_BEAM - 1.0)
		return
	var dl := p.width_left[i] + track.outer_distance(i, 1) + 1.0
	var dr := p.width_right[i] + track.outer_distance(i, -1) + 1.0
	if track.layout.has_pit and track.layout.pit_side < 0 and track.pit_width[i] > 0.0:
		dr = minf(dr, p.width_right[i] + 1.5)  # sobre o muro dos boxes
	elif track.layout.has_pit and track.layout.pit_side > 0 and track.pit_width[i] > 0.0:
		dl = minf(dl, p.width_left[i] + 1.5)
	var center := p.position_at(s)
	var height := 7.5 if not start else START_BEAM
	var beam_h := 2.8
	for lat: float in [dl, -dr]:
		var base := center + left * lat
		mb.posts().box(Transform3D(Basis.looking_at(fwd), base + Vector3.UP * (height + beam_h) * 0.5),
			Vector3(1.0, height + beam_h, 1.0), STEEL)
		mb.posts().box(Transform3D(Basis.looking_at(fwd), base + Vector3.UP * 0.6), Vector3(1.6, 1.2, 1.6), STEEL_DARK)
	var mid := center + left * (dl - dr) * 0.5
	var span := dl + dr
	var basis := Basis(left, Vector3.UP, fwd)
	mb.box(Transform3D(basis, mid + Vector3.UP * (height + beam_h * 0.5)), Vector3(span, beam_h, 0.8), STEEL_DARK)
	# Dois anúncios por face (cada um ~4:1)
	for face: float in [-1.0, 1.0]:
		var normal := fwd * face
		var right := Vector3.UP.cross(normal).normalized()
		for k in 2:
			var w := span * 0.5 - 0.4
			var c := mid + right * (k - 0.5) * (span * 0.5) + Vector3.UP * (height + beam_h * 0.5) + normal * 0.42
			var uv := TrackAds.ad_uv(f.variant + k * 3 + (1 if face > 0 else 0) * 6)
			var hx := right * w * 0.5
			var hy := Vector3.UP * (beam_h - 0.3) * 0.5
			ads.quad(c - hx - hy, c + hx - hy, c + hx + hy, c - hx + hy, Color.WHITE, normal,
				Vector2(uv.position.x, uv.end.y), Vector2(uv.end.x, uv.end.y), Vector2(uv.end.x, uv.position.y), uv.position)
	if start:
		# As lâmpadas ficam abaixo da viga, no centro da pista
		_start_lights(track, parent, center, left, fwd, height - 1.0)


## Altura (m) da viga do pórtico de largada (as luzes ficam 1 m abaixo).
const START_BEAM := 6.8


static func _start_lights(track: RaceTrack, parent: Node3D, center: Vector3, left: Vector3, fwd: Vector3, y: float) -> void:
	var lights := StartLights.new()
	lights.name = "StartLights"
	parent.add_child(lights)
	lights.setup()
	lights.global_transform = Transform3D(Basis(left, Vector3.UP, fwd), center + Vector3.UP * y)
	track.start_lights = lights


## Placa quadrada (atlas) num poste, virada para quem se aproxima.
static func _sign(track: RaceTrack, s: float, side: int, d: float, sign_id: int, mb: MeshBuilder, ads: MeshBuilder,
		size := 1.3, lift := 0.5) -> void:
	var p := track.path
	var i := p.index_at(s)
	var base := track.edge_point(i, side, d)
	var normal := -p.tangents[i]
	var right := Vector3.UP.cross(normal).normalized()
	var c := base + Vector3.UP * (lift + size * 0.5)
	mb.posts().box(Transform3D(Basis(right, Vector3.UP, normal), base + Vector3.UP * (lift + size) * 0.5 - normal * 0.08),
		Vector3(0.12, lift + size, 0.12), STEEL)
	mb.box(Transform3D(Basis(right, Vector3.UP, normal), c - normal * 0.04), Vector3(size + 0.08, size + 0.08, 0.06), STEEL_DARK)
	var uv := TrackAds.sign_uv(sign_id)
	var hx := right * size * 0.5
	var hy := Vector3.UP * size * 0.5
	ads.quad(c - hx - hy, c + hx - hy, c + hx + hy, c - hx + hy, Color.WHITE, normal,
		Vector2(uv.position.x, uv.end.y), Vector2(uv.end.x, uv.end.y), Vector2(uv.end.x, uv.position.y), uv.position)


## Setas do lado de fora das curvas fechadas, presas à barreira.
static func _chevrons(track: RaceTrack, mb: MeshBuilder, ads: MeshBuilder) -> void:
	var p := track.path
	var n := p.size()
	var limit := 1.0 / CHEVRON_MAX_RADIUS
	var i := 0
	while i < n:
		if absf(p.curvature[i]) < limit:
			i += 1
			continue
		var best := i
		while i < n and absf(p.curvature[i]) >= limit:
			if absf(p.curvature[i]) > absf(p.curvature[best]):
				best = i
			i += 1
		var turn_left := p.curvature[best] > 0.0
		var outside := -1 if turn_left else 1
		var sign_id := TrackAds.Sign.CHEVRON_LEFT if turn_left else TrackAds.Sign.CHEVRON_RIGHT
		for k in 3:
			var idx := p.wrap_index(best - 6 + k * 4)
			# Borda aberta (pista no céu): nada de placa na faixa de aviso
			if track.open_edge(idx, outside):
				continue
			var d := track.barrier[RaceTrack._si(outside)][idx] - 0.6
			var base := track.edge_point(idx, outside, d)
			var normal := (-p.tangents[idx] * 0.6 + p.lefts[idx] * -outside * 0.8).normalized()
			var right := Vector3.UP.cross(normal).normalized()
			var c := base + Vector3.UP * 1.9
			mb.posts().box(Transform3D(Basis(right, Vector3.UP, normal), base + Vector3.UP * 1.25 - normal * 0.06), Vector3(0.1, 2.5, 0.1), STEEL)
			var uv := TrackAds.sign_uv(sign_id)
			var hx := right * 0.6
			var hy := Vector3.UP * 0.6
			ads.quad(c - hx - hy, c + hx - hy, c + hx + hy, c - hx + hy, Color.WHITE, normal,
				Vector2(uv.position.x, uv.end.y), Vector2(uv.end.x, uv.end.y), Vector2(uv.end.x, uv.position.y), uv.position)


static func _pit_signs(track: RaceTrack, mb: MeshBuilder, ads: MeshBuilder) -> void:
	var lay := track.layout
	if not lay.has_pit:
		return
	var side := lay.pit_side
	var i := track.path.index_at(lay.pit_entry_s - 40.0)
	_sign(track, lay.pit_entry_s - 40.0, side, track.barrier[RaceTrack._si(side)][i] - 0.8, TrackAds.Sign.PIT, mb, ads, 1.6, 1.0)
	var s_limit := lay.pit_entry_s + lay.pit_taper - 10.0
	i = track.path.index_at(s_limit)
	_sign(track, s_limit, side, track.pit_width[i] + 0.2, TrackAds.Sign.SPEED_80, mb, ads, 1.2, 1.2)
