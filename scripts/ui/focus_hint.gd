extends CanvasLayer
## Dica de seleção dos menus, a mesma do seletor de pneus: ao passar de um item para outro com o
## controle ou o teclado toca o toque curto de seleção (UiSounds.tyre_move) e um marcador na cor
## de destaque desliza do item anterior até o novo e pulsa nele — moldura com cantoneiras, um véu
## que acende e some, e a barra embaixo, como a do cartão do pneu escolhido.
##
## Vale em todos os menus do jogo de uma vez só: escuta a troca de foco da janela
## (Viewport.gui_focus_changed), sem mexer em cada tela. Só aparece navegando com controle ou
## teclado; com o mouse o marcador some e nada toca. Trocas de foco que não são do jogador (a tela
## foi refeita e o foco voltou para o mesmo lugar) não tocam.
##
## Os quatro lados sempre MOVEM o foco (CIMA/BAIXO/ESQUERDA/DIREITA); nenhum deles edita um campo.
## As exceções eram os controles que usam ESQUERDA/DIREITA para si — o controle deslizante
## (Slider) e o carrossel de pistas —, dos quais não se saía pelos lados. Eles agora só são
## editados depois de confirmados:
##   * em foco, os lados passam por ele como por qualquer item, e a dica "A editar" aparece;
##   * A/Enter entra na edição (o marcador fica amarelo, dica "◄ ► ajustar · B concluir");
##   * na edição ESQUERDA/DIREITA mudam o valor; B/Esc ou A/Enter concluem (o B não volta a tela);
##     CIMA/BAIXO também concluem e seguem para o item vizinho.
## Vale para todo Slider e para qualquer controle com a meta SIDE_EDIT (o valor é o verbo da dica:
## "trocar a pista"). Uma tela que se refaz a cada passo (a sala online troca de pista e chega
## outra do servidor) não tira o jogador da edição: o controle novo no mesmo lugar a herda.
## Com o mouse nada muda (arrastar e clicar continuam valendo).
##
## Sem class_name: o GameSettings (autoload) cria um só, com preload.

const PAD := preload("res://scripts/ui/pad_hints.gd")
## Meta dos controles que usam ESQUERDA/DIREITA para si (além dos Slider): o verbo da dica.
const SIDE_EDIT := "side_edit"
## Volume do toque (dB) e o intervalo mínimo entre dois toques (s).
const TICK_DB := -17.0
const TICK_GAP := 0.045
## Tempos (s) do deslize do marcador e do pulso.
const SLIDE := 0.11
const PULSE := 0.38
## Uma troca de foco só é do jogador se houve um comando de navegação há no máximo isto (s).
const NAV_WINDOW := 0.35
## Tempo (s) que a edição espera pelo controle novo quando a tela se refaz.
const ADOPT_WINDOW := 0.8

## Quantos toques já tocou (para os testes).
var ticks := 0

var _marker: Marker
var _target: Control
## Controle em edição (null = nenhum), a classe/nome e o lugar dele (para a tela que se refaz).
var _editing: Control
var _editing_key := ""
var _editing_at := Vector2.ZERO
var _orphan := 0.0
## Navegando com controle/teclado (falso com o mouse).
var _nav := false
var _since_nav := 99.0
var _since_tick := 99.0
var _rect := Rect2()
var _from := Rect2()
var _slide := 1.0
var _pulse := 0.0
var _shown := false


func _ready() -> void:
	layer = 118
	process_mode = Node.PROCESS_MODE_ALWAYS
	_marker = Marker.new()
	_marker.hint = self
	_marker.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_marker.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_marker)
	get_viewport().gui_focus_changed.connect(_on_focus)


## O controle usa ESQUERDA/DIREITA para si (e por isso só é editado depois do A)?
static func side_editable(c: Control) -> bool:
	if c == null:
		return false
	if c is Slider:
		return (c as Slider).editable
	return c.has_meta(SIDE_EDIT)


static func _key(c: Control) -> String:
	return "%s:%s" % [c.get_class(), "" if str(c.name).begins_with("@") else str(c.name)]


func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton or (event is InputEventMouseMotion and (event as InputEventMouseMotion).relative.length() > 2.0):
		_nav = false
		_stop_editing()
		return
	var pressed := false
	if event is InputEventJoypadButton:
		pressed = (event as InputEventJoypadButton).pressed
	elif event is InputEventKey:
		pressed = (event as InputEventKey).pressed
	elif event is InputEventAction:
		pressed = (event as InputEventAction).pressed
	elif event is InputEventJoypadMotion:
		pressed = absf((event as InputEventJoypadMotion).axis_value) > 0.5
	if not pressed:
		return
	_nav = true
	_since_nav = 0.0
	var owner := get_viewport().gui_get_focus_owner()
	if not side_editable(owner):
		return
	if editing() == owner:
		# Editando: os lados mudam o valor (o próprio controle cuida); A/B concluem; cima/baixo saem
		if event.is_action_pressed("ui_cancel") or event.is_action_pressed("ui_accept"):
			_stop_editing()
			_pulse = 1.0
			_tick()
			get_viewport().set_input_as_handled()
		elif event.is_action_pressed("ui_up", true) or event.is_action_pressed("ui_down", true):
			_stop_editing()
		return
	if event.is_action_pressed("ui_accept"):
		_editing = owner
		_editing_key = _key(owner)
		_editing_at = owner.get_global_rect().position
		_orphan = 0.0
		_pulse = 1.0
		_tick()
		_marker.queue_redraw()
		get_viewport().set_input_as_handled()
		return
	# Sem editar, os lados passam por ele como por qualquer item
	var side := -1
	if event.is_action_pressed("ui_left", true):
		side = SIDE_LEFT
	elif event.is_action_pressed("ui_right", true):
		side = SIDE_RIGHT
	if side >= 0:
		var next := owner.find_valid_focus_neighbor(side as Side)
		if next:
			next.grab_focus()
		get_viewport().set_input_as_handled()


func _stop_editing() -> void:
	if _editing_key != "":
		_editing = null
		_editing_key = ""
		_marker.queue_redraw()


## Controle em edição agora (null = nenhum) — para os testes, as telas e o marcador.
func editing() -> Control:
	if _editing_key == "" or not is_instance_valid(_editing) or _editing.is_queued_for_deletion() or not _editing.is_inside_tree():
		return null
	return _editing


## Texto da dica embaixo do marcador ("" = nenhuma): só nos controles editados pelos lados.
func hint_text() -> String:
	if not is_instance_valid(_target) or not side_editable(_target):
		return ""
	var accept := PAD.label(JOY_BUTTON_A) if PAD.active else "Enter"
	var back := PAD.label(JOY_BUTTON_B) if PAD.active else "Esc"
	var verb := str(_target.get_meta(SIDE_EDIT)) if _target.has_meta(SIDE_EDIT) else ""
	if editing() == _target:
		return "◄ ► %s  ·  %s concluir" % [verb if verb != "" else "ajustar", back]
	return "%s %s" % [accept, verb if verb != "" else "editar"]


func _tick() -> void:
	if _since_tick < TICK_GAP:
		return
	_since_tick = 0.0
	ticks += 1
	UiSounds.play(self, UiSounds.tyre_move(), TICK_DB)


func _on_focus(control: Control) -> void:
	if control == null or control.get_viewport() != get_viewport():
		return
	if _editing_key != "" and control != _editing:
		# A tela foi refeita no meio da edição: o controle novo, igual e no mesmo lugar, a herda
		var same_place := control.get_global_rect().position.distance_to(_editing_at) < 12.0
		if editing() == null and side_editable(control) and _key(control) == _editing_key \
				and (not str(control.name).begins_with("@") or same_place):
			_editing = control
			_orphan = 0.0
		else:
			_stop_editing()
	var rect := _visual_rect(control)
	var moved := not _shown or _target == null or not is_instance_valid(_target) or rect.position.distance_to(_rect.position) > 4.0 \
		or absf(rect.size.x - _rect.size.x) > 4.0
	_target = control
	if not _nav or _since_nav > NAV_WINDOW:
		return
	if moved:
		# Desliza de onde o marcador estava (ou nasce no próprio item) e pulsa
		_from = _rect if _shown else rect
		_slide = 0.0
		_pulse = 1.0
		_tick()


func _process(delta: float) -> void:
	_since_nav += delta
	_since_tick += delta
	_pulse = move_toward(_pulse, 0.0, delta / PULSE)
	if _editing_key != "":
		var edited := editing()
		if edited == null:
			# (o controle sumiu: espera um pouco pelo que vem no lugar dele)
			_orphan += delta
			if _orphan > ADOPT_WINDOW:
				_stop_editing()
		elif not edited.has_focus():
			_stop_editing()
		else:
			_orphan = 0.0
			_editing_at = edited.get_global_rect().position
	var show := _nav and _target != null and is_instance_valid(_target) and _target.is_visible_in_tree() and _target.has_focus()
	if show:
		var goal := _visual_rect(_target)
		_slide = move_toward(_slide, 1.0, delta / SLIDE)
		var k := _slide * _slide * (3.0 - 2.0 * _slide)
		_rect = Rect2(_from.position.lerp(goal.position, k), _from.size.lerp(goal.size, k)) if _slide < 1.0 else goal
	if show != _shown or show:
		_shown = show
		_marker.queue_redraw()


## Onde o controle aparece: o retângulo dele, ou o que ele informa (focus_rect: as linhas da garagem
## crescem e se deslocam quando selecionadas, e o marcador vai junto).
static func _visual_rect(c: Control) -> Rect2:
	if c.has_method("focus_rect"):
		return c.call("focus_rect")
	return c.get_global_rect()


## Retângulo do marcador agora (na tela) e se ele está à mostra — para os testes.
func marker_rect() -> Rect2:
	return _rect


func showing() -> bool:
	return _shown


## O desenho do marcador: moldura com cantoneiras, véu do pulso, a barra embaixo e, num controle
## editado pelos lados, a dica de como editar.
class Marker extends Control:
	var hint: Node

	func _draw() -> void:
		if hint == null or not bool(hint.call("showing")):
			return
		var pulse: float = hint.get("_pulse")
		var editing: bool = hint.call("editing") != null
		var accent := Retro.c("warn") if editing else Retro.c("accent_2")
		var frame: Rect2 = (hint.call("marker_rect") as Rect2).grow(3.0 + 3.0 * pulse)
		draw_rect(frame, Color(accent, (0.14 if editing else 0.06) + 0.24 * pulse))
		draw_rect(frame, Color(accent, 0.55 + 0.4 * pulse), false, 2.0)
		Retro.draw_corners(self, frame.grow(2.0), accent, 10.0, 2.0, true)
		# Barra do item escolhido, embaixo (como no cartão do pneu)
		draw_rect(Rect2(frame.position.x, frame.end.y + 2.0, frame.size.x, 3.0), Color(accent, 0.9))
		var mid := frame.position.x + frame.size.x * 0.5
		draw_colored_polygon(PackedVector2Array([Vector2(mid - 5.0, frame.end.y + 5.0), Vector2(mid + 5.0, frame.end.y + 5.0),
			Vector2(mid, frame.end.y + 10.0)]), Color(accent, 0.9))
		# Dica de edição: "A editar" / "◄ ► ajustar · B concluir"
		var text := str(hint.call("hint_text"))
		if text != "":
			var font := Retro.display(700)
			var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x + 18.0
			var chip := Rect2(mid - w * 0.5, frame.end.y + 12.0, w, 22.0)
			# (sem espaço embaixo, a dica vai para cima do item)
			if chip.end.y > size.y - 4.0:
				chip.position.y = frame.position.y - 28.0
			draw_rect(chip, Color(Retro.c("bg"), 0.92))
			draw_rect(chip, Color(accent, 0.9), false, 1.0)
			draw_string(font, chip.position + Vector2(9.0, 15.5), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, accent)
