extends RefCounted
## Aparência do piloto escolhida na tela "Piloto" (CarPartCatalog.LOOK_SLOTS): os desenhos do
## capacete e do macacão (máscaras em assets/driver/designs/, feitas por
## tools/generate_driver_skin.py), o formato do capacete (enfeites montados aqui em código e presos
## ao osso da cabeça: orelhas de gatinho, chifres, crista de gladiador…) e o piloto em pé (pódio e
## tela do piloto), que é o modelo assets/driver/<piloto>.glb com uma pose montada osso a osso.
##
## Sem class_name: quem usa carrega com preload.

const MODELS := {
	"racer_guy": "res://assets/driver/racer_guy.glb",
	"racer_girl": "res://assets/driver/racer_girl.glb",
}
const DESIGN_DIR := "res://assets/driver/designs/"
## Materiais do CarLivery usados nos enfeites.
const MAIN := "HelmetOrnament"
const ACCENT := "HelmetOrnament2"
const BONE := "HelmetOrnamentBone"

static var _textures := {}


## Máscara do desenho ("helmet" ou "suit"); null no desenho padrão.
static func design_texture(kind: String, variant: String) -> Texture2D:
	if variant == "" or variant == "standard":
		return null
	var path := "%s%s_%s.png" % [DESIGN_DIR, kind, variant]
	if _textures.has(path):
		return _textures[path]
	var tex: Texture2D = null
	if ResourceLoader.exists(path):
		tex = load(path) as Texture2D
	elif not OS.has_feature("template"):
		# Rodando da pasta do projeto com o PNG ainda não importado pelo editor
		var file := ProjectSettings.globalize_path(path)
		if FileAccess.file_exists(file):
			var img := Image.load_from_file(file)
			if img:
				img.generate_mipmaps()
				tex = ImageTexture.create_from_image(img)
	if tex:
		_textures[path] = tex
	return tex


# ---------------------------------------------------------------------------
# Formato do capacete
# ---------------------------------------------------------------------------
## Põe (ou tira) no piloto o enfeite do formato de capacete da configuração. `driver` é o modelo
## do piloto (sentado, a peça "driver" do carro, ou em pé); `layers` são as camadas de render dos
## enfeites (no carro, a da cabeça: some na câmera do piloto junto com o capacete).
static func apply(driver: Node, config: CarConfig, materials: Dictionary, layers: int) -> void:
	if driver == null or config == null:
		return
	var skeletons := driver.find_children("*", "Skeleton3D", true, false)
	if skeletons.is_empty():
		return
	var skel := skeletons[0] as Skeleton3D
	var old := skel.get_node_or_null("HelmetShape")
	if old:
		skel.remove_child(old)
		old.queue_free()
	var shape := config.get_part("helmet_shape")
	if shape == "standard":
		return
	var head := skel.find_bone("Head")
	# (o casco: "DriverHelmet" no piloto em pé, "DriverHelmet_001" no sentado; não a viseira nem os
	# enfeites do modelo)
	var mi: MeshInstance3D = null
	for n in driver.find_children("DriverHelmet*", "MeshInstance3D", true, false):
		if n.name == "DriverHelmet" or str(n.name).begins_with("DriverHelmet_"):
			mi = n
			break
	if head < 0 or mi == null:
		return
	var box := mi.get_aabb()
	var rel := _up_to(skel, driver).affine_inverse() * _up_to(mi, driver)
	var center := rel * box.get_center()
	var radius := box.size.x * 0.5
	var head_rest := skel.get_bone_global_rest(head)
	var up := head_rest.basis.y.normalized()
	if up.y < 0.3:
		up = Vector3.UP
	# O centro da calota: do topo do capacete, um raio para baixo
	var origin := center + up * (box.size.y * 0.5 - radius)
	var fwd := (Vector3.BACK - up * up.z).normalized()
	var frame := Transform3D(Basis(up.cross(fwd), up, fwd), origin)
	var att := BoneAttachment3D.new()
	att.name = "HelmetShape"
	skel.add_child(att)
	att.bone_name = "Head"
	var node := ornament(shape, radius, materials)
	att.add_child(node)
	node.transform = head_rest.affine_inverse() * frame
	for vi in node.find_children("*", "VisualInstance3D", true, false):
		(vi as VisualInstance3D).layers = layers


static func _up_to(node: Node, root: Node) -> Transform3D:
	var t := Transform3D.IDENTITY
	var n := node
	while n != null and n != root:
		if n is Node3D:
			t = (n as Node3D).transform * t
		n = n.get_parent()
	return t


## O enfeite de um formato de capacete, no espaço da calota: origem no centro dela, +Y para cima,
## +Z para a frente do piloto, +X para a esquerda dele; `r` é o raio do capacete.
static func ornament(shape: String, r: float, materials: Dictionary) -> Node3D:
	var root := Node3D.new()
	root.name = "Ornament"
	var main: Material = materials.get(MAIN)
	var accent: Material = materials.get(ACCENT)
	var bone: Material = materials.get(BONE)
	match shape:
		"cat_ears":
			for s: float in [-1.0, 1.0]:
				var lean := Basis(Vector3.BACK, deg_to_rad(-22.0 * s))
				var at := Vector3(s * 0.56 * r, 0.66 * r, 0.02 * r)
				_cone(root, main, at, lean * Vector3.UP, 0.42 * r, 0.82 * r, Vector3(1, 1, 0.55))
				_cone(root, accent, at + Vector3(0, 0.04 * r, 0.1 * r), lean * Vector3.UP, 0.27 * r, 0.56 * r, Vector3(1, 1, 0.5))
		"bunny_ears":
			for s: float in [-1.0, 1.0]:
				var lean := Basis(Vector3.BACK, deg_to_rad(-9.0 * s)) * Basis(Vector3.RIGHT, deg_to_rad(-8.0))
				var at := Vector3(s * 0.34 * r, 0.8 * r, -0.05 * r) + lean * Vector3(0, 0.82 * r, 0)
				_blob(root, main, at, lean, Vector3(0.22, 0.9, 0.11) * r)
				_blob(root, accent, at + lean * Vector3(0, 0, 0.07 * r), lean, Vector3(0.12, 0.68, 0.07) * r)
		"horns":
			for s: float in [-1.0, 1.0]:
				_horn(root, accent, [Vector3(s * 0.6, 0.5, 0.22) * r, Vector3(s * 0.95, 0.78, 0.26) * r,
					Vector3(s * 1.04, 1.14, 0.22) * r, Vector3(s * 0.86, 1.5, 0.14) * r], [0.21 * r, 0.17 * r, 0.11 * r, 0.012 * r])
		"viking":
			for s: float in [-1.0, 1.0]:
				_horn(root, bone, [Vector3(s * 0.86, 0.22, 0.0) * r, Vector3(s * 1.32, 0.36, 0.0) * r,
					Vector3(s * 1.62, 0.76, 0.04) * r, Vector3(s * 1.6, 1.3, 0.1) * r], [0.23 * r, 0.21 * r, 0.14 * r, 0.012 * r])
				_cone(root, main, Vector3(s * 0.84, 0.21, 0.0) * r, Vector3(s, 0.3, 0).normalized(), 0.3 * r, 0.2 * r, Vector3.ONE, 0.26 * r)
		"gladiator":
			# Crista: um leque de plumas da testa até a nuca, sobre um friso na cor do capacete
			_crest(root, accent, r * 1.02, r * 1.52, 0.085 * r, -48.0, 118.0)
			_crest(root, main, r * 0.98, r * 1.1, 0.13 * r, -52.0, 122.0)
		"mohawk":
			for k in 6:
				var ang := deg_to_rad(lerpf(-38.0, 104.0, k / 5.0))
				var dir := Vector3(0, cos(ang), -sin(ang))
				_cone(root, accent, dir * r * 0.96, dir, 0.15 * r, (0.62 - 0.05 * absf(k - 2.0)) * r, Vector3(0.55, 1, 1))
		"unicorn":
			var dir := Vector3(0, cos(deg_to_rad(42.0)), sin(deg_to_rad(42.0)))
			_cone(root, bone, dir * r * 0.94, dir, 0.17 * r, 1.45 * r)
			for k in 4:
				_ring(root, accent, dir * r * (1.05 + 0.3 * k), dir, (0.17 - 0.035 * k) * r, 0.022 * r)
		"halo":
			var ring := TorusMesh.new()
			ring.inner_radius = 0.5 * r
			ring.outer_radius = 0.64 * r
			ring.rings = 24
			ring.ring_segments = 8
			_add(root, ring, accent, Transform3D(Basis(Vector3.RIGHT, deg_to_rad(-8.0)), Vector3(0, 1.5 * r, 0)))
		"crown":
			var band := CylinderMesh.new()
			band.top_radius = 0.66 * r
			band.bottom_radius = 0.6 * r
			band.height = 0.24 * r
			band.radial_segments = 16
			band.cap_top = false
			band.cap_bottom = false
			_add(root, band, accent, Transform3D(Basis.IDENTITY, Vector3(0, 0.82 * r, 0)))
			for k in 8:
				var a := TAU * k / 8.0
				_cone(root, accent, Vector3(cos(a) * 0.63, 0.92, sin(a) * 0.63) * r, Vector3(cos(a) * 0.12, 1, sin(a) * 0.12).normalized(),
					0.13 * r, 0.46 * r)
	return root


static func _add(root: Node3D, mesh: Mesh, mat: Material, xf: Transform3D) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.transform = xf
	root.add_child(mi)
	return mi


## Cone com a base em `at` apontando para `dir`; `squash` achata a seção; `top` = raio da ponta.
static func _cone(root: Node3D, mat: Material, at: Vector3, dir: Vector3, radius: float, height: float,
		squash := Vector3.ONE, top := 0.0) -> void:
	var mesh := CylinderMesh.new()
	mesh.top_radius = top
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = 12
	mesh.rings = 1
	var basis := Basis(Quaternion(Vector3.UP, dir.normalized())) * Basis.from_scale(squash)
	_add(root, mesh, mat, Transform3D(basis, at + dir.normalized() * height * 0.5))


static func _blob(root: Node3D, mat: Material, at: Vector3, basis: Basis, size: Vector3) -> void:
	var mesh := SphereMesh.new()
	mesh.radius = 1.0
	mesh.height = 2.0
	mesh.radial_segments = 12
	mesh.rings = 6
	_add(root, mesh, mat, Transform3D(basis * Basis.from_scale(size), at))


static func _ring(root: Node3D, mat: Material, at: Vector3, dir: Vector3, radius: float, thick: float) -> void:
	var mesh := TorusMesh.new()
	mesh.inner_radius = maxf(radius - thick, 0.001)
	mesh.outer_radius = radius + thick
	mesh.rings = 12
	mesh.ring_segments = 6
	_add(root, mesh, mat, Transform3D(Basis(Quaternion(Vector3.UP, dir.normalized())), at))


## Chifre: um tubo que afina ao longo dos pontos.
static func _horn(root: Node3D, mat: Material, points: Array, radii: Array) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sides := 8
	var rings: Array = []
	var normal := Vector3.ZERO
	for i in points.size():
		var p: Vector3 = points[i]
		var tangent: Vector3 = ((points[mini(i + 1, points.size() - 1)] as Vector3) - (points[maxi(i - 1, 0)] as Vector3)).normalized()
		if i == 0:
			normal = tangent.cross(Vector3.BACK)
			if normal.length() < 0.1:
				normal = tangent.cross(Vector3.UP)
		normal = (normal - tangent * normal.dot(tangent)).normalized()
		var binormal := tangent.cross(normal)
		var ring := PackedVector3Array()
		for k in sides:
			var a := TAU * k / sides
			ring.append(p + (normal * cos(a) + binormal * sin(a)) * float(radii[i]))
		rings.append(ring)
	for i in rings.size() - 1:
		var a: PackedVector3Array = rings[i]
		var b: PackedVector3Array = rings[i + 1]
		for k in sides:
			var k2 := (k + 1) % sides
			for v: Vector3 in [a[k], b[k], b[k2], a[k], b[k2], a[k2]]:
				st.add_vertex(v)
	st.generate_normals()
	_add(root, st.commit(), mat, Transform3D.IDENTITY)


## Crista: placa em arco sobre o capacete, no plano do meio (YZ), da testa (ângulo negativo, para
## a frente) até a nuca; ângulos em graus a partir do topo.
static func _crest(root: Node3D, mat: Material, inner: float, outer: float, half: float, from_deg: float, to_deg: float) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var steps := 14
	var prev: Array = []
	for i in steps + 1:
		var ang := deg_to_rad(lerpf(from_deg, to_deg, float(i) / steps))
		var dir := Vector3(0, cos(ang), -sin(ang))
		# (a pluma é mais alta no meio e desce nas pontas)
		var edge := sin(PI * float(i) / steps)
		var top := lerpf(inner + (outer - inner) * 0.35, outer, edge)
		var cur := [dir * inner + Vector3(half, 0, 0), dir * top + Vector3(half * 0.5, 0, 0),
			dir * top - Vector3(half * 0.5, 0, 0), dir * inner - Vector3(half, 0, 0)]
		if not prev.is_empty():
			for k in 3:
				for v: Vector3 in [prev[k], cur[k], cur[k + 1], prev[k], cur[k + 1], prev[k + 1]]:
					st.add_vertex(v)
		if i == 0 or i == steps:
			for v: Vector3 in [cur[0], cur[1], cur[2], cur[0], cur[2], cur[3]]:
				st.add_vertex(v)
		prev = cur
	st.generate_normals()
	_add(root, st.commit(), mat, Transform3D.IDENTITY)


# ---------------------------------------------------------------------------
# Piloto em pé
# ---------------------------------------------------------------------------
## Poses do piloto em pé. Cada uma é um laço de animação montado em código (_pose devolve a
## postura de um instante e _solve a leva para os ossos):
##   "idle"    parado, braços soltos, o peso passando de uma perna para a outra;
##   "hips"    mãos na cintura (tela do piloto);
##   "winner"  1º do pódio: comemora bombeando o punho direito no alto e saúda o público;
##   "wave"    2º: acena com o braço direito erguido, a outra mão na cintura;
##   "yes"     3º: mãos na cintura, olha para o vencedor, concorda com a cabeça e solta um "isso!"
##             de punho fechado.
const POSES := ["idle", "hips", "winner", "wave", "yes"]
const SIDES := ["Left", "Right"]


## Piloto em pé com as cores, os desenhos e o formato de capacete da configuração.
static func figure(config: CarConfig, pose := "idle") -> Node3D:
	var variant := config.get_part("driver")
	var scene := load(MODELS.get(variant, MODELS["racer_guy"])) as PackedScene
	if scene == null:
		return null
	var node := scene.instantiate() as Node3D
	node.name = "Pilot"
	var livery := CarLivery.new()
	livery.update_from_config(config)
	livery.apply_to(node)
	# (o CarLivery guarda os materiais: fica vivo junto com o piloto)
	node.set_meta("livery", livery)
	node.set_meta("driver", variant)
	apply(node, config, livery.materials, 1)
	set_pose(node, pose)
	node.ready.connect(_play.bind(node), CONNECT_ONE_SHOT)
	return node


## Reaplica cores, desenhos e formato do capacete num piloto em pé já montado. Devolve false se o
## modelo do piloto mudou (aí é preciso montar outro com figure()).
static func refresh(node: Node3D, config: CarConfig) -> bool:
	if node == null or node.get_meta("driver", "") != config.get_part("driver"):
		return false
	var livery: CarLivery = node.get_meta("livery")
	livery.update_from_config(config)
	apply(node, config, livery.materials, 1)
	return true


## Troca a pose (uma das POSES). `gaze`: para onde o piloto costuma olhar, em radianos (+ = para
## a esquerda dele); a cabeça passeia em volta disso.
static func set_pose(node: Node3D, pose: String, gaze := 0.0) -> void:
	node.set_meta("pose", pose if POSES.has(pose) else "idle")
	node.set_meta("gaze", gaze)
	animate(node, float(node.get_meta("pose_time", 0.0)))


## Põe o piloto no instante `t` (s) do laço da pose dele.
static func animate(node: Node3D, t: float) -> void:
	var skeletons := node.find_children("*", "Skeleton3D", true, false)
	if skeletons.is_empty():
		return
	node.set_meta("pose_time", t)
	_solve(skeletons[0] as Skeleton3D, _pose(str(node.get_meta("pose", "idle")), t, float(node.get_meta("gaze", 0.0))))


## Roda o laço da pose enquanto o piloto existir (cada piloto começa num ponto diferente do laço,
## para dois lado a lado não se mexerem juntos).
static func _play(node: Node3D) -> void:
	var start := randf() * 40.0
	var tween := node.create_tween().set_loops()
	tween.tween_method(func(t: float) -> void:
		if is_instance_valid(node):
			animate(node, start + t), 0.0, 3600.0, 3600.0)
	node.set_meta("pose_tween", tween)


# --- Posturas ---------------------------------------------------------------
# Uma postura é um dicionário (espaço do modelo: +X esquerda do piloto, +Y cima, +Z frente; os
# ângulos são Vector3(inclinar para a frente, virar para a esquerda, tombar para a esquerda)):
#   "hips"                 deslocamento da bacia (m); ela ainda desce o que as pernas pedirem
#   "hips_rot" "spine" "chest"   giro da bacia e de cada trecho do tronco sobre o de baixo
#   "look"                 para onde a cabeça está virada (o pescoço divide o giro)
#   "l_foot" "r_foot"      deslocamento do pé no chão (m)
#   "l_turn" "r_turn"      ponta do pé para fora (rad);  "l_heel" "r_heel": calcanhar levantado
#   "l_arm" "r_arm"        braço: {"upper", "lower", "hand": direção de cada trecho, "palm": para
#                          onde olha a palma, "shrug": ombro levantado, "pin": osso do tronco em
#                          que o pulso fica apoiado (mão na cintura), "mix": [outro braço, peso]}

static func _smooth(x: float) -> float:
	x = clampf(x, 0.0, 1.0)
	return x * x * (3.0 - 2.0 * x)


## De 0 a 1 entre os instantes `a` e `b`.
static func _ramp(t: float, a: float, b: float) -> float:
	return _smooth((t - a) / (b - a))


## Um golpe: sai do zero em `a`, chega rápido (e pousa macio), segura até `b` e volta mais devagar.
static func _hit(t: float, a: float, b: float, rise := 0.2, fall := 0.34) -> float:
	var up := 1.0 - pow(1.0 - _smooth((t - a) / rise), 2.0)
	return up * (1.0 - _ramp(t, b, b + fall))


## O impulso antes de um golpe que começa em `a`: o corpo recolhe um instante antes de soltar.
static func _windup(t: float, a: float) -> float:
	return _ramp(t, a - 0.3, a - 0.04) * (1.0 - _ramp(t, a - 0.04, a + 0.1))


## Vai e volta entre -1 e +1 parando um tempo em cada ponta (o peso numa perna, depois na outra).
static func _lean(t: float, period: float) -> float:
	return sin(clampf(sin(TAU * t / period) * 1.7, -1.0, 1.0) * PI * 0.5)


static func _pose(pose: String, t: float, gaze: float) -> Dictionary:
	match pose:
		"hips":
			return _pose_hips(t, gaze)
		"winner":
			return _pose_winner(t, gaze)
		"wave":
			return _pose_wave(t, gaze)
		"yes":
			return _pose_yes(t, gaze)
	return _pose_idle(t, gaze)


## Corpo em pé com o peso numa perna (contraposto): `w` = +1 todo na esquerda, -1 na direita. A
## bacia vai para o lado da perna de apoio e sobe desse lado, os ombros compensam para o outro e a
## perna solta dobra o joelho; por cima, a respiração.
static func _stance(w: float, t: float) -> Dictionary:
	var breath := sin(TAU * t / 3.7)
	return {
		"hips": Vector3(w * 0.034, 0.0, 0.004 * breath),
		"hips_rot": Vector3(0.0, w * 0.05, -w * 0.065),
		"spine": Vector3(-0.012 * breath, -w * 0.02, w * 0.05),
		"chest": Vector3(-0.022 * breath, -w * 0.035, w * 0.055),
		"look": Vector3(0.0, 0.0, w * 0.03),
		"l_turn": 0.12, "r_turn": 0.12,
		"breath": breath,
	}


static func _hanging_arm(side: float, breath: float) -> Dictionary:
	return {"upper": Vector3(side * 0.13, -1.0, -0.04), "lower": Vector3(side * 0.1, -1.0, 0.22),
		"hand": Vector3(side * 0.02, -1.0, 0.3), "shrug": 0.02 * breath}


static func _hip_arm(side: float, breath: float) -> Dictionary:
	return {"upper": Vector3(side * 0.62, -0.78, -0.2), "lower": Vector3(side * -0.72, -0.45, 0.4),
		"hand": Vector3(side * -0.8, -0.3, 0.3), "shrug": 0.035 + 0.025 * breath, "pin": "Hips"}


static func _pose_idle(t: float, gaze: float) -> Dictionary:
	var w := _lean(t, 12.0)
	var spec := _stance(w, t)
	var breath: float = spec["breath"]
	spec["l_arm"] = _hanging_arm(1.0, breath)
	spec["r_arm"] = _hanging_arm(-1.0, breath)
	spec["look"] = Vector3(0.02 * sin(t * 0.6), gaze + 0.2 * sin(t * 0.41) + 0.08 * sin(t * 0.93 + 1.0), w * 0.03)
	return spec


static func _pose_hips(t: float, gaze: float) -> Dictionary:
	var w := _lean(t, 13.0)
	var spec := _stance(w, t)
	var breath: float = spec["breath"]
	spec["l_arm"] = _hip_arm(1.0, breath)
	spec["r_arm"] = _hip_arm(-1.0, breath)
	spec["look"] = Vector3(0.02 * sin(t * 0.6), gaze + 0.22 * sin(t * 0.37) + 0.08 * sin(t * 0.83 + 1.0), w * 0.035)
	return spec


static func _pose_winner(t: float, gaze: float) -> Dictionary:
	var u := fposmod(t, 7.0)
	# Dois golpes de punho com o braço direito; no terceiro sobem os dois braços, em V, e o piloto
	# fica assim um tempo, saudando o público de um lado ao outro
	var pump := maxf(maxf(_hit(u, 0.45, 0.82, 0.3), _hit(u, 1.3, 1.67, 0.3)), _hit(u, 2.15, 4.7, 0.34, 0.7))
	var both := _hit(u, 2.15, 4.5, 0.6, 0.8)
	var pop := maxf(maxf(_hit(u, 0.52, 0.7, 0.2, 0.4), _hit(u, 1.37, 1.55, 0.2, 0.4)), _hit(u, 2.25, 2.5, 0.24, 0.5))
	var wind := maxf(maxf(_windup(u, 0.45), _windup(u, 1.3)), _windup(u, 2.15))
	var hold := _ramp(u, 2.6, 3.0) * (1.0 - _ramp(u, 4.1, 4.7))
	var sweep := sin((u - 2.6) / 2.1 * TAU) * hold
	var shake := sin(t * 15.0) * 0.03 * hold
	var spec := _stance(0.3 + 0.3 * pump - 0.45 * both, t)
	var breath: float = spec["breath"]
	spec["hips"] += Vector3(0.0, 0.05 * pop - 0.018 * (1.0 - pump) - 0.022 * wind, 0.0)
	spec["hips_rot"] += Vector3(-0.02 * both, 0.1 * sweep, 0.0)
	spec["spine"] += Vector3(0.03 * (1.0 - pump) - 0.04 * pump - 0.03 * both, 0.1 * sweep, 0.03 * (pump - both))
	spec["chest"] += Vector3(0.04 * (1.0 - pump) - 0.07 * pump - 0.05 * both, 0.12 * sweep, 0.05 * (pump - both))
	spec["look"] = Vector3(-0.18 * pump - 0.14 * both - 0.02, gaze - 0.1 * (pump - both) + 0.42 * sweep, 0.04 * (pump - both))
	spec["l_foot"] = Vector3(0.05, 0.0, 0.0)
	spec["r_foot"] = Vector3(-0.05, 0.0, 0.02)
	spec["l_turn"] = 0.2
	spec["r_turn"] = 0.24
	spec["l_heel"] = 0.2 * pop
	spec["r_heel"] = 0.24 * pop
	spec["r_arm"] = {
		"upper": Vector3(-0.8, -0.25, 0.35).lerp(Vector3(-0.3 - 0.26 * both + shake, 1.0, 0.08), pump - 0.14 * wind),
		"lower": Vector3(0.15, 1.0, 0.25).lerp(Vector3(-0.1 - 0.2 * both + shake * 2.0, 1.0, 0.05), pump - 0.1 * wind),
		"hand": Vector3(0.1, 1.0, 0.1).lerp(Vector3(-0.05 - 0.2 * both + shake * 2.0, 1.0, 0.0), pump),
		"palm": Vector3(0.8, 0.0, 0.6),
	}
	# O punho esquerdo fechado à frente do peito; recua a cada golpe e sobe junto no terceiro
	var back := pump * (1.0 - both)
	spec["l_arm"] = {
		"upper": Vector3(0.28, -0.9, 0.12).lerp(Vector3(0.3, -0.9, -0.28), back).lerp(Vector3(0.56 - shake, 1.0, 0.08), both),
		"lower": Vector3(-0.3, 0.6, 0.75).lerp(Vector3(0.2, -0.6, 0.75), back).lerp(Vector3(0.3 - shake * 2.0, 1.0, 0.05), both),
		"hand": Vector3(-0.3, 0.75, 0.6).lerp(Vector3(0.15, -0.5, 0.85), back).lerp(Vector3(0.25 - shake * 2.0, 1.0, 0.0), both),
		"palm": Vector3(-0.8, 0.0, -0.6).lerp(Vector3(-1.0, 0.2, 0.0), back).lerp(Vector3(-0.8, 0.0, 0.6), both),
		"shrug": 0.02 * breath,
	}
	return spec


static func _pose_wave(t: float, gaze: float) -> Dictionary:
	var u := fposmod(t, 9.0)
	var beat := TAU * t / 0.9
	var swing := sin(beat)
	var late := sin(beat - 0.8)
	var amp := 0.85 + 0.15 * sin(t * 0.7)
	# De tempos em tempos o aceno cresce: o braço estica para o alto e balança inteiro
	var big := _ramp(u, 5.0, 5.8) * (1.0 - _ramp(u, 7.8, 8.7))
	# Ângulos a partir da vertical, para fora: o antebraço balança em volta do cotovelo e a mão vem
	# atrás, um pouco atrasada
	var upper := lerpf(1.2 - 0.07 * swing, 0.52 + 0.24 * swing, big)
	var fore := lerpf(0.22 + 0.46 * amp * swing, 0.2 + 0.5 * late, big)
	var hand := fore + lerpf(0.45 * amp, 0.4, big) * sin(beat - 1.5)
	var turn := 0.25 * sin(t * 0.45)
	var spec := _stance(0.8, t)
	var breath: float = spec["breath"]
	spec["hips"] += Vector3(0.008 * swing * (1.0 + big), 0.0, 0.0)
	spec["spine"] += Vector3(-0.02 * big, 0.25 * turn, 0.02 * big + 0.01 * swing * big)
	spec["chest"] += Vector3(-0.03 - 0.03 * big, 0.35 * turn, 0.03 + 0.04 * big + 0.016 * swing * (1.0 + big))
	spec["look"] = Vector3(-0.05 - 0.06 * big, gaze + turn, -0.05 + 0.025 * swing)
	spec["r_foot"] = Vector3(-0.03, 0.0, 0.04)
	spec["r_turn"] = 0.2
	spec["r_arm"] = {
		"upper": Vector3(-sin(upper), cos(upper), lerpf(0.25, 0.12, big)),
		"lower": Vector3(-sin(fore), cos(fore), 0.18),
		"hand": Vector3(-sin(hand), cos(hand), 0.1),
		"palm": Vector3(0.0, 0.0, 1.0),
	}
	spec["l_arm"] = _hip_arm(1.0, breath)
	return spec


static func _pose_yes(t: float, gaze: float) -> Dictionary:
	var u := fposmod(t, 7.6)
	# O gesto: o punho esquerdo sobe à frente do ombro e dá dois puxões para baixo
	var gesture := _ramp(u, 4.5, 5.0) * (1.0 - _ramp(u, 6.3, 6.9))
	var pull := maxf(_hit(u, 5.15, 5.25, 0.16, 0.25), _hit(u, 5.7, 5.8, 0.16, 0.3))
	# Antes disso, olha para o lado do vencedor e concorda com a cabeça
	var watch := _ramp(u, 0.6, 1.4) * (1.0 - _ramp(u, 3.4, 4.2))
	var nod := maxf(_hit(u, 1.9, 1.95, 0.18, 0.3), _hit(u, 2.5, 2.55, 0.18, 0.3))
	var weight := _lean(t + 3.0, 15.2)
	var spec := _stance(weight, t)
	var breath: float = spec["breath"]
	spec["hips"] += Vector3(0.0, -0.022 * pull, 0.0)
	spec["chest"] += Vector3(0.08 * pull - 0.03 * gesture, -0.08 * watch, 0.0)
	spec["look"] = Vector3(0.1 * nod + 0.14 * pull - 0.05 * gesture, gaze - 0.5 * watch + 0.1 * sin(t * 0.5) * (1.0 - watch), 0.03 * weight)
	spec["r_arm"] = _hip_arm(-1.0, breath)
	spec["l_arm"] = _hip_arm(1.0, breath)
	spec["l_arm"]["mix"] = [{
		"upper": Vector3(0.25, -0.55, 0.75).lerp(Vector3(0.3, -0.95, 0.1), pull),
		"lower": Vector3(-0.15, 0.98, 0.1).lerp(Vector3(-0.1, 0.85, 0.5), pull),
		"hand": Vector3(-0.1, 1.0, 0.2),
		"palm": Vector3(-0.3, 0.0, -1.0),
	}, gesture]
	return spec


# --- Da postura para os ossos -------------------------------------------------
static func _rot(e: Vector3) -> Basis:
	return Basis(Vector3.UP, e.y) * Basis(Vector3.RIGHT, e.x) * Basis(Vector3.BACK, -e.z)


static func _solve(skel: Skeleton3D, spec: Dictionary) -> void:
	var b_hips := skel.find_bone("Hips")
	if b_hips < 0:
		return
	# Quanto cada trecho do tronco girou em relação ao repouso (espaço do modelo)
	var d_hips := _rot(spec.get("hips_rot", Vector3.ZERO))
	var d_spine := d_hips * _rot(spec.get("spine", Vector3.ZERO))
	var d_chest := d_spine * _rot(spec.get("chest", Vector3.ZERO))
	var feet := {}
	for side: String in SIDES:
		feet[side] = _foot(skel, side, spec)
	# A bacia desce o que for preciso para as duas pernas alcançarem o chão
	var rest_hips := skel.get_bone_global_rest(b_hips)
	var origin: Vector3 = rest_hips.origin + spec.get("hips", Vector3.ZERO)
	var drop := 0.0
	for side: String in SIDES:
		var b_leg := skel.find_bone(side + "UpperLeg")
		var joint := origin + d_hips * (skel.get_bone_global_rest(b_leg).origin - rest_hips.origin)
		var reach := (skel.get_bone_rest(skel.find_bone(side + "LowerLeg")).origin.length()
			+ skel.get_bone_rest(skel.find_bone(side + "Foot")).origin.length()) * 0.997
		var to: Vector3 = joint - feet[side][2]
		var flat := Vector2(to.x, to.z).length()
		if flat < reach:
			drop = maxf(drop, to.y - sqrt(reach * reach - flat * flat))
	origin.y -= drop
	var g_hips := Transform3D(d_hips * rest_hips.basis.orthonormalized(), origin)
	skel.set_bone_pose_position(b_hips, origin)
	skel.set_bone_pose_rotation(b_hips, g_hips.basis.get_rotation_quaternion())
	var g_spine := _turn(skel, "Spine", g_hips, d_spine)
	var g_chest := _turn(skel, "Chest", g_spine, d_chest)
	# A cabeça olha para onde a postura manda, quase sem acompanhar o balanço do tronco
	var d_head := _rot(spec.get("look", Vector3.ZERO)) * Basis.IDENTITY.slerp(d_chest, 0.3)
	var g_neck := _turn(skel, "Neck", g_chest, d_chest.slerp(d_head, 0.45))
	_turn(skel, "Head", g_neck, d_head)
	for side: String in SIDES:
		var foot: Array = feet[side]
		var g_shin := _reach(skel, side + "UpperLeg", side + "LowerLeg", side + "Foot", g_hips, foot[2], foot[3])
		var g_foot := _put(skel, skel.find_bone(side + "Foot"), g_shin, foot[0])
		_put(skel, skel.find_bone(side + "Toes"), g_foot, foot[1])
	var body := {"Hips": [g_hips, d_hips], "Spine": [g_spine, d_spine], "Chest": [g_chest, d_chest]}
	for side: String in SIDES:
		var arm: Dictionary = spec.get("l_arm" if side == "Left" else "r_arm", {})
		if arm.is_empty():
			continue
		_arm(skel, side, arm, body)
		var mix: Array = arm.get("mix", [])
		if mix.size() == 2 and float(mix[1]) > 0.0:
			# Passagem de um gesto para outro: mistura os giros dos ossos do braço
			var bones: Array = ["Shoulder", "UpperArm", "LowerArm", "Hand"].map(func(n: String) -> int: return skel.find_bone(side + n))
			var from: Array = bones.map(func(b: int) -> Quaternion: return skel.get_bone_pose_rotation(b))
			_arm(skel, side, mix[0], body)
			for i in bones.size():
				skel.set_bone_pose_rotation(bones[i], (from[i] as Quaternion).slerp(skel.get_bone_pose_rotation(bones[i]), float(mix[1])))


## Pé plantado: [base do pé, base dos dedos, tornozelo, para onde aponta o joelho].
static func _foot(skel: Skeleton3D, side: String, spec: Dictionary) -> Array:
	var key := "l_" if side == "Left" else "r_"
	var rest_foot := skel.get_bone_global_rest(skel.find_bone(side + "Foot"))
	var rest_toes := skel.get_bone_global_rest(skel.find_bone(side + "Toes"))
	var turn := Basis(Vector3.UP, float(spec.get(key + "turn", 0.0)) * (1.0 if side == "Left" else -1.0))
	var ankle: Vector3 = rest_foot.origin + spec.get(key + "foot", Vector3.ZERO)
	# (o calcanhar levanta girando em volta da base dos dedos, que continuam no chão)
	var ball := ankle + turn * (rest_toes.origin - rest_foot.origin)
	var lift := Basis(turn * Vector3.RIGHT, float(spec.get(key + "heel", 0.0)))
	ankle = ball + lift * (ankle - ball)
	return [lift * turn * rest_foot.basis.orthonormalized(), turn * rest_toes.basis.orthonormalized(), ankle,
		turn * Vector3(0.0, 0.0, 1.0)]


## Braço: direções de cada trecho acompanhando o peito, ou o pulso apoiado num osso do tronco.
static func _arm(skel: Skeleton3D, side: String, arm: Dictionary, body: Dictionary) -> void:
	var out := 1.0 if side == "Left" else -1.0
	var b_upper := skel.find_bone(side + "UpperArm")
	var b_lower := skel.find_bone(side + "LowerArm")
	var b_hand := skel.find_bone(side + "Hand")
	var g_chest: Transform3D = body["Chest"][0]
	var delta: Basis = body["Chest"][1]
	var upper: Vector3 = (arm["upper"] as Vector3).normalized()
	var lower: Vector3 = (arm["lower"] as Vector3).normalized()
	# A clavícula sobe junto quando o braço passa da horizontal
	var shrug := float(arm.get("shrug", 0.0)) + maxf(upper.y + 0.25, 0.0) * 0.3
	var g_shoulder := _turn(skel, side + "Shoulder", g_chest, delta * Basis(Vector3.BACK, shrug * out))
	var g_lower: Transform3D
	var pin := str(arm.get("pin", ""))
	if body.has(pin):
		# O pulso fica onde estaria com o corpo em repouso, levado pelo osso em que se apoia
		var rest_pin := skel.get_bone_global_rest(skel.find_bone(pin))
		var at := skel.get_bone_global_rest(b_upper).origin + upper * skel.get_bone_rest(b_lower).origin.length() \
			+ lower * skel.get_bone_rest(b_hand).origin.length()
		var g_pin: Transform3D = body[pin][0]
		g_lower = _reach(skel, side + "UpperArm", side + "LowerArm", side + "Hand", g_shoulder,
			g_pin * (rest_pin.affine_inverse() * at), delta * upper)
		delta = body[pin][1]
	else:
		g_lower = _aim(skel, b_lower, _aim(skel, b_upper, g_shoulder, delta * upper), delta * lower)
	var dir: Vector3 = (delta * (arm.get("hand", lower) as Vector3)).normalized()
	if arm.has("palm"):
		# (a palma é +X do osso na mão esquerda e -X na direita)
		var palm: Vector3 = delta * (arm["palm"] as Vector3)
		var x := (palm - dir * palm.dot(dir)).normalized() * out
		_put(skel, b_hand, g_lower, Basis(x, dir, x.cross(dir)))
	else:
		_aim(skel, b_hand, g_lower, dir)


## Dois ossos em cadeia (braço ou perna) até a ponta chegar em `target`, com a junta do meio
## dobrando para o lado de `pole`. Devolve a pose global do segundo osso.
static func _reach(skel: Skeleton3D, first: String, second: String, tip: String, parent: Transform3D,
		target: Vector3, pole: Vector3) -> Transform3D:
	var b_first := skel.find_bone(first)
	var b_second := skel.find_bone(second)
	var from := parent * skel.get_bone_rest(b_first).origin
	var l1 := skel.get_bone_rest(b_second).origin.length()
	var l2 := skel.get_bone_rest(skel.find_bone(tip)).origin.length()
	var to := target - from
	var dist := clampf(to.length(), absf(l1 - l2) + 0.001, (l1 + l2) * 0.999)
	var dir := to.normalized()
	var along := (l1 * l1 + dist * dist - l2 * l2) / (2.0 * dist)
	var bend := (pole - dir * pole.dot(dir)).normalized() * sqrt(maxf(l1 * l1 - along * along, 0.0))
	var joint := from + dir * along + bend
	return _aim(skel, b_second, _aim(skel, b_first, parent, joint - from), from + dir * dist - joint)


## Gira o osso de `delta` (espaço do modelo) em relação ao repouso. Devolve a pose global dele.
static func _turn(skel: Skeleton3D, bone_name: String, parent: Transform3D, delta: Basis) -> Transform3D:
	var b := skel.find_bone(bone_name)
	return _put(skel, b, parent, delta * skel.get_bone_global_rest(b).basis.orthonormalized())


## Gira o osso para ele apontar numa direção (espaço do modelo), pelo caminho mais curto a partir
## do repouso levado pelo osso pai. Devolve a pose global dele.
static func _aim(skel: Skeleton3D, b: int, parent: Transform3D, dir: Vector3) -> Transform3D:
	var basis := (parent.basis * skel.get_bone_rest(b).basis).orthonormalized()
	return _put(skel, b, parent, Basis(Quaternion(basis.y, dir.normalized())) * basis)


## Põe o osso com a base global `basis` (espaço do modelo). Devolve a pose global dele.
static func _put(skel: Skeleton3D, b: int, parent: Transform3D, basis: Basis) -> Transform3D:
	skel.set_bone_pose_rotation(b, (parent.basis.inverse() * basis).get_rotation_quaternion())
	return Transform3D(basis, parent * skel.get_bone_rest(b).origin)
