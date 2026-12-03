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
## Direção de cada osso do braço em cada pose (espaço do modelo: +X esquerda do piloto, +Y cima,
## +Z frente). "L" e "R"; os ossos que faltam ficam como no repouso.
const POSES := {
	# Braços soltos ao lado do corpo
	"idle": {
		"LeftUpperArm": Vector3(0.2, -1, 0.02), "LeftLowerArm": Vector3(0.1, -1, 0.24), "LeftHand": Vector3(0.03, -1, 0.3),
		"RightUpperArm": Vector3(-0.2, -1, 0.02), "RightLowerArm": Vector3(-0.1, -1, 0.24), "RightHand": Vector3(-0.03, -1, 0.3),
	},
	# Vencedor: punho direito no alto
	"winner": {
		"LeftUpperArm": Vector3(0.24, -1, 0.0), "LeftLowerArm": Vector3(0.14, -1, 0.3), "LeftHand": Vector3(0.05, -1, 0.35),
		"RightShoulder": Vector3(-1, 0.45, 0.0), "RightUpperArm": Vector3(-0.42, 1, 0.1), "RightLowerArm": Vector3(-0.08, 1, 0.12),
		"RightHand": Vector3(0.0, 1, 0.1),
	},
	# Acenando com a mão esquerda
	"wave": {
		"LeftShoulder": Vector3(1, 0.3, 0.0), "LeftUpperArm": Vector3(0.85, 0.5, 0.15), "LeftLowerArm": Vector3(0.25, 1, 0.2),
		"LeftHand": Vector3(0.1, 1, 0.1),
		"RightUpperArm": Vector3(-0.2, -1, 0.02), "RightLowerArm": Vector3(-0.1, -1, 0.24), "RightHand": Vector3(-0.03, -1, 0.3),
	},
	# Mãos na cintura
	"hips": {
		"LeftUpperArm": Vector3(0.62, -0.78, -0.2), "LeftLowerArm": Vector3(-0.72, -0.45, 0.4), "LeftHand": Vector3(-0.8, -0.3, 0.3),
		"RightUpperArm": Vector3(-0.62, -0.78, -0.2), "RightLowerArm": Vector3(0.72, -0.45, 0.4), "RightHand": Vector3(0.8, -0.3, 0.3),
	},
}
const POSE_ORDER := ["LeftShoulder", "LeftUpperArm", "LeftLowerArm", "LeftHand", "RightShoulder", "RightUpperArm",
	"RightLowerArm", "RightHand"]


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
	node.ready.connect(_breathe.bind(node), CONNECT_ONE_SHOT)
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


static func set_pose(node: Node3D, pose: String) -> void:
	var skeletons := node.find_children("*", "Skeleton3D", true, false)
	if skeletons.is_empty():
		return
	var skel := skeletons[0] as Skeleton3D
	skel.reset_bone_poses()
	var dirs: Dictionary = POSES.get(pose, POSES["idle"])
	for bone: String in POSE_ORDER:
		if dirs.has(bone):
			_aim(skel, bone, dirs[bone])
	node.set_meta("pose", pose)


## Gira um osso para ele apontar numa direção (espaço do modelo), pelo caminho mais curto.
static func _aim(skel: Skeleton3D, bone_name: String, dir: Vector3) -> void:
	var b := skel.find_bone(bone_name)
	if b < 0:
		return
	var parent := _global_pose(skel, skel.get_bone_parent(b))
	var g := parent * skel.get_bone_rest(b)
	var basis := g.basis.orthonormalized()
	var turned := Basis(Quaternion(basis.y, dir.normalized())) * basis
	skel.set_bone_pose_rotation(b, (parent.basis.orthonormalized().inverse() * turned).get_rotation_quaternion())


static func _global_pose(skel: Skeleton3D, bone: int) -> Transform3D:
	if bone < 0:
		return Transform3D.IDENTITY
	return _global_pose(skel, skel.get_bone_parent(bone)) * skel.get_bone_pose(bone)


## Respiração e um leve balanço da cabeça (o piloto parado não fica uma estátua).
static func _breathe(node: Node3D) -> void:
	var skeletons := node.find_children("*", "Skeleton3D", true, false)
	if skeletons.is_empty():
		return
	var skel := skeletons[0] as Skeleton3D
	var chest := skel.find_bone("Chest")
	var head := skel.find_bone("Head")
	if chest < 0 or head < 0:
		return
	var chest_q := skel.get_bone_pose_rotation(chest)
	var head_q := skel.get_bone_pose_rotation(head)
	var phase := randf() * TAU
	var tween := node.create_tween().set_loops()
	tween.tween_method(func(t: float) -> void:
		if not is_instance_valid(skel):
			return
		skel.set_bone_pose_rotation(chest, chest_q * Quaternion(Vector3.RIGHT, sin(t + phase) * 0.022))
		skel.set_bone_pose_rotation(head, head_q * Quaternion(Vector3.UP, sin(t * 0.5 + phase) * 0.07)), 0.0, TAU * 2.0, 9.0)
