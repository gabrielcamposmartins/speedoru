extends SceneTree
## Inventário de estilo de uma pista (sem janela):
##   godot --headless --path . -s res://tests/style_inventory.gd -- <pista> --offline
## Lista cada material usado na cena (shader com o modo de luz e as rugosidades que grava, ou
## StandardMaterial3D), marca com CONTORNO os que levam o contorno anime (rugosidade entre 0,02 e
## 0,98, veja outline_post.gdshader) e mostra em que nós aparece. Serve para conferir as regras de
## estilo do README (seção "Estilo do cenário"): no cenário, CONTORNO só deve aparecer nos balões de
## mascote e nos bichos; o resto é dos carros.

var scene: Node3D
var track: RaceTrack
var found := {}
var shader_notes := {}


func _initialize() -> void:
	var args := Array(OS.get_cmdline_user_args()).filter(func(a: String) -> bool: return not a.begins_with("--"))
	RaceSettings.track = RaceSettings.valid_track(args[0]) if args.size() > 0 else "monza"
	RaceSettings.time_of_day = 0
	RaceSettings.biome = 0
	RaceSettings.mode = RaceSettings.Mode.PRACTICE
	RaceSettings.skip_menu = true
	var profile := root.get_node_or_null("Profile") as PlayerProfile
	if profile:
		PlayerProfile.save_path = "user://test_style_inventory_profile.cfg"
		profile.reset_profile()
	scene = (load(RaceSettings.track_scene(RaceSettings.track)) as PackedScene).instantiate()
	root.add_child(scene)
	track = scene.get_node("Track")
	_run.call_deferred()


func _describe(mat: Material) -> String:
	if mat == null:
		return "(sem material)"
	if mat is ShaderMaterial:
		var sm := mat as ShaderMaterial
		if sm.shader == null:
			return "ShaderMaterial sem shader"
		var text := sm.shader.resource_path.get_file() if sm.shader.resource_path != "" else "(shader em código)"
		return text + _shader_style(sm.shader)
	if mat is BaseMaterial3D:
		var bm := mat as BaseMaterial3D
		var light := "unshaded" if bm.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED else ("toon" if bm.diffuse_mode == BaseMaterial3D.DIFFUSE_TOON else "PADRÃO(não toon)")
		var lined := bm.roughness > 0.02 and bm.roughness < 0.98
		return "StandardMaterial3D %s rough=%.2f%s%s" % [light, bm.roughness, " CONTORNO" if lined else "",
			" transparente" if bm.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED else ""]
	return mat.get_class()


## Modo de luz e rugosidades gravadas por um shader (lendo o código e os #include).
func _shader_style(shader: Shader) -> String:
	if shader_notes.has(shader):
		return shader_notes[shader]
	var code := shader.code
	var inc := RegEx.create_from_string("#include\\s+\"([^\"]+)\"")
	for m in inc.search_all(code):
		var file := FileAccess.open(m.get_string(1), FileAccess.READ)
		if file:
			code += "\n" + file.get_as_text()
	var light := "PADRÃO(não toon)"
	if code.contains("unshaded"):
		light = "unshaded"
	elif code.contains("diffuse_toon"):
		light = "toon"
	elif code.contains("diffuse_lambert_wrap"):
		light = "envolvente"
	elif code.contains("diffuse_burley"):
		light = "burley"
	var values: PackedStringArray = []
	var lined := false
	var rough := RegEx.create_from_string("\\bROUGHNESS\\s*=\\s*([^;]+);")
	var number := RegEx.create_from_string("\\d+\\.\\d+")
	for m in rough.search_all(code):
		var expr := m.get_string(1).strip_edges()
		if not expr in values:
			values.append(expr)
		for n in number.search_all(expr):
			var v := float(n.get_string())
			lined = lined or (v > 0.02 and v < 0.98)
	var text := " %s rough=[%s]%s" % [light, ", ".join(values), " CONTORNO" if lined else ""]
	if code.contains("blend_add") or code.contains("blend_mix") or code.contains("blend_premul"):
		text += " transparente"
	shader_notes[shader] = text
	return text


func _note(mat: Material, node: Node) -> void:
	var key := _describe(mat)
	if not found.has(key):
		found[key] = {"count": 0, "nodes": []}
	found[key]["count"] += 1
	var where := str(scene.get_path_to(node))
	if (found[key]["nodes"] as Array).size() < 4:
		(found[key]["nodes"] as Array).append(where)


func _scan(node: Node) -> void:
	if node is CanvasItem or node.name == "HUD":
		return
	if node is GeometryInstance3D:
		var gi := node as GeometryInstance3D
		if gi.material_override:
			_note(gi.material_override, node)
		elif node is MeshInstance3D:
			var mi := node as MeshInstance3D
			if mi.mesh:
				for s in mi.mesh.get_surface_count():
					_note(mi.get_active_material(s), node)
		elif node is MultiMeshInstance3D:
			var mm := (node as MultiMeshInstance3D).multimesh
			if mm and mm.mesh:
				for s in mm.mesh.get_surface_count():
					_note(mm.mesh.surface_get_material(s), node)
	for c in node.get_children():
		_scan(c)


func _run() -> void:
	while not track.is_built:
		await process_frame
	for k in 30:
		await process_frame
	_scan(scene)
	var keys := found.keys()
	keys.sort()
	print("=== ESTILO %s: %d materiais" % [RaceSettings.track, keys.size()])
	for k: String in keys:
		print("%4d  %s   <- %s" % [found[k]["count"], k, ", ".join(found[k]["nodes"])])
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://test_style_inventory_profile.cfg"))
	quit()
