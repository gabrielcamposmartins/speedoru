extends SceneTree
## Capturas da Atlantis Abyss À NOITE ao longo da volta inteira (com janela, não entra na bateria):
##   godot --path . -s res://tests/atlantis_night_shots.gd -- <pasta> [prefixo] [pontos] [horário] --offline
## Em cada ponto (igualmente espaçados na pista) salva a vista da câmera de perseguição e, a cada
## três pontos, a do piloto. Imprime por ponto o brilho médio do asfalto à frente (a faixa de baixo
## da imagem) e, no fim, o mínimo, a média e os pontos mais escuros: serve para comparar antes e
## depois de mexer na iluminação da pista.

const PROFILE := "user://test_atlantis_night_profile.cfg"
const ACCOUNT := "user://test_atlantis_night_account.cfg"

var scene: Node3D
var track: RaceTrack
var cam: Camera3D
var out_dir := ""
var prefix := "noite"
var points := 24


func _initialize() -> void:
	var net := root.get_node_or_null("Net")
	if net:
		net.account_file = ACCOUNT
		net.server_host = "127.0.0.1"
		net.server_port = 9
	var args := Array(OS.get_cmdline_user_args()).filter(func(a: String) -> bool: return not a.begins_with("--"))
	out_dir = args[0] if args.size() > 0 else OS.get_user_data_dir()
	prefix = args[1] if args.size() > 1 else "noite"
	points = int(args[2]) if args.size() > 2 and args[2].is_valid_int() else 24
	RaceSettings.time_of_day = int(args[3]) if args.size() > 3 and args[3].is_valid_int() else DaylightPresets.TimeOfDay.NIGHT
	RaceSettings.mode = RaceSettings.Mode.PRACTICE
	RaceSettings.skip_menu = true
	DirAccess.make_dir_recursive_absolute(out_dir)
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, true)
	DisplayServer.window_set_position(Vector2i(0, 0))
	DisplayServer.window_set_size(Vector2i(1600, 900))
	var profile := root.get_node_or_null("Profile") as PlayerProfile
	if profile:
		PlayerProfile.save_path = PROFILE
		profile.reset_profile()
	scene = (load("res://scenes/tracks/atlantis_abyss.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	track = scene.get_node("Track")
	_run.call_deferred()


func _view(s: float, height: float, back: float, ahead: float) -> Transform3D:
	var p := track.path
	var f := p.frame_at(s - back, 0.0, height)
	var target := p.frame_at(s + ahead, 0.0, 0.6).origin
	return Transform3D(Basis.looking_at(target - f.origin), f.origin)


## Brilho médio (0–1, luma) da faixa de baixo da imagem, no meio: o asfalto logo à frente.
static func road_luma(img: Image) -> float:
	var w := img.get_width()
	var h := img.get_height()
	var sum := 0.0
	var n := 0
	for y in range(int(h * 0.62), int(h * 0.92), 6):
		for x in range(int(w * 0.3), int(w * 0.7), 6):
			sum += img.get_pixel(x, y).get_luminance()
			n += 1
	return sum / maxf(n, 1)


func _shot(name: String, xf: Transform3D, fov: float) -> float:
	cam.global_transform = xf
	cam.fov = fov
	for k in 20:
		await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_viewport().get_texture().get_image()
	img.save_png(out_dir.path_join("%s_%s.png" % [prefix, name]))
	return road_luma(img)


func _run() -> void:
	while not track.is_built:
		await process_frame
	for n in ["HUD", "RaceHud"]:
		var node := scene.get_node_or_null(n)
		if node:
			node.queue_free()
	cam = Camera3D.new()
	cam.far = 12000.0
	scene.add_child(cam)
	cam.current = true
	var outline := scene.get_node_or_null("RaceCamera/Outline")
	if outline:
		outline.reparent(cam, false)
	# O carro do jogador fica no grid; as vistas são da câmera solta
	for k in 90:
		await process_frame
	var p := track.path
	var lumas := []
	for k in points:
		var s := p.length * k / points
		var luma: float = await _shot("%02d_s%04d" % [k, int(s)], _view(s, 1.9, 6.2, 22.0), 70.0)
		lumas.append([luma, int(s)])
		print("ponto %02d  s=%4d m  asfalto %.3f" % [k, int(s), luma])
		if k % 3 == 0:
			await _shot("%02d_s%04d_piloto" % [k, int(s)], _view(s, 0.95, 0.0, 40.0), 75.0)
	# Uma fonte de cada tipo, de perto (a mais próxima de um ponto da pista onde ela aparece bem): da
	# pista, olhando para ela
	var glow: Array = load("res://scripts/track/sea_glow.gd").last
	var wanted := [3571.0, 1983.0, 2000.0, 2380.0]
	for kind in 4:
		var best := {}
		for src: Dictionary in glow:
			if int(src.kind) == kind and (best.is_empty() or absf(float(src.s) - wanted[kind]) < absf(float(best.s) - wanted[kind])):
				best = src
		if best.is_empty():
			continue
		var eye := p.frame_at(float(best.s) - 10.0, -float(best.side) * 1.0, 1.5).origin
		var at: Vector3 = best.at
		await _shot("fonte_%s" % ["coral", "agua_viva", "nervura", "lanterna"][kind], Transform3D(Basis.looking_at(at - eye), eye), 70.0)
	var only := lumas.map(func(l: Array) -> float: return l[0])
	var sorted := lumas.duplicate()
	sorted.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var mean := 0.0
	for v: float in only:
		mean += v
	print("asfalto: mínimo %.3f  média %.3f  máximo %.3f" % [only.min(), mean / maxf(only.size(), 1), only.max()])
	print("mais escuros: ", sorted.slice(0, 6).map(func(l: Array) -> String: return "s=%d (%.3f)" % [l[1], l[0]]))
	var lights := 0
	var on := 0
	for l in track.find_children("*", "Light3D", true, false):
		lights += 1
		if (l as Light3D).visible and (l as Light3D).light_energy > 0.0:
			on += 1
	print("luzes na pista: %d (acesas %d)" % [lights, on])
	for f in [PROFILE, ACCOUNT]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(f))
	quit()
