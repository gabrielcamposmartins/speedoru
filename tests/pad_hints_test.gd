extends SceneTree
## godot --headless --path . -s res://tests/pad_hints_test.gd
## Dicas de botão do controle e o manual do jogo.
## * PadHints: liga com o controle e desliga com teclado/mouse; nomes por família de controle
##   (PlayStation, Xbox); os chips somem sem controle.
## * Menu: cada tela registra o que os botões fazem (Start corre no solo, L1/R1 giram o carrossel,
##   Y abre o manual na página inicial, L1/R1 trocam de capítulo no manual) e resume no rodapé.
## * Manual: todos os capítulos montam o texto (com as teclas preenchidas) sem sobrar "%s".

const PAD := preload("res://scripts/ui/pad_hints.gd")
const MANUAL := preload("res://scripts/menu/manual_panel.gd")

var failures := 0


func _check(ok: bool, msg: String) -> void:
	print(("  OK   " if ok else "  FALHA ") + msg)
	if not ok:
		failures += 1


func _initialize() -> void:
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _pad(button: int) -> InputEventJoypadButton:
	var ev := InputEventJoypadButton.new()
	ev.button_index = button
	ev.pressed = true
	return ev


func _run() -> void:
	print("== PadHints ==")
	PAD.active = false
	var key := InputEventKey.new()
	key.pressed = true
	key.keycode = KEY_A
	PAD.note_event(_pad(JOY_BUTTON_A))
	_check(PAD.active, "botão do controle liga as dicas")
	PAD.note_event(key)
	_check(not PAD.active, "tecla desliga as dicas")
	var motion := InputEventJoypadMotion.new()
	motion.axis = JOY_AXIS_LEFT_X
	motion.axis_value = 0.1
	PAD.note_event(motion)
	_check(not PAD.active, "analógico parado (folga) não liga as dicas")
	motion.axis_value = 0.9
	PAD.note_event(motion)
	_check(PAD.active, "analógico empurrado liga as dicas")
	PAD._style_cache[PAD.device] = "ps"
	_check(PAD.label(JOY_BUTTON_RIGHT_SHOULDER) == "R1" and PAD.label(JOY_BUTTON_START) == "Options" and PAD.label(PAD.RT) == "R2"
		and PAD.label(JOY_BUTTON_A) == "Cruz", "nomes de PlayStation: R1, R2, Options, Cruz")
	PAD._style_cache[PAD.device] = "xbox"
	_check(PAD.label(JOY_BUTTON_RIGHT_SHOULDER) == "RB" and PAD.label(JOY_BUTTON_START) == "Start" and PAD.label(PAD.RT) == "RT"
		and PAD.label(JOY_BUTTON_A) == "A", "nomes de Xbox: RB, RT, Start, A")
	var jb := InputEventJoypadButton.new()
	jb.button_index = JOY_BUTTON_LEFT_SHOULDER
	_check(GameSettings.event_label(jb) == "Botão LB", "Configurações › Controles usa o mesmo nome (%s)" % GameSettings.event_label(jb))
	var chip := PAD.chip(JOY_BUTTON_START)
	root.add_child(chip)
	await _frames(2)
	_check(chip.visible and chip.custom_minimum_size.x > chip.custom_minimum_size.y, "chip do Start visível e em formato de pílula")
	PAD.note_event(key)
	_check(not chip.visible, "chip some com o teclado")
	chip.queue_free()

	print("== Menu ==")
	var scene := (load("res://scenes/menu/main_menu.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	current_scene = scene
	await _frames(20)
	var ui: MenuUI = scene.ui
	_check(ui.screen == "home" and ui.pad_actions.has(JOY_BUTTON_Y) and root.find_child("ManualButton", true, false) != null,
		"página inicial: botão ? do manual, com Y no controle")
	ui._unhandled_input(_pad(JOY_BUTTON_Y))
	await _frames(6)
	_check(ui.screen == "manual" and root.find_child("Manual", true, false) != null, "Y abre o manual")
	var manual := root.find_child("Manual", true, false)
	MANUAL.chapter = 0
	manual.call("open", 0)
	ui._unhandled_input(_pad(JOY_BUTTON_RIGHT_SHOULDER))
	_check(MANUAL.chapter == 1, "R1 vai para o capítulo seguinte")
	ui._unhandled_input(_pad(JOY_BUTTON_LEFT_SHOULDER))
	ui._unhandled_input(_pad(JOY_BUTTON_LEFT_SHOULDER))
	_check(MANUAL.chapter == MANUAL.chapters().size() - 1, "L1 dá a volta para o último capítulo")
	var clean := true
	var list := MANUAL.chapters()
	for k in list.size():
		var text: String = MANUAL._controls() if str(list[k][1]) == "" else MANUAL._fill(k, str(list[k][1]))
		if text.length() < 200 or text.contains("%s") or text.contains("%d"):
			clean = false
			print("    capítulo %d (%s): %d letras" % [k, list[k][0], text.length()])
	_check(clean and list.size() >= 8, "os %d capítulos montam o texto sem sobrar marcador" % list.size())
	_check(MANUAL._controls().contains("Boost da bateria") and MANUAL._controls().contains("CONTROLE"), "capítulo de controles lista as ações com teclado e controle")
	var f1 := InputEventKey.new()
	f1.pressed = true
	f1.keycode = KEY_F1
	ui.show_screen("home")
	await _frames(4)
	ui._unhandled_input(f1)
	await _frames(4)
	_check(ui.screen == "manual", "F1 abre o manual")
	ui.show_screen("solo")
	await _frames(8)
	var carousel := root.find_child("TrackCarousel", true, false) as TrackCarousel
	_check(ui.pad_actions.has(JOY_BUTTON_START) and ui.pad_actions.has(JOY_BUTTON_LEFT_SHOULDER) and ui.pad_actions.has(JOY_BUTTON_RIGHT_SHOULDER),
		"Jogar solo: Start, L1 e R1 com função")
	var before := carousel.selected
	ui._unhandled_input(_pad(JOY_BUTTON_RIGHT_SHOULDER))
	_check(carousel.selected != before, "R1 gira o carrossel de pistas (%d → %d)" % [before, carousel.selected])
	ui._unhandled_input(_pad(JOY_BUTTON_LEFT_SHOULDER))
	_check(carousel.selected == before, "L1 volta para a pista de antes")
	ui.show_screen("garage")
	await _frames(8)
	_check(not ui.pad_actions.has(JOY_BUTTON_START), "garagem: Start sem função (não corre por engano)")
	var tab := StudioPanel.last_category
	ui._unhandled_input(_pad(JOY_BUTTON_RIGHT_SHOULDER))
	await _frames(4)
	_check(StudioPanel.last_category != tab or ui.garage_tab == 1, "garagem: R1 troca de aba")
	ui.show_screen("home")
	await _frames(4)
	print("Falhas: %d" % failures)
	quit(1 if failures > 0 else 0)
