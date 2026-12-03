extends RefCounted
## Estilo visual do jogo (Configurações › Gráficos › Estilo visual):
##   * Anime (padrão): sombreado chapado (toon), borda de luz e o traço de contorno por cima.
##   * Realista: os mesmos materiais com sombreado físico (difuso Burley + brilho GGX), metal e
##     verniz refletindo o céu e a cena (reflexos em espaço de tela), sem contorno, com tonemap de
##     filme.
##
## A troca é feita nos materiais que já existem, sem arquivos novos:
##   * ShaderMaterial cujo shader usa `diffuse_toon` / `specular_toon`: ganha uma variante do mesmo
##     shader, compilada na hora, com `diffuse_burley` / `specular_schlick_ggx` (guardada por
##     shader). Shaders com `uniform bool realistic` recebem o valor (luz própria: piloto e equipe).
##   * StandardMaterial3D com difuso toon: passa para Burley + GGX e perde a borda de luz.
## O material guarda o que era (meta "anime") para voltar ao estilo anime.
##
## Sem class_name: quem usa carrega com preload.

static var realistic := false
static var _variants := {}


## O shader a usar no estilo atual (a variante realista de um shader toon; os outros, eles mesmos).
static func shader(base: Shader) -> Shader:
	if not realistic or base == null:
		return base
	if _variants.has(base):
		return _variants[base]
	var out := base
	var code := base.code
	if code.contains("diffuse_toon") or code.contains("specular_toon"):
		out = Shader.new()
		out.code = code.replace("diffuse_toon", "diffuse_burley").replace("specular_toon", "specular_schlick_ggx")
	_variants[base] = out
	return out


## Põe um material no estilo atual (e lembra como ele era no estilo anime).
static func apply_material(mat: Material) -> void:
	if mat == null:
		return
	if mat is ShaderMaterial:
		var sm := mat as ShaderMaterial
		if sm.shader == null:
			return
		# (get_meta com padrão nulo acusa erro quando a chave não existe: pergunta antes)
		var base: Shader = sm.get_meta("anime") if sm.has_meta("anime") else null
		if base == null:
			if not realistic:
				return
			base = sm.shader
			sm.set_meta("anime", base)
		var want := shader(base) if realistic else base
		if sm.shader != want:
			sm.shader = want
		sm.set_shader_parameter("realistic", realistic)
	elif mat is BaseMaterial3D:
		var bm := mat as BaseMaterial3D
		var was: Variant = bm.get_meta("anime") if bm.has_meta("anime") else null
		if was == null:
			if not realistic or bm.diffuse_mode != BaseMaterial3D.DIFFUSE_TOON:
				return
			was = [bm.diffuse_mode, bm.specular_mode, bm.rim_enabled, bm.metallic]
			bm.set_meta("anime", was)
		if realistic:
			bm.diffuse_mode = BaseMaterial3D.DIFFUSE_BURLEY
			bm.specular_mode = BaseMaterial3D.SPECULAR_SCHLICK_GGX
			bm.rim_enabled = false
			# (o que era "quase metal" no desenho vira metal de verdade e reflete)
			if float(was[3]) >= 0.5:
				bm.metallic = 1.0
		else:
			bm.diffuse_mode = was[0]
			bm.specular_mode = was[1]
			bm.rim_enabled = was[2]
			bm.metallic = was[3]


## Todos os materiais de um nó (malhas, multimalhas, partículas e CSG).
## (sem tipo: chamado com atraso, o nó pode já ter sido liberado)
static func apply_node(node: Variant) -> void:
	if not is_instance_valid(node) or not node is GeometryInstance3D:
		return
	var gi := node as GeometryInstance3D
	apply_material(gi.material_override)
	apply_material(gi.material_overlay)
	var mesh: Mesh = null
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		mesh = mi.mesh
		if mesh:
			for i in mesh.get_surface_count():
				apply_material(mi.get_surface_override_material(i))
	elif node is MultiMeshInstance3D:
		var mm := (node as MultiMeshInstance3D).multimesh
		mesh = mm.mesh if mm else null
	if mesh:
		for i in mesh.get_surface_count():
			apply_material(mesh.surface_get_material(i))


## Uma árvore inteira (a cena, quando o estilo muda).
static func apply_tree(root: Node) -> void:
	apply_node(root)
	for child in root.get_children():
		apply_tree(child)
