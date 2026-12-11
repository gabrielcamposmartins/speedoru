class_name RaceControl
extends Node
## Direção de prova: bandeira amarela, safety car e as regras sob amarela (filho do RaceManager).
##
## * Batida que arranca peça (ou quebra roda) → o carro fica "envolvido" e a bandeira amarela entra
##   (se ainda não estava). O safety car aparece à frente do líder.
## * Envolvido: aperta o botão de ir aos boxes (go_to_pit) → teletransporte para o box e conserto;
##   ou vai sozinho até o box; se não chegar em uma volta (tempo da melhor volta, ou 110 s), é
##   levado ao box automaticamente. Bots vão ao box sozinhos depois de alguns segundos. Quem é
##   levado ao box (botão, tempo esgotado ou bot) recomeça a volta em andamento: ao sair do box e
##   cruzar a linha ela começa de novo, sem contar como completada (quem vai dirigindo até o box
##   segue a volta normalmente).
## * O safety car não aparece na hora: a bandeira amarela e o aviso entram primeiro e uma contagem
##   grande (3, 2, 1, 0, um número por segundo) corre no meio da tela; no fim dela ele entra à
##   frente do líder (SC_COUNTDOWN; sc_countdown é o que falta, também nos clientes).
## * O safety car (e a bandeira amarela) dura no mínimo 30 s e só sai quando todos os carros
##   batidos já estão nos boxes (indo pela faixa, parados no box ou levados até ele).
##   Só na última volta (do líder) é diferente: a amarela dura 10 s e termina mesmo com carro batido
##   ainda indo para o box (se ela começou antes, contam 10 s a partir da última volta).
## * Sob amarela, para quem não está envolvido (fica a cargo do jogador; quem não segue é punido):
##   - não ultrapassar (a não ser quem está nos boxes ou envolvido) → o jogador tem 12 s para
##     devolver a posição; senão +10 s (bots: +10 s na hora);
##   - não passar o safety car → +10 s.
##   O limitador não é obrigatório (é só um jeito fácil de andar devagar atrás do safety car).
##   Quem não bateu pode aproveitar para trocar pneus; isso não muda o estado da bandeira.

signal flag_changed(yellow: bool)

const BOT_PIT_DELAY := 3.5
const DEFAULT_LAP := 110.0
const REPAIR_TIME := 6.0
## Duração mínima da bandeira amarela / safety car (s).
const MIN_YELLOW := 30.0
## Duração da amarela na última volta (s): sai depois disso, mesmo com carro batido na pista.
const LAST_LAP_YELLOW := 10.0
## Ultrapassagem sob amarela sem devolver a posição.
const YELLOW_PASS_PENALTY := 10.0
## Da bandeira amarela até o safety car entrar (s): a contagem mostra 3, 2, 1 e 0, um por segundo.
const SC_COUNTDOWN := 4.0

var manager: RaceManager
var yellow := false
## O safety car na pista (null fora da amarela e durante a contagem).
var safety_car: SafetyCar
## Segundos até o safety car entrar (0 = sem contagem).
var sc_countdown := 0.0
## O safety car guardado: montado e aquecido no carregamento da corrida (SafetyCar.warm_up), fica
## invisível até a amarela. Montar na hora travava o jogo por um instante (mais de 1 s na primeira
## vez), em todos os jogadores que o recebiam. Sem janela (servidor, testes) não há o que montar e
## ele é criado na hora, como antes.
var _parked: SafetyCar
## Envolvidos: RaceEntry -> {"time_left": s, "bot_delay": s, "in_box": bool}
var involved := {}

## Rede (cliente): só espelha o estado que vem do servidor (sem regras nem punições aqui).
var mirror := false

var _yellow_time := 0.0
## Tempo de amarela já passado na última volta do líder.
var _last_lap_time := 0.0
var _mirror_min_left := 0.0
var _sc_target := 0.0
## Progresso em que o safety car termina a volta (onde entrou + uma volta).
var sc_end := 0.0
var _flagged := {}
## Ordem entre pares de carros sob amarela: "idA_idB" -> 1 (A à frente de B) ou -1 (atrás).
var _order := {}


func setup(p_manager: RaceManager) -> void:
	manager = p_manager
	_prepare_safety_car()
	if mirror:
		return
	for e in manager.entries:
		_watch(e)


func _watch(e: RaceEntry) -> void:
	var damage := e.car.get_node_or_null("Damage") as CarDamage
	if damage and not damage.part_detached.is_connected(_on_part_detached):
		damage.part_detached.connect(_on_part_detached.bind(e))


func _exit_tree() -> void:
	if _parked and is_instance_valid(_parked):
		_parked.queue_free()
	_parked = null


func _new_safety_car(at: float) -> SafetyCar:
	var sc := SafetyCar.new()
	sc.name = "SafetyCar"
	manager.get_parent().add_child(sc)
	sc.setup(manager.track, manager.line, at)
	return sc


## Deixa um safety car montado, aquecido e guardado (só com janela).
func _prepare_safety_car() -> void:
	if manager.line == null or manager.track == null or DisplayServer.get_name() == "headless":
		return
	_parked = _new_safety_car(0.0)
	_parked.warm_up()


## Põe o safety car na pista em `at`: o guardado (só aparece) ou, sem ele, um novo.
func _deploy_safety_car(at: float) -> SafetyCar:
	var sc := _parked
	_parked = null
	if sc and is_instance_valid(sc):
		sc.deploy(at)
		return sc
	return _new_safety_car(at)


## Tira o safety car da pista: volta a ficar guardado para a próxima amarela.
func _retire_safety_car() -> void:
	if safety_car == null:
		return
	if DisplayServer.get_name() == "headless":
		safety_car.queue_free()
	else:
		safety_car.park()
		_parked = safety_car
	safety_car = null


## O safety car só é chamado por aqui: quando uma batida arranca uma peça do carro (pancadas que
## só amassam ou danificam não chamam).
func _on_part_detached(_piece: String, e: RaceEntry) -> void:
	report_crash(e)


func is_involved(e: RaceEntry) -> bool:
	return involved.has(e)


## Batida forte (peça arrancada / roda quebrada): entra a amarela.
func report_crash(e: RaceEntry) -> void:
	if manager.state != RaceManager.State.RACING or e.finished or e.retired or involved.has(e) or e.in_pit_stop:
		return
	var lap := e.best_lap if e.best_lap > 0.0 else DEFAULT_LAP
	involved[e] = {"time_left": lap, "bot_delay": BOT_PIT_DELAY, "in_box": false}
	manager.note_crash(e)
	manager.notify_entry(e, "BATIDA", "Vá aos boxes para consertar o carro", false)
	if not yellow:
		_start_yellow()


func _start_yellow() -> void:
	yellow = true
	_yellow_time = 0.0
	_last_lap_time = 0.0
	_flagged.clear()
	_order.clear()
	# O aviso vem antes: o safety car só entra no fim da contagem (sem linha ideal não há safety car)
	sc_countdown = SC_COUNTDOWN if manager.line else 0.0
	for e in manager.entries:
		if e.is_player and not involved.has(e):
			manager.notify_entry(e, "BANDEIRA AMARELA", "Safety car entrando: não ultrapasse e não passe o safety car", false)
	flag_changed.emit(true)


## Fim da contagem: o safety car entra à frente do líder de agora. Sem líder (todos batidos), não há
## safety car e a amarela acaba com o último conserto (ou já, se ninguém mais está batido).
func _send_safety_car() -> void:
	sc_countdown = 0.0
	var leader := _leader()
	if leader == null or manager.line == null:
		if involved.is_empty():
			_end_yellow()
		return
	safety_car = _deploy_safety_car(leader.progress + 60.0)
	safety_car.profile = manager._profile(BotDriver.Difficulty.EASY)
	sc_end = safety_car.progress + manager.track.path.length


## Número da contagem na tela (3, 2, 1, 0); -1 sem contagem.
func countdown_number() -> int:
	if sc_countdown <= 0.0:
		return -1
	return clampi(ceili(sc_countdown) - 1, 0, 3)


func _end_yellow() -> void:
	yellow = false
	sc_countdown = 0.0
	# As peças que caíram dos carros somem da pista
	CarDamage.clear_debris()
	_retire_safety_car()
	for e in manager.entries:
		if e.is_player:
			manager.notify_entry(e, "BANDEIRA VERDE", "Safety car saiu: pista liberada", false)
	flag_changed.emit(false)


## Líder entre os carros que não estão envolvidos (o safety car fica à frente dele).
func _leader() -> RaceEntry:
	var best: RaceEntry = null
	for e in manager.entries:
		if e.retired or e.finished or involved.has(e) or e.in_pit_stop:
			continue
		if best == null or e.progress > best.progress:
			best = e
	return best


## Teletransporte para o box da equipe e conserto (botão, tempo esgotado ou bot).
func send_to_pit(e: RaceEntry) -> void:
	if not involved.has(e) or involved[e]["in_box"]:
		return
	involved[e]["in_box"] = true
	manager.teleport_to_box(e)
	# O tempo de conserto só entra se faltar alguma peça no carro; o resto sai no tempo normal
	var damage := e.car.get_node_or_null("Damage") as CarDamage
	var extra := REPAIR_TIME if damage != null and damage.missing_parts() > 0 else 0.0
	if e.bot:
		e.bot.force_pit_stop(extra)
	else:
		manager.begin_player_pit(e, extra)


## O jogador pode voltar aos boxes agora (Select/K, depois da confirmação)? Na pista, sem estar
## parado no box, nem fora da prova.
func can_return_to_pit(e: RaceEntry) -> bool:
	if e == null or e.bot or e.retired or e.finished or e.in_pit_stop:
		return false
	if involved.has(e):
		return not involved[e]["in_box"]
	return manager.state in [RaceManager.State.RACING, RaceManager.State.QUALIFYING, RaceManager.State.PRACTICE]


## Volta aos boxes a pedido do jogador: batido, é o mesmo caminho da batida; senão teletransporte
## para o box (a volta em andamento recomeça) e um pit stop normal (com conserto se houver dano).
func return_to_pit(e: RaceEntry) -> void:
	if not can_return_to_pit(e):
		return
	if involved.has(e):
		send_to_pit(e)
		return
	manager.teleport_to_box(e)
	manager.begin_player_pit(e, 0.0)


## Fim de um pit stop (chamado pelo RaceManager): se era um envolvido, sai da lista.
func on_pit_done(e: RaceEntry) -> void:
	if not involved.has(e):
		return
	involved.erase(e)
	_flagged.erase(e)
	# Sem safety car (não havia líder/linha ideal): a amarela acaba com o último conserto
	if involved.is_empty() and yellow and safety_car == null and sc_countdown <= 0.0:
		_end_yellow()


func physics_update(delta: float) -> void:
	if manager.state != RaceManager.State.RACING:
		return
	# Envolvidos: bots vão ao box sozinhos; jogador tem uma volta, depois vai à força
	for e in involved.keys():
		var info: Dictionary = involved[e]
		if e.retired or e.finished:
			involved.erase(e)
			continue
		if info["in_box"] or e.in_pit_stop:
			continue
		if e.bot:
			info["bot_delay"] -= delta
			if info["bot_delay"] <= 0.0:
				send_to_pit(e)
		else:
			info["time_left"] -= delta
			if info["time_left"] <= 0.0:
				manager.notify_entry(e, "BOXES", "Tempo esgotado: levado aos boxes", false)
				send_to_pit(e)
	if not yellow:
		return
	_yellow_time += delta
	if sc_countdown > 0.0:
		sc_countdown -= delta
		if sc_countdown <= 0.0:
			_send_safety_car()
			if not yellow:
				return
	var leader := _leader()
	if safety_car and leader:
		safety_car.advance(delta, leader.progress)
	# Última volta: só 10 s, mesmo com carro batido ainda indo para o box
	if last_lap():
		_last_lap_time += delta
		if _last_lap_time >= LAST_LAP_YELLOW:
			_end_yellow()
			return
	# No mínimo 30 s, e até os carros batidos estarem nos boxes
	elif _yellow_time >= MIN_YELLOW and _wrecks_cleared():
		_end_yellow()
		return
	_check_rules(delta)


## Todos os envolvidos já estão nos boxes (na faixa, parados no box ou levados até ele).
func _wrecks_cleared() -> bool:
	for e in involved:
		var info: Dictionary = involved[e]
		if not (info["in_box"] or e.in_pit or e.in_pit_stop):
			return false
	return true


## Segundos que faltam do mínimo da amarela (no cliente, o que veio do servidor). Na última volta,
## o que falta dos 10 s (a amarela termina então).
func yellow_min_left() -> float:
	if mirror:
		return _mirror_min_left
	if last_lap():
		return maxf(LAST_LAP_YELLOW - _last_lap_time, 0.0)
	return maxf(MIN_YELLOW - _yellow_time, 0.0)


## O líder (de quem ainda corre) está na última volta da corrida.
func last_lap() -> bool:
	if manager.state != RaceManager.State.RACING:
		return false
	var best := 0
	for e in manager.entries:
		if not e.retired:
			best = maxi(best, e.laps_completed())
	return best >= manager.laps - 1


func _subject(e: RaceEntry) -> bool:
	return not (e.retired or e.finished or involved.has(e) or e.in_pit or e.in_pit_stop)


func _check_rules(_delta: float) -> void:
	var subjects: Array[RaceEntry] = []
	for e in manager.entries:
		if _subject(e):
			subjects.append(e)
	for e in subjects:
		# Safety car
		if safety_car and e.progress > safety_car.progress + 2.0 and not _flagged.has([e, "sc"]):
			_flagged[[e, "sc"]] = true
			manager.penalize_entry(e, 10.0, "SAFETY CAR", "Ultrapassou o safety car")
	# Ultrapassagens entre quem está sujeito às regras: a ordem de cada par é lembrada (com folga de
	# 2 m para não piscar lado a lado) e quem inverte a ordem é punido. Quem está nos boxes ou
	# envolvido pode ser passado: o par some da memória e recomeça quando ele volta.
	var seen := {}
	for i in subjects.size():
		for j in range(i + 1, subjects.size()):
			var a := subjects[i]
			var b := subjects[j]
			# A lista é reordenada pela classificação: a chave (e o sinal) usam o par em ordem fixa
			if a.get_instance_id() > b.get_instance_id():
				var t := a
				a = b
				b = t
			var key := "%d_%d" % [a.get_instance_id(), b.get_instance_id()]
			seen[key] = true
			var gap := a.progress - b.progress
			var now := 0
			if gap > 2.0:
				now = 1
			elif gap < -2.0:
				now = -1
			if now == 0:
				continue
			var before: int = _order.get(key, 0)
			_order[key] = now
			if before == 0 or before == now:
				continue
			# Inverteu: quem ficou à frente ultrapassou
			var passer := a if now == 1 else b
			var passed := b if now == 1 else a
			# Era a posição sendo devolvida: tudo certo
			if manager.give_back_restored(passed, passer):
				continue
			# O jogador pode devolver a posição antes de ser punido; os bots são punidos na hora
			var under := "safety car" if safety_car else "bandeira amarela"
			var human := passer.is_player or passer.is_human
			if human:
				manager.request_give_back(passer, passed, YELLOW_PASS_PENALTY, "ULTRAPASSAGEM", "Passou %s sob %s" % [passed.code, under])
			else:
				manager.penalize_entry(passer, YELLOW_PASS_PENALTY, "ULTRAPASSAGEM", "Passou %s sob %s" % [passed.code, under])
			# Quem foi ultrapassado também vê o aviso (bot ou outro jogador)
			if passed.is_player or passed.is_human:
				manager.notify_entry(passed, "ULTRAPASSAGEM SOB %s" % under.to_upper(), "%s passou você · %s" % [passer.code,
					"ele tem %d s para devolver a posição" % int(RaceManager.GIVE_BACK_TIME) if human else "+%d s para ele" % int(YELLOW_PASS_PENALTY)], false)
	for key in _order.keys():
		if not seen.has(key):
			_order.erase(key)


## Texto de instrução para o jogador (HUD), com a tecla da ação: [título, instrução, urgente].
func instruction_for(e: RaceEntry) -> Array:
	if e == null:
		return []
	if involved.has(e) and not involved[e]["in_box"] and not e.in_pit_stop:
		var t: float = involved[e]["time_left"]
		return ["BATIDA", "Pressione %s para voltar aos boxes ou vá sozinho %d:%02d" % [
			_label(e, "go_to_pit"), int(t) / 60, int(t) % 60], true]
	if involved.has(e):
		return ["BOXES", "Consertando o carro…", false]
	if yellow:
		if e.in_pit_stop:
			return ["BANDEIRA AMARELA", "Pit stop durante a amarela", false]
		if sc_countdown > 0.0:
			return ["BANDEIRA AMARELA", "Safety car entra em %d · não ultrapasse" % maxi(countdown_number(), 0), true]
		return ["BANDEIRA AMARELA", "Não ultrapasse · não passe o safety car%s" % sc_left_text(), false]
	if e.in_pit and not e.in_pit_stop and not e.car.limiter_on:
		return ["BOXES", "Pressione %s para ativar o limitador (80 km/h)" % _label(e, "pit_limiter"), true]
	return []


## Quando o safety car sai (" · safety car sai em 12 s" ou esperando os carros batidos).
func sc_left_text() -> String:
	var left := yellow_min_left()
	if left > 0.0:
		return " · safety car sai em %d s" % ceili(left)
	if not mirror and last_lap():
		return ""
	var waiting := 0
	for e in involved:
		if not (involved[e]["in_box"] or e.in_pit or e.in_pit_stop):
			waiting += 1
	return " · aguardando %d %s ir aos boxes" % [waiting, "carro batido" if waiting == 1 else "carros batidos"] if waiting > 0 else ""


## Tecla da ação para a entrada `e`: na tela dividida, a do esquema de controles do jogador.
func _label(e: RaceEntry, action: String) -> String:
	var local := e.car.get_node_or_null("LocalInput") if e and e.car else null
	if local:
		return str(local.call("label", "pit" if action == "go_to_pit" else "limiter"))
	return key_label(action)


## Nome da tecla (ou botão do controle, se o jogador está usando controle) de uma ação.
static func key_label(action: String) -> String:
	var settings := Engine.get_main_loop().root.get_node_or_null("Settings") as GameSettings if Engine.get_main_loop() else null
	if settings == null:
		return action
	var ev := settings.get_binding(action, Retro.using_pad)
	if ev == null:
		ev = settings.get_binding(action, not Retro.using_pad)
	return "[%s]" % GameSettings.event_label(ev)


# ---------------------------------------------------------------------------
# Rede (cliente)
# ---------------------------------------------------------------------------
func apply_mirror(d: Dictionary, roster: Array[RaceEntry]) -> void:
	var was := yellow
	yellow = bool(d.get("yellow", false))
	sc_countdown = float(d.get("sc_in", 0.0)) if yellow else 0.0
	involved.clear()
	var inv: Dictionary = d.get("involved", {})
	for idx in inv:
		if int(idx) < roster.size():
			involved[roster[int(idx)]] = {"time_left": float(inv[idx][0]), "in_box": bool(inv[idx][1]), "bot_delay": 0.0}
	var sc: Array = d.get("sc", [])
	if sc.size() >= 2 and manager.line:
		if safety_car == null:
			safety_car = _deploy_safety_car(float(sc[0]))
		_sc_target = float(sc[0])
		safety_car.speed = float(sc[1])
		if sc.size() >= 3:
			_mirror_min_left = float(sc[2])
	else:
		_retire_safety_car()
	if yellow != was:
		if not yellow:
			CarDamage.clear_debris()
		flag_changed.emit(yellow)


## Entre um estado e outro: anda o safety car e conta o tempo dos envolvidos.
func mirror_update(delta: float) -> void:
	for e in involved:
		involved[e]["time_left"] = maxf(float(involved[e]["time_left"]) - delta, 0.0)
	_mirror_min_left = maxf(_mirror_min_left - delta, 0.0)
	sc_countdown = maxf(sc_countdown - delta, 0.0)
	if safety_car:
		_sc_target += safety_car.speed * delta
		safety_car.progress = lerpf(safety_car.progress + safety_car.speed * delta, _sc_target, minf(delta * 3.0, 1.0))
		safety_car._place()
