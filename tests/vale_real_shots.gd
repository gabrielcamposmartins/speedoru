extends SceneTree
## Capturas de tela do Circuito Vale Real para conferência visual (com janela, não entra na bateria
## de testes):
##   godot --path . -s res://tests/vale_real_shots.gd -- <pasta de saída> [horário] [prefixo] [só,estes] --offline
## Gera a pista e salva PNGs dos sete setores do desenho de conceito (largada com a Arquibancada Real,
## Floresta do Vale, Ponte da Cascata, Portão do Castelo, Túnel da Mina, Vila do Mercado e a Reta dos
## Cavaleiros com o castelo ao fundo) e de cada peça de perto: o Arco da Largada, a cachoeira, o lago,
## o castelo, a boca e o interior da mina, a Torre do Relógio, uma estátua, o moinho, as barreiras e
## vistas do alto; e os detalhes do tema ao longo da volta (RoyalDetails.SITES: "d_<nome>" de quem
## chega pela pista e "d_<nome>_alto"). O 4º argumento (nomes separados por vírgula; "d_*" = todos
## os que começam assim) captura só esses.

const RoyalDetails := preload("res://scripts/track/royal_details.gd")

var scene: Node3D
var track: RaceTrack
var cam: Camera3D
var out_dir := ""
var prefix := "vr"
var only: PackedStringArray = []
const PROFILE := "user://test_vale_shots_profile.cfg"
const ACCOUNT := "user://test_vale_shots_account.cfg"


func _initialize() -> void:
	# Nem a conta do jogador nem o servidor de verdade: com janela o Net conectaria sozinho (rode com
	# --offline) e regravaria o account.cfg do jogador
	var net := root.get_node_or_null("Net")
	if net:
		net.account_file = ACCOUNT
		net.server_host = "127.0.0.1"
		net.server_port = 9
	var args := Array(OS.get_cmdline_user_args()).filter(func(a: String) -> bool: return not a.begins_with("--"))
	out_dir = args[0] if args.size() > 0 else OS.get_user_data_dir()
	RaceSettings.time_of_day = int(args[1]) if args.size() > 1 and args[1].is_valid_int() else 0
	prefix = args[2] if args.size() > 2 and not args[2].begins_with("--") else "vr"
	if args.size() > 3:
		only = args[3].split(",", false)
	RaceSettings.track = "vale_real"
	RaceSettings.mode = RaceSettings.Mode.PRACTICE
	RaceSettings.skip_menu = true
	var profile := root.get_node_or_null("Profile") as PlayerProfile
	if profile:
		PlayerProfile.save_path = PROFILE
		profile.reset_profile()
	DirAccess.make_dir_recursive_absolute(out_dir)
	scene = (load("res://scenes/tracks/vale_real.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	track = scene.get_node("Track")
	_run.call_deferred()


## Câmera em s (m) da pista, deslocada (lateral, altura, para trás) e olhando para um ponto.
func _at_track(s: float, lateral: float, height: float, back: float, look_ahead: float, look_lat := 0.0, look_h := 1.0) -> Transform3D:
	var p := track.path
	var f := p.frame_at(s - back, lateral, height)
	var target := p.frame_at(s + look_ahead, look_lat, look_h).origin
	return Transform3D(Basis.looking_at(target - f.origin), f.origin)


func _look(eye: Vector3, at: Vector3) -> Transform3D:
	return Transform3D(Basis.looking_at(at - eye), eye)


func _shot(shot_name: String, xf: Transform3D, fov := 70.0) -> void:
	if not _wanted(shot_name):
		return
	cam.global_transform = xf
	cam.fov = fov
	# Nada de HUD nem do rádio do engenheiro por cima da imagem
	for layer in root.find_children("*", "CanvasLayer", true, false):
		(layer as CanvasLayer).visible = false
	for k in 25:
		await process_frame
	var img := root.get_viewport().get_texture().get_image()
	img.save_png(out_dir.path_join("%s_%s.png" % [prefix, shot_name]))
	print("captura: ", shot_name)


func _wanted(shot_name: String) -> bool:
	if only.is_empty():
		return true
	for o in only:
		if o == shot_name or (o.ends_with("*") and shot_name.begins_with(o.trim_suffix("*"))):
			return true
	return false


func _run() -> void:
	while not track.is_built:
		await process_frame
	for n in ["HUD"]:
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
	for k in 60:
		await process_frame
	var p := track.path
	var w := RoyalWorld.of(track)
	var mid := p.bounds().get_center()
	var center := Vector3(mid.x, 20.0, mid.y)
	var bridge := (w.span("bridge").x + w.span("bridge").y) * 0.5
	var gate := w.at("gate")
	var tunnel := w.span("tunnel")
	var village := w.span("village")
	var statues := w.span("statues")
	var castle := Vector3(w.castle_center.x, w.castle_base + 30.0, w.castle_center.y)
	var pool := Vector3(w.pool_center.x, w.water_level, w.pool_center.y)
	var lake := Vector3(w.lake_center.x, w.water_level, w.lake_center.y)
	# Os sete setores, como no desenho de conceito
	await _shot("1_largada", _at_track(-70.0, 0.0, 2.6, 0.0, 80.0, 0.0, 3.0))
	await _shot("2_floresta", _at_track(w.span("Esses da Floresta (2)").x, 0.0, 2.6, 0.0, 90.0, 0.0, 2.0))
	await _shot("3_ponte", _at_track(bridge - 110.0, 0.0, 2.6, 0.0, 110.0, 0.0, 2.0))
	await _shot("4_portao", _at_track(gate - 70.0, 0.0, 2.6, 0.0, 70.0, 0.0, 5.0))
	await _shot("5_mina", _at_track(tunnel.x + 120.0, 0.0, 2.4, 0.0, 70.0, 0.0, 2.0), 75.0)
	await _shot("6_vila", _at_track(village.x + 190.0, 0.0, 2.6, 0.0, 90.0, 0.0, 3.0))
	await _shot("7_cavaleiros", _at_track(statues.x + 10.0, 0.0, 2.6, 0.0, 120.0, 0.0, 4.0))
	# De perto
	await _shot("arco", _at_track(-34.0, 1.0, 2.4, 0.0, 34.0, 0.0, 7.0), 75.0)
	await _shot("grid_lado", _look(p.frame_at(-90.0, -22.0, 8.0).origin, p.frame_at(-10.0, 10.0, 5.0).origin), 70.0)
	await _shot("boxes", _look(p.frame_at(-150.0, 14.0, 7.0).origin, p.frame_at(-60.0, -30.0, 3.0).origin), 70.0)
	await _shot("reta_real", _at_track(120.0, 0.0, 2.6, 0.0, 200.0, 0.0, 6.0))
	await _shot("cerca", _look(p.frame_at(700.0, -2.0, 1.5).origin, p.frame_at(716.0, -9.5, 0.8).origin), 60.0)
	await _shot("floresta2", _at_track(w.span("Esses da Floresta (4)").x, 0.0, 2.6, 0.0, 90.0, 0.0, 2.0))
	var down := w.river[int(w.river.size() * 0.66)]
	var up_river := w.river[int(w.river.size() * 0.22)]
	await _shot("ponte_lado", _look(Vector3(down.x, w.water_level + 2.6, down.y) + Vector3(6.0, 0.0, 4.0), p.frame_at(bridge, 0.0, -2.0).origin), 70.0)
	await _shot("ponte_lado2", _look(Vector3(up_river.x, w.water_level + 7.0, up_river.y) + Vector3(10.0, 0.0, 10.0), p.frame_at(bridge, 0.0, -2.0).origin), 60.0)
	await _shot("ponte_cima", _at_track(bridge - 30.0, 0.0, 2.6, 0.0, 60.0, 0.0, 2.0))
	await _shot("cascata", _look(p.frame_at(bridge, 6.0, 3.2).origin, pool + Vector3.UP * 12.0), 60.0)
	await _shot("cascata_perto", _look(pool - Vector3(w.upstream.x, 0.0, w.upstream.y) * 55.0 + Vector3.UP * 9.0, pool + Vector3.UP * 12.0), 65.0)
	await _shot("lago", _look(p.frame_at(bridge, -6.0, 3.2).origin, lake), 60.0)
	await _shot("lago_alto", _look(lake + Vector3(60.0, 70.0, 90.0), lake), 65.0)
	await _shot("portao_perto", _at_track(gate - 26.0, 0.0, 2.6, 0.0, 26.0, 0.0, 7.0), 75.0)
	await _shot("portao_lado", _look(p.frame_at(gate - 44.0, -5.0, 14.0).origin, p.frame_at(gate, 4.0, 7.0).origin), 70.0)
	await _shot("portao_saida", _at_track(gate + 60.0, 0.0, 4.0, 0.0, -60.0, 0.0, 7.0), 70.0)
	await _shot("grampo_castelo", _at_track(w.span("Grampo do Castelo").x - 40.0, 0.0, 2.6, 0.0, 60.0, 0.0, 6.0))
	await _shot("castelo", _look(p.frame_at(w.span("Grampo do Castelo").x, 0.0, 6.0).origin, castle), 55.0)
	await _shot("castelo_perto", _look(castle + Vector3(110.0, 26.0, 130.0), castle + Vector3.UP * 8.0), 60.0)
	# A casa do portão do castelo, a calçada e o burgo (do lado do Grampo do Castelo)
	var seen := p.frame_at(float(w.data["castle"]["s"]), 0.0, 0.0).origin
	var to_seen := Vector3(seen.x - castle.x, 0.0, seen.z - castle.z).normalized()
	await _shot("castelo_portao", _look(castle + to_seen * 120.0 + Vector3.UP * 6.0, castle + to_seen * 50.0), 60.0)
	await _shot("castelo_burgo", _look(castle + to_seen * 130.0 + to_seen.cross(Vector3.UP) * 60.0 + Vector3.UP * 40.0, castle + to_seen * 55.0), 60.0)
	await _shot("portao_guarda", _at_track(gate - 62.0, 0.0, 2.6, 0.0, 60.0, 0.0, 6.0), 72.0)
	await _shot("mina_boca", _at_track(tunnel.x - 60.0, 0.0, 2.8, 0.0, 60.0, 0.0, 4.0), 68.0)
	await _shot("mina_boca_lado", _look(p.frame_at(tunnel.x - 46.0, 30.0, 12.0).origin, p.frame_at(tunnel.x + 10.0, 0.0, 4.0).origin), 65.0)
	await _shot("mina_dentro", _at_track(tunnel.x + 40.0, 3.0, 2.2, 0.0, 30.0, -8.0, 1.5), 75.0)
	await _shot("mina_saida", _at_track(tunnel.y - 70.0, 0.0, 2.6, 0.0, 70.0, 0.0, 3.0), 70.0)
	await _shot("mina_morro", _look(p.frame_at(tunnel.x - 90.0, -60.0, 42.0).origin, p.frame_at(tunnel.x + 60.0, 0.0, 6.0).origin), 65.0)
	await _shot("chicane", _at_track(w.span("Chicane do Mercado (esq.)").x - 50.0, 0.0, 2.6, 0.0, 60.0, 0.0, 3.0))
	await _shot("relogio", _at_track(w.at("clock") - 46.0, 0.0, 2.6, 0.0, 46.0, 9.0, 14.0), 72.0)
	await _shot("vila_lado", _look(p.frame_at(village.x + 300.0, -3.0, 2.0).origin, p.frame_at(village.x + 318.0, 12.0, 3.5).origin), 70.0)
	await _shot("vila_alto", _look(p.frame_at(village.x + 240.0, -40.0, 32.0).origin, p.frame_at(village.x + 310.0, 0.0, 2.0).origin), 65.0)
	# A feira e as casas de perto, a pracinha do chafariz, o poço, a capela e a segunda fila
	var clock := w.at("clock")
	await _shot("vila_feira", _look(p.frame_at(clock + 140.0, 3.0, 2.2).origin, p.frame_at(clock + 152.0, -12.0, 2.4).origin), 75.0)
	await _shot("vila_casas", _look(p.frame_at(clock + 60.0, -3.0, 2.4).origin, p.frame_at(clock + 78.0, 14.0, 5.0).origin), 75.0)
	await _shot("vila_chafariz", _look(p.frame_at(clock + 6.0, 0.0, 3.0).origin, p.frame_at(clock + 26.0, 18.0, 2.0).origin), 70.0)
	await _shot("vila_poco", _look(p.frame_at(clock + 76.0, 2.0, 3.0).origin, p.frame_at(clock + 94.0, -18.0, 2.0).origin), 70.0)
	await _shot("vila_capela", _look(p.frame_at(clock + 166.0, 4.0, 3.0).origin, p.frame_at(clock + 198.0, -22.0, 8.0).origin), 75.0)
	await _shot("vila_capela_alto", _look(p.frame_at(clock + 170.0, 16.0, 24.0).origin, p.frame_at(clock + 198.0, -24.0, 5.0).origin), 70.0)
	await _shot("vila_fundos", _look(p.frame_at(clock + 250.0, 62.0, 16.0).origin, p.frame_at(clock + 290.0, 20.0, 3.0).origin), 70.0)
	await _shot("esse_vale", _at_track(w.span("Esse do Vale (esq.)").x - 30.0, 0.0, 2.6, 0.0, 120.0, 0.0, 2.0))
	await _shot("colheita", _at_track(w.span("Reta da Colheita").x + 80.0, 0.0, 2.6, 0.0, 150.0, 4.0, 3.0))
	await _shot("moinho", _at_track(w.span("Subida do Moinho").x + 40.0, 0.0, 2.6, 0.0, 150.0, 30.0, 10.0))
	await _shot("grampo_moinho", _at_track(w.span("Grampo do Moinho").x - 30.0, 0.0, 2.6, 0.0, 60.0, 0.0, 3.0))
	await _shot("bandeiras", _at_track(w.span("Reta das Bandeiras").x + 60.0, 0.0, 2.6, 0.0, 200.0, 0.0, 3.0))
	await _shot("coroa", _at_track(w.span("Curva da Coroa").x - 30.0, 0.0, 2.6, 0.0, 90.0, 0.0, 3.0))
	await _shot("estatua", _look(p.frame_at(statues.x + 40.0, -2.0, 2.4).origin, p.frame_at(statues.x + 58.0, 11.0, 6.0).origin), 70.0)
	await _shot("estatua_perto", _look(p.frame_at(statues.x + 50.0, 4.0, 5.0).origin, p.frame_at(statues.x + 58.0, 12.0, 6.5).origin), 62.0)
	await _shot("muro", _look(p.frame_at(statues.x + 100.0, -3.0, 1.4).origin, p.frame_at(statues.x + 112.0, 10.0, 0.8).origin), 60.0)
	await _shot("arquibancada", _look(p.frame_at(-40.0, -9.0, 5.0).origin, p.frame_at(20.0, 22.0, 7.0).origin), 70.0)
	# Os detalhes do tema ao longo da volta: de quem chega pela pista e de cima
	for e: Array in RoyalDetails.SITES:
		var ds: float = e[1]
		var side: int = e[2]
		var di := p.index_at(ds)
		var at := p.points[di] + p.lefts[di] * side * (track.structure_extent(di, side) + float(e[3]) + 5.0)
		await _shot("d_%s" % e[0], _look(p.frame_at(ds - 40.0, -side * 2.0, 2.6).origin, at + Vector3.UP * 2.5), 70.0)
		await _shot("d_%s_alto" % e[0], _look(p.frame_at(ds - 24.0, -side * 5.0, 15.0).origin, at + Vector3.UP * 1.0), 70.0)
	var flags := w.span("Reta das Bandeiras")
	await _shot("d_torneio_reta", _at_track(flags.x + 40.0, 0.0, 2.6, 0.0, 200.0, 0.0, 3.0))
	await _shot("d_torneio_lica", _look(p.frame_at(4215.0, 3.0, 4.0).origin, p.frame_at(4250.0, -28.0, 2.0).origin), 70.0)
	await _shot("d_torneio_tendas", _look(p.frame_at(4300.0, 2.0, 3.0).origin, p.frame_at(4335.0, -30.0, 2.0).origin), 70.0)
	await _shot("d_coroa_reta", _at_track(flags.y - 150.0, 0.0, 2.6, 0.0, 150.0, 30.0, 6.0))
	await _shot("d_trigal_reta", _at_track(w.span("Reta da Colheita").x + 60.0, 0.0, 2.6, 0.0, 150.0, -10.0, 3.0))
	await _shot("d_forja_reta", _at_track(w.span("Reta da Colheita").y - 60.0, 0.0, 2.6, 0.0, 90.0, -8.0, 3.0))
	await _shot("alto", _look(center + Vector3(-900.0, 1300.0, 500.0), center), 65.0)
	await _shot("alto_norte", _look(castle + Vector3(260.0, 260.0, 700.0), castle + Vector3(0.0, -40.0, 200.0)), 65.0)
	await _shot("alto_sul", _look(p.frame_at(village.x + 200.0, 0.0, 0.0).origin + Vector3(420.0, 320.0, 60.0), p.frame_at(village.x + 200.0, 0.0, 0.0).origin), 65.0)
	print("capturas prontas")
	for f in [PROFILE, ACCOUNT]:
		if FileAccess.file_exists(f):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(f))
	quit(0)
