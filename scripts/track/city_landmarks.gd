class_name CityLandmarks
extends Node3D
## Marcos de uma cidade (TrackCity, chave "landmarks" do JSON gerado por tools/build_las_vegas.py),
## desenhados à parte dos prédios comuns:
## * "sphere": a Sphere — tela de LED esférica (shader vegas_sphere: olho, planeta, ondas de néon)
##   sobre uma base escura; olha para o centro do circuito;
## * "eiffel": a Torre Eiffel do Paris Las Vegas — treliça de bronze (pernas curvas, travessas em X,
##   dois andares, mirante e antena) com lâmpadas douradas que acendem à noite;
## * "wheel": a roda-gigante High Roller (FerrisWheel em escala real, de frente para o plano mapeado);
## * "fountain": os jatos das fontes do Bellagio no lago (shader vegas_fountain, coreografia).
## Coordenadas dos dados: x leste, y norte (TrackCity.to_world).

## Tipos de prédio que viram marco (o TrackCity não desenha a caixa deles).
const KINDS := ["sphere", "eiffel"]
## Prédios do mapa que, pelo nome, dão lugar a um marco montado em código (VegasIcons): o campanário,
## o Arco do Triunfo, o balão do Paris, o templo romano e a torre-guitarra.
const NAMED := {"The Campanile": "campanile", "Arc de Triomphe": "hide", "Paris Balloon": "balloon", "Spanish Steps": "hide",
	"Hard Rock Las Vegas Guitar Tower": "guitar"}
## Marcos que ficam num lote de preenchimento colado na pista (o do mapa fica escondido atrás de
## outros prédios): [marco, ponto (x leste, y norte), raio de busca]. O prédio inventado mais perto
## do ponto sai e o marco entra no lugar dele.
const CLAIMS := [["temple", Vector2(-603.9, -155.0), 14.0], ["arc", Vector2(-540.0, -540.0), 12.0]]
const VegasIcons := preload("res://scripts/track/vegas_icons.gd")
const VegasSky := preload("res://scripts/track/vegas_sky.gd")
## Passarelas de pedestres sobre a Strip (s em m; cada uma procura um ponto livre ali por perto).
const BRIDGES := [3990.0, 4395.0, 4790.0]
## Marcos do horizonte, fora do mapa (x leste, y norte, m): na direção real, mais perto do que de verdade.
const NEEDLE_AT := Vector2(424.0, 1698.0)
const NEEDLE_HEIGHT := 350.0
const PYRAMID_AT := Vector2(-611.0, -1587.0)
const PYRAMID_SIZE := Vector2(190.0, 118.0)
const GUITAR_HEIGHT := 170.0
const BRONZE := Color(0.52, 0.36, 0.24)
const BRONZE_DARK := Color(0.36, 0.25, 0.17)
const GOLD := Color(1.0, 0.78, 0.35)

static var _night_mats: Array[ShaderMaterial] = []


static func build(track: RaceTrack, city: TrackCity, parent: Node3D) -> void:
	var list: Array = city.data.get("landmarks", [])
	if list.is_empty():
		return
	var root := CityLandmarks.new()
	root.name = "Landmarks"
	parent.add_child(root)
	_night_mats.clear()
	var center := Vector3.ZERO
	var n := 0
	var s := 0.0
	while s < track.path.length:
		center += track.path.position_at(s)
		n += 1
		s += 50.0
	center /= maxi(n, 1)
	for l: Dictionary in list:
		match str(l.get("kind", "")):
			"sphere":
				root._sphere(l, center)
			"eiffel":
				root._eiffel(l)
			"wheel":
				root._wheel(l, track)
			"fountain":
				root._fountain(l)
	if city.modern():
		root._icons(track, city)
		root._bridges(track, city)
		VegasSky.build(track, city, root)


## Marca nos dados da cidade os prédios que viram marco (chave "icon"): os do mapa pelo nome e os
## lotes de preenchimento reservados (CLAIMS). Chamado antes de os prédios serem desenhados.
static func prepare(city: TrackCity) -> void:
	if not city.modern() or city.data.has("icons_ready"):
		return
	city.data["icons_ready"] = true
	var best := {}
	for b: Dictionary in city.data["buildings"]:
		var kind: String = NAMED.get(str(b.get("n", "")), "")
		if kind != "":
			b["icon"] = kind
		if int(b.get("f", 0)) == 0:
			continue
		var p: Array = b["p"]
		var c := Vector2.ZERO
		for i in range(0, p.size(), 2):
			c += Vector2(p[i], p[i + 1])
		c /= p.size() / 2.0
		for claim: Array in CLAIMS:
			var dist := c.distance_to(claim[1])
			if dist < float(claim[2]) and (not best.has(claim[0]) or dist < float(best[claim[0]][0])):
				best[claim[0]] = [dist, b]
	for kind: String in best:
		(best[kind][1] as Dictionary)["icon"] = kind


## O TrackCity não desenha a caixa deste prédio e o CityNeon não põe letreiro nele (vira marco).
static func replaces(b: Dictionary) -> bool:
	return str(b.get("lm", "")) in KINDS or b.has("icon")


## Noite (0..1): telas e jatos mais fortes.
static func set_night(amount: float) -> void:
	for m in _night_mats:
		if is_instance_valid(m):
			m.set_shader_parameter("night", amount)


# ---------------------------------------------------------------------------
# Marcos montados em código (VegasIcons)
# ---------------------------------------------------------------------------
func _icons(track: RaceTrack, city: TrackCity) -> void:
	prepare(city)
	var made := {}
	for b: Dictionary in city.data["buildings"]:
		var kind := str(b.get("icon", ""))
		if kind == "" or kind == "hide" or made.has(kind):
			continue
		made[kind] = true
		var p: Array = b["p"]
		var poly := PackedVector2Array()
		for i in range(0, p.size(), 2):
			poly.append(Vector2(p[i], p[i + 1]))
		var c := TrackCity._centroid(poly)
		var base := TrackCity.to_world(c.x, c.y, 0.0)
		base.y = city.height_at(base.x, base.z)
		# De frente para o ponto mais perto da pista
		var front := track.path.position_at(track.path.project(base).x) - base
		front.y = 0.0
		front = front.normalized()
		var xf := Transform3D(Basis(Vector3.UP.cross(front).normalized(), Vector3.UP, front), base)
		# Tamanho do lote: ao longo da pista (x local) e na direção dela (z local)
		var lot := Vector2.ZERO
		for v in poly:
			var rel := TrackCity.to_world(v.x, v.y, 0.0) - Vector3(base.x, 0.0, base.z)
			lot.x = maxf(lot.x, absf(rel.dot(xf.basis.x)) * 2.0)
			lot.y = maxf(lot.y, absf(rel.dot(front)) * 2.0)
		var top := float(b["t"])
		match kind:
			"campanile":
				VegasIcons.campanile(self, xf, maxf(top, 90.0))
			"arc":
				VegasIcons.arc(self, xf, 24.0)
			"balloon":
				VegasIcons.balloon(self, xf, maxf(top, 44.0))
			"temple":
				VegasIcons.temple(self, xf, lot.x, lot.y, 19.0)
			"guitar":
				# A planta é um retângulo: a guitarra fica de pé no lado comprido dela
				var long := Vector2.RIGHT
				var best := 0.0
				for i in poly.size():
					var e := poly[(i + 1) % poly.size()] - poly[i]
					if e.length() > best:
						best = e.length()
						long = e.normalized()
				var x_axis := Vector3(long.x, 0.0, -long.y)
				var gxf := Transform3D(Basis(x_axis, Vector3.UP, x_axis.cross(Vector3.UP)), base)
				var guitar: Node3D = VegasIcons.guitar(self, gxf, minf(best * 0.85, GUITAR_HEIGHT * 0.45), 22.0, GUITAR_HEIGHT)
				_guitar_beams(guitar, gxf)
	# No horizonte: a torre-agulha ao norte e a pirâmide com o feixe de luz ao sul
	var center := Vector3.ZERO
	var count := 0
	for i in range(0, track.path.size(), 20):
		center += track.path.points[i]
		count += 1
	center /= maxf(count, 1.0)
	var needle_at := TrackCity.to_world(NEEDLE_AT.x, NEEDLE_AT.y, -1.0)
	VegasIcons.needle(self, Transform3D(Basis(), needle_at), NEEDLE_HEIGHT)
	var pyr_at := TrackCity.to_world(PYRAMID_AT.x, PYRAMID_AT.y, -1.0)
	var pyr_front := center - pyr_at
	pyr_front.y = 0.0
	pyr_front = pyr_front.normalized()
	VegasIcons.pyramid(self, Transform3D(Basis(Vector3.UP.cross(pyr_front).normalized(), Vector3.UP, pyr_front), pyr_at), PYRAMID_SIZE.x, PYRAMID_SIZE.y)
	_sky_beam(self, "PyramidBeam", pyr_at + Vector3.UP * (PYRAMID_SIZE.y - 2.0), Vector3.UP, 2600.0, 3.0, 14.0, Color(0.85, 0.92, 1.0), 1.1)


## Passarelas com faixa de LED sobre a pista (sem colisão: o carro passa por baixo). Cada uma fica
## no ponto mais perto do pedido em que as duas torres e as escadas não encostam em prédio nenhum.
func _bridges(track: RaceTrack, city: TrackCity) -> void:
	var p := track.path
	var polys: Array = []
	for b: Dictionary in city.data["buildings"]:
		var pts: Array = b["p"]
		var poly := PackedVector2Array()
		for i in range(0, pts.size(), 2):
			poly.append(Vector2(pts[i], pts[i + 1]))
		var rect := Rect2(poly[0], Vector2.ZERO)
		for v in poly:
			rect = rect.expand(v)
		if absf(p.project(TrackCity.to_world(rect.get_center().x, rect.get_center().y, 0.0)).y) < 90.0 + rect.size.length() * 0.5:
			polys.append([rect.grow(6.0), poly])
	var built := 0
	for s0: float in BRIDGES:
		for shift: float in [0.0, 12.0, -12.0, 24.0, -24.0, 36.0, -36.0, 48.0, -48.0, 60.0, -60.0]:
			var s := s0 + shift
			var i := p.index_at(s)
			var left := track.structure_extent(i, 1) + VegasIcons.BRIDGE_TOWER + 1.2
			var right := track.structure_extent(i, -1) + VegasIcons.BRIDGE_TOWER + 1.2
			var f := p.frame_at(s)
			var free := left < 30.0 and right < 30.0
			for side: float in [1.0, -1.0]:
				for along: float in [-16.0, -8.0, 0.0, 8.0, 16.0]:
					var q3 := f.origin + f.basis.x * side * (left if side > 0.0 else right) + f.basis.z * along
					var q := Vector2(q3.x, -q3.z)
					for item: Array in polys:
						if (item[0] as Rect2).has_point(q) and (Geometry2D.is_point_in_polygon(q, item[1]) or CityProps._near_poly(q, item[1], 4.0)):
							free = false
							break
			if not free:
				continue
			var fwd := Vector3(f.basis.z.x, 0.0, f.basis.z.z).normalized()
			var xf := Transform3D(Basis(Vector3.UP.cross(fwd).normalized(), Vector3.UP, fwd), f.origin)
			var mi: MeshInstance3D = VegasIcons.bridge(self, xf, left, right, built)
			mi.set_meta("s", s)
			built += 1
			break
	set_meta("bridges", built)


## Feixe de luz (searchlight.gdshader) saindo de `at` na direção `dir`; só à noite.
func _sky_beam(parent: Node3D, node_name: String, at: Vector3, dir: Vector3, length: float, r0: float, r1: float, color: Color, strength: float) -> MeshInstance3D:
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/track/searchlight.gdshader")
	mat.set_shader_parameter("beam_length", length)
	mat.set_shader_parameter("beam_color", color)
	mat.set_shader_parameter("day_strength", 0.0)
	mat.set_shader_parameter("night_strength", strength)
	var beam := MeshInstance3D.new()
	beam.name = node_name
	beam.mesh = SkyBeams.beam_mesh(length, r0, r1, 20)
	beam.material_override = mat
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	beam.custom_aabb = AABB(Vector3(-r1 * 2.0, 0.0, -r1 * 2.0), Vector3(r1 * 4.0, length, r1 * 4.0))
	parent.add_child(beam)
	var y := dir.normalized()
	var x := y.cross(Vector3.FORWARD if absf(y.z) < 0.9 else Vector3.RIGHT).normalized()
	beam.global_transform = Transform3D(Basis(x, y, x.cross(y)), at)
	return beam


## Seis feixes coloridos saindo da mão da guitarra para o céu (as cordas continuam em luz).
func _guitar_beams(guitar: Node3D, xf: Transform3D) -> void:
	var gap := float(guitar.get_meta("string_gap", 2.0))
	var colors := [Color(1.0, 0.3, 0.75), Color(0.35, 0.8, 1.0), Color(1.0, 0.8, 0.35), Color(0.5, 1.0, 0.55), Color(1.0, 0.5, 0.25), Color(0.7, 0.5, 1.0)]
	for k in 6:
		var at := xf * Vector3((k - 2.5) * gap, GUITAR_HEIGHT - 1.0, 0.0)
		_sky_beam(self, "GuitarBeam%d" % k, at, xf.basis * Vector3((k - 2.5) * 0.012, 1.0, 0.0), 1400.0, 0.5, 5.0, colors[k], 0.75)


# ---------------------------------------------------------------------------
# Sphere
# ---------------------------------------------------------------------------
func _sphere(l: Dictionary, look_at_pt: Vector3) -> void:
	var h := float(l["h"])
	var radius := clampf(float(l["r"]) * 0.92, 55.0, 80.0)
	var ground := float(l["z"])
	var c := TrackCity.to_world(float(l["x"]), float(l["y"]), ground + h - radius)
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = 96
	mesh.rings = 48
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/track/vegas_sphere.gdshader")
	var to_track := look_at_pt - c
	to_track.y = 0.0
	mat.set_shader_parameter("look_dir", (to_track.normalized() + Vector3(0, 0.12, 0)).normalized())
	_night_mats.append(mat)
	var mi := MeshInstance3D.new()
	mi.name = "Sphere"
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = c
	add_child(mi)
	# Base escura onde a esfera encosta no chão
	var base_r := sqrt(maxf(radius * radius - (h - radius) * (h - radius), 1.0))
	var plinth := CylinderMesh.new()
	plinth.top_radius = base_r * 0.92
	plinth.bottom_radius = base_r * 1.05
	plinth.height = 6.0
	var pmat := StandardMaterial3D.new()
	pmat.albedo_color = Color(0.12, 0.12, 0.14)
	# Toon e sem reflexo, como o resto do cenário
	pmat.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
	pmat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	plinth.material = pmat
	var pi := MeshInstance3D.new()
	pi.name = "SphereBase"
	pi.mesh = plinth
	pi.position = TrackCity.to_world(float(l["x"]), float(l["y"]), ground + 3.0)
	add_child(pi)


# ---------------------------------------------------------------------------
# Torre Eiffel (réplica do Paris Las Vegas)
# ---------------------------------------------------------------------------
func _eiffel(l: Dictionary) -> void:
	var height := float(l["h"])
	var base := TrackCity.to_world(float(l["x"]), float(l["y"]), float(l["z"]))
	var mb := MeshBuilder.new()
	var bulbs := MeshBuilder.new()
	var levels := 26
	var corners := [Vector2(1, 1), Vector2(-1, 1), Vector2(-1, -1), Vector2(1, -1)]
	var prev: Array[Vector3] = []
	for k in levels + 1:
		var t := float(k) / levels
		var y := t * height * 0.9
		var w := _eiffel_half(t, height)
		var ring: Array[Vector3] = []
		for c: Vector2 in corners:
			ring.append(base + Vector3(c.x * w, y, c.y * w))
		if not prev.is_empty():
			var thick := lerpf(2.2, 0.6, t)
			for i in 4:
				_beam(mb, prev[i], ring[i], thick, BRONZE)
				var j := (i + 1) % 4
				# Travessas em X nas faces (menos no alto, onde a torre já é fina)
				if t < 0.85:
					_beam(mb, prev[i], ring[j], thick * 0.35, BRONZE_DARK)
					_beam(mb, prev[j], ring[i], thick * 0.35, BRONZE_DARK)
				_beam(mb, ring[i], ring[j], thick * 0.4, BRONZE_DARK)
				# Lâmpadas ao longo das pernas (cintilam à noite, cada uma no seu ritmo)
				for q in 3:
					bulbs.box(Transform3D(Basis(), prev[i].lerp(ring[i], q / 3.0) + c_out(i) * thick * 0.5), Vector3.ONE * thick * 0.5,
						VegasIcons.lit(Color(1.0, 0.86, 0.5), 0.05 + 0.9 * fposmod(k * 0.37 + i * 0.21 + q * 0.13, 1.0)))
		prev = ring
	# Andares e mirante
	for f: Array in [[0.19, 3.0], [0.38, 2.4], [0.86, 1.6]]:
		var t: float = f[0]
		var w := _eiffel_half(t, height) * 1.12
		var y := t * height * 0.9
		mb.box(Transform3D(Basis(), base + Vector3(0, y, 0)), Vector3(w * 2.0, float(f[1]), w * 2.0), BRONZE_DARK)
		# Fileira de lâmpadas na borda de cada andar
		var per := maxi(int(w * 2.0 / 3.0), 2)
		for e in 4:
			var ca: Vector2 = corners[e]
			var cb: Vector2 = corners[(e + 1) % 4]
			for q in per:
				var cq := ca.lerp(cb, float(q) / per) * w
				bulbs.box(Transform3D(Basis(), base + Vector3(cq.x, y + float(f[1]) * 0.5 + 0.4, cq.y)), Vector3(0.9, 0.9, 0.9),
					VegasIcons.lit(Color(1.0, 0.9, 0.6), 0.05 + 0.9 * fposmod(q * 0.41 + e * 0.17 + t, 1.0)))
	# Arcos na base (entre as pernas)
	var w0 := _eiffel_half(0.0, height)
	for i in 4:
		var a: Vector2 = corners[i]
		var b: Vector2 = corners[(i + 1) % 4]
		var last := Vector3.ZERO
		for k in 9:
			var u := float(k) / 8.0
			var p := a.lerp(b, u) * w0 * 0.82
			var y := sin(u * PI) * height * 0.14 + height * 0.02
			var q := base + Vector3(p.x, y, p.y)
			if k > 0:
				_beam(mb, last, q, 1.3, BRONZE)
			last = q
	# Antena
	var top := base + Vector3(0, height * 0.9, 0)
	_beam(mb, top, base + Vector3(0, height, 0), 0.8, BRONZE_DARK)
	bulbs.box(Transform3D(Basis(), base + Vector3(0, height, 0)), Vector3(1.6, 1.6, 1.6), VegasIcons.lit(Color(1.0, 0.2, 0.15)))
	var mi := MeshInstance3D.new()
	mi.name = "EiffelTower"
	# (à noite a treliça inteira fica dourada pelos refletores, como a de verdade)
	mi.mesh = mb.commit(null, VegasIcons.material("eiffel", {"flood": Color(1.0, 0.72, 0.3), "flood_energy": 1.5, "flood_height": height * 1.6,
		"base_y": base.y}))
	add_child(mi)
	var lights := MeshInstance3D.new()
	lights.name = "EiffelLights"
	lights.mesh = bulbs.commit(null, VegasIcons.material("eiffel_bulbs", {"sparkle": 1.0, "glow_day": 0.7, "glow_night": 4.0}))
	lights.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(lights)
	# Farol no topo: dois feixes girando devagar
	var beacon := VegasMotion.new()
	beacon.name = "EiffelBeacon"
	beacon.spin = 0.35
	add_child(beacon)
	beacon.global_position = base + Vector3(0, height * 0.9, 0)
	for sx: float in [-1.0, 1.0]:
		_sky_beam(beacon, "Beam%d" % (0 if sx < 0.0 else 1), beacon.global_position, Vector3(sx, 0.16, 0.0), 900.0, 0.6, 16.0, Color(1.0, 0.92, 0.75), 0.6)


## Meia-largura da torre na altura relativa t (curva das pernas: larga embaixo, fina em cima).
static func _eiffel_half(t: float, height: float) -> float:
	return height * (0.19 * pow(1.0 - t, 2.4) + 0.012)


## Para fora da torre na quina i (x, z = ±1).
static func c_out(i: int) -> Vector3:
	return [Vector3(1, 0, 1), Vector3(-1, 0, 1), Vector3(-1, 0, -1), Vector3(1, 0, -1)][i]


static func _beam(mb: MeshBuilder, a: Vector3, b: Vector3, thick: float, color: Color) -> void:
	var d := b - a
	var length := d.length()
	if length < 0.01:
		return
	var y := d / length
	var x := y.cross(Vector3.UP if absf(y.y) < 0.95 else Vector3.RIGHT).normalized()
	var z := x.cross(y).normalized()
	mb.box(Transform3D(Basis(x, y, z), (a + b) * 0.5), Vector3(thick, length, thick), color)


# ---------------------------------------------------------------------------
# High Roller
# ---------------------------------------------------------------------------
func _wheel(l: Dictionary, track: RaceTrack) -> void:
	var wheel := FerrisWheel.create(float(l["d"]))
	wheel.name = "HighRoller"
	# Plano da roda na direção mapeada (dx, dy): o eixo local Z da roda; o eixo de giro em X
	var plane := Vector3(float(l["dx"]), 0.0, -float(l["dy"])).normalized()
	var axis := plane.cross(Vector3.UP).normalized()
	var c := TrackCity.to_world(float(l["x"]), float(l["y"]), float(l["z"]) - 0.2)
	wheel.transform = Transform3D(Basis(axis, Vector3.UP, plane), c)
	wheel.speed = 0.012  # uma volta a cada ~9 min, como a de verdade (30 min) mas visível
	add_child(wheel)
	# Aro de LED (o de verdade troca de cor a noite toda): gomos acesos nos dois aros, a luz correndo
	# e a cor girando devagar
	var led := MeshBuilder.new()
	var r := float(l["d"]) * 0.5
	var segs := 96
	for sx: float in [-2.4, 2.4]:
		for k in segs:
			var a0 := TAU * k / segs
			var a1 := TAU * (k + 0.82) / segs
			var p0 := Vector3(sx, sin(a0) * r, cos(a0) * r)
			var p1 := Vector3(sx, sin(a1) * r, cos(a1) * r)
			var dir := (p1 - p0).normalized()
			var x := dir.cross(Vector3.RIGHT).normalized()
			led.box(Transform3D(Basis(x, dir, x.cross(dir)), (p0 + p1) * 0.5), Vector3(1.1, p0.distance_to(p1), 1.1),
				VegasIcons.lit(Color(0.3, 0.6, 1.0), 0.02 + 0.24 * (k % 4)))
	var ring := MeshInstance3D.new()
	ring.name = "LedRing"
	ring.mesh = led.commit(null, VegasIcons.material("wheel_led", {"hue_cycle": 0.05, "chase_speed": 0.8, "glow_day": 0.8, "glow_night": 3.2}))
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var turning := wheel.get_node_or_null("Wheel")
	if turning:
		turning.add_child(ring)
	var poly := PackedVector2Array()
	for d in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		var q: Vector3 = c + axis * d.x * 18.0 + plane * d.y * float(l["d"]) * 0.42
		poly.append(Vector2(q.x, q.z))
	track.footprints.append(poly)


# ---------------------------------------------------------------------------
# Fontes do Bellagio
# ---------------------------------------------------------------------------
func _fountain(l: Dictionary) -> void:
	var p: Array = l["p"]
	var poly := PackedVector2Array()
	for i in range(0, p.size(), 2):
		poly.append(Vector2(p[i], p[i + 1]))
	var center := TrackCity._centroid(poly)
	# Fileira de jatos: a borda do lago que dá para a Strip (leste), 22 m para dentro
	var pts: Array[Vector2] = []
	var east := -INF
	for v in poly:
		east = maxf(east, v.x)
	for i in poly.size():
		var a := poly[i]
		var b := poly[(i + 1) % poly.size()]
		var steps := maxi(int(a.distance_to(b) / 7.0), 1)
		for k in steps:
			var q := a.lerp(b, float(k) / steps)
			if q.x < east - 140.0:
				continue
			var inner := q + (center - q).normalized() * 22.0
			if Geometry2D.is_point_in_polygon(inner, poly):
				pts.append(inner)
	if pts.is_empty():
		return
	pts.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.y < b.y)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	var jet := CylinderMesh.new()
	jet.top_radius = 0.35
	jet.bottom_radius = 0.9
	jet.height = 1.0
	jet.radial_segments = 8
	jet.rings = 6
	# Base em y = 0 (o shader estica para cima)
	var arrays := jet.get_mesh_arrays()
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	for i in verts.size():
		verts[i].y += 0.5
	arrays[Mesh.ARRAY_VERTEX] = verts
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mm.mesh = mesh
	mm.instance_count = pts.size()
	var z := float(l["z"])
	for i in pts.size():
		mm.set_instance_transform(i, Transform3D(Basis(), TrackCity.to_world(pts[i].x, pts[i].y, z)))
		mm.set_instance_custom_data(i, Color(float(i) / maxf(pts.size() - 1, 1.0), 0, 0, 0))
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/track/vegas_fountain.gdshader")
	_night_mats.append(mat)
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "BellagioFountains"
	mmi.multimesh = mm
	mmi.material_override = mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.custom_aabb = AABB(Vector3(-2000, -10, -2000), Vector3(4000, 200, 4000))
	add_child(mmi)
