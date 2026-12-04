extends SceneTree
## Capturas das câmeras de bordo (com janela):
##   godot --path . -s res://tests/capture_onboard.gd -- <pasta> [prefixo]
## Na pista de teste, com o volante virado: T-Cam, piloto (1ª pessoa) e capô, cada uma de frente
## (as mãos e o volante têm de aparecer), a do piloto olhando para o retrovisor, e uma vista de
## perto das rodas. Salva <prefixo>_tcam.png, _piloto.png, _capo.png, _piloto_espelho.png e
## _rodas.png.

var out_dir := "user://captures"
var prefix := "bordo"
var car: F1Car
var cam: RaceCamera
var t := 0.0
var steps := [
	[2.5, "mode", RaceCamera.Mode.T_CAM],
	[3.6, "shot", "tcam"],
	[3.7, "mode", RaceCamera.Mode.DRIVER],
	[4.8, "shot", "piloto"],
	[4.9, "mode", RaceCamera.Mode.HOOD],
	[6.0, "shot", "capo"],
	[6.1, "mode", RaceCamera.Mode.DRIVER],
	[6.2, "press", "look_back"],
	[7.2, "shot", "piloto_espelho"],
	[7.3, "release", "look_back"],
	[7.4, "stop", null],
	[10.2, "mode", RaceCamera.Mode.ORBIT],
	[10.3, "orbit", Vector3(2.2, 0.05, 3.2)],
	[11.2, "shot", "rodas"],
	[11.3, "quit", null],
]
var index := 0


func _initialize() -> void:
	var args := Array(OS.get_cmdline_user_args()).filter(func(a: String) -> bool: return not a.begins_with("--"))
	if args.size() > 0:
		out_dir = args[0]
	if args.size() > 1:
		prefix = args[1]
	DirAccess.make_dir_recursive_absolute(out_dir)
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, true)
	DisplayServer.window_set_position(Vector2i(0, 0))
	DisplayServer.window_set_size(Vector2i(1600, 900))
	var scene := (load("res://scenes/test/test_track.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	car = scene.get_node("F1Car")
	cam = scene.get_node("RaceCamera")
	car.player_controlled = false


func _process(delta: float) -> bool:
	t += delta
	if index < 11:
		car.throttle_input = 1.0 if car.speed_kmh < 120.0 else 0.25
		# Volante virado de um lado para o outro: as mãos têm de acompanhar
		car.steer_input = 0.22 * sin(t * 1.6)
	while index < steps.size() and t >= steps[index][0]:
		var step: Array = steps[index]
		index += 1
		match step[1]:
			"mode":
				cam.set_mode(step[2])
			"press":
				Input.action_press(step[2])
			"release":
				Input.action_release(step[2])
			"stop":
				car.throttle_input = 0.0
				car.brake_input = 1.0
				car.steer_input = 0.0
			"orbit":
				cam._orbit_yaw = step[2].x
				cam._orbit_pitch = step[2].y
				cam._orbit_distance = step[2].z
				cam._orbit_idle = 0.0
			"shot":
				root.get_texture().get_image().save_png(out_dir.path_join("%s_%s.png" % [prefix, step[2]]))
				print("salvo %s  volante %.2f  vel=%.0f" % [step[2], car.steer_input, car.speed_kmh])
			"quit":
				return true
	return false
