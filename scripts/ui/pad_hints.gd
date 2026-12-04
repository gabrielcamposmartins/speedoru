extends RefCounted
## Dicas de botão do controle na interface: o desenho do botão ao lado do que ele faz ("R1" à
## direita das abas, "Start" no botão LARGAR, "✕ Selecionar / ○ Voltar" no rodapé...). Só aparecem
## quando o último comando veio de um controle (`active`); com teclado e mouse somem.
##
## Os nomes seguem o controle ligado (style()): PlayStation (✕ ○ □ △, L1/R1, Options), Xbox
## (A B X Y, LB/RB, Start) ou Nintendo. As ações continuam sendo as do Godot (JOY_BUTTON_A é o botão
## de baixo em qualquer controle).
##
## * chip(botão): o desenho de um botão (Control); attach(alvo, botão, lado) prende um chip na
##   borda de qualquer Control (um botão, o carrossel, a barra de abas).
## * bar([[botão, texto], ...]): linha de dicas para o rodapé de uma tela.
## * label(botão): o nome em texto ("R1", "Cruz"), para frases.
##
## Sem class_name: quem usa carrega com preload.

## Gatilhos (não são botões no Godot: eixos), para chip() e label().
const LT := 100
const RT := 101
## Direcional inteiro (navegar) e analógico esquerdo.
const DPAD := 102
const STICK := 103

static var active := false
static var device := 0
static var _events: Events
static var _style_cache := {}


class Events extends RefCounted:
	signal changed


static func events() -> Events:
	if _events == null:
		_events = Events.new()
	return _events


## Chamado a cada evento de entrada (GameSettings._input): liga as dicas com o controle e desliga
## com teclado ou mouse.
static func note_event(event: InputEvent) -> void:
	var now := active
	if event is InputEventJoypadButton:
		if (event as InputEventJoypadButton).pressed:
			now = true
			device = event.device
	elif event is InputEventJoypadMotion:
		if absf((event as InputEventJoypadMotion).axis_value) > 0.5:
			now = true
			device = event.device
	elif event is InputEventKey:
		if (event as InputEventKey).pressed:
			now = false
	elif event is InputEventMouseButton or (event is InputEventMouseMotion and (event as InputEventMouseMotion).relative.length() > 4.0):
		now = false
	if now != active:
		active = now
		events().changed.emit()


## Família do controle em uso: "ps", "xbox" ou "nintendo" (pelo nome que o sistema dá a ele).
static func style() -> String:
	if _style_cache.has(device):
		return _style_cache[device]
	var name := Input.get_joy_name(device).to_lower()
	var out := "xbox"
	for key in ["ps4", "ps5", "ps3", "dualsense", "dualshock", "sony", "playstation", "wireless controller"]:
		if name.contains(key):
			out = "ps"
	for key in ["nintendo", "switch", "joy-con", "pro controller"]:
		if name.contains(key):
			out = "nintendo"
	if name != "":
		_style_cache[device] = out
	return out


## Nome do botão em texto, no estilo do controle em uso.
static func label(button: int) -> String:
	var s := style()
	var names := {
		JOY_BUTTON_A: {"ps": "Cruz", "xbox": "A", "nintendo": "B"},
		JOY_BUTTON_B: {"ps": "Círculo", "xbox": "B", "nintendo": "A"},
		JOY_BUTTON_X: {"ps": "Quadrado", "xbox": "X", "nintendo": "Y"},
		JOY_BUTTON_Y: {"ps": "Triângulo", "xbox": "Y", "nintendo": "X"},
		JOY_BUTTON_LEFT_SHOULDER: {"ps": "L1", "xbox": "LB", "nintendo": "L"},
		JOY_BUTTON_RIGHT_SHOULDER: {"ps": "R1", "xbox": "RB", "nintendo": "R"},
		LT: {"ps": "L2", "xbox": "LT", "nintendo": "ZL"},
		RT: {"ps": "R2", "xbox": "RT", "nintendo": "ZR"},
		JOY_BUTTON_START: {"ps": "Options", "xbox": "Start", "nintendo": "+"},
		JOY_BUTTON_BACK: {"ps": "Share", "xbox": "Back", "nintendo": "−"},
		JOY_BUTTON_LEFT_STICK: {"ps": "L3", "xbox": "L3", "nintendo": "L3"},
		JOY_BUTTON_RIGHT_STICK: {"ps": "R3", "xbox": "R3", "nintendo": "R3"},
		JOY_BUTTON_TOUCHPAD: {"ps": "Touchpad", "xbox": "Touchpad", "nintendo": "Touchpad"},
		JOY_BUTTON_MISC1: {"ps": "Mic", "xbox": "Share", "nintendo": "Captura"},
		JOY_BUTTON_DPAD_UP: {"ps": "D-pad ↑", "xbox": "D-pad ↑", "nintendo": "D-pad ↑"},
		JOY_BUTTON_DPAD_DOWN: {"ps": "D-pad ↓", "xbox": "D-pad ↓", "nintendo": "D-pad ↓"},
		JOY_BUTTON_DPAD_LEFT: {"ps": "D-pad ←", "xbox": "D-pad ←", "nintendo": "D-pad ←"},
		JOY_BUTTON_DPAD_RIGHT: {"ps": "D-pad →", "xbox": "D-pad →", "nintendo": "D-pad →"},
		DPAD: {"ps": "D-pad", "xbox": "D-pad", "nintendo": "D-pad"},
		STICK: {"ps": "L", "xbox": "L", "nintendo": "L"},
	}
	if names.has(button):
		return str(names[button][s])
	return str(button)


## O desenho de um botão. Some sozinho quando o jogador volta para teclado e mouse.
static func chip(button: int, size := 22.0) -> Control:
	var c := Chip.new()
	c.button = button
	c.height = size
	return c


## Prende um chip na borda de um Control: side "left", "right" (fora da borda, no meio da altura),
## "in_left", "in_right" (dentro, no meio da altura), "top_right" (no canto de cima, por dentro) ou
## "badge" (no canto de cima, metade para fora: para botões com texto).
static func attach(target: Control, button: int, side := "in_right", size := 22.0) -> Control:
	var c := chip(button, size) as Chip
	c.side = side
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	target.add_child(c)
	c.place.call_deferred()
	target.resized.connect(c.place)
	return c


## Linha de dicas ([[botão, texto], ...]) para o rodapé de uma tela.
static func bar(items: Array) -> Control:
	var row := HintBar.new()
	row.items = items
	return row


class Chip extends Control:
	const PadHints := preload("res://scripts/ui/pad_hints.gd")
	var button := JOY_BUTTON_A
	var height := 22.0
	var side := ""

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		PadHints.events().changed.connect(_sync)
		Retro.events.changed.connect(queue_redraw)
		_sync()

	func _sync() -> void:
		visible = PadHints.active
		custom_minimum_size = Vector2(_width(), height)
		size = custom_minimum_size
		if side != "":
			place()
		queue_redraw()

	func _face() -> bool:
		return button in [JOY_BUTTON_A, JOY_BUTTON_B, JOY_BUTTON_X, JOY_BUTTON_Y]

	func _text() -> String:
		return PadHints.label(button).to_upper()

	func _width() -> float:
		if _face() or button in [PadHints.DPAD, PadHints.STICK]:
			return height
		var f := Retro.display(800)
		return maxf(f.get_string_size(_text(), HORIZONTAL_ALIGNMENT_LEFT, -1, int(height * 0.5)).x + height * 0.7, height * 1.3)

	## Posição na borda do pai (attach).
	func place() -> void:
		var p := get_parent() as Control
		if p == null or side == "":
			return
		var w := _width()
		match side:
			"left":
				position = Vector2(-w - 6.0, (p.size.y - height) * 0.5)
			"right":
				position = Vector2(p.size.x + 6.0, (p.size.y - height) * 0.5)
			"in_left":
				position = Vector2(8.0, (p.size.y - height) * 0.5)
			"top_right":
				position = Vector2(p.size.x - w - 6.0, 6.0)
			"badge":
				# No canto de cima, metade para fora: não cobre o texto do botão
				position = Vector2(p.size.x - w - 4.0, -height * 0.55)
			_:
				position = Vector2(p.size.x - w - 8.0, (p.size.y - height) * 0.5)

	func _draw() -> void:
		var w := _width()
		var r := Rect2(0, 0, w, height)
		var ink := Retro.c("text")
		var bg := Color(Retro.c("bg"), 0.92)
		var c := r.get_center()
		var s := PadHints.style()
		if _face():
			draw_circle(c, height * 0.5, bg)
			draw_arc(c, height * 0.5 - 1.0, 0, TAU, 28, Color(ink, 0.85), 1.5)
			var k := height * 0.2
			if s == "ps":
				match button:
					JOY_BUTTON_A:
						var col := Color("7ab8ff")
						draw_line(c + Vector2(-k, -k), c + Vector2(k, k), col, 2.0)
						draw_line(c + Vector2(-k, k), c + Vector2(k, -k), col, 2.0)
					JOY_BUTTON_B:
						draw_arc(c, k * 1.15, 0, TAU, 20, Color("ff6b6b"), 2.0)
					JOY_BUTTON_X:
						draw_rect(Rect2(c - Vector2(k, k), Vector2(k, k) * 2.0), Color("ff8fd8"), false, 2.0)
					JOY_BUTTON_Y:
						draw_polyline(PackedVector2Array([c + Vector2(0, -k * 1.2), c + Vector2(k * 1.15, k * 0.85), c + Vector2(-k * 1.15, k * 0.85),
							c + Vector2(0, -k * 1.2)]), Color("5ff3c0"), 2.0)
			else:
				var cols := {JOY_BUTTON_A: "6ee06e", JOY_BUTTON_B: "ff6b6b", JOY_BUTTON_X: "6aa8ff", JOY_BUTTON_Y: "ffd84d"}
				var f := Retro.display(800)
				var fs := int(height * 0.58)
				draw_string(f, Vector2(0, c.y + fs * 0.36), PadHints.label(button), HORIZONTAL_ALIGNMENT_CENTER, w, fs, Color(str(cols[button])))
			return
		if button == PadHints.DPAD:
			var a := height * 0.16
			draw_rect(Rect2(c - Vector2(a, height * 0.42), Vector2(a * 2.0, height * 0.84)), bg)
			draw_rect(Rect2(c - Vector2(height * 0.42, a), Vector2(height * 0.84, a * 2.0)), bg)
			draw_rect(Rect2(c - Vector2(a, height * 0.42), Vector2(a * 2.0, height * 0.84)), Color(ink, 0.85), false, 1.5)
			draw_rect(Rect2(c - Vector2(height * 0.42, a), Vector2(height * 0.84, a * 2.0)), Color(ink, 0.85), false, 1.5)
			draw_rect(Rect2(c - Vector2(a, a) * 0.8, Vector2(a, a) * 1.6), bg)
			return
		if button == PadHints.STICK:
			draw_circle(c, height * 0.5, bg)
			draw_arc(c, height * 0.5 - 1.0, 0, TAU, 28, Color(ink, 0.85), 1.5)
			draw_circle(c, height * 0.24, Color(ink, 0.85))
			return
		# Pílula com o nome (L1, R1, Start, Options, Touchpad...)
		var rad := height * 0.32
		var sb := StyleBoxFlat.new()
		sb.bg_color = bg
		sb.border_color = Color(ink, 0.85)
		sb.set_border_width_all(1)
		sb.border_width_bottom = 2
		sb.set_corner_radius_all(int(rad))
		draw_style_box(sb, r)
		var f := Retro.display(800)
		var fs := int(height * 0.5)
		draw_string(f, Vector2(0, c.y + fs * 0.36), _text(), HORIZONTAL_ALIGNMENT_CENTER, w, fs, ink)


class HintBar extends HBoxContainer:
	const PadHints := preload("res://scripts/ui/pad_hints.gd")
	var items: Array = []

	func _ready() -> void:
		add_theme_constant_override("separation", 6)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		PadHints.events().changed.connect(_sync)
		_build()
		_sync()

	func _sync() -> void:
		visible = PadHints.active

	func set_items(list: Array) -> void:
		items = list
		if is_inside_tree():
			_build()

	func _build() -> void:
		for c in get_children():
			c.queue_free()
		for it: Array in items:
			var buttons: Array = it[0] if it[0] is Array else [it[0]]
			for b: int in buttons:
				add_child(PadHints.chip(b, 20.0))
			var l := Label.new()
			l.text = str(it[1])
			l.add_theme_font_size_override("font_size", 13)
			l.add_theme_color_override("font_color", Retro.c("text_2"))
			l.mouse_filter = Control.MOUSE_FILTER_IGNORE
			add_child(l)
			var gap := Control.new()
			gap.custom_minimum_size = Vector2(10, 0)
			add_child(gap)
