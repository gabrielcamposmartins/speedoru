extends SceneTree
## Capturas de comparação (com janela, fora da bateria de testes): as mesmas câmeras em qualquer
## pista, para comparar antes × depois de mudanças de luz, clima e reflexo no chão.
##   godot --path . -s res://tests/ajustes_shots.gd -- <pasta> <pista> [horário] [clima] [prefixo] --offline
## horário: 0 dia, 1 entardecer, 2 noite. clima: 0 seco, 1 chuva. Salva <prefixo>_<pista>_<vista>.png.

var scene: Node3D
var track: RaceTrack
var cam: Camera3D
var out_dir := ""
var prefix := "antes"
var track_id := "monza"
const PROFILE := "user://test_ajustes_shots_profile.cfg"
const ACCOUNT := "user://test_ajustes_shots_account.cfg"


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
	RaceSettings.time_of_day = int(args[2]) if args.size() > 2 and args[2].is_valid_int() else 0
	var wet: bool = args.size() > 3 and str(args[3]) == "1"
	_set_weather(wet)
	prefix = args[4] if args.size() > 4 else "antes"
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
	scene = (load(RaceSettings.track_scene(track_id)) as PackedScene).instantiate()
	root.add_child(scene)
	track = scene.get_node("Track")
	_run.call_deferred()


## Sem HUD nem rádio: só o cenário (o HUD nasce depois da pista, então repete a cada captura).
func _hide_ui() -> void:
	for layer in root.find_children("*", "CanvasLayer", true, false):
		(layer as CanvasLayer).visible = false


## Clima da captura: fixo (sem sorteio).
func _set_weather(wet: bool) -> void:
	RaceSettings.force_rain = 1 if wet else 0


func _at_track(s: float, lateral: float, height: float, look_ahead: float, look_h := 1.0) -> Transform3D:
	var p := track.path
	var f := p.frame_at(s, lateral, height)
	var target := p.frame_at(s + look_ahead, 0.0, look_h).origin
	return Transform3D(Basis.looking_at(target - f.origin), f.origin)


func _shot(name: String, xf: Transform3D, fov := 70.0) -> void:
	cam.global_transform = xf
	cam.fov = fov
	for k in 30:
		await process_frame
		_hide_ui()
	await process_frame
	var img := root.get_viewport().get_texture().get_image()
	img.save_png(out_dir.path_join("%s_%s_%s.png" % [prefix, track_id, name]))
	print("captura: ", name)


func _run() -> void:
	while not track.is_built:
		await process_frame
	_hide_ui()
	cam = Camera3D.new()
	cam.far = 12000.0
	scene.add_child(cam)
	cam.current = true
	var outline := scene.get_node_or_null("RaceCamera/Outline")
	if outline:
		outline.reparent(cam, false)
	for k in 90:
		await process_frame
	var length := track.path.length
	# Altura de câmera de perseguição no grid, em três pontos da volta e uma vista mais alta
	await _shot("grid", _at_track(-45.0, 0.0, 2.2, 60.0))
	await _shot("baixa", _at_track(-20.0, 1.5, 0.9, 40.0, 0.4))
	await _shot("p25", _at_track(length * 0.25, 0.0, 2.2, 70.0))
	await _shot("p50", _at_track(length * 0.5, 0.0, 2.2, 70.0))
	await _shot("p75", _at_track(length * 0.75, 0.0, 2.2, 70.0))
	await _shot("alta", _at_track(length * 0.1, -6.0, 14.0, 90.0))
	for path in [PROFILE, ACCOUNT]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	quit()
