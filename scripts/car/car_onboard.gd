class_name CarOnboard
extends Node3D
## Equipamentos de bordo visíveis da câmera do piloto:
##  * Retrovisores funcionais: cada "MirrorGlassL/R" do modelo recebe a imagem (espelhada) de uma
##    câmera traseira renderizada num SubViewport. A imagem tem o FORMATO do espelho de verdade: o
##    contorno da face de trás da carcaça do retrovisor (lido da malha, com uma borda de carcaça em
##    volta), não um retângulo — os cantos do retângulo passavam da carcaça arredondada. A câmera
##    fica um pouco acima do vidro e virada para fora, para o próprio carro ocupar só o canto de
##    dentro e de baixo do espelho (antes a roda traseira e a carroceria tomavam metade dele).
##  * Display do volante: SteeringDisplay desenhado num SubViewport e aplicado sobre a face do
##    "SteeringWheel" (gira junto com o volante).
##  * Detalhes do cockpit (feitos em código, só neste carro): o modelo traz o volante solto numa
##    cuba escura. Entram a coluna de direção com o engate rápido (anel vermelho), entre o volante
##    e a parede da frente, e um painel estreito nessa parede, na faixa que aparece acima do aro
##    do volante (placa, régua de luzes de estado e dois botões) — o que se vê da 1ª pessoa, do
##    capô e da T-Cam.
## Reconecta tudo sozinho quando as peças do carro são trocadas (CarAssembly.parts_rebuilt).

## Tamanho da textura de cada retrovisor (proporção do vidro ≈ 2,7:1).
@export var mirror_resolution := Vector2i(432, 160)
## Resolução do retrovisor para o qual o piloto está olhando (ele ocupa boa parte da tela).
@export var mirror_focus_resolution := Vector2i(1080, 400)
@export var mirror_fov := 22.0
## Giro das câmeras dos retrovisores para fora (graus), para enxergar as laterais traseiras.
@export var mirror_outward_deg := 24.0
## Quanto a câmera de cada retrovisor fica acima do vidro (m): a roda traseira e a carroceria do
## próprio carro descem no quadro.
@export var mirror_raise := 0.13
## Borda de carcaça em volta do espelho (m).
@export var mirror_rim := 0.004
@export var display_resolution := Vector2i(512, 256)
## Retrovisores atualizam todo quadro só quando `mirrors_active` (câmeras de bordo).
## Fora disso atualizam a cada N quadros (um espelho de cada vez), para economizar; o display do
## volante também.
@export var idle_mirror_interval := 30
## Abaixo deste FPS, nas câmeras de bordo, os dois espelhos se revezam (cada um a meio FPS): cada
## espelho é a cidade inteira renderizada de novo.
@export var mirror_alternate_below_fps := 90
## Taxa máxima de redesenho do display do volante (Hz).
const DISPLAY_HZ := 30.0

var mirrors_active := false
## Retrovisor que o piloto está olhando (0 esquerdo, 1 direito; -1 = nenhum): veja _process.
var focus_mirror := -1

var car: F1Car
var _mirror_views: Array[SubViewport] = []
var _mirror_cameras: Array[Camera3D] = []
var _mirror_locals: Array[Transform3D] = []
var _mirror_glass: Array[Node3D] = []
## Proporção (largura ÷ altura) de cada espelho, para a textura dele.
var _mirror_aspect: Array[float] = [2.7, 2.7]
var _display_view: SubViewport
var _display: SteeringDisplay
var _frame := 0
var _display_wait := 0.0


func _ready() -> void:
	if Engine.is_editor_hint():
		return
	car = get_parent() as F1Car
	for i in 2:
		var view := SubViewport.new()
		view.name = "MirrorView%d" % i
		view.size = mirror_resolution
		view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		var cam := Camera3D.new()
		cam.fov = mirror_fov
		cam.near = 0.05
		cam.far = 400.0
		cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		view.add_child(cam)
		add_child(view)
		_mirror_views.append(view)
		_mirror_cameras.append(cam)
		_mirror_locals.append(Transform3D.IDENTITY)
		_mirror_glass.append(null)

	_display_view = SubViewport.new()
	_display_view.name = "SteeringDisplayView"
	_display_view.size = display_resolution
	_display_view.render_target_update_mode = SubViewport.UPDATE_ONCE
	_display = SteeringDisplay.new()
	_display.car = car
	_display.set_anchors_preset(Control.PRESET_FULL_RECT)
	_display_view.add_child(_display)
	add_child(_display_view)

	# Os filhos ficam prontos antes do pai: o F1Car ainda não montou as peças. A montagem
	# emite parts_rebuilt quando terminar (e a cada troca de peça).
	(car.get_node("Visual") as CarAssembly).parts_rebuilt.connect(_attach)


## Posição global do vidro de um retrovisor (0 = esquerdo, 1 = direito), para a câmera do piloto mirar.
func get_mirror_position(index: int) -> Vector3:
	var glass := _mirror_glass[index]
	if is_instance_valid(glass):
		return glass.global_position
	return car.global_transform * Vector3(0.5 if index == 0 else -0.5, 0.75, 0.42)


func _attach() -> void:
	if car == null or car.assembly == null:
		return
	var mirrors := car.assembly.get_part_node("mirrors")
	for i in 2:
		var suffix := "L" if i == 0 else "R"
		var glass := (mirrors.find_child("MirrorGlass" + suffix + "*", true, false) as MeshInstance3D) if mirrors else null
		_mirror_glass[i] = glass
		if glass == null:
			continue
		var aabb := glass.get_aabb()
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_texture = _mirror_views[i].get_texture()
		# Espelho: imagem invertida na horizontal
		mat.uv1_scale = Vector3(-1, 1, 1)
		mat.uv1_offset = Vector3(1, 0, 0)
		var front := aabb.position.z - 0.0005
		var outline := mirror_outline(mirrors, glass)
		if outline.size() >= 6:
			_mirror_aspect[i] = _add_shaped_screen(glass, "MirrorImage", outline, front, mat)
			# O vidro do modelo é uma caixa retangular: some (os cantos dela passavam do espelho)
			glass.transparency = 1.0
		else:
			# Carcaça sem face de trás reconhecível: o retângulo do vidro
			_mirror_aspect[i] = aabb.size.x / maxf(aabb.size.y, 0.001)
			_add_screen(glass, "MirrorImage", Vector2(aabb.size.x, aabb.size.y),
				aabb.get_center() + Vector3(0, 0, front - aabb.get_center().z), mat)
		# Câmera um pouco acima do vidro, olhando para trás (câmera olha para -Z, que é a traseira do
		# carro) e virada para fora
		var outward := deg_to_rad(mirror_outward_deg) * (-1.0 if i == 0 else 1.0)
		var to_car := car.global_transform.affine_inverse() * glass.global_transform
		_mirror_locals[i] = Transform3D(Basis(Vector3.UP, outward), to_car.origin + Vector3(0, 0.01 + mirror_raise, -0.02))

	var wheel := car.assembly.find_in_part("cockpit", "SteeringWheel*")
	if wheel:
		_build_interior(wheel as Node3D)
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_texture = _display_view.get_texture()
		# Face do volante voltada para o piloto (-Z local), logo à frente do corpo do volante.
		_add_screen(wheel, "DisplayImage", Vector2(0.222, 0.111), Vector3(0, 0, -0.0245), mat)


## Contorno do espelho no espaço do vidro (pontos XY em volta do centro, em ordem): a face de trás
## da carcaça do retrovisor deste lado, lida da malha. Vazio se a carcaça não tiver essa face.
static func mirror_outline(mirrors: Node, glass: MeshInstance3D) -> PackedVector2Array:
	var points := {}
	var back := INF
	var found: Array[Vector3] = []
	var to_glass := glass.global_transform.affine_inverse()
	var reach: float = glass.get_aabb().size.x * 1.2
	for n in mirrors.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		var node_name := str(mi.name)
		if mi.mesh == null or node_name.begins_with("MirrorGlass") or node_name.begins_with("MirrorImage") or node_name.begins_with("Damaged"):
			continue
		var xf := to_glass * mi.global_transform
		for s in mi.mesh.get_surface_count():
			var verts: Variant = mi.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]
			if not verts is PackedVector3Array:
				continue
			for v: Vector3 in verts:
				var p := xf * v
				# Só a carcaça deste lado (a haste e o outro retrovisor ficam longe do vidro)
				if absf(p.x) > reach or absf(p.y) > reach:
					continue
				found.append(p)
				back = minf(back, p.z)
	for p in found:
		if p.z < back + 0.004:
			points["%d,%d" % [roundi(p.x * 1000.0), roundi(p.y * 1000.0)]] = Vector2(p.x, p.y)
	var ring := PackedVector2Array(points.values())
	if ring.size() < 6:
		return PackedVector2Array()
	var centre := Vector2.ZERO
	for p in ring:
		centre += p
	centre /= ring.size()
	var sorted := Array(ring)
	sorted.sort_custom(func(a: Vector2, b: Vector2) -> bool: return (a - centre).angle() < (b - centre).angle())
	return PackedVector2Array(sorted)


## Imagem do espelho no formato do contorno (com a borda de carcaça em volta), na frente do vidro.
## Devolve a proporção largura ÷ altura dela.
func _add_shaped_screen(parent: Node3D, node_name: String, outline: PackedVector2Array, z: float, mat: StandardMaterial3D) -> float:
	var old := parent.get_node_or_null(node_name)
	if old:
		old.free()
	var box := Rect2(outline[0], Vector2.ZERO)
	for p in outline:
		box = box.expand(p)
	var centre := box.get_center()
	var half := box.size * 0.5
	var scale := Vector2(maxf((half.x - mirror_rim) / maxf(half.x, 0.001), 0.5), maxf((half.y - mirror_rim) / maxf(half.y, 0.001), 0.5))
	var size := box.size * scale
	var verts := PackedVector3Array([Vector3(centre.x, centre.y, z)])
	var uvs := PackedVector2Array([Vector2(0.5, 0.5)])
	for p in outline:
		var q := centre + (p - centre) * scale
		verts.append(Vector3(q.x, q.y, z))
		# (o material inverte o U: aqui ele já vai invertido, como no QuadMesh virado para trás)
		uvs.append(Vector2(0.5 - (q.x - centre.x) / size.x, 0.5 - (q.y - centre.y) / size.y))
	var normals := PackedVector3Array()
	normals.resize(verts.size())
	normals.fill(Vector3(0, 0, -1))
	var indices := PackedInt32Array()
	for k in outline.size():
		indices.append_array(PackedInt32Array([0, 1 + k, 1 + (k + 1) % outline.size()]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if parent is VisualInstance3D:
		mi.layers = (parent as VisualInstance3D).layers
	parent.add_child(mi)
	return size.x / maxf(size.y, 0.001)


## Detalhes do cockpit em volta do volante, na camada do interior. O cockpit do modelo é uma cuba
## escura: a parede da frente fica a 11 cm do volante (z = 0,47 no carro) e o topo do chassi começa
## nela, a 0,67 m de altura. Entram:
##   * a coluna de direção com o engate rápido (anel vermelho), do volante até a parede (parada, no
##     lugar de repouso do volante: +Z local é o eixo da coluna);
##   * um painel estreito na própria parede, na faixa que aparece acima do aro do volante: a
##     placa, uma régua de luzes de estado e um botão giratório em cada ponta. (Uma caixa em cima
##     da borda ficava parecendo um objeto solto sobre o bico.)
func _build_interior(wheel: Node3D) -> void:
	var holder := wheel.get_parent()
	if holder == null:
		return
	var old := holder.get_node_or_null("InteriorDetails")
	if old:
		old.free()
	var root := Node3D.new()
	root.name = "InteriorDetails"
	holder.add_child(root)
	var metal := CarLivery._toon(Color("9aa0ab"), 0.3, 0.7, 0.35)
	var dark := CarLivery._toon(Color("2a2d36"), 0.45, 0.2, 0.3)
	var red := CarLivery._toon(Color("d2262b"), 0.3, 0.3, 0.4)
	# Coluna de direção e o engate rápido, atrás do volante
	var column := Node3D.new()
	column.name = "SteeringColumn"
	column.transform = car.get_steering_wheel_rest()
	root.add_child(column)
	_interior_cylinder(column, "Column", 0.019, 0.13, Vector3(0, 0, 0.085), metal)
	_interior_cylinder(column, "QuickRelease", 0.035, 0.036, Vector3(0, 0, 0.046), dark)
	_interior_cylinder(column, "ReleaseRing", 0.038, 0.008, Vector3(0, 0, 0.068), red)
	# Painel na parede da frente da cuba, na faixa que aparece acima do aro do volante (logo abaixo
	# da borda do cockpit): a placa, a régua de luzes de estado e um botão em cada ponta
	_interior_box(root, "DashFace", Vector3(0.196, 0.034, 0.006), Vector3(0, 0.651, 0.466), dark)
	_interior_box(root, "DashTrim", Vector3(0.196, 0.004, 0.008), Vector3(0, 0.634, 0.465), metal)
	for k in 7:
		var col := Color("36d67a") if k < 4 else (Color("ffd23f") if k < 6 else Color("ff4b4b"))
		_interior_box(root, "DashLed%d" % k, Vector3(0.011, 0.008, 0.004), Vector3(-0.054 + k * 0.018, 0.653, 0.462), _lit(col))
	for side: float in [-1.0, 1.0]:
		_interior_cylinder(root, "DashKnob%d" % int(side), 0.009, 0.012, Vector3(0.082 * side, 0.652, 0.46), metal)


## Material sem sombreamento, na cor dada (pontas dos interruptores e luzes do painel).
static func _lit(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = color
	return mat


func _interior_mesh(parent: Node3D, node_name: String, mesh: Mesh, at: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = at
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.layers = CarAssembly.INTERIOR_LAYER
	parent.add_child(mi)
	return mi


func _interior_box(parent: Node3D, node_name: String, size: Vector3, at: Vector3, mat: Material) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	_interior_mesh(parent, node_name, mesh, at, mat)


## Cilindro deitado no eixo Z local (o da coluna de direção).
func _interior_cylinder(parent: Node3D, node_name: String, radius: float, length: float, at: Vector3, mat: Material) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = length
	mesh.radial_segments = 16
	mesh.rings = 1
	var mi := _interior_mesh(parent, node_name, mesh, at, mat)
	mi.rotation.x = PI * 0.5
	return mi


func _add_screen(parent: Node3D, node_name: String, quad_size: Vector2, pos: Vector3, mat: Material) -> void:
	var old := parent.get_node_or_null(node_name)
	if old:
		old.free()
	var quad := QuadMesh.new()
	quad.size = quad_size
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = quad
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = pos
	mi.rotation.y = PI  # o QuadMesh olha para +Z; aqui precisa olhar para trás (-Z, piloto)
	# Mesma camada da peça (o painel do volante some junto com ele na câmera do capô)
	if parent is VisualInstance3D:
		mi.layers = (parent as VisualInstance3D).layers
	parent.add_child(mi)


func _process(delta: float) -> void:
	if car == null:
		return
	_frame += 1
	var xf := car.get_global_transform_interpolated()
	var alternate := Engine.get_frames_per_second() < mirror_alternate_below_fps
	for i in 2:
		var update: bool
		# Retrovisor em foco (o piloto olhando para ele, com zoom): mais definição e todo quadro
		var size := mirror_focus_resolution if i == focus_mirror else mirror_resolution
		# (a altura da textura acompanha a proporção do espelho)
		size.y = maxi(roundi(size.x / maxf(_mirror_aspect[i], 0.5)), 16)
		if _mirror_views[i].size != size:
			_mirror_views[i].size = size
		if i == focus_mirror:
			update = true
		elif mirrors_active:
			update = not alternate or (_frame + i) % 2 == 0
		else:
			update = (_frame + i * idle_mirror_interval / 2) % idle_mirror_interval == 0
		_mirror_views[i].render_target_update_mode = SubViewport.UPDATE_ONCE if update else SubViewport.UPDATE_DISABLED
		if update:
			_mirror_cameras[i].global_transform = xf * _mirror_locals[i]
	# Display do volante: a 30 Hz nas câmeras de bordo; fora delas, de vez em quando
	_display_wait -= delta
	if (mirrors_active and _display_wait <= 0.0) or (not mirrors_active and _frame % idle_mirror_interval == 0):
		_display_wait = 1.0 / DISPLAY_HZ
		_display.queue_redraw()
		_display_view.render_target_update_mode = SubViewport.UPDATE_ONCE
