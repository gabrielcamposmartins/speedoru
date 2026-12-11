extends SceneTree
## Sala do multiplayer em vitrine (sem janela, com uma sala de mentira, sem servidor): até quatro
## pilotos, os carros lado a lado na garagem com o cartão de cada um por cima; mais de quatro, a
## lista e o carro do escolhido; a troca entre os dois modos, os ajustes da sala, as ações de quem
## é e de quem não é anfitrião, e a saída. Usa um perfil de teste. (Sem servidor, os pedidos que a
## tela manda ao abrir aparecem no log como "RPC 'msg' on yourself is not allowed": é esperado.)
##   godot --headless --path . -s res://tests/room_stage_test.gd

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


func _run() -> void:
	var profile := root.get_node("Profile") as PlayerProfile
	PlayerProfile.save_path = "user://test_room_stage.cfg"
	profile.reset_profile()
	root.size = Vector2i(1600, 900)
	scene = (load("res://scenes/menu/main_menu.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	current_scene = scene
	await _frames(10)
	ui = scene.ui
	net = root.get_node("Net")
	net.online = true
	net.account = {"id": "p0", "name": "Gabi", "level": 3, "code": "GABI#1", "title": "", "xp": 1, "xp_next": 10}
	net.room = _room(3)
	MultiplayerPanel.tab = "rooms"
	MultiplayerPanel.room_view = "stage"
	ui.show_screen("multiplayer")
	await _frames(8)
	var panel := _find_panel(ui)
	_check(panel != null, "a tela do multiplayer abre")
	if panel == null:
		quit(1)
		return
	# (a lista de amigos já veio: a tela não pede de novo ao servidor de mentira)
	panel._friends = {"friends": [{"id": "amigo1", "name": "Tati", "online": true, "in_race": false}], "incoming": [], "outgoing": []}

	# --- Até quatro pilotos: os carros lado a lado
	var stage := _stage()
	_check(stage != null and panel.stage_mode == "row" and not ui._main_panel.visible and not ui._shade.visible,
		"3 pilotos: a vitrine abre no modo lado a lado e o painel grande some")
	_check(scene.lobby_mode == "row" and _cars() == 3 and not scene.car.visible, "a garagem mostra os 3 carros e esconde o do jogador")
	var cards_ok := stage.get_node_or_null("StageCard0") != null and stage.get_node_or_null("StageCard2") != null \
		and stage.get_node_or_null("StageCard3") == null and stage.get_node_or_null("StageFree3") != null
	_check(cards_ok, "um cartão por piloto e 'Vaga livre' na vaga que sobra")
	var title := stage.get_node("StageTop").find_child("StageTitle", true, false) as Label
	var count := stage.get_node("StageTop").find_child("StageCount", true, false) as Label
	_check(title != null and title.text == "SALA: Sala da Gabi" and count != null and count.text == "3/10 JOGADORES",
		"cabeçalho: nome da sala e contagem (%s | %s)" % [title.text if title else "", count.text if count else ""])
	var s0 := (stage.get_node("StageStatus0") as Control).get_child(0) as Label
	var s1 := (stage.get_node("StageStatus1") as Control).get_child(0) as Label
	_check(s0.text == "✓ PRONTO" and s1.text == "AGUARDANDO...", "estado de cada piloto: PRONTO ou AGUARDANDO...")
	_check(stage.get_node_or_null("StageCrown0") != null and stage.get_node_or_null("StageCrown1") == null, "a coroa fica sobre o cartão do anfitrião")
	await _frames(4)
	var order_ok := true
	var over_ok := true
	for i in 3:
		var card := stage.get_node("StageCard%d" % i) as Control
		var anchor: Vector2 = scene.lobby_anchor(i, "top")
		if absf(card.get_global_rect().get_center().x - anchor.x) > 3.0 or card.get_global_rect().end.y > anchor.y + 1.0:
			over_ok = false
		if i > 0 and card.position.x <= (stage.get_node("StageCard%d" % (i - 1)) as Control).position.x + 200.0:
			order_ok = false
	_check(over_ok and order_ok, "os cartões ficam sobre os carros, um ao lado do outro sem se sobrepor")
	var chip := stage.get_node("StageStatus1") as Control
	_check(chip.get_global_rect().position.y > (stage.get_node("StageCard1") as Control).get_global_rect().end.y + 80.0,
		"o estado fica embaixo do carro")
	# O carro de cada um: o do jogador vem do perfil; o dos outros, do que o servidor manda
	var other: F1Car = scene._lobby_cars[1]
	var mine: F1Car = scene._lobby_cars[0]
	_check(other.config.primary_color.is_equal_approx(Color("2440ff")) and other.config.get_part("halo") == "crown"
		and other.config.get_part("rear_wing") == "dragon", "o carro do outro piloto tem a pintura e as peças dele")
	_check(mine.config.primary_color.is_equal_approx(Color(str(profile.equipped["primary"]))), "o carro do jogador é o do perfil dele")
	var actions := stage.get_node("StageActions")
	_check(actions.get_node_or_null("StartButton") != null and (actions.get_node("StartButton") as Button).text == "INICIAR CORRIDA"
		and actions.get_node_or_null("SettingsButton") != null and actions.get_node_or_null("InviteButton") != null
		and actions.get_node_or_null("ReadyButton") != null and actions.get_node_or_null("LeaveButton") != null
		and actions.get_node_or_null("WatchButton") != null, "anfitrião: configurações, sair, só assistir, convidar, pronto e INICIAR CORRIDA")
	_check((actions.get_node("StartButton") as Button).focus_neighbor_left != NodePath(""), "controle: os botões da vitrine estão ligados pelos lados")
	# Quatro pilotos: ainda lado a lado
	await _push(_room(4))
	stage = _stage()
	_check(panel.stage_mode == "row" and _cars() == 4 and stage.get_node_or_null("StageCard3") != null, "4 pilotos: ainda lado a lado, quatro carros")

	# --- Mais de quatro: a lista e o carro do escolhido
	await _push(_room(5))
	stage = _stage()
	await _frames(4)
	_check(panel.stage_mode == "list" and scene.lobby_mode == "single" and _cars() == 0 and scene.car.visible,
		"5 pilotos: passa para a lista, os quatro carros saem e a plataforma grande volta")
	var rows := stage.get_node("StageList").find_child("Rows", true, false)
	var buttons := rows.get_children().filter(func(c: Node) -> bool: return c is Button)
	_check(buttons.size() == 5 and rows.get_child_count() == 7, "lista: uma linha por piloto e duas de 'Vaga livre'")
	_check(MultiplayerPanel.stage_pick == "p0" and (buttons[0] as Button).theme_type_variation == "PrimaryButton",
		"o escolhido começa sendo o próprio jogador")
	(buttons[3] as Button).pressed.emit()
	await _frames(8)
	stage = _stage()
	var card := stage.get_node("StageCard")
	_check(MultiplayerPanel.stage_pick == "p3" and str(card.data.get("name", "")) == "Léo"
		and scene.car.config.primary_color.is_equal_approx(Color("22b04a")) and scene.car.config.get_part("halo") == "capella",
		"clicar num piloto mostra o cartão e o carro dele")
	# Observadores não contam para o modo nem têm carro
	await _push(_room(4, 2))
	stage = _stage()
	count = stage.get_node("StageTop").find_child("StageCount", true, false) as Label
	_check(panel.stage_mode == "row" and _cars() == 4 and count.text == "4/10 JOGADORES  ·  2 OBSERVADORES",
		"4 pilotos e 2 observadores: lado a lado, com os observadores na contagem (%s)" % count.text)

	# --- Ajustes da sala e volta
	(stage.get_node("StageActions/SettingsButton") as Button).pressed.emit()
	await _frames(6)
	_check(MultiplayerPanel.room_view == "settings" and _stage() == null and ui._main_panel.visible and scene.lobby_mode == ""
		and scene.car.visible and _cars() == 0, "CONFIGURAÇÕES DA SALA: abre os ajustes no painel e a garagem volta ao normal")
	_check(scene.car.config.primary_color.is_equal_approx(Color(str(profile.equipped["primary"]))), "o carro da garagem volta a ser o do jogador")
	await _frames(4)
	_check(ui._main_panel.get_global_rect().end.x <= root.size.x + 0.5, "o painel dos ajustes cabe na tela (%d de %d)" % [int(ui._main_panel.get_global_rect().end.x), root.size.x])
	var back := panel._footer.get_node_or_null("StageButton") as Button
	_check(back != null and panel.find_child("TrackCarousel", true, false) != null, "os ajustes têm a pista e o botão VER A SALA")
	if back:
		back.pressed.emit()
	await _frames(6)
	_check(MultiplayerPanel.room_view == "stage" and _stage() != null and scene.lobby_mode == "row", "VER A SALA volta à vitrine")

	# --- Quem não é anfitrião
	var guest := _room(3, 0, 1)
	(guest["members"][0] as Dictionary)["ready"] = false
	await _push(guest)
	stage = _stage()
	actions = stage.get_node("StageActions")
	_check(actions.get_node_or_null("StartButton") == null and actions.get_node_or_null("ReadyButton") != null
		and (actions.get_node("ReadyButton") as Button).theme_type_variation == "PrimaryButton"
		and (actions.get_node("ReadyButton") as Button).text == "MARCAR PRONTO",
		"quem não é anfitrião não tem INICIAR CORRIDA; o destaque é MARCAR PRONTO")
	# Servidor antigo (não manda o carro): o carro padrão, sem erro
	var old := _room(2, 0, 1)
	(old["members"][1] as Dictionary).erase("car")
	await _push(old)
	var def: F1Car = scene._lobby_cars[1]
	_check(is_instance_valid(def) and def.config.get_part("halo") == CarPartCatalog.default_variant("halo"), "sem o carro na mensagem (servidor antigo): carro padrão")

	# --- Sair
	await _push({})
	_check(_stage() == null and scene.lobby_mode == "" and scene.car.visible and ui._main_panel.visible, "sair da sala: a vitrine some e a lista de salas volta")
	await _push(_room(2))
	_check(_stage() != null and MultiplayerPanel.room_view == "stage", "entrar numa sala abre a vitrine")
	ui.show_screen("home")
	await _frames(6)
	_check(scene.lobby_mode == "row" and _cars() == 2 and ui._shade.visible and scene.lobby_shift > 0.0,
		"tela inicial ainda na sala: os carros da sala ficam, à direita da tela")
	_check(ui._room_tags.get_child_count() == 2, "tela inicial: o nome de cada piloto sobre o carro (%d)" % ui._room_tags.get_child_count())
	# Alguém entra: os outros não mudam de vaga e o novo ganha o feixe de luz
	var first: F1Car = scene._lobby_cars[0]
	var second: F1Car = scene._lobby_cars[1]
	await _push(_room(3))
	_check(scene._lobby_cars[0] == first and scene._lobby_cars[1] == second and is_instance_valid(scene._lobby_cars[2]),
		"entrou um piloto: os que estavam ficam nas vagas deles")
	_check(scene.get_node_or_null("LobbyBeam2") != null, "quem entra ganha o feixe de luz")
	_check("entrou" in ui._toast.text, "aviso de quem entrou: %s" % ui._toast.text)
	# Sai o do meio: a vaga dele fica livre e os outros continuam onde estavam
	var third: F1Car = scene._lobby_cars[2]
	var room := _room(3)
	(room["members"] as Array).remove_at(1)
	await _push(room)
	_check(scene.get_node_or_null("LobbyBeam1") != null, "quem sai também tem o feixe de luz")
	await create_timer(0.4).timeout
	_check(scene._lobby_cars[0] == first and scene._lobby_cars[2] == third and not is_instance_valid(scene._lobby_cars[1]),
		"saiu um piloto: a vaga dele fica livre, os outros não se mexem")
	_check("saiu" in ui._toast.text, "aviso de quem saiu: %s" % ui._toast.text)
	ui.show_screen("garage")
	await _frames(6)
	_check(scene.lobby_mode == "" and scene.car.visible and _cars() == 0, "na garagem fica só o carro do jogador")
	ui.show_screen("home")
	await _frames(6)
	_check(scene.lobby_mode == "row" and _cars() == 2, "de volta ao início, a sala de novo")
	await _push({})
	_check(scene.lobby_mode == "" and scene.car.visible and _cars() == 0, "saiu da sala: só o carro do jogador")
	net.room = {}
	net.online = false
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PlayerProfile.save_path))
	print("Falhas: %d" % failures)
	quit(1 if failures > 0 else 0)
