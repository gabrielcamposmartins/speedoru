class_name RaceSession
extends Node
## Uma corrida em rede rodando no servidor dedicado (servidor autoritativo).
##
## A cena do circuito roda dentro de um SubViewport com mundo 3D próprio (cada sala tem a sua
## física, sem interferir nas outras). O RaceManager em modo SERVER monta o grid com os humanos
## (carros com o visual e a engenharia das contas) e bots; aqui chegam as entradas dos jogadores,
## saem os instantâneos (30/s), o estado da prova (5/s) e os acontecimentos; no fim, os resultados
## voltam ao GameServer, que paga e registra.
##
## Comandos dos jogadores (predição no cliente, NetRaceClient): cada comando tem um número de
## sequência, um por passo de física do cliente, e entra numa fila. Cada passo do servidor
## corresponde a UM número (_step_seq, normalmente +1 por passo): o servidor aplica o comando com
## esse número. Se ele ainda não chegou (a rede engasgou), repete o último e o número passa assim
## mesmo; quando o atrasado chega, já ficou para trás (só as ações de toque e os pedais mais novos
## valem). Cada instantâneo leva, só para o jogador, o "ack" = número do passo: o passo do cliente
## que corresponde ao estado do carro no servidor — o cliente compara com o que previu para aquele
## passo e corrige o carro.
## O relógio do cliente e o do servidor não andam juntos: um quadro longo (> max_physics_steps_per_frame
## passos) faz o jogo perder passos, e o servidor também. Por isso o número acompanha a chegada dos
## comandos: a folga (o comando mais novo que chegou menos o número do passo) é medida a cada passo,
## e um percentil baixo da última janela (SLACK_WINDOW) é a folga do jogador. Ela vai no instantâneo
## de cada um e o cliente a mantém entre NetRaceClient.SLACK_LOW e SLACK_HIGH andando um pouco mais
## rápido ou mais devagar (1 ou 2 passos por segundo, sem o jogador perceber). Segurar ou pular o
## número aqui move o carro do servidor um passo inteiro (~0,7 m a 300 km/h, um tranco na correção),
## então só acontece fora disso: folga abaixo de SLACK_MIN (os comandos chegam depois do passo
## deles) segura o número um passo; acima de SLACK_MAX (atrás) pula um. Descompasso grande
## (SLACK_RESYNC) realinha de uma vez.
## Cada comando traz também os INPUT_REDUNDANCY anteriores (NetProtocol): o que se perdeu ou chegou
## fora de ordem entra na fila pelo pacote seguinte, sem precisar repetir o último.
##
## Votações (comando "vote" {kind, yes}; uma de cada vez; aprovam com a maioria dos humanos ainda
## na corrida em até VOTE_TIME s):
## * "restart": a corrida é descartada (sem resultado nem prêmio) e o GameServer larga uma nova
##   com a mesma sala (restart_requested);
## * "pause": a física do mundo da sala e a corrida param (os carros congelam onde estão);
## * "resume" (só pausado): retoma depois de RESUME_DELAY s de contagem. A pausa também acaba
##   sozinha depois de PAUSE_MAX s.

signal finished(results: Array)
signal restart_requested

const LOAD_TIMEOUT := 45.0
## Depois que o primeiro humano termina, os outros têm esse tempo (s) para cruzar a linha.
const FINISH_TIMEOUT := 150.0
const END_DELAY := 5.0
## Duração de uma votação (s).
const VOTE_TIME := 30.0
const VOTE_KINDS := ["restart", "pause", "resume"]
## Pausa: duração máxima (s) e a contagem antes de retomar (s).
const PAUSE_MAX := 180.0
const RESUME_DELAY := 3.0

var server: GameServer
var room_id := ""
var settings := {}
## [{id, name, peers, profile}]
var players: Array = []
## Observadores: [{id, name}] — recebem a largada, os instantâneos e o estado da prova, sem carro.
var spectators: Array = []
var manager: RaceManager
var viewport: SubViewport

## Fila de comandos por conta (os mais novos no fim), o último aplicado, a sequência dele e o
## número do passo atual (ver acima).
var _inputs := {}
var _queues := {}
var _applied_seq := {}
var _step_seq := {}
var _last_counts := {}
## Folga (ver acima): o comando mais novo que chegou de cada conta, as folgas da janela (guardadas
## sem os ajustes feitos depois: valor + _slack_shift = folga de agora) e a soma dos ajustes.
var _newest := {}
var _slack := {}
var _slack_shift := {}
## Folga do jogador (percentil baixo da janela, passos): abaixo de SLACK_MIN o servidor segura o
## número, acima de SLACK_MAX pula (o cliente normalmente a mantém no meio). A folga no começo e
## depois de realinhar é SLACK_START.
const SLACK_MIN := 0
const SLACK_MAX := 8
const SLACK_START := 2
## Janela da folga (passos, 1 s a 120 Hz), quantos passos medidos antes de ajustar e o percentil
## que decide (um pico de rede mais curto que essa fração da janela não conta: os comandos
## atrasados chegam juntos depois e a repetição do último já cobre).
const SLACK_WINDOW := 120
const SLACK_WINDOW_MIN := 30
const SLACK_PERCENTILE := 0.05
## Descompasso que realinha de uma vez (passos): o servidor à frente (o jogo perdeu esse tempo) ou
## atrás.
const SLACK_RESYNC_AHEAD := 12
const SLACK_RESYNC_BEHIND := 24
## Medidas para o log do servidor (ServerStats, por minuto): passos sem o comando do número (repetiu
## o último), comandos aplicados depois do passo deles, passos segurados (servidor à frente),
## pulados (atrás) e realinhamentos.
static var input_repeats := 0
static var input_late := 0
static var input_held := 0
static var input_skipped := 0
static var input_resyncs := 0
## Comandos que chegaram só no pacote seguinte (perdidos ou fora de ordem).
static var input_recovered := 0
## Folga de cada conta (percentil da janela), mandada no instantâneo.
var _slack_report := {}
var _loaded := {}
var _left := {}
var _phase := "loading"
var _wait := 0.0
var _t := 0.0
var _snap_acc := 0.0
var _state_acc := 0.0
var _first_finish := -1.0
var _end_timer := -1.0
var _net: Node
## Votação aberta: tipo, contas que votaram sim e até quando ela vale (_t; < 0 = fechada).
var _vote_kind := ""
var _votes := {}
var _vote_until := -1.0
## Pausa: se está pausada, desde quando (_t) e quando retoma (_t; < 0 = sem contagem).
var paused := false
var _pause_since := 0.0
var _resume_at := -1.0
## Classificação final de todos os carros (torneio): [{key, name, bot, pos, scored, fastest}], a
## chave é o id da conta ou "bot:SIGLA". Preenchida no fim, antes do sinal finished.
var final_rows: Array = []
## Torneio: os pneus que sobraram a cada jogador ({conta: [macios, médios, duros]}), no fim da corrida.
var tyres_left := {}
## Bots desta corrida ([nome, sigla, nível]), para o torneio repetir nas próximas pistas.
var bots: Array = []


func start(p_server: GameServer, p_room: String, p_settings: Dictionary, p_players: Array, p_spectators := []) -> void:
	server = p_server
	_net = get_node("/root/Net")
	room_id = p_room
	settings = p_settings
	players = p_players
	spectators = p_spectators
	viewport = SubViewport.new()
	viewport.name = "World"
	viewport.own_world_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	viewport.size = Vector2i(2, 2)
	add_child(viewport)
	var scene := (load(RaceSettings.track_scene(str(settings.get("track", "monza")))) as PackedScene).instantiate()
	# Nada de câmera, HUD nem céu no servidor; o carro da cena nasce sem som, efeitos, piloto
	# animado e retrovisores (como os outros do grid, RaceManager._strip_server_visuals)
	for n in ["HUD", "RaceCamera", "Daylight", "F1Car/Audio", "F1Car/Effects", "F1Car/DriverRig", "F1Car/Onboard"]:
		var node := scene.get_node_or_null(n)
		if node:
			node.get_parent().remove_child(node)
			node.free()
	manager = scene.get_node("RaceManager") as RaceManager
	var list := []
	for p in players:
		list.append({"id": p["id"], "name": p["name"], "title": p.get("title", ""), "profile": p["profile"],
			"behavior": p.get("behavior", 80)})
	manager.net_setup = {"laps": settings.get("laps", 5), "difficulty": settings.get("difficulty", 1), "drs": settings.get("drs", 0),
		"pit_collisions": settings.get("pit_collisions", false), "formation": settings.get("formation", false),
		"formation_key": settings.get("formation_key", ""), "formation_restore": settings.get("formation_restore", false),
		"bots": settings.get("bots", true), "cars": settings.get("cars", NetProtocol.MAX_ROOM_PLAYERS),
		"quali_laps": settings.get("quali_laps", 0), "quali_collisions": settings.get("quali_collisions", true),
		"quali_time": settings.get("quali_time", 0), "quali_strict": settings.get("quali_strict", true), "players": list,
		"bot_roster": settings.get("bot_roster", []),
		# Clima sorteado pelo servidor e, no torneio, os pneus que restam a cada conta
		"rain": bool(settings.get("rain", false)), "weather": int(settings.get("weather", 0)), "tyres": settings.get("tyres", {})}
	# (testes: SPEEDORU_RAIN_PLAN="início,fim" fixa quando a chuva começa e para, em fração do
	# percurso, nas corridas em que o sorteio deu chuva)
	var plan := OS.get_environment("SPEEDORU_RAIN_PLAN").split_floats(",", false)
	if plan.size() >= 2:
		manager.net_setup["rain_plan"] = [plan[0], plan[1]]
	manager.net_grid_ready.connect(_on_grid_ready)
	manager.net_event.connect(_broadcast_event)
	manager.infraction.connect(_on_infraction)
	var t0 := Time.get_ticks_usec()
	viewport.add_child(scene)
	print("Servidor: sala %s: cena da corrida montada em %d ms" % [room_id, (Time.get_ticks_usec() - t0) / 1000])


func _peers() -> Array:
	var out := []
	for p in players + spectators:
		if _left.has(p["id"]):
			continue
		for peer in server.online.get(p["id"], []):
			if not server._gone.has(peer):
				out.append(peer)
	return out


func _peers_of(acc_id: String) -> Array:
	return [] if _left.has(acc_id) else server.online.get(acc_id, [])


func _on_grid_ready() -> void:
	_phase = "waiting"
	_wait = 0.0
	# Humanos travados no grid enquanto a sala espera todos carregarem (o RaceManager solta no
	# semáforo). Sem isso, no recomeço o carro andava sozinho com o último comando da corrida
	# anterior (quem vota está acelerando) e, quando o jogo carregava, voltava aos saltos.
	for id in manager.humans:
		var e: RaceEntry = manager.humans[id]
		e.car.hold = true
	for p in players:
		for peer in _peers_of(p["id"]):
			server._send(peer, "race_start", _race_start_data(p["id"]))
	for p in spectators:
		for peer in _peers_of(p["id"]):
			server._send(peer, "race_start", _race_start_data(""))


## Largada para um cliente: o grid e os ajustes; `me` vazio = observador (assiste, sem carro).
func _race_start_data(me: String) -> Dictionary:
	var race_settings := {"track": settings.get("track", "monza"), "laps": manager.laps, "drs": settings.get("drs", 0), "time_of_day": settings.get("time_of_day", 0),
		"biome": settings.get("biome", 0), "difficulty": settings.get("difficulty", 1), "pit_collisions": settings.get("pit_collisions", false),
		"formation": settings.get("formation", false), "line_guide": settings.get("line_guide", true)}
	# Clima: o que foi escolhido e o que o servidor sorteou (há chuva nesta corrida?), igual para
	# todos. Quando chove e quanto vem depois, no estado da prova ("wx").
	race_settings["weather"] = int(settings.get("weather", 0))
	race_settings["rain"] = manager.rain_planned
	# Torneio: qual corrida é esta ({round, total}) e os pneus que restam a este piloto
	if settings.get("tour") is Dictionary:
		race_settings["tour"] = settings["tour"]
	var mine: RaceEntry = manager.humans.get(me) if me != "" else null
	if mine and not mine.tyre_stock.is_empty():
		race_settings["tyres"] = mine.tyre_stock
	return {"room": room_id, "me": me, "spectator": me == "", "roster": manager.net_roster(), "settings": race_settings}


## Observador que entrou (ou voltou) com a corrida já montada: recebe a largada agora e assiste dali
## em diante.
func add_spectator(acc_id: String, acc_name: String) -> void:
	if not spectators.any(func(p: Dictionary) -> bool: return p["id"] == acc_id):
		spectators.append({"id": acc_id, "name": acc_name})
	_left.erase(acc_id)
	if _phase in ["waiting", "racing"]:
		for peer in _peers_of(acc_id):
			server._send(peer, "race_start", _race_start_data(""))


func _go() -> void:
	if _phase != "waiting":
		return
	_phase = "racing"
	manager.net_go()


func set_input(acc_id: String, data: PackedFloat32Array) -> void:
	if data.size() < 14:
		return
	var base := 6 + NetRaceClient.ACTIONS.size()
	var q: Array = _queues.get(acc_id, [])
	var last_seq: int = int((q[-1] as PackedFloat32Array)[0]) if not q.is_empty() else int(_applied_seq.get(acc_id, -1))
	var seq := int(data[0])
	if seq <= last_seq:
		# Numeração que voltou muito para trás: o jogo recomeçou a contar (reiniciado, versão
		# antiga que recomeça a cada corrida). Recomeça a fila desse jogador em vez de descartar
		# tudo até a numeração nova passar da velha.
		if last_seq - seq > 240:
			q.clear()
			_applied_seq.erase(acc_id)
			_step_seq.erase(acc_id)
			_last_counts.erase(acc_id)
			_newest.erase(acc_id)
			_slack.erase(acc_id)
			_slack_shift.erase(acc_id)
			_slack_report.erase(acc_id)
			last_seq = -1
		else:
			return
	# Os anteriores que não chegaram (do mais velho ao mais novo). Sem as ações de toque: repetem os
	# contadores do comando de antes, e as ações valem no comando que as trouxe.
	var prev := maxi(data.size() - base, 0) / NetProtocol.INPUT_PREV_FIELDS
	if prev > 0:
		if last_seq >= 0:
			var counts: PackedFloat32Array = (q[-1] as PackedFloat32Array).slice(6, base) if not q.is_empty() \
				else _last_counts.get(acc_id, data.slice(6, base))
			for h in range(mini(prev, NetProtocol.INPUT_REDUNDANCY), 0, -1):
				var s_h := seq - h
				if s_h <= last_seq:
					continue
				var o := base + (h - 1) * NetProtocol.INPUT_PREV_FIELDS
				var cmd := PackedFloat32Array([s_h, data[o], data[o + 1], data[o + 2], data[o + 3], data[o + 4]])
				cmd.append_array(counts)
				q.append(cmd)
				input_recovered += 1
		data = data.slice(0, base)
	q.append(data)
	_queues[acc_id] = q
	_newest[acc_id] = seq


func command(acc_id: String, cmd: String, data: Dictionary) -> void:
	var e: RaceEntry = manager.humans.get(acc_id) if manager else null
	match cmd:
		"loaded":
			_loaded[acc_id] = true
			if _all_loaded():
				_go()
		"go_to_pit":
			if e and manager.control:
				manager.control.return_to_pit(e)
		"pit_compound":
			# (o RaceManager confere: composto esgotado no torneio não entra)
			if e and (data.get("value") is int or data.get("value") is float):
				manager.choose_pit_compound(e, int(data["value"]))
		"start_compound":
			# Pneu da largada, escolhido no grid até as luzes apagarem
			if e and (data.get("value") is int or data.get("value") is float):
				manager.choose_start_compound(e, int(data["value"]))
		"quit":
			player_left(acc_id)
		"give_up":
			# Desistir depois da bandeirada do primeiro (o RaceManager confere se pode)
			if e and not _left.has(acc_id):
				manager.give_up(e)
		"vote":
			_vote(acc_id, str(data.get("kind", "")), bool(data.get("yes", true)))


func _all_loaded() -> bool:
	for p in players:
		if not _loaded.has(p["id"]) and not _left.has(p["id"]):
			return false
	return true


## Voto (sim/não) numa votação; o primeiro "sim" abre a votação daquele tipo (se não houver outra).
func _vote(acc_id: String, kind: String, yes: bool) -> void:
	if _phase != "racing" or _left.has(acc_id) or not manager.humans.has(acc_id) or not kind in VOTE_KINDS:
		return
	if (kind == "pause" and (paused or _resume_at >= 0.0)) or (kind == "resume" and (not paused or _resume_at >= 0.0)):
		return
	if yes:
		if _vote_until < 0.0:
			_vote_kind = kind
			_votes.clear()
			_vote_until = _t + VOTE_TIME
		elif _vote_kind != kind:
			return  # já há outra votação aberta
		_votes[acc_id] = true
	elif _vote_until >= 0.0 and _vote_kind == kind:
		_votes.erase(acc_id)
	_check_vote()


## Humanos ainda na corrida (votam) e quantos "sim" aprovam (maioria simples).
func votes_needed() -> int:
	var active := 0
	for p in players:
		if not _left.has(p["id"]):
			active += 1
	return active / 2 + 1


func _check_vote() -> void:
	if _vote_until < 0.0:
		return
	for id in _votes.keys():
		if _left.has(id):
			_votes.erase(id)
	var needed := votes_needed()
	if _votes.size() >= needed:
		var kind := _vote_kind
		_close_vote()
		match kind:
			"restart":
				_phase = "done"
				_broadcast_event({"event": "restarting"})
				restart_requested.emit()
			"pause":
				_set_paused(true)
			"resume":
				_begin_resume()
		return
	var names := []
	for p in players:
		if _votes.has(p["id"]):
			names.append(p["name"])
	_broadcast_event({"event": "vote", "kind": _vote_kind, "yes": _votes.size(), "needed": needed,
		"left": maxf(_vote_until - _t, 0.0), "voters": names, "ids": _votes.keys()})


func _close_vote() -> void:
	var kind := _vote_kind
	_vote_until = -1.0
	_vote_kind = ""
	_votes.clear()
	_broadcast_event({"event": "vote", "kind": kind, "yes": 0, "needed": votes_needed(), "left": 0.0, "closed": true})


## Pausa ou retoma: a física do mundo da sala (todos os carros, bots e o safety car) e o
## processamento da corrida (tempo, regras, bots) param juntos.
func _set_paused(on: bool) -> void:
	paused = on
	_resume_at = -1.0
	_pause_since = _t
	var world := viewport.find_world_3d()
	if world:
		PhysicsServer3D.space_set_active(world.space, not on)
	var scene := manager.get_parent()
	if scene:
		scene.process_mode = Node.PROCESS_MODE_DISABLED if on else Node.PROCESS_MODE_INHERIT
	_broadcast_event({"event": "paused", "paused": on, "max": PAUSE_MAX})


func _begin_resume() -> void:
	if not paused or _resume_at >= 0.0:
		return
	_resume_at = _t + RESUME_DELAY
	_broadcast_event({"event": "resuming", "in": RESUME_DELAY})


## Saiu da sala ou da corrida: o carro abandona (DNF). Depois que os três primeiros chegaram, sair
## conta como chegada com as voltas que tinha (recebe os créditos da corrida inteiros).
func player_left(acc_id: String) -> void:
	_left[acc_id] = true
	if _vote_until >= 0.0 and _phase == "racing":
		_check_vote()
	var e: RaceEntry = manager.humans.get(acc_id) if manager else null
	if e and not e.finished and not e.retired:
		if manager.podium_done and e.laps_completed() > 0:
			manager.leave_after_podium(e)
		else:
			manager.retire(e)
	if _phase == "waiting" and _all_loaded():
		_go()


func stop() -> void:
	_phase = "done"
	queue_free()


func _physics_process(delta: float) -> void:
	if manager == null or _phase == "done":
		return
	_t += delta
	if _phase == "waiting":
		_wait += delta
		if _wait > LOAD_TIMEOUT:
			_go()
	if paused:
		# Retomada: votação aprovada (contagem) ou tempo máximo da pausa
		if _resume_at < 0.0 and _t - _pause_since > PAUSE_MAX:
			_begin_resume()
		if _resume_at >= 0.0 and _t >= _resume_at:
			_set_paused(false)
	else:
		_apply_inputs()
	_snap_acc += delta
	if _snap_acc >= 1.0 / NetProtocol.SNAPSHOT_HZ and not manager.roster.is_empty():
		# Desconta o intervalo (não zera): 30 por segundo certinhos, sem deriva; depois de um atraso
		# manda no máximo um a mais para alcançar
		_snap_acc = minf(_snap_acc - 1.0 / NetProtocol.SNAPSHOT_HZ, 1.0 / NetProtocol.SNAPSHOT_HZ)
		var bytes := NetSnapshot.encode(_t, manager.roster)
		# Cada jogador recebe o ack dos próprios comandos no fim (clientes antigos ignoram)
		for pl in players:
			if _left.has(pl["id"]):
				continue
			var ack := int(_step_seq.get(pl["id"], 0))
			# ack (u32) e a folga do jogador (i8; 127 = ainda sem medida)
			var tail := PackedByteArray()
			tail.resize(5)
			tail.encode_u32(0, clampi(ack, 0, 0xFFFFFFFF))
			tail.encode_s8(4, clampi(int(_slack_report.get(pl["id"], 127)), -127, 127))
			var personal := bytes + tail
			for peer in server.online.get(pl["id"], []):
				if not server._gone.has(peer):
					_net.snap.rpc_id(peer, personal)
		# Observadores: o mesmo instantâneo, sem ack (não têm carro)
		var watch := bytes + PackedByteArray([0, 0, 0, 0])
		for pl in spectators:
			if _left.has(pl["id"]):
				continue
			for peer in server.online.get(pl["id"], []):
				if not server._gone.has(peer):
					_net.snap.rpc_id(peer, watch)
	_state_acc += delta
	if _state_acc >= 1.0 / NetProtocol.RACE_STATE_HZ and _phase != "loading":
		_state_acc = 0.0
		var st := manager.net_state()
		for peer in _peers():
			_net.race.rpc_id(peer, st)
	if _phase == "racing":
		if _vote_until >= 0.0 and _t > _vote_until:
			_close_vote()
		if not paused:
			_check_end(delta)


func _apply_inputs() -> void:
	for acc_id in manager.humans:
		var e: RaceEntry = manager.humans[acc_id]
		var car := e.car
		if e.retired or _left.has(acc_id):
			car.throttle_input = 0.0
			car.brake_input = 1.0
			car.steer_input = 0.0
			continue
		# Um número por passo; aplica o comando dele (ou o mais novo que já ficou para trás)
		var q: Array = _queues.get(acc_id, [])
		if not _step_seq.has(acc_id):
			if q.is_empty():
				continue
			_step_seq[acc_id] = int((q[0] as PackedFloat32Array)[0]) - 1 - SLACK_START
			_slack[acc_id] = PackedInt32Array()
			_slack_shift[acc_id] = 0
		var cur: int = _next_step(acc_id)
		_step_seq[acc_id] = cur
		var got: Variant = null
		while not q.is_empty() and int((q[0] as PackedFloat32Array)[0]) <= cur:
			got = q.pop_front()
		var repeat := false
		if got != null:
			_inputs[acc_id] = got
			_applied_seq[acc_id] = int((got as PackedFloat32Array)[0])
			if _applied_seq[acc_id] < cur:
				input_late += 1
		elif _inputs.has(acc_id):
			repeat = true
			input_repeats += 1
		var d: Variant = _inputs.get(acc_id)
		if d == null:
			continue
		var inp: PackedFloat32Array = d
		if repeat:
			# Repetição: pedais e direção iguais, sem repetir as ações de toque
			car.throttle_input = clampf(inp[1], 0.0, 1.0)
			car.brake_input = clampf(inp[2], 0.0, 1.0)
			car.reverse_input = clampf(inp[3], 0.0, 1.0) if car.automatic else 0.0
			car.steer_input = clampf(inp[4], -1.0, 1.0)
			continue
		car.throttle_input = clampf(inp[1], 0.0, 1.0)
		car.brake_input = clampf(inp[2], 0.0, 1.0)
		# No manual a ré é uma marcha (a tecla de ré não faz nada)
		car.reverse_input = clampf(inp[3], 0.0, 1.0) if car.automatic else 0.0
		car.steer_input = clampf(inp[4], -1.0, 1.0)
		var buttons := int(inp[5])
		car.drs_requested = buttons & NetProtocol.BTN_DRS != 0
		car.boost_input = buttons & NetProtocol.BTN_BOOST != 0
		var counts := inp.slice(6, 6 + NetRaceClient.ACTIONS.size())
		var last: Variant = _last_counts.get(acc_id)
		_last_counts[acc_id] = counts
		if last == null:
			continue
		for k in mini(counts.size(), (last as PackedFloat32Array).size()):
			var times := clampi(int(counts[k] - last[k]), 0, 3)
			for _i in times:
				_action(car, k)


## Número do passo de agora para a conta: o seguinte, ou o mesmo (segura), ou dois adiante (pula),
## ou realinhado com o comando mais novo, pela folga da janela (ver o topo).
func _next_step(acc_id: String) -> int:
	var last: int = _step_seq[acc_id]
	var newest: int = _newest.get(acc_id, last)
	var win: PackedInt32Array = _slack[acc_id]
	var shift: int = _slack_shift[acc_id]
	var cur := last + 1
	if win.size() >= SLACK_WINDOW_MIN:
		var sorted := win.duplicate()
		sorted.sort()
		var worst: int = sorted[int(sorted.size() * SLACK_PERCENTILE)] + shift
		_slack_report[acc_id] = worst
		if worst < -SLACK_RESYNC_AHEAD or worst > SLACK_RESYNC_BEHIND:
			# Descompasso grande: o número vai direto para perto do comando mais novo (pode voltar)
			input_resyncs += 1
			cur = newest - SLACK_START
			win.clear()
			shift = 0
		elif worst < SLACK_MIN:
			# À frente: os comandos chegam depois do passo deles; este passo não avança o número
			input_held += 1
			cur = last
			shift += 1
		elif worst > SLACK_MAX:
			# Atrás: comandos demais esperando; avança dois
			input_skipped += 1
			cur = last + 2
			shift -= 1
	win.append(newest - cur - shift)
	if win.size() > SLACK_WINDOW:
		win = win.slice(win.size() - SLACK_WINDOW)
	_slack[acc_id] = win
	_slack_shift[acc_id] = shift
	return cur


func _action(car: F1Car, k: int) -> void:
	match k:
		8:
			car.pass_signal()
		0:
			car.shift_up()
		1:
			car.shift_down()
		2:
			car.automatic = not car.automatic
		3:
			car.limiter_on = not car.limiter_on
		4:
			car.traction_control = not car.traction_control
		5:
			car.adjust_brake_bias(0.005)
		6:
			car.adjust_brake_bias(-0.005)
		7:
			car.reset_car()


func _on_infraction(entry: RaceEntry, title: String, detail: String, is_penalty: bool) -> void:
	if not entry.is_human:
		return
	var ev := {"event": "notice", "title": title, "detail": detail, "penalty": is_penalty}
	for peer in _peers_of(entry.net_id):
		_net.race.rpc_id(peer, ev)


func _broadcast_event(data: Dictionary) -> void:
	for peer in _peers():
		_net.race.rpc_id(peer, data)


## Fim: todos os humanos terminaram/abandonaram (ou saíram), ou acabou o tempo depois do 1º.
func _check_end(delta: float) -> void:
	if _end_timer >= 0.0:
		_end_timer -= delta
		if _end_timer <= 0.0:
			_finish()
		return
	var any_active := false
	var all_done := true
	for acc_id in manager.humans:
		var e: RaceEntry = manager.humans[acc_id]
		if _left.has(acc_id):
			continue
		any_active = true
		if e.finished and _first_finish < 0.0:
			_first_finish = _t
		if not e.finished and not e.retired:
			all_done = false
	if not any_active:
		_finish()
	elif all_done:
		_end_timer = END_DELAY
	elif _first_finish >= 0.0 and _t - _first_finish > FINISH_TIMEOUT:
		_finish()


func _finish() -> void:
	if _phase == "done":
		return
	_phase = "done"
	var st := manager.net_state()
	var classification := manager.final_classification()
	var results := []
	for acc_id in manager.humans:
		var e: RaceEntry = manager.humans[acc_id]
		# Quem saiu sem completar volta fica sem resultado, a não ser que tenha causado colisões:
		# essas contam no comportamento mesmo de quem bate e vai embora
		if _left.has(acc_id) and e.laps_completed() <= 0 and e.faults_humans + e.faults_bots == 0:
			continue
		var pos := classification.find(e) + 1
		results.append({
			"id": acc_id, "difficulty": int(settings.get("difficulty", 1)) if bool(settings.get("bots", true)) else 1,
			"dsq": e.disqualified, "fastest": manager.fastest_entry == e,
			"record": {"pos": pos, "total": classification.size(), "grid": e.grid_slot + 1, "finished": e.finished and not e.retired,
				"penalty": e.penalty_seconds, "best_lap": e.best_lap, "laps": e.laps_completed(),
				"consistency": Progression.consistency_of(Array(e.lap_times)), "online": true,
				"track": RaceSettings.valid_track(str(settings.get("track", "monza"))),
				"time_of_day": int(settings.get("time_of_day", 0)), "crashes_caused": e.crashes_caused,
				"nightmare": 1 if e.nightmare else 0, "faults_humans": e.faults_humans, "faults_bots": e.faults_bots},
		})
	final_rows = []
	for k in classification.size():
		var c: RaceEntry = classification[k]
		final_rows.append({"key": c.net_id if c.is_human else "bot:" + c.code, "name": c.name, "bot": not c.is_human, "pos": k + 1,
			"scored": c.finished and not c.retired and not c.disqualified, "fastest": manager.fastest_entry == c})
	bots = manager.net_bots()
	tyres_left = manager.net_tyres()
	for peer in _peers():
		_net.race.rpc_id(peer, st)
		_net.race.rpc_id(peer, {"event": "closed"})
	finished.emit(results)
