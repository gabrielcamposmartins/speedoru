extends SceneTree
## Capturas para revisar o estilo visual de uma pista (com janela, não entra na bateria de testes):
##   godot --path . -s res://tests/style_shots.gd -- <pasta de saída> <pista> [horário] [quantas] --offline
## Os mesmos pontos de vista em qualquer pista, para comparar uma com a outra: a cada trecho, uma
## vista de dentro da pista (olhando para a frente) e uma de fora, de lado (o que fica na beira).
## Cada vista sai duas vezes: normal ("..._v") e com a máscara do contorno anime ("..._m"): em
## magenta o que NÃO leva contorno (rugosidade 0 ou 1 no shader, a mesma conta do
## outline_post.gdshader). Serve para achar itens vizinhos com regras diferentes de contorno.

const PROFILE := "user://test_style_shots_profile.cfg"
const ACCOUNT := "user://test_style_shots_account.cfg"
const MASK := """
shader_type spatial;
render_mode unshaded, fog_disabled, depth_draw_never, depth_test_disabled, cull_disabled, shadows_disabled;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;
uniform sampler2D normal_tex : hint_normal_roughness_texture, filter_nearest, repeat_disable;
void vertex() { POSITION = vec4(VERTEX.xy, 1.0, 1.0); }
float rough(vec2 uv) {
	float r = textureLod(normal_tex, uv, 0.0).a;
	return min(r, 1.0 - r);
}
void fragment() {
	float d = textureLod(depth_tex, SCREEN_UV, 0.0).r;
	vec4 v = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, d, 1.0);
	float z = -v.z / v.w;
	if (z > 11000.0) { discard; }
	float r = rough(SCREEN_UV);
	ALBEDO = r < 0.02 ? vec3(1.0, 0.0, 0.8) : vec3(0.0);
	ALPHA = r < 0.02 ? 0.6 : 0.0;
}
"""

var scene: Node3D
var track: RaceTrack
var cam: Camera3D
var out_dir := ""
var track_id := "monza"
var count := 8
var outline: MeshInstance3D
var mask: MeshInstance3D


func _initialize() -> void:
	var net := root.get_node_or_null("Net")
	if net:
		net.account_file = ACCOUNT
		net.server_host = "127.0.0.1"
		net.server_port = 9
	var args := Array(OS.get_cmdline_user_args()).filter(func(a: String) -> bool: return not a.begins_with("--"))
	out_dir = args[0] if args.size() > 0 else OS.get_user_data_dir()
	track_id = RaceSettings.valid_track(args[1]) if args.size() > 1 else "monza"
	RaceSettings.track = track_id
	RaceSettings.time_of_day = int(args[2]) if args.size() > 2 and str(args[2]).is_valid_int() else 0
	count = int(args[3]) if args.size() > 3 and str(args[3]).is_valid_int() else 8
	RaceSettings.biome = 0
	RaceSettings.mode = RaceSettings.Mode.PRACTICE
	RaceSettings.skip_menu = true
	var profile := root.get_node_or_null("Profile") as PlayerProfile
	if profile:
		PlayerProfile.save_path = PROFILE
		profile.reset_profile()
	DirAccess.make_dir_recursive_absolute(out_dir)
	scene = (load(RaceSettings.track_scene(track_id)) as PackedScene).instantiate()
	root.add_child(scene)
	track = scene.get_node("Track")
	_run.call_deferred()


func _at_track(s: float, lateral: float, height: float, look_ahead: float, look_lat := 0.0, look_h := 1.0) -> Transform3D:
	var p := track.path
	var f := p.frame_at(s, lateral, height)
	var target := p.frame_at(s + look_ahead, look_lat, look_h).origin
	return Transform3D(Basis.looking_at(target - f.origin), f.origin)


func _shot(shot_name: String, xf: Transform3D, fov := 70.0) -> void:
	cam.global_transform = xf
	cam.fov = fov
	mask.visible = false
	for k in 24:
		await process_frame
	root.get_viewport().get_texture().get_image().save_png(out_dir.path_join("%s_%s_v.png" % [track_id, shot_name]))
	mask.visible = true
	for k in 4:
		await process_frame
	root.get_viewport().get_texture().get_image().save_png(out_dir.path_join("%s_%s_m.png" % [track_id, shot_name]))
	print("captura: ", shot_name)


func _run() -> void:
	while not track.is_built:
		await process_frame
	var hud := scene.get_node_or_null("HUD")
	if hud:
		hud.queue_free()
	cam = Camera3D.new()
	cam.far = 12000.0
	scene.add_child(cam)
	cam.current = true
	outline = scene.get_node_or_null("RaceCamera/Outline") as MeshInstance3D
	if outline:
		outline.reparent(cam, false)
	# Máscara: quadrado de tela cheia igual ao do contorno, desenhado por cima dele
	mask = MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(2.0, 2.0)
	var shader := Shader.new()
	shader.code = MASK
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.render_priority = 10
	quad.material = mat
	mask.mesh = quad
	mask.extra_cull_margin = 16384.0
	mask.visible = false
	cam.add_child(mask)
	while LoadingScreen.is_loading():
		await process_frame
	for k in 60:
		await process_frame
	var length := track.path.length
	for i in count:
		var s := length * (float(i) + 0.15) / float(count)
		await _shot("%02da" % i, _at_track(s, 0.0, 2.4, 70.0))
		# De fora, de um lado e do outro, olhando através da pista
		var side := 1.0 if i % 2 == 0 else -1.0
		await _shot("%02db" % i, _at_track(s, side * 16.0, 7.0, 45.0, -side * 14.0, 3.0), 75.0)
	for f: String in [PROFILE, ACCOUNT]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(f))
	quit()
