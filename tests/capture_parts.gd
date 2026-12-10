extends SceneTree
## Capturas (com janela) das peças do carro montadas no jogo: cada variante de cada lugar vista de
## perto (as coberturas das rodas inclusive), conjuntos de peças vistos de fora, e a câmera do
## piloto, a T-cam e a do capô com cada halo/canopy e cada retrovisor.
##   godot --path . -s res://tests/capture_parts.gd -- <pasta> [lugares,separados,por,vírgula] --offline
## Os arquivos saem como <lugar>__<variante>__<vista>.png e <conjunto>__<vista>.png.

## Lugar: vistas [olho, alvo, abertura] no espaço do carro (+Z frente, +X esquerda).
const VIEWS := {
	"nose": [[Vector3(2.3, 1.5, 5.3), Vector3(0.0, 0.25, 2.2), 24.0], [Vector3(0.01, 4.6, 2.3), Vector3(0.0, 0.0, 2.31), 26.0]],
	"front_wing": [[Vector3(2.6, 1.7, 5.4), Vector3(0.0, 0.25, 2.2), 28.0], [Vector3(5.6, 0.6, 2.3), Vector3(0.0, 0.32, 2.25), 22.0]],
	"rear_wing": [[Vector3(-3.7, 2.4, -6.7), Vector3(0.0, 0.6, -2.2), 30.0], [Vector3(6.2, 0.9, -2.3), Vector3(0.0, 0.62, -2.2), 26.0]],
	"sidepods": [[Vector3(3.9, 1.7, 2.6), Vector3(0.4, 0.4, -0.5), 28.0], [Vector3(0.01, 5.0, -0.5), Vector3(0.0, 0.0, -0.51), 30.0]],
	"engine_cover": [[Vector3(-3.4, 2.7, -4.8), Vector3(0.0, 0.5, -1.3), 30.0], [Vector3(6.6, 0.9, -1.3), Vector3(0.0, 0.6, -1.3), 24.0]],
	"halo": [[Vector3(2.3, 1.7, 2.9), Vector3(0.0, 0.75, 0.2), 28.0], [Vector3(3.6, 0.85, 0.2), Vector3(0.0, 0.75, 0.2), 26.0]],
	"mirrors": [[Vector3(1.6, 1.25, 2.0), Vector3(0.42, 0.72, 0.5), 22.0], [Vector3(1.7, 1.1, -0.9), Vector3(0.45, 0.72, 0.45), 22.0]],
	"rim": [[Vector3(2.9, 0.55, 2.6), Vector3(0.83, 0.36, 1.8), 25.0]],
	"fender_front": [[Vector3(3.4, 1.5, 4.4), Vector3(0.5, 0.5, 1.2), 26.0], [Vector3(6.0, 0.8, 1.2), Vector3(0.0, 0.55, 1.2), 22.0]],
	"fender_rear": [[Vector3(3.6, 1.6, -0.2), Vector3(0.5, 0.5, -1.7), 26.0], [Vector3(6.0, 0.8, -1.7), Vector3(0.0, 0.55, -1.7), 22.0]],
}
const SET_VIEWS := [[Vector3(4.6, 2.3, 6.2), Vector3(0, 0.35, 0.2), 30.0], [Vector3(10.6, 0.9, 0.0), Vector3(0, 0.45, 0.0), 30.0],
	[Vector3(-4.4, 2.6, -6.0), Vector3(0, 0.4, -0.4), 30.0], [Vector3(0.01, 12.5, 0.0), Vector3(0, 0.0, 0.0), 30.0],
	# (a traseira de perto: 3/4, de trás, de lado e de cima)
	[Vector3(-3.4, 1.8, -5.8), Vector3(0, 0.5, -1.8), 30.0], [Vector3(0.01, 1.3, -8.5), Vector3(0, 0.5, -1.8), 26.0],
	[Vector3(7.5, 0.8, -1.7), Vector3(0, 0.5, -1.7), 24.0], [Vector3(0.01, 7.5, -1.6), Vector3(0, 0.0, -1.61), 26.0]]
## Conjuntos: os oito kits (as peças de cada um e três cores parecidas com as do carro de
## referência do kit) e o carro base.
const SETS := {
	"1_vega": [{"nose": "pointed", "front_wing": "gull", "fender_front": "petals", "sidepods": "gills", "halo": "winged",
		"engine_cover": "twin_airbox", "fender_rear": "petals", "rear_wing": "lowdf", "mirrors": "bullet", "rim": "disc"}, ["e97aa2", "fbdcec", "4fd9a3"]],
	"2_sirius": [{"nose": "hammer", "front_wing": "biplane", "fender_front": "sirius", "sidepods": "bulge", "halo": "crown",
		"engine_cover": "sharkfin", "fender_rear": "sirius", "rear_wing": "dragon", "mirrors": "bullet", "rim": "disc"}, ["3f5fe0", "eef3f8", "f0502a"]],
	"3_altair": [{"nose": "duckbill", "front_wing": "bat", "fender_front": "shell", "sidepods": "slim", "halo": "ribbed",
		"engine_cover": "spine", "fender_rear": "shell", "rear_wing": "omega", "mirrors": "bullet", "rim": "disc"}, ["6cbfe2", "1d3a52", "c6ee1a"]],
	"4_spica": [{"nose": "drill", "front_wing": "ring", "fender_front": "drop", "sidepods": "periscope", "halo": "horned",
		"engine_cover": "twing", "fender_rear": "drop", "rear_wing": "highdf", "mirrors": "bullet", "rim": "disc"}, ["f3f0e6", "cfcec8", "a7a59d"]],
	"5_antares": [{"nose": "tusks", "front_wing": "scales", "fender_front": "ribbon", "sidepods": "jet", "halo": "antares",
		"engine_cover": "antares", "fender_rear": "ribbon", "rear_wing": "twin", "mirrors": "bullet", "rim": "disc"}, ["a48bd6", "f1e9f6", "e0458f"]],
	"6_capella": [{"nose": "dragon_snout", "front_wing": "delta", "fender_front": "wave", "sidepods": "vents", "halo": "capella",
		"engine_cover": "exhaust", "fender_rear": "wave", "rear_wing": "blade", "mirrors": "bullet", "rim": "disc"}, ["3f9a48", "1b1d1c", "ecd24a"]],
	"7_rigel": [{"nose": "shark", "front_wing": "lowdf", "fender_front": "rigel", "sidepods": "scales", "halo": "rigel",
		"engine_cover": "scales", "fender_rear": "rigel", "rear_wing": "phoenix", "mirrors": "bullet", "rim": "disc"}, ["3f6b5a", "1c3a31", "8fe3a8"]],
	"8_polaris": [{"nose": "polaris", "front_wing": "polaris", "fender_front": "polaris", "sidepods": "polaris", "halo": "polaris",
		"engine_cover": "horns", "fender_rear": "polaris", "rear_wing": "butterfly", "mirrors": "bullet", "rim": "disc"}, ["d5303f", "efece4", "ffd21f"]],
	"base": [{}, ["d81e2c", "f1f2f6", "12a4e8"]],
}

var out_dir := "user://captures_parts"
var only: Array = []
var car: F1Car
var cam: RaceCamera


func _initialize() -> void:
	var args := Array(OS.get_cmdline_user_args()).filter(func(a: String) -> bool: return not a.begins_with("--"))
	if args.size() > 0:
		out_dir = args[0]
	if args.size() > 1:
		only = Array(str(args[1]).split(","))
	DirAccess.make_dir_recursive_absolute(out_dir)
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, true)
	DisplayServer.window_set_size(Vector2i(1280, 720))
	DisplayServer.window_set_position(Vector2i(0, 0))
	var scene := (load("res://scenes/test/test_track.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	car = scene.get_node("F1Car")
	cam = scene.get_node("RaceCamera")
	car.player_controlled = false
	# Sem o HUD nem a ajuda por cima das fotos
	for layer in scene.find_children("*", "CanvasLayer", true, false):
		(layer as CanvasLayer).visible = false
	_run.call_deferred()


func _shot(name: String) -> void:
	for k in 5:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png(out_dir.path_join(name + ".png"))


func _outside(view: Array) -> void:
	cam.set_mode(RaceCamera.Mode.ORBIT)
	cam.set_process(false)
	var xf := car.global_transform
	cam.global_position = xf * (view[0] as Vector3)
	cam.look_at(xf * (view[1] as Vector3))
	cam.fov = view[2]


func _apply(parts: Dictionary, colors: Array = []) -> void:
	var cfg: CarConfig = car.config.duplicate(true)
	for slot in CarPartCatalog.all_slots():
		if CarPartCatalog.variants(slot).size() > 1 and slot != "driver":
			cfg.set_part(slot, parts.get(slot, CarPartCatalog.default_variant(slot)))
	if colors.size() == 3:
		cfg.primary_color = Color(colors[0])
		cfg.secondary_color = Color(colors[1])
		cfg.accent_color = Color(colors[2])
	car.config = cfg
	for k in 6:
		await physics_frame


func _wants(what: String) -> bool:
	return only.is_empty() or what in only


func _run() -> void:
	for k in 40:
		await process_frame
	for slot: String in VIEWS:
		if not _wants(slot):
			continue
		for v in CarPartCatalog.variants(slot):
			await _apply({slot: v})
			for k in (VIEWS[slot] as Array).size():
				_outside(VIEWS[slot][k])
				await _shot("%s__%s__%d" % [slot, v, k])
		print("feito ", slot)
	if _wants("sets"):
		for name: String in SETS:
			await _apply(SETS[name][0], SETS[name][1])
			for k in SET_VIEWS.size():
				_outside(SET_VIEWS[k])
				await _shot("%s__%d" % [name, k])
		print("feito conjuntos")
	if _wants("cams"):
		# Câmeras de bordo com cada halo/canopy e cada retrovisor
		for pair in [["halo", RaceCamera.Mode.DRIVER], ["halo", RaceCamera.Mode.T_CAM], ["halo", RaceCamera.Mode.HOOD],
				["mirrors", RaceCamera.Mode.DRIVER], ["engine_cover", RaceCamera.Mode.T_CAM]]:
			var slot: String = pair[0]
			for v in CarPartCatalog.variants(slot):
				await _apply({slot: v})
				cam.set_process(true)
				cam.set_mode(pair[1])
				for k in 20:
					await process_frame
				await _shot("cam%d_%s__%s__0" % [pair[1], slot, v])
		print("feito câmeras")
	quit()
