extends SceneTree
## Carro da garagem na sala do multiplayer (sem janela, sala de mentira, sem servidor): escondido na
## vitrine da sala ele fica sem colisão; o perfil que chega do servidor (setup_changed) ou entrar na sala
## com ele ainda assentando não pode fazê-lo atravessar o chão. Ao voltar para a garagem ele está na
## plataforma. (Os "RPC 'msg' on yourself is not allowed" do log são esperados: não há servidor.)
##   godot --headless --path . -s res://tests/room_garage_floor_test.gd

var failures := 0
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


func _check(ok: bool, msg: String) -> void:
	print(("  OK   " if ok else "  FALHA ") + msg)
	if not ok:
		failures += 1


func _initialize() -> void:
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


## A sala mudou (como quando chega a mensagem do servidor).
func _push(room: Dictionary) -> void:
	net.room = room
	net.message.emit("room", {"room": room})
	await _frames(6)


func _stage() -> Control:
	var panel := _find_panel(ui)
	return panel._stage if panel and is_instance_valid(panel._stage) else null


func _cars() -> int:
	var n := 0
	for c: Variant in scene._lobby_cars:
		if is_instance_valid(c) and not (c as Node).is_queued_for_deletion():
			n += 1
	return n


func _y() -> float:
	return (scene.car as F1Car).global_position.y


func _run() -> void:
	var profile := root.get_node("Profile") as PlayerProfile
	PlayerProfile.save_path = "user://test_room_floor.cfg"
	profile.reset_profile()
	root.size = Vector2i(1600, 900)
	scene = (load("res://scenes/menu/main_menu.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	current_scene = scene
	await _frames(90)
	ui = scene.ui
	var y0 := _y()
	net = root.get_node("Net")
	net.online = true
	net.account = {"id": "p0", "name": "Gabi", "level": 3, "code": "GABI#1", "title": "", "xp": 1, "xp_next": 10}
	net.room = _room(2)
	MultiplayerPanel.tab = "rooms"
	MultiplayerPanel.room_view = "stage"
	ui.show_screen("multiplayer")
	await _frames(20)
	_check(scene.lobby_mode == "row" and not scene.car.visible, "2 pilotos: a sala em fileira esconde o carro da garagem")
	# O perfil do servidor chega com a sala aberta
	profile.from_dict(profile.to_dict())
	await _frames(90)
	_check(absf(_y() - y0) < 0.02 and scene.car.freeze, "perfil do servidor na sala: o carro escondido fica no lugar (%.3f → %.3f)" % [y0, _y()])
	ui.show_screen("garage")
	await _frames(120)
	_check(scene.car.visible and absf(_y() - y0) < 0.05 and scene.car.freeze,
		"na garagem: o carro aparece assentado na plataforma (%.3f, antes %.3f)" % [_y(), y0])
	# Entrar na sala com o carro ainda assentando (engenharia acabou de mudar)
	profile.setup_changed.emit()
	await _frames(2)
	ui.show_screen("multiplayer")
	await _frames(90)
	_check(absf(_y() - y0) < 0.5 and scene.car.freeze, "entrando na sala com o carro assentando: ele não cai (%.3f)" % _y())
	ui.show_screen("garage")
	await _frames(120)
	_check(absf(_y() - y0) < 0.05 and scene.car.freeze, "e volta assentado na garagem (%.3f)" % _y())
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://test_room_floor.cfg"))
	print("Falhas: %d" % failures)
	quit(1 if failures > 0 else 0)
