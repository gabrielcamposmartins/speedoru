class_name RoyalLook
extends RefCounted
## Cores, materiais e peças comuns do Circuito Vale Real (pista medieval): estandartes com o leão do
## brasão, braseiros e tochas com chama, torres redondas e muros com ameias. A pedra e a madeira são
## o material das construções (TrackMaterials.building(), castle_stone.gdshader): cinza na cor de
## vértice vira cantaria, marrom vira tábuas; o que vai em MeshBuilder.posts() fica liso (reboco,
## troncos, pedra sem juntas).
##
## Regra de estilo do cenário (README): nada aqui leva o contorno anime (rugosidade 0 ou 1).

const DIR := "res://assets/track/vale_real/"
const STONE := Color(0.63, 0.62, 0.61)
const STONE_DARK := Color(0.47, 0.46, 0.47)
const STONE_LIGHT := Color(0.76, 0.75, 0.72)
const WOOD := Color(0.5, 0.33, 0.19)
const WOOD_DARK := Color(0.34, 0.215, 0.13)
const WOOD_LIGHT := Color(0.6, 0.43, 0.26)
## Reboco das casas (vai em posts(): sem juntas de pedra).
const PLASTER := Color(0.93, 0.89, 0.8)
const ROOF_RED := Color(0.7, 0.17, 0.13)
const ROOF_TILE := Color(0.76, 0.34, 0.17)
const RED := Color(0.72, 0.1, 0.12)
const PURPLE := Color(0.4, 0.16, 0.6)
const GOLD := Color(0.98, 0.78, 0.2)
const IRON := Color(0.15, 0.15, 0.18)
const STEEL := Color(0.42, 0.45, 0.52)
const FIRE := Color(1.0, 0.6, 0.16)
const WINDOW := Color(1.0, 0.78, 0.42)
const CRYSTAL := Color(0.32, 0.8, 1.0)
const STRAW := Color(0.86, 0.7, 0.34)
## Cores dos toldos e panos (pares listrados).
const AWNINGS := [[Color(0.78, 0.13, 0.13), Color(0.97, 0.82, 0.3)], [Color(0.78, 0.13, 0.13), Color(0.96, 0.94, 0.88)],
	[Color(0.42, 0.18, 0.62), Color(0.97, 0.82, 0.3)], [Color(0.2, 0.42, 0.7), Color(0.96, 0.94, 0.88)]]
## Luz quente das tochas, braseiros e lanternas à noite.
const FIRE_LIGHT := Color(1.0, 0.68, 0.36)

static var _cache := {}


static func _cached(key: String, maker: Callable) -> Material:
	if not _cache.has(key) or _cache[key] == null:
		_cache[key] = maker.call()
	return _cache[key]


## Atlas de panos de brasão (mesmo arranjo do atlas de anúncios; tools/generate_heraldry.py).
static func heraldry_atlas() -> Texture2D:
	var path := DIR + "heraldry_atlas.png"
	if ResourceLoader.exists(path):
		return load(path) as Texture2D
	return TrackAds.load_atlas()


## Pano com o leão dourado (royal_banner.gdshader). still = sem balançar (escudos).
static func cloth(still := false) -> Material:
	return _cached("cloth_%s" % still, func() -> Material:
		var mat := ShaderMaterial.new()
		mat.shader = load("res://shaders/track/royal_banner.gdshader")
		mat.set_shader_parameter("emblem", load(DIR + "lion.png"))
		if still:
			mat.set_shader_parameter("sway", 0.0)
		return mat)


## Ferro e aço (braseiros, armaduras, grades): cor de vértice, toon, sem contorno.
static func metal() -> Material:
	return _cached("metal", func() -> Material:
		var mat := StandardMaterial3D.new()
		mat.vertex_color_use_as_albedo = true
		mat.vertex_color_is_srgb = true
		mat.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
		mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
		mat.roughness = 1.0
		mat.rim_enabled = true
		mat.rim = 0.35
		mat.rim_tint = 0.5
		return mat)


## Luz na cor do vértice (royal_glow.gdshader): força de dia e à noite, tremida (fogo) e pulso (cristal).
static func glow(day := 1.0, night := 2.5, flicker := 0.0, pulse := 0.0) -> Material:
	return _cached("glow_%.2f_%.2f_%.2f_%.2f" % [day, night, flicker, pulse], func() -> Material:
		var mat := ShaderMaterial.new()
		mat.shader = load("res://shaders/track/royal_glow.gdshader")
		mat.set_shader_parameter("day_energy", day)
		mat.set_shader_parameter("night_energy", night)
		mat.set_shader_parameter("flicker", flicker)
		mat.set_shader_parameter("pulse", pulse)
		return mat)


static func fire() -> Material:
	return _cached("fire", func() -> Material:
		var mat := ShaderMaterial.new()
		mat.shader = load("res://shaders/track/royal_fire.gdshader")
		return mat)


static func water() -> Material:
	return _cached("water", func() -> Material:
		var mat := ShaderMaterial.new()
		mat.shader = load("res://shaders/track/royal_water.gdshader")
		return mat)


## Água caindo e névoa (waterfall.gdshader; veja os modos lá).
static func fall(mode: int) -> Material:
	return _cached("fall_%d" % mode, func() -> Material:
		var mat := ShaderMaterial.new()
		mat.shader = load("res://shaders/track/waterfall.gdshader")
		mat.set_shader_parameter("mode", mode)
		mat.set_shader_parameter("water_color", Color(0.62, 0.86, 0.98))
		mat.render_priority = 1
		return mat)


## Vidro das janelas aceso (mais forte à noite; de dia só parte delas, pela cor de vértice).
static func windows() -> Material:
	return glow(0.9, 2.6)


# ---------------------------------------------------------------------------
# Peças
# ---------------------------------------------------------------------------
## Conjunto de malhas de uma construção: pedra/madeira (com posts() liso), ferro, pano, luzes e fogo.
class Kit:
	extends RefCounted
	var stone := MeshBuilder.new()
	var roof := MeshBuilder.new()
	var iron := MeshBuilder.new()
	var cloth := MeshBuilder.new()
	## Bandeiras e flâmulas tremulando (TrackFlags: UV.x = 0 no mastro .. 1 na ponta).
	var flags := MeshBuilder.new()
	var still := MeshBuilder.new()
	var lights := MeshBuilder.new()
	var embers := MeshBuilder.new()
	var flames := MeshBuilder.new()
	## Pontos de luz de fogo para a noite: [posição, força, alcance].
	var fires: Array = []

	## Vira nós sob `parent` (um MeshInstance3D por material) e acende as luzes de fogo.
	func commit(parent: Node3D, node_name: String, shadows := true) -> Node3D:
		var root := Node3D.new()
		root.name = node_name
		parent.add_child(root)
		var mi := MeshInstance3D.new()
		mi.name = "Structure"
		var mesh := stone.commit(null, TrackMaterials.structure())
		roof.commit(mesh, TrackMaterials.structure_two_sided())
		iron.commit(mesh, RoyalLook.metal())
		mi.mesh = mesh
		if not shadows:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mi)
		var soft := MeshInstance3D.new()
		soft.name = "Soft"
		var soft_mesh := cloth.commit(null, RoyalLook.cloth())
		still.commit(soft_mesh, RoyalLook.cloth(true))
		if not flags.is_empty():
			TrackFlags.commit_to(flags, soft_mesh)
		lights.commit(soft_mesh, RoyalLook.windows())
		embers.commit(soft_mesh, RoyalLook.glow(1.6, 3.0, 0.35))
		soft.mesh = soft_mesh
		soft.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if soft_mesh.get_surface_count() > 0:
			root.add_child(soft)
		if not flames.is_empty():
			var fl := MeshInstance3D.new()
			fl.name = "Flames"
			fl.mesh = flames.commit(null, RoyalLook.fire())
			fl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			root.add_child(fl)
		if not RaceTrack.server_mode:
			for f: Array in fires:
				RoyalLook.fire_light(root, f[0], f[1], f[2])
		return root


## Luz de fogo (OmniLight3D do grupo "night_lights": apagada de dia, dosada pelo NightLightBalance).
static func fire_light(parent: Node3D, pos: Vector3, energy := 2.2, reach := 16.0) -> OmniLight3D:
	var light := OmniLight3D.new()
	light.light_color = FIRE_LIGHT
	light.light_energy = energy
	light.set_meta("base_energy", energy)
	light.omni_range = reach
	light.omni_attenuation = 1.1
	light.shadow_enabled = false
	light.light_specular = 0.2
	light.visible = false
	light.add_to_group("night_lights")
	parent.add_child(light)
	light.position = pos
	return light


## Chama: dois quads cruzados com a base em `base` (largura w, altura h).
static func flame(mb: MeshBuilder, base: Vector3, w: float, h: float, seed_value := 0.0) -> void:
	var col := Color(fposmod(seed_value * 0.137 + base.x * 0.011 + base.z * 0.017, 1.0), 0.0, 0.0)
	for k in 2:
		var dir := Vector3(1, 0, 0) if k == 0 else Vector3(0, 0, 1)
		var a := base - dir * w * 0.5
		var b := base + dir * w * 0.5
		mb.quad(a, b, b + Vector3.UP * h, a + Vector3.UP * h, col, dir.cross(Vector3.UP),
			Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1))


## Braseiro num pedestal de pedra (base no chão): coluna, bacia de ferro, brasas e chama; luz à noite.
static func brazier(kit: Kit, base: Vector3, height := 1.5, size := 1.0, light := true) -> void:
	var xf := Transform3D(Basis(), base)
	kit.stone.box(Transform3D(Basis(), base + Vector3.UP * 0.2), Vector3(1.1, 0.4, 1.1) * size, STONE_DARK)
	kit.stone.box(Transform3D(Basis(), base + Vector3.UP * (0.4 + (height - 0.4) * 0.5)), Vector3(0.72 * size, height - 0.4, 0.72 * size), STONE)
	kit.stone.box(Transform3D(Basis(), base + Vector3.UP * (height + 0.08)), Vector3(0.95, 0.16, 0.95) * size, STONE_LIGHT)
	var bowl := PackedVector2Array([Vector2(0.18, 0.0), Vector2(0.42, 0.1), Vector2(0.62, 0.34), Vector2(0.66, 0.5)])
	for k in bowl.size():
		bowl[k] *= size
	kit.iron.lathe(xf.translated(Vector3.UP * (height + 0.16)), bowl, IRON, 10)
	var top := base + Vector3.UP * (height + 0.16 + 0.44 * size)
	kit.embers.cylinder(Transform3D(Basis(), top), 0.6 * size, 0.6 * size, 0.04, Color(1.0, 0.42, 0.08), 10)
	flame(kit.flames, top, 1.15 * size, 1.5 * size, base.x + base.z)
	if light:
		kit.fires.append([top + Vector3.UP * 0.9, 2.4, 17.0])


## Tocha num suporte de ferro saindo de uma parede (`out` = para fora da parede).
static func torch(kit: Kit, at: Vector3, out: Vector3, light := false) -> void:
	var tip := at + out * 0.45 + Vector3.UP * 0.35
	var dir := (tip - at).normalized()
	var x := dir.cross(Vector3.UP).normalized()
	kit.iron.cylinder(Transform3D(Basis(x, dir, x.cross(dir)), at), 0.05, 0.07, at.distance_to(tip), WOOD_DARK, 6)
	kit.embers.cylinder(Transform3D(Basis(), tip), 0.09, 0.11, 0.12, Color(1.0, 0.45, 0.1), 6)
	flame(kit.flames, tip + Vector3.UP * 0.08, 0.42, 0.62, at.x + at.z)
	if light:
		kit.fires.append([tip + out * 0.4 + Vector3.UP * 0.4, 1.8, 13.0])


## Estandarte num mastro (base no chão): haste de madeira com ponteira dourada e travessa, e o pano
## vermelho com o leão, de frente para `face`. tail = ponta em rabo de andorinha.
static func banner(kit: Kit, base: Vector3, face: Vector3, height := 7.0, width := 1.5, color := RED, tail := true) -> void:
	face = Vector3(face.x, 0.0, face.z).normalized()
	var right := Vector3.UP.cross(face).normalized()
	kit.stone.posts().cylinder(Transform3D(Basis(), base), 0.09, 0.07, height, WOOD_DARK, 6)
	kit.stone.posts().box(Transform3D(Basis(), base + Vector3.UP * (height + 0.12)), Vector3(0.2, 0.26, 0.2), GOLD)
	var bar := base + Vector3.UP * (height - 0.35)
	kit.stone.posts().box(Transform3D(Basis(right, Vector3.UP, face), bar), Vector3(width + 0.3, 0.08, 0.08), WOOD_DARK)
	hanging(kit.cloth, bar - Vector3.UP * 0.06 + face * 0.06, right, width, width * 2.6, color, tail)


## Pano pendurado: canto de cima no meio em `top`, `right` = sentido da largura. A altura segue a
## proporção do emblema do shader (2,6 x a largura deixa o leão quadrado).
static func hanging(cloth: MeshBuilder, top: Vector3, right: Vector3, width: float, length: float, color := RED, tail := true,
		trim := GOLD) -> void:
	var normal := right.cross(Vector3.UP).normalized()
	var rows := 5
	var body := length * (0.86 if tail else 1.0)
	for r in rows:
		var v0 := float(r) / rows
		var v1 := float(r + 1) / rows
		var a := top - right * width * 0.5 - Vector3.UP * body * v0
		var b := top + right * width * 0.5 - Vector3.UP * body * v0
		var c := top + right * width * 0.5 - Vector3.UP * body * v1
		var d := top - right * width * 0.5 - Vector3.UP * body * v1
		var k := body / length
		cloth.quad(a, b, c, d, color, normal, Vector2(0, v0 * k), Vector2(1, v0 * k), Vector2(1, v1 * k), Vector2(0, v1 * k))
	# Barra dourada no alto e a ponta (rabo de andorinha)
	var lift := normal * 0.012
	var t0 := top - right * width * 0.5 + lift
	var t1 := top + right * width * 0.5 + lift
	cloth.quad(t0, t1, t1 - Vector3.UP * 0.16, t0 - Vector3.UP * 0.16, trim, normal,
		Vector2(0, 0), Vector2(1, 0), Vector2(1, 0.01), Vector2(0, 0.01))
	if tail:
		var y0 := top - Vector3.UP * body
		var l := y0 - right * width * 0.5
		var m := y0
		var rr := y0 + right * width * 0.5
		var drop := Vector3.UP * (length - body)
		cloth.tri(l, m, l - drop, color, normal, Vector2(0, 0.86), Vector2(0.5, 0.86), Vector2(0, 1.0))
		cloth.tri(m, rr, rr - drop, color, normal, Vector2(0.5, 0.86), Vector2(1, 0.86), Vector2(1, 1.0))


## Escudo com o leão (placa em gota, de frente para `face`), centrado em `center`.
static func shield(kit: Kit, center: Vector3, face: Vector3, up: Vector3, size := 1.0, color := RED) -> void:
	face = face.normalized()
	var right := up.cross(face).normalized()
	var w := 0.5 * size
	var pts := [Vector2(-w, 0.6 * size), Vector2(w, 0.6 * size), Vector2(w, -0.05 * size), Vector2(0.0, -0.72 * size),
		Vector2(-w, -0.05 * size)]
	var p3 := func(q: Vector2, depth: float) -> Vector3:
		return center + right * q.x + up * q.y + face * depth
	# Aro de ferro (um pouco maior, atrás) e o campo com o emblema
	for k in range(1, pts.size() - 1):
		kit.iron.tri(p3.call(pts[0] * 1.12, 0.0), p3.call(pts[k] * 1.12, 0.0), p3.call(pts[k + 1] * 1.12, 0.0), GOLD.darkened(0.25), face)
	var uv := func(q: Vector2) -> Vector2:
		# O emblema (emblem_rect do shader) cobre o escudo de -w..w e de 0,6 a -0,6
		var e := Vector2((q.x + w) / (2.0 * w), (0.6 * size - q.y) / (1.2 * size))
		return Vector2(0.08 + e.x * 0.84, 0.2 + e.y * 0.34)
	for k in range(1, pts.size() - 1):
		kit.still.tri(p3.call(pts[0], 0.04), p3.call(pts[k], 0.04), p3.call(pts[k + 1], 0.04), color, face,
			uv.call(pts[0]), uv.call(pts[k]), uv.call(pts[k + 1]))


## Ameias: dentes de `tooth` m ao longo do topo de um muro, de a até b (centros do topo), com
## espessura `thick` para o lado `out`.
static func merlons(mb: MeshBuilder, a: Vector3, b: Vector3, out: Vector3, thick: float, tooth := 1.1, height := 0.9,
		color := STONE) -> void:
	var length := a.distance_to(b)
	if length < tooth:
		return
	var n := maxi(int(length / (tooth * 2.0)), 1)
	var dir := (b - a) / length
	var flat := Vector3(dir.x, 0.0, dir.z).normalized()
	var z := (out - flat * out.dot(flat)).normalized()
	var basis := Basis(flat, Vector3.UP, flat.cross(Vector3.UP).normalized())
	for k in n:
		var c := a + dir * ((k + 0.5) * length / n) + z * thick * 0.5 + Vector3.UP * height * 0.5
		mb.box(Transform3D(basis, c), Vector3(length / n * 0.5, height, thick), color)


## Torre redonda: fuste de pedra de `base` (centro no chão; desce `sink` m abaixo dele) até `height`,
## cornija saliente com ameias e, com roof_h > 0, telhado em cone com ponteira dourada.
## Devolve o topo do fuste (onde ficam as ameias).
static func tower(kit: Kit, base: Vector3, radius: float, height: float, roof_h := 0.0, roof_color := ROOF_RED,
		sides := 14, sink := 6.0, lit := 0.5) -> Vector3:
	var xf := Transform3D(Basis(), base - Vector3.UP * sink)
	kit.stone.cylinder(xf, radius * 1.04, radius, height + sink, STONE, sides, false)
	var top := base + Vector3.UP * height
	# Cornija e parapeito
	var lip := radius * 1.16
	kit.stone.cylinder(Transform3D(Basis(), top - Vector3.UP * 0.9), radius, lip, 0.9, STONE_DARK, sides, false)
	kit.stone.cylinder(Transform3D(Basis(), top), lip, lip, 1.0, STONE, sides, true)
	for k in sides:
		if k % 2 == 0:
			var a := TAU * (k + 0.5) / sides
			var d := Vector3(cos(a), 0.0, sin(a))
			var w := TAU * lip / sides * 0.62
			kit.stone.box(Transform3D(Basis(d.cross(Vector3.UP), Vector3.UP, d), top + d * (lip - 0.22) + Vector3.UP * 1.45),
				Vector3(w, 0.9, 0.44), STONE)
	# Seteiras e janelas acesas em volta, em andares
	var floors := maxi(int(height / 7.0), 1)
	for fl in floors:
		for k in 4:
			var a := TAU * (k + 0.25 * fl) / 4.0 + 0.3
			var d := Vector3(cos(a), 0.0, sin(a))
			var y := height * (fl + 0.62) / floors
			var c := base + d * (radius * 1.03) + Vector3.UP * y
			var basis := Basis(d.cross(Vector3.UP), Vector3.UP, d)
			var on := fposmod(sin(base.x * 0.37 + base.z * 0.71 + k * 2.1 + fl * 1.3) * 43.7, 1.0) < lit
			kit.lights.box(Transform3D(basis, c), Vector3(0.5, 1.5, 0.08), Color(WINDOW, 1.0 if on else 0.0))
			kit.stone.box(Transform3D(basis, c - Vector3.UP * 0.86), Vector3(0.8, 0.14, 0.2), STONE_LIGHT)
	if roof_h > 0.0:
		var eave := lip * 1.08
		var cone := PackedVector2Array([Vector2(eave, 0.0), Vector2(eave * 0.62, roof_h * 0.42), Vector2(eave * 0.22, roof_h * 0.82),
			Vector2(0.0, roof_h)])
		kit.stone.cylinder(Transform3D(Basis(), top + Vector3.UP * 1.0), lip * 0.9, lip * 0.9, 1.4, STONE_DARK, sides, false)
		kit.stone.lathe(Transform3D(Basis(), top + Vector3.UP * 2.3), cone, roof_color, sides)
		kit.stone.posts().cylinder(Transform3D(Basis(), top + Vector3.UP * (2.3 + roof_h - 0.2)), 0.07, 0.04, 2.6, WOOD_DARK, 5)
		kit.stone.posts().box(Transform3D(Basis(), top + Vector3.UP * (2.3 + roof_h + 2.5)), Vector3(0.3, 0.3, 0.3), GOLD)
	return top


## Flâmula no alto de uma haste (bandeira triangular tremulando com o vento das outras bandeiras).
static func pennant(cloth: MeshBuilder, at: Vector3, length := 2.4, height := 0.9, color := RED) -> void:
	var along := TrackFlags.WIND.normalized()
	var side := along.cross(Vector3.UP).normalized()
	cloth.tri(at, at - Vector3.UP * height, at + along * length - Vector3.UP * height * 0.5, color, side,
		Vector2(0, 0), Vector2(0, 0), Vector2(1, 0))
