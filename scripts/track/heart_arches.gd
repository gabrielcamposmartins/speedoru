class_name HeartArches
extends RefCounted
## Arcos sobre a pista fofa nas nuvens (Rainbow Raceway):
##   * o Arco do Coração na largada (TrackFeature START_GANTRY): um tubo grosso de pelúcia cor-de-rosa
##     com manchas pastel (fleece.gdshader) sobre a pista e a pista dos boxes, as seis faixas largas do
##     arco-íris por dentro, no topo a almofada branca felpuda com o coração cor-de-rosa brilhante e o
##     miolo aceso, estrelas amarelas estufadas nos ombros, montes de nuvem nos pés e a faixa xadrez
##     lilás e branca que segura as luzes de largada (TrackProps só põe as luzes, na altura START_BEAM);
##   * arcos de arco-íris translúcidos e animados atravessando a pista (RAINBOWS; rainbow_glass.gdshader,
##     um nó "Rainbow<n>" cada), com os pés em nuvens fofas atrás das barreiras;
##   * portais de pirulitos gigantes com bandeirolas pastel cruzando por cima da pista (GARLANDS).
## Nada tem colisão (o carro passa por baixo de tudo).

## s (m) dos arcos de arco-íris e dos portais de pirulito.
const RAINBOWS := [235.0, 650.0, 1080.0, 2010.0, 3450.0, 3585.0]
const GARLANDS := [150.0, 470.0, 880.0, 1460.0, 2235.0, 2885.0, 3215.0, 3940.0, 4090.0]
## Altura mínima (m) de qualquer parte de um arco sobre a pista (os carros passam bem por baixo).
const CLEARANCE := 6.0


static func build(track: RaceTrack, parent: Node3D) -> void:
	var root := Node3D.new()
	root.name = "HeartArches"
	parent.add_child(root)
	var mb := MeshBuilder.new()
	var glow := MeshBuilder.new()
	var cloth := MeshBuilder.new()
	var fleece := MeshBuilder.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 6060
	var count := 0
	for f in track.layout.features:
		if f and f.kind == TrackFeature.Kind.START_GANTRY:
			root.set_meta("start_feet", _start_arch(track, mb, fleece, glow, f.s_start, rng))
			root.set_meta("start_s", f.s_start)
			count += 1
	var rainbows := 0
	for s: float in RAINBOWS:
		if _blocked(track, s):
			continue
		_rainbow(track, root, mb, s, rng, rainbows)
		rainbows += 1
	var garlands := 0
	for s: float in GARLANDS:
		if _blocked(track, s):
			continue
		_garland(track, mb, cloth, s, rng)
		garlands += 1
	# Ponte do Arco-Íris: um arco-íris sobre a pista de baixo, logo debaixo da de cima
	var bridges := 0
	for c in track.path.crossings:
		_bridge_rainbow(track, root, mb, c, rng, bridges)
		bridges += 1
	var mesh := mb.commit(null, CandyDecor.material())
	TrackFlags.commit_to(cloth, mesh)
	CloudLook.add_mesh(root, "Arches", mesh)
	if not fleece.is_empty():
		CloudLook.add_mesh(root, "ArchFleece", fleece.commit(null, CloudLook.fleece_material(0.9, 0.08)))
	if not glow.is_empty():
		CloudLook.add_mesh(root, "ArchLights", glow.commit(null, CloudLook.glow(1.4, 3.0)))
	root.set_meta("start", count)
	root.set_meta("rainbows", rainbows)
	root.set_meta("garlands", garlands)
	root.set_meta("bridges", bridges)


## Trecho onde não cabe arco: túnel, perto de um cruzamento (a pista de cima passa ali) ou dos boxes.
static func _blocked(track: RaceTrack, s: float) -> bool:
	var p := track.path
	if track.in_tunnel(p.index_at(s)):
		return true
	for c in p.crossings:
		if track.in_span(s, c.x - 60.0, c.x + 60.0) or track.in_span(s, c.y - 60.0, c.y + 60.0):
			return true
	return false


## Pés de um arco em s: distância lateral (com sinal) até onde dá para apoiar, dos dois lados
## (atrás das barreiras, da pista dos boxes e das arquibancadas; no máximo a borda da plataforma).
static func _feet(track: RaceTrack, s: float) -> Vector2:
	var p := track.path
	var i := p.index_at(s)
	var out := Vector2.ZERO
	for side: int in [1, -1]:
		var k := RaceTrack._si(side)
		var d := p.half_width(i, side) + track.barrier[k][i] + TrackBarriers.CLOUD_THICK + 1.8
		d = minf(maxf(d, p.half_width(i, side) + 4.0), track.deck_edge(i, side) + 1.5)
		if side > 0:
			out.x = d
		else:
			out.y = -d
	return out


# ---------------------------------------------------------------------------
# Arco do Coração (largada)
# ---------------------------------------------------------------------------
## Raio do tubo de pelúcia do arco e a altura da linha do meio dele sobre a pista.
const START_TUBE := 3.3
const START_HEIGHT := 19.5


## Monta o arco e devolve os dois pés dele (para os ursinhos que ficam ao lado: PlushFriends).
static func _start_arch(track: RaceTrack, mb: MeshBuilder, fleece: MeshBuilder, glow: MeshBuilder, s: float, rng: RandomNumberGenerator) -> Array:
	var p := track.path
	var feet := _feet(track, s)
	var f := p.frame_at(s)
	var left := f.basis.x
	var center := f.origin + left * (feet.x + feet.y) * 0.5
	var a := (feet.x - feet.y) * 0.5 + START_TUBE * 0.6
	var height := START_HEIGHT
	var tube := START_TUBE
	# Plano do arco: X = esquerda da pista, Y = cima, Z = sentido da pista (horizontal)
	var fwd := Vector3(f.basis.z.x, 0.0, f.basis.z.z).normalized()
	var xf := Transform3D(Basis(left, Vector3.UP, fwd), center)
	# Arco de pelúcia: um tubo grosso na meia-elipse, cor-de-rosa com manchas pastel
	var centers := PackedVector3Array()
	centers.append(xf * Vector3(a, -4.0, 0.0))
	var n := 60
	for k in n + 1:
		var t := PI * k / n
		centers.append(xf * Vector3(cos(t) * a, sin(t) * height, 0.0))
	centers.append(xf * Vector3(-a, -4.0, 0.0))
	var pastel := [Color(1.0, 0.86, 0.94), Color(0.88, 0.8, 1.0), Color(1.0, 0.84, 0.76), Color(0.8, 0.94, 0.9), Color(1.0, 0.92, 0.7)]
	var tint := func(k: int, q: int) -> Color:
		var base := Color(1.0, 0.66, 0.82).lerp(Color(1.0, 0.78, 0.9), 0.5 + 0.5 * sin(k * 0.61 + q * 1.3))
		var blot := sin(k * 0.37 + q * 0.9 + 2.0) * sin(k * 0.83 - q * 0.6)
		if blot > 0.45:
			base = base.lerp(pastel[(k / 5 + q) % pastel.size()], smoothstep(0.45, 0.75, blot) * 0.85)
		return base
	CloudLook.sweep(fleece, centers, fwd, tube, 1.12, 18, tint, 0.07)
	# Arco-íris por dentro: as seis faixas largas na face de baixo do arco (maciço: forra a pelúcia)
	var rr := a - tube * 0.5
	CandyDecor.rainbow_arch(mb, xf, rr, 0.5, 5.0, 48, (height - tube * 0.5) / rr)
	# Montes de nuvem nos pés
	var bases := []
	for side: float in [-1.0, 1.0]:
		var foot := Vector3(side * a, 0.0, 0.0)
		bases.append(xf * foot)
		for q in 7:
			var ang := TAU * q / 7.0 + rng.randf_range(-0.3, 0.3)
			var d := rng.randf_range(2.0, 4.6)
			var size := rng.randf_range(2.6, 4.2) * (1.0 if q > 0 else 1.3)
			var pos := foot + Vector3(cos(ang) * d * 0.7, size * 0.35 - 1.0, sin(ang) * d)
			fleece.blob(xf * pos, Vector3(size, size * 0.85, size), Color(1.0, 0.97, 0.99), 14, 9)
	# Coração no topo: almofada branca felpuda, o coração cor-de-rosa brilhante e o miolo aceso
	var heart_xf := xf * Transform3D(Basis(), Vector3(0, height + tube * 0.55, 0))
	CloudLook.puffy(fleece, CloudLook.heart(13.0, 48), heart_xf, 6.4, Color(1.0, 0.98, 0.99), 8, 0.62)
	CloudLook.puffy(mb, CloudLook.heart(8.4, 40), heart_xf * Transform3D(Basis(), Vector3(0, -0.2, 0)), 7.6, Color(1.0, 0.36, 0.64), 6, 0.72)
	for face: float in [1.0, -1.0]:
		var turn := Basis(Vector3.UP, 0.0 if face > 0 else PI)
		CloudLook.slab(glow, CloudLook.heart(5.0), heart_xf * Transform3D(turn, Vector3(0, -0.2, face * 4.15)), 0.1, Color(1.0, 0.5, 0.72))
		CloudLook.slab(glow, CloudLook.heart(2.6), heart_xf * Transform3D(turn, Vector3(0, -0.1, face * 4.25)), 0.1, Color(1.0, 0.86, 0.94))
	# Estrelas amarelas estufadas nos ombros do arco (frente e verso) e estrelinhas em volta
	for side: float in [-1.0, 1.0]:
		for q in 3:
			var frac: float = [0.26, 0.15, 0.37][q]
			var size: float = [3.0, 1.5, 1.7][q]
			var push: float = [0.0, 1.4, -0.9][q]
			var t := PI * (0.5 - side * frac)
			var at := Vector3(cos(t) * a, sin(t) * height, 0.0) + Vector3(cos(t), sin(t), 0.0) * push
			for face: float in [1.0, -1.0]:
				var sx := xf * Transform3D(Basis(Vector3.BACK, side * 0.25 + q * 0.4), at + Vector3(0, 0, face * tube * 1.08))
				CloudLook.puffy(mb, CloudLook.star(size, 0.5), sx, size * 0.55, Color(1.0, 0.84, 0.25), 4, 0.6)
	# Faixa xadrez (lilás e branca) na altura das luzes, de uma perna à outra, com debrum cor-de-rosa
	var beam_y := TrackProps.START_BEAM
	var half := (a - tube) * sqrt(maxf(1.0 - pow((beam_y + 1.4) / (height - tube), 2.0), 0.0)) + 0.6
	var cells := int(half * 2.0 / 1.1)
	var cell := half * 2.0 / cells
	for c in cells:
		for row in 3:
			var col := Color.WHITE if (c + row) % 2 == 0 else Color(0.72, 0.6, 1.0)
			var cx := -half + (c + 0.5) * cell
			mb.box(xf * Transform3D(Basis(), Vector3(cx, beam_y + 0.5 + row * 0.8, 0.0)), Vector3(cell, 0.8, 0.5), col)
	mb.box(xf * Transform3D(Basis(), Vector3(0, beam_y + 0.02, 0)), Vector3(half * 2.0, 0.22, 0.8), Color(1.0, 0.5, 0.72))
	mb.box(xf * Transform3D(Basis(), Vector3(0, beam_y + 2.6, 0)), Vector3(half * 2.0, 0.22, 0.8), Color(1.0, 0.5, 0.72))
	return bases


# ---------------------------------------------------------------------------
# Arcos de arco-íris e portais de pirulito
# ---------------------------------------------------------------------------
static func _rainbow(track: RaceTrack, root: Node3D, mb: MeshBuilder, s: float, rng: RandomNumberGenerator, n: int) -> void:
	var p := track.path
	var feet := _feet(track, s)
	var f := p.frame_at(s)
	var fwd := Vector3(f.basis.z.x, 0.0, f.basis.z.z).normalized()
	var center := f.origin + f.basis.x * (feet.x + feet.y) * 0.5
	var band := 0.95
	# (as seis faixas apoiam do pé para fora: a de dentro fica atrás da barreira)
	var r := (feet.x - feet.y) * 0.5 + band * 6.0
	# Esticado para passar alto sobre a pista
	var stretch := 1.25
	var xf := Transform3D(Basis(f.basis.x, Vector3.UP, fwd), center + Vector3.DOWN * 1.0)
	CandyDecor.add_rainbow(root, "Rainbow%d" % n, xf, r, band, 1.4, 48, stretch, n * 0.37)
	for side: float in [-1.0, 1.0]:
		for q in 3:
			var pos := Vector3(side * (r - band * 3.0) + rng.randf_range(-1.5, 1.5), -0.5 + q * 0.9, rng.randf_range(-1.2, 1.2))
			mb.blob(xf * pos, Vector3.ONE * rng.randf_range(2.2, 3.2), Color(1.0, 0.95, 0.99), 12, 8, 0.25)


## Arco-íris sobre a pista de baixo de um cruzamento (c = s de baixo, s de cima), com o topo 3 m abaixo
## da pista de cima (a laje e as nuvens dela ficam por cima).
static func _bridge_rainbow(track: RaceTrack, root: Node3D, mb: MeshBuilder, c: Vector3, rng: RandomNumberGenerator, n: int) -> void:
	var p := track.path
	var gap := p.height_at(c.y) - p.height_at(c.x)
	var feet := _feet(track, c.x)
	var f := p.frame_at(c.x)
	var fwd := Vector3(f.basis.z.x, 0.0, f.basis.z.z).normalized()
	var band := 0.95
	var r := (feet.x - feet.y) * 0.5 + band * 6.0
	var top := maxf(gap - CloudDeck.DEPTH - 3.0, CLEARANCE + band * 6.0)
	var xf := Transform3D(Basis(f.basis.x, Vector3.UP, fwd), f.origin + f.basis.x * (feet.x + feet.y) * 0.5 + Vector3.DOWN * 1.0)
	CandyDecor.add_rainbow(root, "BridgeRainbow%d" % n, xf, r, band, 1.6, 48, (top + 1.0) / r, 0.61 + n * 0.3)
	for side: float in [-1.0, 1.0]:
		for q in 3:
			var pos := Vector3(side * (r - band * 3.0) + rng.randf_range(-1.5, 1.5), -0.5 + q * 0.9, rng.randf_range(-1.2, 1.2))
			mb.blob(xf * pos, Vector3.ONE * rng.randf_range(2.2, 3.2), Color(1.0, 0.95, 0.99), 12, 8, 0.25)


static func _garland(track: RaceTrack, mb: MeshBuilder, cloth: MeshBuilder, s: float, rng: RandomNumberGenerator) -> void:
	var p := track.path
	var feet := _feet(track, s)
	var f := p.frame_at(s)
	var fwd := Vector3(f.basis.z.x, 0.0, f.basis.z.z).normalized()
	var tops: Array[Vector3] = []
	for d: float in [feet.x, feet.y]:
		var base := f.origin + f.basis.x * d
		var height := 9.5
		mb.posts().cylinder(Transform3D(Basis(), base), 0.22, 0.18, height, CloudLook.CREAM, 10)
		var col := CloudLook.pick(rng, CloudLook.RAINBOW)
		var face := Basis(f.basis.x, Vector3.UP, fwd)
		CandyDecor.lollipop_swirl(mb, Transform3D(face, base + Vector3.UP * (height + 2.2)), 2.4, 0.5, col, Color.WHITE)
		mb.blob(base + Vector3.UP * 0.2, Vector3(1.6, 0.9, 1.6), Color(1.0, 0.95, 0.99), 10, 6, 0.25)
		tops.append(base + Vector3.UP * (height - 0.3))
	pennants(cloth, tops[0], tops[1], 1.4, 0.9, int(s))
	pennants(cloth, tops[0] + Vector3.DOWN * 1.1, tops[1] + Vector3.DOWN * 1.1, 1.1, 0.9, int(s) + 3)


## Cordão de bandeirinhas em tons pastel do arco-íris (igual ao TrackFlags.bunting, outras cores).
static func pennants(cloth: MeshBuilder, a: Vector3, b: Vector3, sag := 0.6, spacing := 0.8, offset := 0) -> void:
	var length := a.distance_to(b)
	if length < 1.0:
		return
	var dir := (b - a) / length
	var side := dir.cross(Vector3.UP).normalized()
	if side.length_squared() < 0.5:
		side = Vector3.RIGHT
	var point := func(t: float) -> Vector3:
		return a.lerp(b, t) - Vector3.UP * sag * 4.0 * t * (1.0 - t)
	var segs := maxi(int(length / 2.0), 2)
	for k in segs:
		var p0: Vector3 = point.call(float(k) / segs)
		var p1: Vector3 = point.call(float(k + 1) / segs)
		cloth.quad(p0, p1, p1 - Vector3.UP * 0.04, p0 - Vector3.UP * 0.04, Color(1.0, 0.95, 0.98), side,
			Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO)
	var n := int(length / spacing)
	var size := minf(spacing * 0.75, 0.6)
	var colors: Array = CloudLook.RAINBOW + [Color.WHITE, CloudLook.PINK]
	for k in n:
		var top0: Vector3 = point.call((k + 0.12) / n)
		var top1: Vector3 = point.call((k + 0.88) / n)
		var tip := (top0 + top1) * 0.5 - Vector3.UP * size * 1.2
		var color: Color = colors[(k + offset) % colors.size()]
		cloth.tri(top0, top1, tip, color, side, Vector2(0, 0), Vector2(0, 0), Vector2(1, 0))
