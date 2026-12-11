extends SceneTree
## Captura (com janela) a garagem em lista e a sala na tela principal, sem servidor: Estúdio (pinturas,
## peças com o que falta desativado, aura com um item que falta escolhido, decalques, engenharia),
## Piloto e Loja; e a tela inicial numa sala de mentira (os carros dos pilotos à direita), com alguém
## entrando e saindo (o feixe de luz no meio).
##   godot --path . -s res://tests/capture_garage_list.gd -- <pasta de saída> --offline

var out_dir := "user://captures"
var scene: Node
var ui: MenuUI
var net: Node

const PEOPLE := [
	["Gabi", "vega", "ff6fae", "ffd1e6", "62f0c0"],
	["Bruno", "sirius", "2440ff", "ffffff", "ff5a2a"],
	["Ana Clara", "altair", "7fd4f5", "0b1f4f", "d8f23c"],
	["Léo", "capella", "22b04a", "0c3d1c", "f2c53d"],
]


func _member(i: int) -> Dictionary:
	var p: Array = PEOPLE[i]
	var look := PlayerProfile.look_of(PlayerProfile.default_equipped())
	look["primary"] = p[2]
	look["secondary"] = p[3]
	look["accent"] = p[4]
	look["parts"] = (ShopCatalog.KITS[p[1]] as Dictionary).duplicate()
	return {"id": "p%d" % i, "name": p[0], "title": "", "level": 1 + i * 3, "ready": i % 2 == 1, "host": i == 0, "spectator": false,
		"behavior": 90, "icon": "", "banner": "", "wins": 0, "races": 1, "car": look}


func _room(ids: Array) -> Dictionary:
	var members := []
	for i: int in ids:
		members.append(_member(i))
	return {"id": "sala1", "kind": "custom", "name": "Sala da Gabi", "host": "p0", "locked": false, "state": "lobby",
		"settings": {"track": "monza", "laps": 5, "max": 10, "bots": true, "cars": 10, "difficulty": 1}, "members": members, "tour": {}}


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


func _wait(seconds: float) -> void:
	await create_timer(seconds).timeout


func _studio() -> StudioPanel:
	for c in ui.find_children("*", "StudioPanel", true, false):
		if not c.is_queued_for_deletion():
			return c
	return null


func _tile(studio: StudioPanel, locked: bool) -> StudioPanel.OptionTile:
	for t in studio._tiles():
		if t.locked == locked:
			return t
	return null


func _push(room: Dictionary) -> void:
	net.room = room
	net.message.emit("room", {"room": room})


func _run() -> void:
	var profile := root.get_node("Profile") as PlayerProfile
	PlayerProfile.save_path = "user://test_capture_garage_list.cfg"
	profile.reset_profile()
	# Metade das auras, alguns kits e algumas peças: o resto aparece desativado
	var n := 0
	for id: String in ShopCatalog.ITEMS:
		var ty := str(ShopCatalog.ITEMS[id]["type"])
		if ty in ["trail", "part", "boost", "decal", "kit", "fx"] and n % 2 == 0:
			profile.grant_item(id)
		n += 1
	profile.equip_livery("livery_aurora")
	scene = (load("res://scenes/menu/main_menu.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	current_scene = scene
	await _wait(1.5)
	ui = scene.ui
	net = root.get_node("Net")
	# --- Garagem
	ui.garage_tab = 0
	ui.show_screen("garage")
	await _wait(1.2)
	var studio := _studio()
	studio._select_category("livery")
	await _wait(1.0)
	await _snap("garagem_pinturas")
	studio._select_category("scheme")
	await _wait(0.8)
	await _snap("garagem_esquemas")
	studio._select_category("parts")
	await _wait(1.6)
	await _snap("garagem_pecas")
	studio._select_category("trail")
	await _wait(0.12)
	await _snap("garagem_aura_entrando")
	await _wait(1.0)
	var locked := _tile(studio, true)
	if locked:
		locked.grab_focus()
		locked.pressed.emit()
	await _wait(1.6)
	await _snap("garagem_aura_falta")
	studio._select_category("kit")
	await _wait(1.0)
	await _snap("garagem_kits")
	studio._select_category("decals")
	await _wait(1.4)
	await _snap("garagem_decalques")
	studio._select_category("engineering")
	await _wait(1.0)
	await _snap("garagem_engenharia")
	studio._select_category("skin")
	await _wait(0.8)
	await _snap("garagem_skin")
	(studio._squares.find_child("SkinHelp", false, false) as BaseButton).pressed.emit()
	await _wait(0.5)
	await _snap("garagem_skin_ajuda")
	ui.close_confirm()
	studio._select_category("rim")
	await _wait(1.2)
	await _snap("garagem_rodas")
	for id: String in ShopCatalog.items_of_type("fx"):
		if profile.owns(id) and not ShopCatalog.fx_colors(ShopCatalog.effect_of(id)).is_empty():
			profile.equip_fx(id)
			break
	studio._select_category("fx")
	await _wait(1.2)
	var fx_sq := studio._squares.find_child("Square_fx", false, false) as Button
	if fx_sq:
		fx_sq.pressed.emit()
	await _wait(0.6)
	await _snap("garagem_efeitos_cor")
	# Controle: o marcador segue a linha deslocada, a cruz de botões e a paleta de cores
	Retro.using_pad = true
	(load("res://scripts/ui/pad_hints.gd") as Script).call("events").emit_signal("changed")
	studio._select_category("livery")
	await _wait(0.8)
	var rows := studio._tiles().filter(func(t: StudioPanel.OptionTile) -> bool: return not t.disabled)
	if rows.size() > 6:
		(rows[5] as Control).grab_focus()
	var ev := InputEventJoypadButton.new()
	ev.button_index = JOY_BUTTON_DPAD_DOWN
	ev.pressed = true
	Input.parse_input_event(ev)
	await _wait(0.1)
	ev = ev.duplicate()
	ev.pressed = false
	Input.parse_input_event(ev)
	await _wait(0.8)
	await _snap("garagem_controle")
	var sq := studio._squares.get_child(0) as Control
	if sq:
		StudioPanel.pad_palette(sq, "Cor principal", Color.RED, profile.color_suggestions("primary"), func(_c: Color) -> void: pass, func(_c: Color) -> void: pass)
	await _wait(0.6)
	await _snap("garagem_paleta_controle")
	for pp in sq.find_children("PadPalette", "", true, false):
		(pp as Window).hide()
	await _wait(0.3)
	Retro.using_pad = false
	(load("res://scripts/ui/pad_hints.gd") as Script).call("events").emit_signal("changed")
	ui.garage_tab = 1
	ui.show_screen("garage")
	await _wait(1.8)
	await _snap("garagem_piloto")
	ui.show_screen("tickets")
	await _wait(1.2)
	await _snap("tickets")
	# --- Sala na tela principal
	net.online = true
	net.account = {"id": "p0", "name": "Gabi", "level": 3, "code": "GABI#1", "title": "", "xp": 4, "xp_next": 10}
	_push(_room([0, 1, 2]))
	ui.show_screen("home")
	await _wait(2.5)
	await _snap("inicio_sala_3")
	_push(_room([0, 1, 2, 3]))
	await _wait(0.2)
	await _snap("inicio_sala_entrando")
	await _wait(1.2)
	await _snap("inicio_sala_4")
	_push(_room([0, 2, 3]))
	await _wait(0.2)
	await _snap("inicio_sala_saindo")
	await _wait(1.2)
	await _snap("inicio_sala_saiu")
	ui.garage_tab = 0
	ui.show_screen("garage")
	await _wait(1.5)
	await _snap("garagem_na_sala")
	net.room = {}
	net.online = false
	ui.show_screen("home")
	await _wait(1.0)
	(ui.find_child("QuitButton", true, false) as BaseButton).pressed.emit()
	await _wait(0.5)
	await _snap("inicio_confirmar_sair")
	ui.close_confirm()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PlayerProfile.save_path))
	quit()
