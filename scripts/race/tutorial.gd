extends Node
## Tutorial (botão TUTORIAL do menu principal): um treino livre em Monza, sozinho na pista, em que o
## Gerald (engenheiro `genzo`) ensina pelo rádio cada funcionalidade, uma etapa por vez.
##
## Cada etapa tem uma fala do Gerald (voz em inglês ou japonês, legenda em português; as falas
## "tutorial_*" da ficha tools/data/engineers/genzo.json) e uma tarefa no quadro do canto de cima à
## esquerda, com as teclas/botões de verdade do jogador (RaceControl.key_label) e uma barra de
## progresso. A etapa só passa quando a tarefa foi feita E a fala terminou; aí vem um "boa" curto e a
## próxima. Etapas só de informação passam quando a fala acaba.
##
## Ajudas: fora da pista na etapa da direção (tutorial_hint_offtrack), rápido demais nos boxes sem
## limitador (tutorial_hint_limiter) e etapa demorando (tutorial_hint_slow, uma vez por etapa).
## A pausa do tutorial tem "Pular esta etapa", "Recomeçar o tutorial" e "Sair do tutorial"
## (RaceModeHud._toggle_pause).
##
## Montado pelo RaceManager no treino livre quando RaceSettings.tutorial (sem class_name: preload).

signal step_changed(index: int)
signal completed

const ENGINEER := preload("res://scripts/race/race_engineer.gd")
const TYRES := preload("res://scripts/car/tyre_model.gd")
const ENGINEER_ID := "genzo"
## Pausa (s) depois de uma fala antes da próxima.
const GAP := 0.6
## Etapa demorando: a dica de onde está a tarefa (s).
const SLOW_HINT := 75.0
const OFFTRACK_COOLDOWN := 12.0
const GOOD_LINES := ["tutorial_good_01", "tutorial_good_02", "tutorial_good_03"]

## As etapas, na ordem: id (também a fala "tutorial_<id>"), título, texto da tarefa ({ação} vira a
## tecla/botão do jogador) e o tipo de tarefa ("info" = só ouvir).
const STEPS := [
	["intro", "BEM-VINDO", "Escute o Gerald no rádio. As tarefas aparecem neste quadro.", "info"],
	["throttle", "ACELERADOR", "Acelere com {accelerate} até 150 km/h.", "speed"],
	["brake", "FREIO", "Passe de 110 km/h e freie forte com {brake} até 60 km/h, em linha reta.", "brake"],
	["steer", "DIREÇÃO", "Faça as próximas curvas com {steer_left} e {steer_right}, sem sair do asfalto.", "steer"],
	["line", "LINHA IDEAL", "Siga as setas no chão. Verde: dá para acelerar. Vermelho: rápido demais, freie.", "line"],
	["camera", "CÂMERAS", "Troque a câmera com {camera_next}. Segure {look_back} para olhar para trás.", "camera"],
	["gears", "CÂMBIO", "", "gears"],
	["tc", "CONTROLE DE TRAÇÃO", "Desligue o controle de tração com {toggle_tc} e ligue de novo.", "tc"],
	["drs", "DRS", "Numa reta, abra a asa com {drs} (ela fecha sozinha na freada).", "drs"],
	["boost", "BOOST DA BATERIA", "Segure {boost} na saída de uma curva (2 s de boost).", "boost"],
	["tyres", "PNEUS", "Leve os pneus para a janela ideal (amarelo no painel): curvas fortes e freadas aquecem.", "tyres"],
	["limits", "LIMITES DE PISTA", "As quatro rodas além da linha branca: advertência. Três advertências: punição.", "info"],
	["bias", "BALANÇO DE FREIO", "Mexa no balanço de freio: {brake_bias_forward} para a frente e {brake_bias_rearward} para trás.", "bias"],
	["reset", "RECOLOCAR O CARRO", "Aperte {reset_car}: o carro volta para a pista (serve quando ele fica preso).", "reset"],
	["pit_in", "ENTRADA DOS BOXES", "Entre nos boxes antes da linha de chegada. Na faixa dos boxes, ligue o limitador com {pit_limiter} (80 km/h).", "pit_in"],
	["pit_stop", "PIT STOP", "Pare na marca em frente ao seu box e escolha o pneu no painel de baixo.", "pit_stop"],
	["pit_exit", "SAÍDA DOS BOXES", "Saia dos boxes a 80 km/h e desligue o limitador com {pit_limiter} depois da linha branca.", "pit_exit"],
	["lap", "VOLTA COMPLETA", "Feche uma volta inteira passando pela linha de chegada.", "lap"],
	["end", "TUTORIAL CONCLUÍDO", "Pronto! {pause} abre o menu: continue treinando ou volte ao menu principal.", "info"],
]

var manager: RaceManager
var engineer: Node
var panel: Control
## Etapa atual e o progresso da tarefa (0 a 1).
var index := -1
var progress := 0.0
var done := false
## Tempo na etapa (s) e o que ela acompanha.
var step_time := 0.0
var _acc := {}
var _wait := 0.0
var _good_said := false
var _slow_said := false
var _offtrack_wait := 0.0
var _limiter_said := false
var _finished := false
var _good_bag: Array = []


func setup(p_manager: RaceManager) -> void:
	manager = p_manager
	var hud := manager.hud
	# Gerald no rádio (mesmo desligado nas configurações), só com as falas pedidas aqui
	var entry := {}
	for en: Dictionary in ENGINEER.engineers():
		if str(en.get("id", "")) == ENGINEER_ID:
			entry = en
	engineer = ENGINEER.new()
	engineer.name = "TutorialEngineer"
	engineer.set("scripted", true)
	engineer.set("forced", true)
	add_child(engineer)
	if entry.is_empty() or not engineer.call("setup", manager, hud, entry):
		engineer.queue_free()
		engineer = null
	# Linha ideal completa durante o tutorial (a etapa da linha ensina a ler as setas)
	if manager.line_guide:
		manager.line_guide.mode = 2
	if hud:
		panel = TaskPanel.new()
		panel.name = "TutorialPanel"
		panel.set("tutorial", self)
		panel.position = Vector2(RaceModeHud.MARGIN, RaceModeHud.MARGIN)
		panel.size = Vector2(460, 200)
		hud.add_child(panel)
	_begin(0)


func _exit_tree() -> void:
	if is_instance_valid(panel):
		panel.queue_free()


func entry() -> RaceEntry:
	return manager.player_entry if manager else null


func step() -> Array:
	return STEPS[clampi(index, 0, STEPS.size() - 1)]


func step_count() -> int:
	return STEPS.size()


## Ids das etapas, na ordem (testes).
func step_ids() -> Array:
	return STEPS.map(func(s: Array) -> String: return str(s[0]))


## Texto da tarefa com as teclas/botões do jogador.
func task_text() -> String:
	var s: Array = step()
	var text := str(s[2])
	if s[0] == "gears":
		var car := entry().car if entry() else null
		text = "Aperte {toggle_gearbox} para o câmbio manual, troque uma marcha com {shift_up} ou {shift_down} e aperte {toggle_gearbox} de novo para voltar ao automático." \
			if car == null or bool(_acc.get("auto0", true)) else \
			"Aperte {toggle_gearbox} para o automático e {toggle_gearbox} de novo para voltar ao manual; no manual, troque uma marcha com {shift_up} ou {shift_down}."
	var rx := RegEx.create_from_string("\\{([a-z_]+)\\}")
	for m in rx.search_all(text):
		text = text.replace(m.get_string(0), RaceControl.key_label(m.get_string(1)))
	return text


func can_skip() -> bool:
	return index >= 0 and index < STEPS.size() - 1 and not _finished


## Pula a etapa atual (pausa do tutorial).
func skip_step() -> void:
	if can_skip():
		_begin(index + 1)


## Começa a etapa `i`: zera o que ela acompanha e o Gerald fala.
func _begin(i: int) -> void:
	index = i
	progress = 0.0
	done = false
	step_time = 0.0
	_acc = {}
	_good_said = false
	_slow_said = false
	_limiter_said = false
	var e := entry()
	if e and e.car:
		_acc["auto0"] = e.car.automatic
		_acc["tc0"] = e.car.traction_control
		_acc["pits"] = e.pit_count
		_acc["progress0"] = e.progress
		_acc["crossings0"] = e.crossings
	_wait = _say("tutorial_" + str(step()[0])) + GAP
	step_changed.emit(index)


## Fala por id; devolve quanto dura (sem engenheiro, um tempo de leitura).
func _say(id: String) -> float:
	if engineer:
		var t: float = engineer.call("say_id", id)
		if t > 0.0:
			return t
	return 2.0


func _speaking() -> bool:
	return engineer != null and bool(engineer.call("speaking"))


func _physics_process(delta: float) -> void:
	if index < 0 or _finished or get_tree().paused:
		return
	var e := entry()
	if e == null or e.car == null:
		return
	step_time += delta
	_wait = maxf(_wait - delta, 0.0)
	_offtrack_wait = maxf(_offtrack_wait - delta, 0.0)
	if not done:
		progress = clampf(_check(e, delta), 0.0, 1.0)
		done = progress >= 1.0
	if _wait > 0.0 or _speaking():
		return
	if not done:
		if step_time > SLOW_HINT and not _slow_said:
			_slow_said = true
			_wait = _say("tutorial_hint_slow") + GAP
		return
	# Feito: um "boa" (não depois das etapas só de ouvir) e a próxima
	var info := str(step()[3]) == "info"
	if index >= STEPS.size() - 1:
		_finished = true
		completed.emit()
		if panel:
			panel.queue_redraw()
		return
	if not info and not _good_said:
		_good_said = true
		_wait = _say(_next_good()) + GAP * 0.5
		return
	_begin(index + 1)


func _next_good() -> String:
	if _good_bag.is_empty():
		_good_bag = GOOD_LINES.duplicate()
		_good_bag.shuffle()
	return _good_bag.pop_back()


func _pressed(action: String) -> bool:
	return InputMap.has_action(action) and Input.is_action_just_pressed(action)


## Progresso (0 a 1) da tarefa da etapa atual.
func _check(e: RaceEntry, delta: float) -> float:
	var car := e.car
	var kmh := car.speed_kmh
	match str(step()[3]):
		"info":
			return 1.0
		"speed":
			return kmh / 150.0
		"brake":
			if kmh >= 110.0:
				_acc["fast"] = true
			if not _acc.get("fast", false):
				return kmh / 110.0 * 0.5
			return 1.0 if kmh <= 60.0 else 0.5 + 0.5 * clampf((110.0 - kmh) / 50.0, 0.0, 1.0)
		"steer":
			# Distância na pista; fora dela a conta cai pela metade (e o Gerald avisa)
			var dist: float = _acc.get("dist", 0.0)
			if e.off_time > 0.6:
				if not _acc.get("off", false):
					_acc["off"] = true
					dist *= 0.5
					if _offtrack_wait <= 0.0 and not _speaking():
						_offtrack_wait = OFFTRACK_COOLDOWN
						_say("tutorial_hint_offtrack")
			else:
				_acc["off"] = false
				dist += car.linear_velocity.length() * delta
			_acc["dist"] = dist
			return dist / 900.0
		"line":
			var d: float = _acc.get("dist", 0.0) + car.linear_velocity.length() * delta
			_acc["dist"] = d
			return d / 700.0
		"camera":
			if _pressed("camera_next"):
				_acc["cam"] = true
			return 1.0 if _acc.get("cam", false) else 0.0
		"gears":
			# Troca de câmbio, uma marcha no manual e de volta ao que era
			var flips: int = _acc.get("flips", 0)
			if car.automatic != bool(_acc.get("last_auto", _acc.get("auto0", true))):
				flips += 1
				_acc["flips"] = flips
			_acc["last_auto"] = car.automatic
			if not car.automatic and (_pressed("shift_up") or _pressed("shift_down")):
				_acc["shifted"] = true
			var parts := mini(flips, 2) + (1 if _acc.get("shifted", false) else 0)
			return 1.0 if flips >= 2 and _acc.get("shifted", false) and car.automatic == bool(_acc.get("auto0", true)) else parts / 3.0 * 0.99
		"tc":
			var tflips: int = _acc.get("flips", 0)
			if car.traction_control != bool(_acc.get("last_tc", _acc.get("tc0", true))):
				tflips += 1
				_acc["flips"] = tflips
			_acc["last_tc"] = car.traction_control
			return 1.0 if tflips >= 2 and car.traction_control else tflips / 2.0 * 0.99
		"drs":
			var open: float = _acc.get("open", 0.0) + (delta if car.drs_open else 0.0)
			_acc["open"] = open
			return open / 1.0
		"boost":
			var used: float = _acc.get("used", 0.0) + (delta if car.boost_active else 0.0)
			_acc["used"] = used
			return used / 2.0
		"tyres":
			var compound: int = car.config.tyre_compound if car.config else 1
			var w: Vector2 = TYRES.WINDOW[clampi(compound, 0, TYRES.WINDOW.size() - 1)]
			var temps := car.tire_temp
			var avg := (temps[0] + temps[1] + temps[2] + temps[3]) * 0.25
			var lowest := minf(minf(temps[0], temps[1]), minf(temps[2], temps[3]))
			if lowest >= w.x:
				_acc["warm"] = _acc.get("warm", 0.0) + delta
			return 1.0 if _acc.get("warm", 0.0) >= 3.0 else clampf((avg - TYRES.BLANKET) / maxf(w.x - TYRES.BLANKET, 1.0), 0.0, 0.95)
		"bias":
			if _pressed("brake_bias_forward"):
				_acc["fwd"] = true
			if _pressed("brake_bias_rearward"):
				_acc["rear"] = true
			return (0.5 if _acc.get("fwd", false) else 0.0) + (0.5 if _acc.get("rear", false) else 0.0)
		"reset":
			if _pressed("reset_car"):
				_acc["reset"] = true
			return 1.0 if _acc.get("reset", false) else 0.0
		"pit_in":
			_watch_limiter(e)
			if e.in_pit:
				return 1.0
			# Quanto falta para a linha (a entrada fica antes dela)
			var length := manager.track.path.length
			return clampf(fposmod(e.s, length) / length, 0.0, 0.95)
		"pit_stop":
			_watch_limiter(e)
			if e.pit_count > int(_acc.get("pits", 0)):
				return 1.0
			return 0.6 if e.in_pit_stop else (0.3 if e.in_pit else 0.0)
		"pit_exit":
			_watch_limiter(e)
			return 1.0 if not e.in_pit else 0.5
		"lap":
			if e.crossings > int(_acc.get("crossings0", e.crossings)):
				return 1.0
			var length := manager.track.path.length
			return clampf((e.progress - float(_acc.get("progress0", e.progress))) / length, 0.0, 0.97)
	return 1.0


## Nos boxes rápido demais e sem o limitador: o Gerald lembra (uma vez por etapa).
func _watch_limiter(e: RaceEntry) -> void:
	if _limiter_said or not e.in_pit or e.in_pit_stop or e.car.limiter_on or e.car.speed_kmh < 84.0 or _speaking():
		return
	_limiter_said = true
	_say("tutorial_hint_limiter")


## Acabou? (todas as etapas feitas)
func finished() -> bool:
	return _finished


# ---------------------------------------------------------------------------
# Quadro da tarefa (canto de cima à esquerda; no treino a classificação não aparece)
# ---------------------------------------------------------------------------
class TaskPanel extends Control:
	var tutorial: Node
	var _shown: Array = []

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		Retro.events.changed.connect(queue_redraw)

	func _process(_d: float) -> void:
		if tutorial == null:
			return
		var now := [tutorial.get("index"), snappedf(float(tutorial.get("progress")), 0.01), tutorial.get("done"),
			tutorial.call("finished"), Retro.using_pad]
		if now != _shown:
			_shown = now
			queue_redraw()

	func _draw() -> void:
		if tutorial == null or int(tutorial.get("index")) < 0:
			return
		var s: Array = tutorial.call("step")
		var i: int = tutorial.get("index")
		var total: int = tutorial.call("step_count")
		var ok: bool = tutorial.get("done") or tutorial.call("finished")
		var accent := Retro.c("good") if ok else Retro.c("accent")
		var text: String = tutorial.call("task_text")
		var body := Retro.body(600)
		var w := size.x - 36
		var lines := maxi(body.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, w, 15).y / body.get_height(15), 1)
		var h := 96.0 + lines * 19.0
		var r := Rect2(0, 0, size.x, h)
		Retro.draw_panel(self, r, 0.5, false)
		draw_rect(Rect2(0, 0, 6, h), accent)
		Retro.draw_label(self, Retro.display(800), Vector2(18, 24), "TUTORIAL · ETAPA %d/%d" % [i + 1, total],
			HORIZONTAL_ALIGNMENT_LEFT, w, 12, Retro.c("text_2"))
		Retro.draw_glow_text(self, Retro.display(900), Vector2(18, 52), str(s[1]) + ("  · FEITO" if ok else ""), HORIZONTAL_ALIGNMENT_LEFT,
			w, 22, accent, accent)
		draw_multiline_string_outline(body, Vector2(18, 78), text, HORIZONTAL_ALIGNMENT_LEFT, w, 15, -1, 4, Color(Retro.c("bg"), 0.85))
		draw_multiline_string(body, Vector2(18, 78), text, HORIZONTAL_ALIGNMENT_LEFT, w, 15, -1, Retro.c("text"))
		# Barra de progresso da tarefa
		if str(s[3]) != "info":
			var bar := Rect2(18, h - 16, w, 6)
			draw_rect(bar, Color(Retro.c("bg"), 0.8))
			draw_rect(Rect2(bar.position, Vector2(bar.size.x * float(tutorial.get("progress")), bar.size.y)), accent)
		Retro.draw_corners(self, r.grow(1.0), Color(accent, 0.8), 10.0, 2.0)
