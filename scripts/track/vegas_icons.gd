extends RefCounted
## Marcos de Las Vegas montados em código (homenagens, sem nomes de verdade), nos lugares que o mapa
## dá a eles (CityLandmarks.NAMED: o prédio do OSM com aquele nome sai e entra o marco):
##   * o campanário do Venetian: torre de tijolo com o campanário de pedra branca, a agulha verde e o
##     anjo dourado;
##   * o Arco do Triunfo e o balão de ar quente do Paris (letreiro com anel de lâmpadas correndo);
##   * um templo romano com frontão, colunas, estátuas douradas e fonte (Caesars Palace);
##   * a torre em forma de guitarra (Hard Rock): corpo e braço de vidro azul, o contorno aceso mudando
##     de cor e seis cordas de luz correndo até a mão, de onde saem feixes para o céu à noite;
## e, fora do mapa, no horizonte (direção real, distância encurtada):
##   * a torre-agulha (Stratosphere), com o disco no alto e o anel de luz;
##   * a pirâmide de vidro preto (Luxor) com as quinas piscando e o feixe de luz do topo;
## e, sobre a Strip, as passarelas de pedestres (como as de verdade): tabuleiro coberto com uma faixa
## de LED correndo dos dois lados, torres de elevador de vidro e escadas rolantes.
## Tudo com o vegas_icon.gdshader: refletores à noite e as partes acesas na cor do vértice (alfa < 1).
## Local de cada marco: +Z = frente (para a pista), X para o lado, Y para cima, base em y = 0.

const BRICK := Color(0.72, 0.4, 0.29)
const BRICK_LIGHT := Color(0.8, 0.5, 0.36)
const STONE := Color(0.93, 0.9, 0.82)
const STONE_SHADE := Color(0.8, 0.76, 0.68)
const COPPER := Color(0.34, 0.6, 0.5)
const GOLD := Color(0.95, 0.74, 0.25)
const DARK := Color(0.07, 0.06, 0.08)
const AMBER := Color(0.32, 0.18, 0.07)
const GLASS_BLUE := Color(0.1, 0.2, 0.5)
const GLASS_BLACK := Color(0.035, 0.04, 0.055)
const CONCRETE := Color(0.82, 0.8, 0.78)

static var _mats := {}


## Material dos marcos (um por conjunto de parâmetros).
static func material(key: String, params := {}) -> ShaderMaterial:
	if not _mats.has(key):
		var mat := ShaderMaterial.new()
		mat.shader = load("res://shaders/track/vegas_icon.gdshader")
		for k: String in params:
			mat.set_shader_parameter(k, params[k])
		_mats[key] = mat
	return _mats[key]


## Cor acesa (o shader não sombreia): fase 0 = direto; > 0 = lâmpada em sequência / cintilando.
static func lit(c: Color, phase := 0.0) -> Color:
	return Color(c.r, c.g, c.b, clampf(phase, 0.0, 0.98))


static func _node(parent: Node3D, node_name: String, mb: MeshBuilder, mat: Material, xf: Transform3D, shadow := true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = mb.commit(null, mat)
	if not shadow:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	mi.global_transform = xf
	return mi


static func _box(mb: MeshBuilder, c: Vector3, size: Vector3, col: Color, xf := Transform3D.IDENTITY) -> void:
	mb.box(xf * Transform3D(Basis(), c), size, col)


## Face k (0..3) de uma torre quadrada de meia-largura `hw`: plano XY local com +Z para fora.
static func _face(k: int, hw: float) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, k * PI * 0.5), Vector3.ZERO) * Transform3D(Basis(), Vector3(0, 0, hw))


## Contorno de um vão em arco (largura w, altura h até o topo do arco), base em y = 0.
static func _arch(w: float, h: float, n := 10) -> PackedVector2Array:
	var out := PackedVector2Array([Vector2(-w * 0.5, 0.0), Vector2(w * 0.5, 0.0)])
	var spring := h - w * 0.5
	for k in n + 1:
		var a := PI * k / n
		out.append(Vector2(cos(a) * w * 0.5, spring + sin(a) * w * 0.5))
	return out


## Painel plano com o contorno `poly` (plano XY de `xf`, +Z para fora), `depth` de espessura.
static func _panel(mb: MeshBuilder, poly: PackedVector2Array, xf: Transform3D, depth: float, col: Color) -> void:
	CloudLook.slab(mb, poly, xf, depth, col, col)


## Coluna com base e capitel: pé em `at`, altura h, raio r.
static func _column(mb: MeshBuilder, at: Vector3, h: float, r: float, col: Color, xf := Transform3D.IDENTITY) -> void:
	_box(mb, at + Vector3(0, r * 0.3, 0), Vector3(r * 2.8, r * 0.6, r * 2.8), col, xf)
	mb.cylinder(xf * Transform3D(Basis(), at + Vector3(0, r * 0.6, 0)), r, r * 0.86, h - r * 1.5, col, 12, false)
	_box(mb, at + Vector3(0, h - r * 0.45, 0), Vector3(r * 2.9, r * 0.9, r * 2.9), col, xf)


## Figura dourada simples (estátua): pedestal, corpo, cabeça, um braço erguido e asas opcionais.
static func _statue(mb: MeshBuilder, at: Vector3, h: float, col: Color, wings := false, xf := Transform3D.IDENTITY) -> void:
	var body := h * 0.62
	mb.cylinder(xf * Transform3D(Basis(), at), h * 0.13, h * 0.08, body, col, 8)
	mb.blob(xf * (at + Vector3(0, body + h * 0.1, 0)), Vector3.ONE * h * 0.1, col, 8, 5)
	mb.box(xf * Transform3D(Basis(Vector3.BACK, -0.5), at + Vector3(h * 0.16, body * 0.95, 0)), Vector3(h * 0.07, h * 0.4, h * 0.07), col)
	if wings:
		for sx: float in [-1.0, 1.0]:
			mb.tri(xf * (at + Vector3(0, body * 0.75, -h * 0.05)), xf * (at + Vector3(sx * h * 0.42, body * 1.25, -h * 0.12)),
				xf * (at + Vector3(sx * h * 0.1, body * 0.35, -h * 0.08)), col, xf.basis.z)
			mb.tri(xf * (at + Vector3(0, body * 0.75, -h * 0.05)), xf * (at + Vector3(sx * h * 0.1, body * 0.35, -h * 0.08)),
				xf * (at + Vector3(sx * h * 0.42, body * 1.25, -h * 0.12)), col, -xf.basis.z)


# ---------------------------------------------------------------------------
# Campanário
# ---------------------------------------------------------------------------
static func campanile(parent: Node3D, xf: Transform3D, height: float) -> MeshInstance3D:
	var mb := MeshBuilder.new()
	var hw := height * 0.068
	var shaft := height * 0.6
	# Embasamento de pedra e o fuste de tijolo com lesenas claras
	_box(mb, Vector3(0, height * 0.02, 0), Vector3(hw * 2.5, height * 0.04, hw * 2.5), STONE)
	_box(mb, Vector3(0, shaft * 0.5, 0), Vector3(hw * 2.0, shaft, hw * 2.0), BRICK)
	for k in 4:
		var f := _face(k, hw)
		for x: float in [-0.86, -0.3, 0.3, 0.86]:
			_box(mb, Vector3(x * hw, shaft * 0.5, 0.12), Vector3(hw * 0.2, shaft, 0.5), BRICK_LIGHT, f)
		# Janelinhas estreitas no fuste
		for q in 5:
			_box(mb, Vector3(0, shaft * (0.2 + q * 0.16), 0.2), Vector3(hw * 0.14, shaft * 0.045, 0.3), DARK, f)
	# Campanário de pedra branca: cornijas e quatro vãos em arco por face, acesos por dentro
	var bell0 := shaft
	var bell := height * 0.14
	_box(mb, Vector3(0, bell0 + height * 0.006, 0), Vector3(hw * 2.3, height * 0.012, hw * 2.3), STONE)
	_box(mb, Vector3(0, bell0 + bell * 0.5, 0), Vector3(hw * 2.06, bell, hw * 2.06), STONE)
	_box(mb, Vector3(0, bell0 + bell + height * 0.008, 0), Vector3(hw * 2.4, height * 0.016, hw * 2.4), STONE)
	for k in 4:
		var f := _face(k, hw * 1.03)
		for q in 4:
			var x := (q - 1.5) * hw * 0.46
			_panel(mb, _arch(hw * 0.32, bell * 0.8), f * Transform3D(Basis(), Vector3(x, bell0 + bell * 0.1, 0.12)), 0.3, lit(AMBER))
		for q in 5:
			_box(mb, Vector3((q - 2.0) * hw * 0.46, bell0 + bell * 0.45, 0.3), Vector3(hw * 0.08, bell * 0.7, 0.5), STONE_SHADE, f)
	# Ático de tijolo com o leão dourado e a agulha verde em pirâmide
	var attic0 := bell0 + bell + height * 0.016
	var attic := height * 0.09
	_box(mb, Vector3(0, attic0 + attic * 0.5, 0), Vector3(hw * 1.86, attic, hw * 1.86), BRICK)
	for k in 4:
		_box(mb, Vector3(0, attic0 + attic * 0.5, 0.15), Vector3(hw * 0.9, attic * 0.55, 0.3), lit(GOLD.darkened(0.25)), _face(k, hw * 0.93))
	_box(mb, Vector3(0, attic0 + attic + height * 0.006, 0), Vector3(hw * 2.1, height * 0.012, hw * 2.1), STONE)
	var spire0 := attic0 + attic + height * 0.012
	var spire := height * 0.13
	mb.cylinder(Transform3D(Basis(Vector3.UP, PI * 0.25), Vector3(0, spire0, 0)), hw * 1.3, 0.0, spire, COPPER, 4, false)
	# Anjo dourado no topo
	_statue(mb, Vector3(0, spire0 + spire - height * 0.01, 0), height * 0.05, lit(GOLD), true)
	return _node(parent, "Campanile", mb, material("campanile", {"courses": 0.6, "course_dark": 0.1, "flood_height": height}), xf)


# ---------------------------------------------------------------------------
# Arco do Triunfo e balão do Paris
# ---------------------------------------------------------------------------
static func arc(parent: Node3D, xf: Transform3D, height: float) -> MeshInstance3D:
	var mb := MeshBuilder.new()
	var w := height * 0.92
	var d := height * 0.44
	var body := height * 0.72
	var gate_w := w * 0.34
	var pier := (w - gate_w) * 0.5
	# Dois pilares, o vão em arco entre eles e o ático por cima
	for sx: float in [-1.0, 1.0]:
		_box(mb, Vector3(sx * (gate_w + pier) * 0.5, body * 0.5, 0), Vector3(pier, body, d), STONE)
		# Grupos esculpidos (relevos claros) e o vão lateral
		for face: float in [-1.0, 1.0]:
			_box(mb, Vector3(sx * (gate_w + pier) * 0.5, body * 0.3, face * (d * 0.5 + 0.2)), Vector3(pier * 0.62, body * 0.42, 0.5), STONE_SHADE)
			_box(mb, Vector3(sx * (gate_w + pier) * 0.5, body * 0.74, face * (d * 0.5 + 0.15)), Vector3(pier * 0.7, body * 0.2, 0.3), STONE_SHADE)
		_panel(mb, _arch(d * 0.36, body * 0.42), Transform3D(Basis(Vector3.UP, sx * PI * 0.5), Vector3(sx * (w * 0.5 + 0.05), 0, 0)), 0.3, DARK)
	var spring := body * 0.78
	_box(mb, Vector3(0, (spring + body) * 0.5, 0), Vector3(gate_w, body - spring, d), STONE)
	for face: float in [-1.0, 1.0]:
		var f := Transform3D(Basis(Vector3.UP, 0.0 if face > 0.0 else PI), Vector3(0, 0, face * (d * 0.5 - 0.5)))
		# (o fundo escuro do vão: quem olha de frente vê a sombra de dentro do arco)
		_panel(mb, _arch(gate_w, spring + gate_w * 0.02), f, 0.2, DARK)
	# Miolo do vão (teto em abóbada, simplificado) e as cornijas
	_box(mb, Vector3(0, body + height * 0.02, 0), Vector3(w * 1.06, height * 0.04, d * 1.1), STONE)
	_box(mb, Vector3(0, body + height * 0.04 + height * 0.1, 0), Vector3(w, height * 0.2, d * 0.98), STONE)
	_box(mb, Vector3(0, height - height * 0.015, 0), Vector3(w * 1.05, height * 0.03, d * 1.08), STONE)
	# Friso de escudos dourados no ático (acesos à noite)
	for face: float in [-1.0, 1.0]:
		for q in 9:
			_box(mb, Vector3((q - 4.0) * w * 0.1, body + height * 0.15, face * (d * 0.49 + 0.15)), Vector3(w * 0.045, height * 0.07, 0.3), lit(GOLD.darkened(0.2)))
	return _node(parent, "ArcDeTriomphe", mb, material("stone", {"courses": 1.4, "course_dark": 0.08, "flood_height": 60.0, "flood_energy": 0.75}), xf)


static func balloon(parent: Node3D, xf: Transform3D, height: float) -> MeshInstance3D:
	var mb := MeshBuilder.new()
	var r := height * 0.26
	var cy := height - r * 1.12
	# Mastro treliçado e a cesta
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			_box(mb, Vector3(sx * r * 0.16, (cy - r) * 0.5, sz * r * 0.16), Vector3(0.5, cy - r, 0.5), Color(0.3, 0.3, 0.34))
	for q in 6:
		var y := (cy - r) * (q + 0.5) / 6.0
		_box(mb, Vector3(0, y, 0), Vector3(r * 0.36, 0.3, r * 0.36), Color(0.3, 0.3, 0.34))
	_box(mb, Vector3(0, cy - r * 1.32, 0), Vector3(r * 0.5, r * 0.3, r * 0.5), Color(0.62, 0.42, 0.22))
	_box(mb, Vector3(0, cy - r * 1.14, 0), Vector3(r * 0.56, r * 0.06, r * 0.56), lit(GOLD))
	# Envelope: gota azul com gomos dourados e uma faixa de lâmpadas correndo no equador
	var prof := PackedVector2Array()
	for k in 17:
		var t := k / 16.0
		var a := lerpf(-1.25, PI * 0.5, t)
		var rr := cos(a) * r * (1.0 if a > 0.0 else lerpf(0.42, 1.0, 1.0 + a / 1.25))
		prof.append(Vector2(maxf(rr, 0.0) if k < 16 else 0.0, cy + sin(a) * r * (1.0 if a > 0.0 else 1.22)))
	mb.lathe(Transform3D(), prof, Color(0.13, 0.27, 0.72), 28)
	var ribs := 12
	for q in ribs:
		var ang := TAU * q / ribs
		var dir := Vector3(cos(ang), 0, sin(ang))
		var side := Vector3(-sin(ang), 0, cos(ang))
		for k in 15:
			var p0 := prof[k]
			var p1 := prof[k + 1]
			var half0 := p0.x * 0.035 + 0.05
			var half1 := p1.x * 0.035 + 0.05
			var a0 := dir * (p0.x * 1.012) + Vector3.UP * p0.y
			var a1 := dir * (p1.x * 1.012) + Vector3.UP * p1.y
			mb.quad(a0 - side * half0, a0 + side * half0, a1 + side * half1, a1 - side * half1, lit(GOLD.darkened(0.12)), dir)
	var bulbs := 48
	for q in bulbs:
		var ang := TAU * q / bulbs
		var at := Vector3(cos(ang), 0, sin(ang)) * r * 1.02 + Vector3.UP * cy
		mb.blob(at, Vector3.ONE * r * 0.04, lit(Color(1.0, 0.9, 0.6), 0.02 + 0.24 * (q % 4)), 6, 4)
	# Faixa larga (onde fica o nome no de verdade): painel creme com estrelas douradas
	var band := PackedVector2Array([Vector2(r * 0.99, cy - r * 0.2), Vector2(r * 1.006, cy - r * 0.05), Vector2(r * 0.99, cy + r * 0.1)])
	mb.lathe(Transform3D(), band, Color(0.95, 0.9, 0.78), 28)
	return _node(parent, "ParisBalloon", mb, material("balloon", {"flood_height": height, "flood_energy": 0.7, "gloss": 0.5, "chase_speed": 1.6}), xf)


# ---------------------------------------------------------------------------
# Templo romano com fonte
# ---------------------------------------------------------------------------
static func temple(parent: Node3D, xf: Transform3D, width: float, depth: float, height: float) -> MeshInstance3D:
	var mb := MeshBuilder.new()
	# Lote largo (ao longo da pista) e raso: o templo no meio, encostado no fundo, uma colunata de cada
	# lado e, na frente, a fonte e as estátuas
	var w := minf(width * 0.56, 24.0)
	var d := depth * 0.62
	var back := -depth * 0.5 + d * 0.5
	for q in 3:
		_box(mb, Vector3(0, (q + 0.5) * 0.5, back), Vector3(w + (2 - q) * 1.4, 0.5, d + (2 - q) * 1.4), STONE)
	var floor_y := 1.5
	var col_h := height * 0.56
	_box(mb, Vector3(0, floor_y + col_h * 0.5, back - d * 0.1), Vector3(w * 0.74, col_h, d * 0.62), STONE_SHADE)
	_panel(mb, _arch(w * 0.17, col_h * 0.72), Transform3D(Basis(), Vector3(0, floor_y, back - d * 0.1 + d * 0.31 + 0.1)), 0.3, lit(AMBER))
	var cols := 6
	var r := w * 0.03
	for q in cols:
		var x := (q - (cols - 1) * 0.5) * (w * 0.9 / (cols - 1))
		_column(mb, Vector3(x, floor_y, back + d * 0.5 - r * 1.6), col_h, r, STONE)
	for q in range(1, 3):
		var z := back + d * 0.5 - r * 1.6 - (d - r * 3.2) * q / 2.0
		for sx: float in [-1.0, 1.0]:
			_column(mb, Vector3(sx * w * 0.45, floor_y, z), col_h, r, STONE)
	var ent0 := floor_y + col_h
	var ent := height * 0.1
	_box(mb, Vector3(0, ent0 + ent * 0.5, back), Vector3(w, ent, d), STONE)
	_box(mb, Vector3(0, ent0 + ent * 0.5, back + d * 0.5 + 0.1), Vector3(w * 0.8, ent * 0.4, 0.3), lit(GOLD.darkened(0.2)))
	# Frontão dourado e a estátua alada no topo
	var ped := height - ent0 - ent
	var tri := PackedVector2Array([Vector2(-w * 0.52, 0.0), Vector2(w * 0.52, 0.0), Vector2(0.0, ped)])
	_panel(mb, tri, Transform3D(Basis(), Vector3(0, ent0 + ent, back)), d * 1.02, STONE)
	_panel(mb, PackedVector2Array([Vector2(-w * 0.3, 0.0), Vector2(w * 0.3, 0.0), Vector2(0.0, ped * 0.55)]),
		Transform3D(Basis(), Vector3(0, ent0 + ent + ped * 0.12, back + d * 0.51 + 0.12)), 0.25, lit(GOLD.darkened(0.15)))
	_statue(mb, Vector3(0, ent0 + ent + ped, back + d * 0.45), height * 0.16, lit(GOLD), true)
	# Colunatas dos lados (mais baixas), cada vão com uma estátua dourada no pedestal
	var wing := (width - w) * 0.5 - 0.6
	var wing_h := col_h * 0.72
	if wing > 4.0:
		var bays := maxi(int(wing / 3.6), 1)
		for sx: float in [-1.0, 1.0]:
			var x0 := sx * (w * 0.5 + 0.8)
			_box(mb, Vector3(x0 + sx * wing * 0.5, 0.4, back), Vector3(wing, 0.8, d * 0.7), STONE)
			_box(mb, Vector3(x0 + sx * wing * 0.5, 0.8 + wing_h * 0.5, back - d * 0.3), Vector3(wing, wing_h, 0.6), STONE_SHADE)
			for q in bays + 1:
				_column(mb, Vector3(x0 + sx * wing * q / bays, 0.8, back + d * 0.2), wing_h, r * 0.8, STONE)
			_box(mb, Vector3(x0 + sx * wing * 0.5, 0.8 + wing_h + height * 0.03, back - d * 0.05), Vector3(wing + r * 2.0, height * 0.06, d * 0.62), STONE)
			for q in bays:
				var sxp := x0 + sx * wing * (q + 0.5) / bays
				_box(mb, Vector3(sxp, 1.5, back - d * 0.08), Vector3(1.3, 1.4, 1.3), STONE)
				_statue(mb, Vector3(sxp, 2.2, back - d * 0.08), wing_h * 0.6, lit(GOLD), q % 2 == 0)
	# Na frente: a fonte redonda (água acesa, um jato no meio) e dois leões dourados em pedestais
	var front := depth * 0.5 - depth * 0.2
	var basin := minf(depth * 0.17, 3.4)
	mb.cylinder(Transform3D(Basis(), Vector3(0, 0, front)), basin, basin, 0.9, STONE, 20)
	mb.cylinder(Transform3D(Basis(), Vector3(0, 0.92, front)), basin * 0.9, basin * 0.9, 0.05, lit(Color(0.2, 0.6, 0.9)), 20)
	mb.cylinder(Transform3D(Basis(), Vector3(0, 0.9, front)), basin * 0.22, basin * 0.14, 1.8, STONE, 12)
	mb.cylinder(Transform3D(Basis(), Vector3(0, 2.7, front)), basin * 0.5, basin * 0.5, 0.25, STONE, 16)
	mb.cylinder(Transform3D(Basis(), Vector3(0, 2.95, front)), basin * 0.07, 0.02, 3.6, lit(Color(0.75, 0.9, 1.0)), 6, false)
	for sx: float in [-1.0, 1.0]:
		var lx := sx * minf(w * 0.42, width * 0.3)
		_box(mb, Vector3(lx, 0.9, front), Vector3(1.8, 1.8, 3.2), STONE)
		_box(mb, Vector3(lx, 2.3, front - 0.2), Vector3(1.0, 1.0, 2.4), lit(GOLD))
		mb.blob(Vector3(lx, 3.1, front + 1.0), Vector3(0.75, 0.75, 0.75), lit(GOLD), 8, 5)
	return _node(parent, "RomanTemple", mb, material("stone", {"courses": 1.4, "course_dark": 0.08, "flood_height": 60.0, "flood_energy": 0.75}), xf)


# ---------------------------------------------------------------------------
# Torre-guitarra
# ---------------------------------------------------------------------------
## Meio contorno do corpo (x em meias-larguras, y em alturas do corpo), de baixo para cima.
const GUITAR_HALF := [Vector2(0.0, 0.0), Vector2(0.45, 0.01), Vector2(0.8, 0.07), Vector2(0.97, 0.18), Vector2(1.0, 0.3),
	Vector2(0.93, 0.42), Vector2(0.78, 0.52), Vector2(0.74, 0.6), Vector2(0.8, 0.7), Vector2(0.86, 0.8), Vector2(0.84, 0.9),
	Vector2(0.78, 0.99), Vector2(0.6, 0.93), Vector2(0.42, 0.84), Vector2(0.2, 0.82)]


static func guitar_body(half_w: float, body_h: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for q: Vector2 in GUITAR_HALF:
		out.append(Vector2(q.x * half_w, q.y * body_h))
	for k in range(GUITAR_HALF.size() - 1, 0, -1):
		var q: Vector2 = GUITAR_HALF[k]
		out.append(Vector2(-q.x * half_w, q.y * body_h))
	return out


## Devolve o nó (Node3D "GuitarTower") com a malha e, à noite, os feixes que saem da mão.
static func guitar(parent: Node3D, xf: Transform3D, width: float, depth: float, height: float) -> Node3D:
	var root := Node3D.new()
	root.name = "GuitarTower"
	parent.add_child(root)
	root.global_transform = xf
	var mb := MeshBuilder.new()
	var half_w := width * 0.5
	var body_h := height * 0.44
	var body := guitar_body(half_w, body_h)
	var rim := lit(Color(0.75, 0.25, 1.0))
	# Corpo de vidro azul e o contorno aceso (uma fatia um pouco maior no meio da espessura)
	CloudLook.slab(mb, body, Transform3D.IDENTITY, depth, GLASS_BLUE, GLASS_BLUE.darkened(0.3))
	var outline := PackedVector2Array()
	for q in body:
		outline.append(Vector2(q.x * 1.025, (q.y - body_h * 0.45) * 1.025 + body_h * 0.45))
	CloudLook.slab(mb, outline, Transform3D.IDENTITY, depth * 0.18, rim, rim)
	# Braço, a mão (mais larga, com as tarraxas) e a escala escura nas duas faces
	var neck_w := width * 0.17
	var neck0 := body_h * 0.8
	var head0 := height * 0.86
	_box(mb, Vector3(0, (neck0 + head0) * 0.5, 0), Vector3(neck_w, head0 - neck0, depth * 0.7), GLASS_BLUE)
	_box(mb, Vector3(0, (neck0 + head0) * 0.5, 0), Vector3(neck_w * 1.06, head0 - neck0, depth * 0.12), rim)
	var head := PackedVector2Array([Vector2(-neck_w * 0.5, head0), Vector2(neck_w * 0.5, head0), Vector2(neck_w * 0.86, head0 + height * 0.03),
		Vector2(neck_w * 0.8, height), Vector2(-neck_w * 0.8, height), Vector2(-neck_w * 0.86, head0 + height * 0.03)])
	CloudLook.slab(mb, head, Transform3D.IDENTITY, depth * 0.7, GLASS_BLUE, GLASS_BLUE.darkened(0.3))
	var head_rim := PackedVector2Array()
	for q in head:
		head_rim.append(Vector2(q.x * 1.05, (q.y - head0) * 1.03 + head0))
	CloudLook.slab(mb, head_rim, Transform3D.IDENTITY, depth * 0.12, rim, rim)
	for face: float in [-1.0, 1.0]:
		var z := face * (depth * 0.5 + 0.2)
		var zn := face * (depth * 0.35 + 0.2)
		# Escala, captadores, ponte e os botões
		_box(mb, Vector3(0, (body_h * 0.62 + neck0) * 0.5, z), Vector3(neck_w * 0.78, neck0 - body_h * 0.62 + 2.0, 0.4), GLASS_BLACK)
		_box(mb, Vector3(0, (neck0 + head0) * 0.5, zn), Vector3(neck_w * 0.78, head0 - neck0, 0.4), GLASS_BLACK)
		for y: float in [0.36, 0.5]:
			_box(mb, Vector3(0, body_h * y, z), Vector3(neck_w * 1.25, body_h * 0.05, 0.5), Color(0.75, 0.76, 0.8))
		_box(mb, Vector3(0, body_h * 0.2, z), Vector3(neck_w * 1.35, body_h * 0.035, 0.6), lit(GOLD))
		for q in 3:
			mb.cylinder(Transform3D(Basis(Vector3.RIGHT, PI * 0.5 * face), Vector3(half_w * (0.5 + q * 0.12), body_h * (0.2 - q * 0.035), z - face * 0.3)),
				half_w * 0.035, half_w * 0.035, 0.6, lit(GOLD), 10)
		# Seis cordas de luz, em pedaços com a fase subindo (a luz corre da ponte até a mão)
		var segs := 30
		for sidx in 6:
			var x := (sidx - 2.5) * neck_w * 0.13
			var col := [Color(1.0, 0.25, 0.7), Color(0.3, 0.8, 1.0), Color(1.0, 0.8, 0.3), Color(0.5, 1.0, 0.5), Color(1.0, 0.45, 0.2),
				Color(0.7, 0.45, 1.0)][sidx] as Color
			for k in segs:
				var y0 := lerpf(body_h * 0.2, height * 0.955, float(k) / segs)
				var y1 := lerpf(body_h * 0.2, height * 0.955, float(k + 1) / segs)
				var zz := z + face * 0.25 if y1 < body_h * 0.62 else zn + face * 0.3
				if y0 > head0:
					zz = zn + face * 0.05
				_box(mb, Vector3(x, (y0 + y1) * 0.5, zz), Vector3(neck_w * 0.035, y1 - y0, 0.3), lit(col, 0.02 + 0.24 * ((k + sidx) % 4)))
		# Tarraxas na mão
		for q in 6:
			var sx := -1.0 if q < 3 else 1.0
			_box(mb, Vector3(sx * neck_w * 0.86, head0 + height * (0.045 + (q % 3) * 0.03), 0), Vector3(neck_w * 0.14, height * 0.012, depth * 0.3), Color(0.8, 0.8, 0.84))
	var mi := MeshInstance3D.new()
	mi.name = "Guitar"
	mi.mesh = mb.commit(null, material("guitar", {"courses": 3.8, "course_dark": 0.35, "gloss": 0.85, "flood": Color(0.45, 0.4, 1.0),
		"flood_energy": 0.5, "flood_height": height, "hue_cycle": 0.04, "chase_speed": 1.4, "glow_night": 3.4}))
	root.add_child(mi)
	root.set_meta("head", xf * Vector3(0, height, 0))
	root.set_meta("string_gap", neck_w * 0.13)
	return root


# ---------------------------------------------------------------------------
# No horizonte: torre-agulha e pirâmide
# ---------------------------------------------------------------------------
static func needle(parent: Node3D, xf: Transform3D, height: float) -> MeshInstance3D:
	var mb := MeshBuilder.new()
	var pod := height * 0.74
	# Três pernas que se juntam no fuste
	for k in 3:
		var ang := TAU * k / 3.0
		var foot := Vector3(cos(ang), 0, sin(ang)) * height * 0.075
		var top := Vector3(cos(ang), 0, sin(ang)) * height * 0.018 + Vector3.UP * pod
		var dir := (top - foot).normalized()
		var x := dir.cross(Vector3.UP).normalized()
		mb.cylinder(Transform3D(Basis(x, dir, x.cross(dir)), foot), height * 0.022, height * 0.014, foot.distance_to(top), CONCRETE, 10, false)
	mb.cylinder(Transform3D(), height * 0.03, height * 0.022, pod, CONCRETE, 12, false)
	# Disco no alto: saia, o corpo envidraçado, o anel de luz e a coroa
	var prof := PackedVector2Array([Vector2(height * 0.03, pod - height * 0.03), Vector2(height * 0.085, pod + height * 0.012),
		Vector2(height * 0.1, pod + height * 0.035), Vector2(height * 0.098, pod + height * 0.07), Vector2(height * 0.075, pod + height * 0.095),
		Vector2(height * 0.04, pod + height * 0.11), Vector2(height * 0.025, pod + height * 0.13), Vector2(0.0, pod + height * 0.135)])
	mb.lathe(Transform3D(), prof, Color(0.88, 0.88, 0.9), 28)
	var ring := PackedVector2Array([Vector2(height * 0.101, pod + height * 0.04), Vector2(height * 0.1035, pod + height * 0.052),
		Vector2(height * 0.1, pod + height * 0.064)])
	mb.lathe(Transform3D(), ring, lit(Color(1.0, 0.25, 0.6)), 28)
	var glass := PackedVector2Array([Vector2(height * 0.094, pod + height * 0.072), Vector2(height * 0.086, pod + height * 0.084),
		Vector2(height * 0.078, pod + height * 0.094)])
	mb.lathe(Transform3D(), glass, lit(Color(1.0, 0.85, 0.55)), 28)
	# Antena com as luzes vermelhas piscando
	var mast0 := pod + height * 0.135
	mb.cylinder(Transform3D(Basis(), Vector3(0, mast0, 0)), height * 0.006, height * 0.002, height - mast0, Color(0.9, 0.9, 0.92), 6, false)
	for q in 3:
		mb.blob(Vector3(0, lerpf(mast0, height, (q + 1) / 3.0), 0), Vector3.ONE * height * 0.008, lit(Color(1.0, 0.1, 0.08), 0.3 + q * 0.2), 6, 4)
	return _node(parent, "NeedleTower", mb, material("needle", {"flood": Color(0.7, 0.75, 1.0), "flood_energy": 0.45,
		"flood_height": height, "hue_cycle": 0.03, "chase_speed": 0.5}), xf)


static func pyramid(parent: Node3D, xf: Transform3D, base: float, height: float) -> MeshInstance3D:
	var mb := MeshBuilder.new()
	var h := base * 0.5
	var apex := Vector3(0, height, 0)
	var corners := [Vector3(h, 0, h), Vector3(-h, 0, h), Vector3(-h, 0, -h), Vector3(h, 0, -h)]
	for k in 4:
		var a: Vector3 = corners[k]
		var b: Vector3 = corners[(k + 1) % 4]
		mb.tri(a, b, apex, GLASS_BLACK, (a + b) * 0.5 + Vector3.UP * h)
		# Quina com luzes correndo até o topo
		var segs := 16
		for q in segs:
			var p0 := a.lerp(apex, float(q) / segs)
			var p1 := a.lerp(apex, float(q + 1) / segs)
			var dir := (p1 - p0).normalized()
			var x := dir.cross(Vector3.UP).normalized()
			mb.box(Transform3D(Basis(x, dir, x.cross(dir)), (p0 + p1) * 0.5 + Vector3(a.x, 0, a.z).normalized() * 0.6),
				Vector3(1.4, p0.distance_to(p1), 1.4), lit(Color(1.0, 0.95, 0.85), 0.02 + 0.24 * (q % 4)))
	# Topo aceso (de onde sai o feixe) e, na frente, a esfinge
	mb.cylinder(Transform3D(Basis(Vector3.UP, PI * 0.25), Vector3(0, height * 0.94, 0)), h * 0.06 * sqrt(2.0), 0.0, height * 0.06, lit(Color(0.9, 0.95, 1.0)), 4, false)
	var sand := Color(0.83, 0.68, 0.42)
	var sz := h + base * 0.16
	_box(mb, Vector3(0, base * 0.035, sz), Vector3(base * 0.11, base * 0.07, base * 0.3), sand)
	_box(mb, Vector3(0, base * 0.02, sz + base * 0.2), Vector3(base * 0.12, base * 0.04, base * 0.12), sand)
	_box(mb, Vector3(0, base * 0.11, sz + base * 0.11), Vector3(base * 0.085, base * 0.1, base * 0.08), sand)
	_box(mb, Vector3(0, base * 0.125, sz + base * 0.1), Vector3(base * 0.13, base * 0.09, base * 0.03), lit(GOLD.darkened(0.1)))
	return _node(parent, "Pyramid", mb, material("pyramid", {"gloss": 0.9, "flood": Color(1.0, 0.75, 0.4), "flood_energy": 0.25,
		"flood_height": height, "chase_speed": 2.0}), xf)


# ---------------------------------------------------------------------------
# Passarela de pedestres com faixa de LED
# ---------------------------------------------------------------------------
## Altura livre sob a passarela (m) e meia-largura das torres.
const BRIDGE_CLEAR := 7.6
const BRIDGE_TOWER := 2.8
const STEEL := Color(0.6, 0.62, 0.66)
const LED_COLORS := [Color(1.0, 0.2, 0.75), Color(0.2, 0.85, 1.0), Color(1.0, 0.8, 0.2), Color(0.55, 0.3, 1.0)]


## `xf`: X = esquerda da pista, Z = sentido dela, origem no eixo; torres a `left` e `right` m do eixo.
static func bridge(parent: Node3D, xf: Transform3D, left: float, right: float, n: int) -> MeshInstance3D:
	var mb := MeshBuilder.new()
	var y0 := BRIDGE_CLEAR
	var span := left + right
	var mid := (left - right) * 0.5
	var half_d := 2.6
	# Tabuleiro, a faixa de luz branca por baixo e a cobertura
	_box(mb, Vector3(mid, y0 + 0.4, 0), Vector3(span, 0.8, half_d * 2.0), STEEL)
	_box(mb, Vector3(mid, y0 - 0.03, 0), Vector3(span - 6.0, 0.06, 0.5), lit(Color(1.0, 0.97, 0.9)))
	_box(mb, Vector3(mid, y0 + 4.4, 0), Vector3(span + 1.0, 0.3, half_d * 2.0 + 1.0), STEEL.darkened(0.25))
	var posts := maxi(int(span / 6.0), 2)
	for q in posts + 1:
		var x := mid - span * 0.5 + span * q / posts
		for sz: float in [-1.0, 1.0]:
			_box(mb, Vector3(x, y0 + 2.6, sz * half_d), Vector3(0.25, 3.6, 0.25), STEEL.darkened(0.1))
	# Faixa de LED dos dois lados: blocos de cor com a luz correndo, entre dois filetes brancos
	var cells := maxi(int(span / 1.6), 4)
	var cell := span / cells
	for sz: float in [-1.0, 1.0]:
		var z := sz * (half_d + 0.12)
		_box(mb, Vector3(mid, y0 + 1.45, z - sz * 0.08), Vector3(span, 2.3, 0.12), DARK)
		for q in cells:
			var x := mid - span * 0.5 + (q + 0.5) * cell
			var col: Color = LED_COLORS[(q / 3 + n) % LED_COLORS.size()]
			_box(mb, Vector3(x, y0 + 1.45, z), Vector3(cell * 0.82, 1.6, 0.1), lit(col, 0.02 + 0.24 * (q % 4)))
		for y: float in [0.42, 2.48]:
			_box(mb, Vector3(mid, y0 + y, z), Vector3(span, 0.14, 0.14), lit(Color(1.0, 0.97, 0.9)))
	# Torres de elevador (vidro, quinas acesas) e as escadas rolantes descendo para os dois lados
	for side: float in [1.0, -1.0]:
		var tx := left if side > 0.0 else -right
		var th := y0 + 5.4
		_box(mb, Vector3(tx, th * 0.5, 0), Vector3(BRIDGE_TOWER * 2.0, th, BRIDGE_TOWER * 2.0), GLASS_BLUE.lightened(0.12))
		_box(mb, Vector3(tx, th + 0.3, 0), Vector3(BRIDGE_TOWER * 2.3, 0.6, BRIDGE_TOWER * 2.3), STEEL)
		for cx: float in [-1.0, 1.0]:
			for cz: float in [-1.0, 1.0]:
				_box(mb, Vector3(tx + cx * BRIDGE_TOWER, th * 0.5, cz * BRIDGE_TOWER), Vector3(0.3, th, 0.3), lit(LED_COLORS[(n + 1) % LED_COLORS.size()]))
		for sz: float in [-1.0, 1.0]:
			var run := 13.0
			var top := Vector3(tx + side * 0.6, y0 + 0.4, sz * BRIDGE_TOWER)
			var foot := Vector3(tx + side * 0.6, 0.3, sz * (BRIDGE_TOWER + run))
			var dir := (foot - top).normalized()
			var basis := Basis(Vector3.RIGHT, dir.cross(Vector3.RIGHT).normalized(), dir)
			mb.box(Transform3D(basis, (top + foot) * 0.5), Vector3(2.2, 0.5, top.distance_to(foot)), STEEL)
			for rx: float in [-1.0, 1.0]:
				mb.box(Transform3D(basis, (top + foot) * 0.5 + Vector3(rx * 1.1, 0.7, 0)), Vector3(0.1, 0.9, top.distance_to(foot)), GLASS_BLUE.lightened(0.3))
	var mi := MeshInstance3D.new()
	mi.name = "LedBridge%d" % n
	mi.mesh = mb.commit(null, material("bridge", {"hue_cycle": 0.05, "chase_speed": 1.5, "gloss": 0.6, "flood": Color(0.8, 0.85, 1.0), "flood_energy": 0.5,
		"flood_height": 20.0}))
	parent.add_child(mi)
	mi.global_transform = xf
	return mi
