extends SceneTree
## godot --headless --path . -s res://tests/tournament_test.gd
## Torneio, comportamento e cards de jogador.
## 1. Regras puras: pontos e desempate do torneio (Tournament), variação do comportamento e ordem
##    do grid (Behavior), ícone/banner do card no perfil (só o que a conta tem).
## 2. Com um servidor aberto pelo próprio teste (banco em arquivo, user://test_tour_host) e dois
##    clientes: a sala mostra o card e o comportamento de cada um; o anfitrião monta um torneio de
##    duas pistas; depois de cada corrida chega o placar (igual para os dois), o intervalo acaba
##    quando os dois pedem a próxima, a segunda corrida larga na segunda pista e o resultado final
##    devolve a sala ao lobby.
## 3. No mesmo torneio: cada pista com o seu horário, ambiente e clima (só o anfitrião muda, o
##    servidor corrige o que vier errado, pista sem chuva fica sem chuva), a chuva sorteada pelo
##    servidor chega igual aos dois, e os pneus limitados: 2 jogos de cada composto para 2 pistas,
##    o jogo escolhido no grid é descontado quando as luzes apagam, o saldo aparece no placar e
##    vale na corrida seguinte.

const Behavior := preload("res://scripts/net/behavior.gd")
const Tournament := preload("res://scripts/net/tournament.gd")
const PORT := 7366
const LOCAL_DIR := "user://test_tour_host"

var failures := 0
var server_pid := -1
var a: Node
var b: Node
var inbox := {"A": [], "B": []}
## Eventos da corrida (rpc "race") recebidos por cada cliente.
var events := {"A": [], "B": []}


func _check(ok: bool, msg: String) -> void:
	print(("  OK   " if ok else "  FALHA ") + msg)
	if not ok:
		failures += 1


func _initialize() -> void:
	_run.call_deferred()


func _wait(seconds: float) -> void:
	await create_timer(seconds).timeout


func _wait_for(cond: Callable, timeout: float) -> bool:
	var t := 0.0
	while not cond.call() and t < timeout:
		await create_timer(0.05).timeout
		t += 0.05
	return cond.call()


func _client(tag: String) -> Node:
	var holder := Node.new()
	holder.name = "Client" + tag
	root.add_child(holder)
	set_multiplayer(SceneMultiplayer.new(), holder.get_path())
	var n: Node = load("res://scripts/net/net.gd").new()
	n.name = "Net"
	n.account_file = "user://test_tour_%s.cfg" % tag.to_lower()
	n.auto_profile = false
	n.auto_race = false
	holder.add_child(n)
	n.message.connect(func(type: String, data: Dictionary) -> void: inbox[tag].append([type, data]))
	n.race_state.connect(func(data: Dictionary) -> void:
		if data.has("event"):
			events[tag].append(data))
	return n


## Eventos "tyres" (estoque de pneus) recebidos por um cliente.
func _tyre_events(tag: String) -> Array:
	return events[tag].filter(func(d: Dictionary) -> bool: return str(d.get("event", "")) == "tyres")


func _all(tag: String, type: String) -> Array:
	return inbox[tag].filter(func(m: Array) -> bool: return m[0] == type).map(func(m: Array) -> Dictionary: return m[1])


func _clean() -> void:
	var dir := ProjectSettings.globalize_path(LOCAL_DIR)
	if DirAccess.dir_exists_absolute(dir):
		for f in DirAccess.get_files_at(dir):
			DirAccess.remove_absolute(dir.path_join(f))
	for f in ["user://test_tour_a.cfg", "user://test_tour_b.cfg"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(f))


func _rules() -> void:
	print("== Regras do torneio ==")
	_check(Tournament.clean_tracks(["monza"]).is_empty() and Tournament.clean_tracks("x").is_empty(), "menos de 2 pistas = sem torneio")
	_check(Tournament.clean_tracks(["monza", "nao_existe", "monaco"]) == ["monza", "monaco"], "pista desconhecida fica fora da lista")
	var many := []
	for k in 12:
		many.append("monza")
	_check(Tournament.clean_tracks(many).size() == Tournament.MAX_TRACKS, "no máximo %d pistas" % Tournament.MAX_TRACKS)
	var st := Tournament.new_state(["monza", "monaco"])
	var race1 := [
		{"key": "p1", "name": "Ana", "bot": false, "pos": 1, "scored": true, "fastest": false},
		{"key": "bot:SAT", "name": "Hikari Sato", "bot": true, "pos": 2, "scored": true, "fastest": true},
		{"key": "p2", "name": "Bia", "bot": false, "pos": 3, "scored": true, "fastest": false},
		{"key": "p3", "name": "Caio", "bot": false, "pos": 4, "scored": false, "fastest": false},
	]
	var rows := Tournament.apply_round(st, race1)
	_check(rows[0]["key"] == "p1" and int(rows[0]["points"]) == 25 and int(rows[0]["gained"]) == 25, "1º lugar: 25 pontos")
	_check(rows[1]["key"] == "bot:SAT" and int(rows[1]["points"]) == 18 + Tournament.FASTEST_BONUS and rows[1]["fastest"],
		"2º com a volta mais rápida: 18 + %d (bots pontuam)" % Tournament.FASTEST_BONUS)
	_check(int(rows[3]["points"]) == 0 and int(rows[3]["last_pos"]) == 0, "quem abandonou não pontua")
	var race2 := [
		{"key": "p2", "name": "Bia", "bot": false, "pos": 1, "scored": true, "fastest": true},
		{"key": "p3", "name": "Caio", "bot": false, "pos": 2, "scored": true, "fastest": false},
		{"key": "p1", "name": "Ana", "bot": false, "pos": 3, "scored": true, "fastest": false},
		{"key": "bot:SAT", "name": "Hikari Sato", "bot": true, "pos": 4, "scored": true, "fastest": false},
	]
	rows = Tournament.apply_round(st, race2)
	# Bia 15 + 26 = 41; Ana 25 + 15 = 40; bot 19 + 12 = 31; Caio 18
	_check(rows[0]["key"] == "p2" and int(rows[0]["points"]) == 41 and int(rows[0]["prev_pos"]) == 3 and int(rows[0]["pos"]) == 1,
		"segunda corrida: Bia sobe de 3º para 1º com 41 (%s %d, antes em %d)" % [rows[0]["key"], rows[0]["points"], rows[0]["prev_pos"]])
	_check(rows[1]["key"] == "p1" and int(rows[1]["prev_points"]) == 25 and int(rows[1]["gained"]) == 15, "Ana: 25 → 40 (ganhou 15)")
	_check(int(st["round"]) == 2, "duas corridas disputadas")
	# Desempate: mesmos pontos, mais vitórias na frente
	var tie := Tournament.new_state(["monza", "monaco"])
	Tournament.apply_round(tie, [{"key": "x", "name": "X", "bot": false, "pos": 1, "scored": true, "fastest": false},
		{"key": "y", "name": "Y", "bot": false, "pos": 2, "scored": true, "fastest": true}])
	tie["rows"]["y"]["points"] = 25
	var tied := Tournament.standings(tie)
	_check(tied[0]["key"] == "x", "empate em pontos: quem tem mais vitórias fica na frente")
	_check(Tournament.prize(1, 4) == Tournament.PRIZE_PER_TRACK[0] * 4 and Tournament.prize(4, 4) == 0, "prêmio do torneio só para os 3 primeiros, por pista")
	_check(Tournament.prize(1, 4, 0) == 0, "sem pontos não há prêmio (largar e sair não paga)")
	var fresh := Tournament.new_state(["monza", "monaco"])
	var first := Tournament.apply_round(fresh, race1)
	_check(int(first[0]["prev_pos"]) >= 1 and int(first[0]["prev_pos"]) <= 4 and int(first[3]["prev_pos"]) != int(first[0]["prev_pos"]),
		"primeira corrida: a ordem de antes é a do placar zerado (cada um num lugar)")

	print("== Comportamento ==")
	_check(Behavior.of({}) == Behavior.START, "conta nova começa em %d" % Behavior.START)
	_check(Behavior.delta(0, 0, 0, true, 5) == Behavior.CLEAN_GAIN, "corrida limpa completada: +%d" % Behavior.CLEAN_GAIN)
	_check(Behavior.delta(0, 0, 0, false, 3) == 0, "abandonar sem bater: não muda")
	_check(Behavior.delta(2, 1, 1, true, 5) == -(2 * Behavior.LOSS_HUMAN + Behavior.LOSS_BOT + Behavior.LOSS_CRASH),
		"2 colisões em jogadores, 1 em bot e 1 peça arrancada: %d" % Behavior.delta(2, 1, 1, true, 5))
	_check(Behavior.delta(20, 0, 0, true, 5) == -Behavior.MAX_LOSS, "perda limitada a %d por corrida" % Behavior.MAX_LOSS)
	_check(Behavior.apply(98, 4) == Behavior.MAX and Behavior.apply(3, -30) == 0, "pontuação fica entre 0 e %d" % Behavior.MAX)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var front_ok := true
	for k in 20:
		var order := Behavior.grid_order([{"id": "ruim", "behavior": 25}, {"id": "bom", "behavior": 95}, {"id": "medio", "behavior": 60},
			{"id": "bom2", "behavior": 91}], rng)
		var ids := order.map(func(p: Dictionary) -> String: return p["id"])
		if not (ids.find("bom") < 2 and ids.find("bom2") < 2 and ids[2] == "medio" and ids[3] == "ruim"):
			front_ok = false
	_check(front_ok, "grid sem classificatória: as melhores faixas largam na frente (sorteio só dentro da faixa)")
	_check(Behavior.grid_drop(80) == 0 and Behavior.grid_drop(45) == 1 and Behavior.grid_drop(30) == 2 and Behavior.grid_drop(10) == 3,
		"com classificatória: comportamento baixo perde 1, 2 ou 3 posições")
	_check(Behavior.apply_drops(["a", "b", "c", "d"], [2, 0, 0, 0]) == ["b", "c", "a", "d"], "pole com 2 posições perdidas larga em 3º")
	_check(Behavior.apply_drops(["a", "b", "c"], [0, 0, 3]) == ["a", "b", "c"], "o último não tem para onde descer")
	_check(Behavior.apply_drops(["a", "b", "c", "d"], [1, 1, 0, 0]) == ["c", "a", "b", "d"] or Behavior.apply_drops(["a", "b", "c", "d"], [1, 1, 0, 0]) == ["c", "b", "a", "d"]
		or Behavior.apply_drops(["a", "b", "c", "d"], [1, 1, 0, 0]) == ["b", "c", "a", "d"], "dois penalizados seguidos descem os dois (%s)" % [
		Behavior.apply_drops(["a", "b", "c", "d"], [1, 1, 0, 0])])

	# O diretor de prova conta as colisões por culpa de cada piloto (servidor)
	var m := RaceManager.new()
	m.net = RaceManager.Net.SERVER
	var ea := RaceEntry.new()
	ea.code = "AAA"
	ea.is_human = true
	var eb := RaceEntry.new()
	eb.code = "BBB"
	eb.is_human = true
	var ebot := RaceEntry.new()
	ebot.code = "BOT"
	m.entries.assign([ea, eb, ebot])
	m._penalize(ea, 5.0, "COLISÃO", "Causou um acidente com BBB")
	m._penalize(ea, 5.0, "COLISÃO", "Causou um acidente com BOT")
	m._penalize(eb, 5.0, "LIMITES DE PISTA", "Saiu da pista")
	_check(ea.faults_humans == 1 and ea.faults_bots == 1 and eb.faults_humans + eb.faults_bots == 0 and ea.penalty_seconds == 10.0,
		"colisão punida conta para o culpado (1 em jogador, 1 em bot); outras penalidades não contam")
	_check(Behavior.delta(ea.faults_humans, ea.faults_bots, ea.crashes_caused, true, 5) == -(Behavior.LOSS_HUMAN + Behavior.LOSS_BOT),
		"essa corrida custaria %d pontos de comportamento" % (Behavior.LOSS_HUMAN + Behavior.LOSS_BOT))
	m.free()

	print("== Card no perfil ==")
	var p := PlayerProfile.new()
	p.mode = "server"
	p.equipped = PlayerProfile.default_equipped()
	p.equip_card("icon", "icon_gem")
	_check(str(p.equipped["card_icon"]) == "", "ícone que a conta não tem não equipa")
	p.owned["icon_gem"] = true
	p.owned["banner_aurora"] = true
	p.equip_card("icon", "icon_gem")
	p.equip_card("banner", "banner_aurora")
	_check(str(p.equipped["card_icon"]) == "icon_gem" and str(p.equipped["card_banner"]) == "banner_aurora", "ícone e banner ganhos equipam")
	p.equip_card("icon", "banner_aurora")
	_check(str(p.equipped["card_icon"]) == "icon_gem", "banner não entra no lugar do ícone")
	p.owned.erase("icon_gem")
	p.clamp_equipped()
	_check(str(p.equipped["card_icon"]) == "", "item que saiu da conta volta para o padrão")
	_check(ShopCatalog.card_art("", "icon") == "helmet" and ShopCatalog.card_art("icon_gem", "banner") == "grid"
		and ShopCatalog.card_art("banner_aurora", "banner") == "aurora", "arte do card: a do item, ou a padrão do tipo")
	var d := p.to_dict()
	var q := PlayerProfile.new()
	q.mode = "server"
	q.from_dict(d)
	_check(str(q.equipped["card_banner"]) == "banner_aurora", "card vai e volta no perfil salvo")
	p.free()
	q.free()


func _run() -> void:
	_rules()
	print("== Servidor ==")
	_clean()
	server_pid = OS.create_process(OS.get_executable_path(), ["--headless", "--path", ".", "--", "--server", "--port=%d" % PORT,
		"--host-dir=" + ProjectSettings.globalize_path(LOCAL_DIR)])
	_check(server_pid > 0, "servidor dedicado iniciado")
	await _wait(6.0)
	a = _client("A")
	b = _client("B")
	a.connect_to_server("127.0.0.1", PORT)
	b.connect_to_server("127.0.0.1", PORT)
	var ok := await _wait_for(func() -> bool: return a.online and b.online, 25.0)
	_check(ok, "os dois clientes entraram")
	if not ok:
		await _finish()
		return
	await a.request("set_name", {"name": "Alice"})
	await b.request("set_name", {"name": "Bruno"})
	_check(int(a.account.get("behavior", -1)) == Behavior.START, "a conta nova chega com comportamento %d" % Behavior.START)
	# Card: o servidor confere a posse — ícone e banner que a conta não tem voltam aos padrões
	var eq := PlayerProfile.default_equipped()
	eq["card_icon"] = "icon_cat"
	eq["card_banner"] = "banner_sakura"
	eq["edited"] = Time.get_unix_time_from_system()
	b.send_to_server("equip", {"equipped": eq})
	var r: Dictionary = await a.request("room_create", {"kind": "custom", "name": "Torneio de teste"})
	_check(r.get("ok", false), "sala criada")
	var room_id := str(r.get("room", ""))
	r = await b.request("room_join", {"id": room_id})
	_check(r.get("ok", false), "B entrou na sala")
	await _wait(0.5)
	var members: Array = (a.room as Dictionary).get("members", [])
	var mb: Dictionary = {}
	for m: Dictionary in members:
		if m["name"] == "Bruno":
			mb = m
	_check(str(mb.get("icon", "")) != "icon_cat" and str(mb.get("banner", "")) != "banner_sakura" and int(mb.get("behavior", -1)) == Behavior.START,
		"a sala mostra o card do B só com o que a conta tem (ícone %s, banner %s) e o comportamento" % [mb.get("icon", "?"), mb.get("banner", "?")])
	# Torneio: só o anfitrião monta; lista inválida não vale
	r = await b.request("room_settings", {"tournament": ["monza", "monaco"]})
	_check(not r.get("ok", true), "quem não é o anfitrião não monta o torneio")
	await a.request("room_settings", {"tournament": ["monza"]})
	await _wait(0.3)
	_check(((a.room as Dictionary)["settings"]["tournament"] as Array).is_empty(), "torneio de uma pista só é recusado (fica corrida única)")
	_check((a.room as Dictionary)["settings"].get("line_guide", false) == true, "a sala nasce com a guia de linha ideal permitida")
	await b.request("room_settings", {"line_guide": false})
	await _wait(0.3)
	_check((a.room as Dictionary)["settings"].get("line_guide", false) == true, "quem não é o anfitrião não desliga a guia de linha ideal")
	await a.request("room_settings", {"tournament": ["monaco", "sky_aerobase"], "bots": false, "laps": 3, "formation": true, "line_guide": false})
	await _wait(0.3)
	var st: Dictionary = (b.room as Dictionary)["settings"]
	_check(st.get("formation", false) == true, "a volta de aquecimento é uma opção da sala (ligada pelo anfitrião)")
	_check(st.get("line_guide", true) == false, "a guia de linha ideal é uma opção da sala (desligada pelo anfitrião)")
	_check(st["tournament"] == ["monaco", "sky_aerobase"] and st["track"] == "monaco", "torneio de 2 pistas; a pista da sala vira a primeira")
	# Horário, ambiente e clima de cada pista
	var plain := {"time_of_day": 0, "biome": 0, "weather": 0}
	_check(st.get("tournament_moods") == [plain, plain], "cada pista começa em dia, ambiente da pista e clima padrão")
	r = await b.request("room_settings", {"tournament_mood": {"index": 0, "time_of_day": 2}})
	await _wait(0.3)
	_check(not r.get("ok", true) and (a.room as Dictionary)["settings"]["tournament_moods"][0] == plain, "quem não é o anfitrião não muda o horário de uma pista")
	await a.request("room_settings", {"tournament_mood": {"index": 0, "time_of_day": 2, "weather": 1}})
	await a.request("room_settings", {"tournament_mood": {"index": 1, "time_of_day": 1, "biome": 2, "weather": 1}})
	await _wait(0.3)
	st = (b.room as Dictionary)["settings"]
	_check(st["tournament_moods"][0] == {"time_of_day": 2, "biome": 0, "weather": 1}, "pista 1 (Mônaco): noite e chuva, visto pelo outro jogador")
	_check(st["tournament_moods"][1] == {"time_of_day": 1, "biome": 2, "weather": 0}, "pista 2 (Sky Aerobase): entardecer e sakura; chuva pedida numa pista sem chuva é recusada")
	await a.request("room_settings", {"tournament_mood": {"index": 0, "time_of_day": 77, "biome": -4}})
	await a.request("room_settings", {"tournament_mood": {"index": 9, "time_of_day": 1}})
	await a.request("room_settings", {"tournament_mood": "errado"})
	await a.request("room_settings", {"weather": 9})
	await _wait(0.3)
	st = (b.room as Dictionary)["settings"]
	_check(st["tournament_moods"][0] == {"time_of_day": 2, "biome": 0, "weather": 1} and (st["tournament_moods"] as Array).size() == 2 and int(st["weather"]) == 1,
		"valores fora da faixa são corrigidos e pista que não existe é ignorada")
	# Primeira corrida
	r = await a.request("room_start")
	ok = await _wait_for(func() -> bool: return _all("A", "race_start").size() == 1 and _all("B", "race_start").size() == 1, 90.0)
	_check(ok, "primeira corrida montada para os dois")
	if not ok:
		await _finish()
		return
	var rs: Dictionary = _all("A", "race_start")[0]
	_check(rs["settings"]["track"] == "monaco" and rs["settings"].get("tour", {}).get("round", 0) == 1 and rs["settings"]["tour"]["total"] == 2,
		"largada da corrida 1 de 2 em Mônaco")
	_check((b.room as Dictionary).get("tour", {}).get("total", 0) == 2, "a sala mostra o torneio em andamento")
	var rsb: Dictionary = _all("B", "race_start")[0]
	_check(rs["settings"].get("line_guide", true) == false and rsb["settings"].get("line_guide", true) == false,
		"a largada avisa os dois jogadores de que a guia de linha ideal está desligada")
	_check(int(rs["settings"]["time_of_day"]) == 2 and int(rs["settings"].get("weather", -1)) == 1 and rs["settings"].get("rain", false) == true
		and rsb["settings"].get("rain", false) == true, "corrida 1 à noite e com chuva, igual para os dois")
	_check(rs["settings"].get("tyres") == [2, 2, 2] and rsb["settings"].get("tyres") == [2, 2, 2], "torneio de 2 pistas: cada um recebe 2 jogos de cada composto")
	var room_tyres: Dictionary = (b.room as Dictionary).get("tour", {}).get("tyres", {})
	_check(room_tyres.size() == 2 and room_tyres.get(str(a.account.get("id", ""))) == [2, 2, 2], "a sala mostra o saldo de pneus de cada conta")
	a.send_to_server("race_cmd", {"cmd": "loaded"})
	b.send_to_server("race_cmd", {"cmd": "loaded"})
	# Volta de aquecimento: o servidor avisa (com a vaga de cada carro) antes do grid
	var named := func(tag: String, kind: String) -> Array:
		return events[tag].filter(func(d: Dictionary) -> bool: return str(d.get("event", "")) == kind)
	ok = await _wait_for(func() -> bool: return not named.call("A", "formation").is_empty() and not named.call("B", "formation").is_empty(), 30.0)
	_check(ok and (named.call("A", "formation")[0].get("slots", []) as Array).size() == 2 and named.call("A", "grid").is_empty(),
		"a corrida começa pela volta de aquecimento (evento com as vagas, antes do grid)")
	var formation_at := Time.get_ticks_msec()
	# No grid: A troca o pneu de chuva pelo macio (composto inválido é ignorado); B fica com o de chuva
	await _wait(1.0)
	a.send_to_server("race_cmd", {"cmd": "start_compound", "value": 3})
	a.send_to_server("race_cmd", {"cmd": "start_compound", "value": "macio"})
	a.send_to_server("race_cmd", {"cmd": "start_compound", "value": 0})
	_check(_tyre_events("A").is_empty(), "antes de as luzes apagarem nenhum jogo é gasto")
	ok = await _wait_for(func() -> bool: return not named.call("A", "grid").is_empty(), 60.0)
	var formation_s := (Time.get_ticks_msec() - formation_at) / 1000.0
	_check(ok and formation_s > 5.0, "ninguém dirigiu: os carros são colocados nas vagas e o grid começa (%.0f s depois)" % formation_s)
	_check(_tyre_events("A").is_empty(), "a volta de aquecimento não gasta jogo de pneus (a troca de composto vale nela)")
	ok = await _wait_for(func() -> bool: return not _tyre_events("A").is_empty() and not _tyre_events("B").is_empty(), 90.0)
	_check(ok, "as luzes apagaram: o servidor avisa o estoque novo")
	if ok:
		var spent: Array = _tyre_events("B").filter(func(d: Dictionary) -> bool: return d.get("stock") == [1, 2, 2])
		_check(spent.size() == 1 and _tyre_events("B").size() == 1,
			"só o macio do A foi descontado (%s); o pneu de chuva do B não gasta nada" % [_tyre_events("B").map(func(d: Dictionary) -> Variant: return d.get("stock"))])
	await _wait(1.0)
	a.send_to_server("race_cmd", {"cmd": "quit"})
	b.send_to_server("race_cmd", {"cmd": "quit"})
	ok = await _wait_for(func() -> bool: return _all("A", "tournament").size() == 1 and _all("B", "tournament").size() == 1, 30.0)
	_check(ok, "placar do torneio chegou para os dois depois da primeira corrida")
	if not ok:
		await _finish()
		return
	var t1: Dictionary = _all("A", "tournament")[0]
	_check(int(t1["round"]) == 1 and int(t1["total"]) == 2 and not t1["final"] and t1["next"] == "sky_aerobase" and t1["track"] == "monaco",
		"placar: corrida 1 de 2, próxima pista Sky Aerobase")
	_check((t1["rows"] as Array).size() == 2 and var_to_str(t1["rows"]) == var_to_str(_all("B", "tournament")[0]["rows"]),
		"o mesmo placar para os dois (2 linhas)")
	var left := {}
	for row: Dictionary in t1["rows"]:
		left[str(row["name"])] = row.get("tyres")
	_check(left.get("Alice") == [1, 2, 2] and left.get("Bruno") == [2, 2, 2], "o placar mostra os pneus que restam a cada um (%s)" % [left])
	_check(t1.get("next_mood") == {"time_of_day": 1, "biome": 2, "weather": 0, "rain": false},
		"o placar já diz como é a próxima pista: entardecer, sakura, sem chuva (%s)" % [t1.get("next_mood")])
	_check((b.room as Dictionary).get("state", "") == "racing", "no intervalo a sala continua fechada (em corrida)")
	# Os dois pedem a próxima: o intervalo acaba antes do tempo cheio
	var t0 := Time.get_ticks_msec()
	a.send_to_server("tour_ready")
	b.send_to_server("tour_ready")
	ok = await _wait_for(func() -> bool: return _all("A", "race_start").size() == 2 and _all("B", "race_start").size() == 2, 90.0)
	var waited := (Time.get_ticks_msec() - t0) / 1000.0
	_check(ok, "segunda corrida larga sozinha (%.0f s depois do pedido)" % waited)
	_check(waited < Tournament.PODIUM_TIME + Tournament.BREAK_TIME - 2.0, "os dois prontos encurtam o intervalo")
	_check(not _all("A", "tournament_ready").is_empty(), "contagem de prontos avisada")
	if not ok:
		await _finish()
		return
	rs = _all("A", "race_start")[1]
	_check(rs["settings"]["track"] == "sky_aerobase" and rs["settings"]["tour"]["round"] == 2, "corrida 2 de 2 na Sky Aerobase")
	_check(int(rs["settings"]["time_of_day"]) == 1 and int(rs["settings"]["biome"]) == 2 and rs["settings"].get("rain", true) == false,
		"corrida 2 no entardecer, sakura e seca")
	_check(rs["settings"].get("tyres") == [1, 2, 2] and _all("B", "race_start")[1]["settings"].get("tyres") == [2, 2, 2],
		"o saldo de pneus vale na corrida seguinte (A com um macio a menos)")
	a.send_to_server("race_cmd", {"cmd": "loaded"})
	b.send_to_server("race_cmd", {"cmd": "loaded"})
	await _wait(2.0)
	a.send_to_server("race_cmd", {"cmd": "quit"})
	b.send_to_server("race_cmd", {"cmd": "quit"})
	ok = await _wait_for(func() -> bool: return _all("A", "tournament").size() == 2, 30.0)
	_check(ok, "resultado final do torneio chegou")
	if ok:
		var t2: Dictionary = _all("A", "tournament")[1]
		_check(t2["final"] and int(t2["round"]) == 2 and t2.has("prizes") and (t2["prizes"] as Dictionary).is_empty(),
			"placar final (corrida 2 de 2); ninguém pontuou, ninguém leva prêmio")
		await _wait(0.5)
		_check((a.room as Dictionary).get("state", "") == "lobby" and (a.room as Dictionary).get("tour", {}).is_empty(),
			"a sala volta para o lobby, sem torneio em andamento")
		_check(int(a.account.get("counters", {}).get("tournaments", 0)) == 1, "torneio contado na conta")
	await _finish()


func _finish() -> void:
	if server_pid > 0:
		OS.kill(server_pid)
	await _wait(0.5)
	_clean()
	print("Falhas: %d" % failures)
	quit(1 if failures > 0 else 0)
