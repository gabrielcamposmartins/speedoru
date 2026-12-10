extends SceneTree
## Captura a sala do multiplayer em vitrine (com janela, com uma sala de mentira, sem servidor): 2 e
## 4 pilotos (os carros lado a lado), 7 pilotos (a lista e o carro do escolhido) e os ajustes.
##   godot --path . -s res://tests/capture_room_stage.gd -- <pasta de saída> --offline

var out_dir := "user://captures"
var net: Node
var scene: Node
var ui: MenuUI

const PEOPLE := [
	["Gabi", "", "", "vega", "ff6fae", "ffd1e6", "62f0c0"],
	["Bruno", "icon_flame", "banner_flames", "sirius", "2440ff", "ffffff", "ff5a2a"],
	["Ana Clara", "icon_cat", "banner_sakura", "altair", "7fd4f5", "0b1f4f", "d8f23c"],
	["Léo", "icon_dragon_eye", "banner_magma", "capella", "22b04a", "0c3d1c", "f2c53d"],
	["Edu", "icon_tyre", "banner_carbon", "antares", "b79cf2", "ffffff", "ff3fa0"],
	["Mika", "icon_ghost", "banner_aurora", "rigel", "0f6b4f", "0a2b22", "8cf09a"],
	["Rafa", "", "", "polaris", "e8222e", "ffffff", "f2c53d"],
	["Dani", "", "", "spica", "f4f4f0", "c9c9d4", "e23a3a"],
]


func _member(i: int, ready: bool, host: bool, spectator := false) -> Dictionary:
	var p: Array = PEOPLE[i]
	var look := PlayerProfile.look_of(PlayerProfile.default_equipped())
	look["primary"] = p[4]
	look["secondary"] = p[5]
	look["accent"] = p[6]
	look["parts"] = (ShopCatalog.KITS[p[3]] as Dictionary).duplicate()
	return {"id": "p%d" % i, "name": p[0], "title": "", "level": 1 + i * 3, "ready": ready, "host": host, "spectator": spectator,
		"behavior": 96 - i * 9, "icon": p[1], "banner": p[2], "wins": i, "races": 4 + i, "car": look}


func _room(racers: int, watchers := 0, host := 0) -> Dictionary:
	var members := []
	for i in racers + watchers:
		members.append(_member(i, i % 2 == 0, i == host, i >= racers))
	return {"id": "sala1", "kind": "custom", "name": "Sala da Gabi", "host": "p%d" % host, "locked": false, "state": "lobby",
		"settings": {"track": "monza", "laps": 5, "max": 10, "bots": true, "cars": 10, "difficulty": 1}, "members": members, "tour": {}}


func _find_panel(node: Node) -> MultiplayerPanel:
	if node is MultiplayerPanel and not node.is_queued_for_deletion():
		return node
	for c in node.get_children():
		var found := _find_panel(c)
		if found:
			return found
	return null


func _initialize() -> void:
	var args := Array(OS.get_cmdline_user_args()).filter(func(a: String) -> bool: return not a.begins_with("--"))
	if args.size() > 0:
		out_dir = args[0]
	DirAccess.make_dir_recursive_absolute(out_dir)
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, true)
	DisplayServer.window_set_position(Vector2i(0, 0))
	DisplayServer.window_set_size(Vector2i(1600, 900))
	_run.call_deferred()


func _snap(name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out_dir, name])
	print("salvo ", name)


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _push(room: Dictionary, frames := 150) -> void:
	net.room = room
	net.message.emit("room", {"room": room})
	await _frames(frames)


func _run() -> void:
	var profile := root.get_node("Profile") as PlayerProfile
	PlayerProfile.save_path = "user://test_capture_room_stage.cfg"
	profile.reset_profile()
	profile.grant_item("kit_vega")
	for slot: String in ShopCatalog.KITS["vega"]:
		profile.equip_part(slot, str(ShopCatalog.KITS["vega"][slot]))
	profile.equip_livery("livery_aurora")
	scene = (load("res://scenes/menu/main_menu.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	current_scene = scene
	await _frames(60)
	ui = scene.ui
	net = root.get_node("Net")
	net.online = true
	net.account = {"id": "p0", "name": "Gabi", "level": 3, "code": "GABI#1", "title": "", "xp": 4, "xp_next": 10}
	net.room = _room(2)
	MultiplayerPanel.tab = "rooms"
	MultiplayerPanel.room_view = "stage"
	ui.show_screen("multiplayer")
	await _frames(20)
	var panel := _find_panel(ui)
	panel._friends = {"friends": [{"id": "amigo1", "name": "Tati", "online": true, "in_race": false}], "incoming": [], "outgoing": []}
	await _frames(160)
	await _snap("sala_b_2")
	await _push(_room(4))
	await _snap("sala_b_4")
	await _push(_room(4, 0, 1))
	await _snap("sala_b_4_convidado")
	await _push(_room(7))
	await _snap("sala_c_7")
	MultiplayerPanel.stage_pick = "p4"
	await _push(_room(7, 1))
	await _snap("sala_c_7_escolhido")
	MultiplayerPanel.room_view = "settings"
	await _push(_room(4), 40)
	await _snap("sala_ajustes")
	net.room = {}
	net.online = false
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PlayerProfile.save_path))
	quit()
