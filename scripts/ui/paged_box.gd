extends VBoxContainer
## Paginação no lugar da rolagem (Loja, Estúdio, Galeria e Piloto da garagem do menu).
##
## Guarda um conteúdo mais alto que o espaço e mostra uma página dele por vez, sem cortar item
## nenhum ao meio: as quebras caem entre as linhas do conteúdo (linhas de cartões de uma grade,
## linhas de um formulário), um título de seção não fica sozinho no fim da página e um bloco que
## cabe inteiro numa página não é dividido. Embaixo, a barra "◄ PÁGINA 2 / 5 ►".
##
## * Mouse: os botões da barra ou a roda.
## * Controle/teclado: o foco passa de uma página para a outra sozinho (descer do último item de
##   uma página abre a seguinte); a tela dona pode ligar botões a flip() (na garagem, L2/R2).
## * Conteúdo que cabe inteiro: uma página só, sem barra.
##
## Uso: add_child(pager); pager.set_content(conteudo). O conteúdo pode ser refeito à vontade
## (apagar e criar filhos): as páginas são recalculadas e a página aberta continua a mesma.
## compact = true (antes de entrar na árvore): barra de um botão só ("1/2 ▾", que passa para a
## página seguinte e dá a volta), para colunas estreitas como a das abas do Estúdio.
##
## Sem class_name: quem usa faz preload.

signal page_changed(page: int)

const PAD := preload("res://scripts/ui/pad_hints.gd")
## Abaixo desta altura (px) não pagina (painel ainda sem tamanho, ou num lugar sem altura fixa).
const MIN_HEIGHT := 90.0
## Um bloco mais alto que esta fração da página é quebrado pelas linhas de dentro dele.
const SPLIT_OVER := 0.5

## Página aberta (0 = a primeira).
var page := 0
var compact := false
## Página em que abrir (para telas que apagam e recriam o paginador a cada mudança, como a do
## Piloto): vale uma vez, assim que o conteúdo tiver páginas.
var initial_page := 0
## Botões do controle desenhados ao lado das setas (0 = nenhum). Só o desenho: quem liga os
## botões a flip() é a tela dona.
var prev_button := 0
var next_button := 0

var _window: Control
var _clip: Control
var _content: Control
var _bar: HBoxContainer
var _label: Label
var _prev: Button
var _next: Button
var _cycle: Button
var _starts := PackedFloat32Array([0.0])
var _ends := PackedFloat32Array([0.0])
var _view := 0.0
var _dirty := true
var _settling := 0
var _since := 0.0
var _last_min := Vector2(-1, -1)
var _last_size := Vector2(-1, -1)
## Controle que ganhou o foco: a página dele abre quando as posições estiverem assentadas.
var _follow: Control
## Controle a mostrar mesmo sem foco (a aba escolhida de uma coluna de abas), idem.
var _reveal: Control


func _init() -> void:
	add_theme_constant_override("separation", 6)
	_window = Control.new()
	_window.name = "Window"
	_window.clip_contents = true
	_window.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_window.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_window.gui_input.connect(_on_window_input)
	add_child(_window)
	_clip = Control.new()
	_clip.name = "Page"
	_clip.clip_contents = true
	_clip.mouse_filter = Control.MOUSE_FILTER_PASS
	_window.add_child(_clip)


func _ready() -> void:
	_bar = HBoxContainer.new()
	_bar.name = "PageBar"
	_bar.add_theme_constant_override("separation", 6)
	_bar.alignment = BoxContainer.ALIGNMENT_CENTER
	_bar.visible = false
	add_child(_bar)
	if compact:
		_cycle = _bar_button("1/1", 0.0)
		_cycle.tooltip_text = "Próxima página"
		# (coluna estreita: sem as margens do tema, para o "1/2" caber na largura das abas)
		_cycle.clip_text = true
		_cycle.add_theme_font_override("font", Retro.display(700))
		_cycle.add_theme_font_size_override("font_size", 11)
		for state in ["normal", "hover", "pressed"]:
			var style := StyleBoxFlat.new()
			style.bg_color = Color(Retro.c("surface_2"), 0.9 if state == "normal" else 1.0)
			style.border_color = Retro.c("accent_2") if state != "normal" else Retro.line(2)
			style.set_border_width_all(1)
			style.set_content_margin_all(2.0)
			_cycle.add_theme_stylebox_override(state, style)
		_cycle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_cycle.pressed.connect(func() -> void: to_page((page + 1) % page_count()))
		_bar.add_child(_cycle)
	else:
		if prev_button != 0:
			_bar.add_child(_chip(prev_button))
		_prev = _bar_button("◄", 34.0)
		_prev.tooltip_text = "Página anterior"
		_prev.pressed.connect(flip.bind(-1))
		_bar.add_child(_prev)
		_label = Label.new()
		_label.custom_minimum_size = Vector2(118, 0)
		_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_label.add_theme_font_override("font", Retro.display(700))
		_label.add_theme_font_size_override("font_size", 11)
		_label.add_theme_color_override("font_color", Retro.c("text_2"))
		_bar.add_child(_label)
		_next = _bar_button("►", 34.0)
		_next.tooltip_text = "Próxima página"
		_next.pressed.connect(flip.bind(1))
		_bar.add_child(_next)
		if next_button != 0:
			_bar.add_child(_chip(next_button))
	get_viewport().gui_focus_changed.connect(_on_focus)


func _exit_tree() -> void:
	var vp := get_viewport()
	if vp and vp.gui_focus_changed.is_connected(_on_focus):
		vp.gui_focus_changed.disconnect(_on_focus)


func _bar_button(text: String, width: float) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(width, 24)
	b.add_theme_font_size_override("font_size", 11)
	return b


func _chip(button: int) -> Control:
	var chip := PAD.chip(button, 20.0)
	chip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return chip


## Põe o conteúdo a paginar (um só; o anterior, se houver, sai).
func set_content(content: Control) -> void:
	if _content != null and is_instance_valid(_content) and _content.get_parent() == _clip:
		_clip.remove_child(_content)
		_content.queue_free()
	_content = content
	_clip.add_child(content)
	content.minimum_size_changed.connect(func() -> void: _dirty = true)
	_dirty = true


func content() -> Control:
	return _content if is_instance_valid(_content) else null


func page_count() -> int:
	return _starts.size()


## Volta para a primeira página (o conteúdo virou outro: trocou a aba, a categoria…).
func reset() -> void:
	_follow = null
	to_page(0)


func to_page(index: int) -> void:
	var target := clampi(index, 0, page_count() - 1)
	if target == page:
		_apply()
		return
	page = target
	_apply()
	page_changed.emit(page)


## Página anterior (-1) ou seguinte (+1). Com o foco dentro do conteúdo, ele vai para o primeiro
## item da página nova.
func flip(step: int) -> void:
	var before := page
	var owner := get_viewport().gui_get_focus_owner() if is_inside_tree() else null
	var inside := owner != null and _content != null and is_instance_valid(_content) and _content.is_ancestor_of(owner)
	_follow = null
	to_page(page + step)
	if page != before and inside:
		var first := first_on_page()
		if first:
			first.grab_focus()


## Página (índice) em que está a altura y do conteúdo.
func page_of(y: float) -> int:
	var k := 0
	for i in _starts.size():
		if _starts[i] <= y + 0.5:
			k = i
	return k


## O controle está na página aberta?
func on_page(c: Control) -> bool:
	return page_of(_top(c) + minf(c.size.y * 0.5, 10.0)) == page


## Abre a página em que está o controle (um descendente do conteúdo).
func show_control(c: Control) -> void:
	if _content == null or not is_instance_valid(_content) or not _content.is_ancestor_of(c):
		return
	to_page(page_of(_top(c) + minf(c.size.y * 0.5, 10.0)))


## Abre a página do controle quando o conteúdo assentar (logo depois de refazer a tela, as
## posições ainda não valem).
func reveal(c: Control) -> void:
	_reveal = c


## Primeiro item focável da página aberta (na ordem da árvore).
func first_on_page() -> Control:
	if _content == null or not is_instance_valid(_content):
		return null
	return _first_focusable(_content)


func _first_focusable(node: Node) -> Control:
	for child in node.get_children():
		var c := child as Control
		if c != null:
			if not c.visible or c.is_queued_for_deletion():
				continue
			if c.focus_mode == Control.FOCUS_ALL and (c is BaseButton or c is Range or c is LineEdit) \
					and not (c is BaseButton and (c as BaseButton).disabled) and on_page(c):
				return c
		var deeper := _first_focusable(child)
		if deeper:
			return deeper
	return null


func _top(c: Control) -> float:
	return c.get_global_rect().position.y - _content.get_global_rect().position.y


func _on_focus(c: Control) -> void:
	if c != null and _content != null and is_instance_valid(_content) and _content.is_ancestor_of(c):
		_follow = c


func _on_window_input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb == null or not mb.pressed or page_count() < 2:
		return
	if mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
		to_page(page + 1)
		_window.accept_event()
	elif mb.button_index == MOUSE_BUTTON_WHEEL_UP:
		to_page(page - 1)
		_window.accept_event()


func _process(delta: float) -> void:
	if _content == null or not is_instance_valid(_content) or _bar == null:
		return
	_since += delta
	var min_size := _content.get_combined_minimum_size()
	if _dirty or min_size != _last_min or size != _last_size or _since > 0.25:
		_layout(min_size)
	elif _settling > 0:
		# (os contêineres arrumam os filhos no fim do quadro: as posições valem no seguinte)
		_settling -= 1
		_layout(min_size)
	if _follow != null and _settling == 0:
		if is_instance_valid(_follow) and _follow.has_focus():
			show_control(_follow)
		_follow = null
	if _reveal != null and _settling == 0:
		if is_instance_valid(_reveal) and not _reveal.is_queued_for_deletion():
			show_control(_reveal)
		_reveal = null


func _layout(min_size: Vector2) -> void:
	if min_size != _last_min or size != _last_size or _dirty:
		_settling = 2
	_since = 0.0
	_dirty = false
	_last_min = min_size
	_last_size = size
	_window.custom_minimum_size.x = min_size.x
	var separation := float(get_theme_constant("separation"))
	var bar_height := _bar.get_combined_minimum_size().y + separation
	var full := size.y
	var starts := PackedFloat32Array([0.0])
	if full >= MIN_HEIGHT and min_size.y > full + 0.5:
		_view = maxf(full - bar_height, 40.0)
		starts = _page_starts(_view, min_size.y)
	else:
		_view = maxf(full, min_size.y)
	var ends := PackedFloat32Array()
	for i in starts.size():
		ends.append(starts[i + 1] if i + 1 < starts.size() else min_size.y)
	_starts = starts
	_ends = ends
	_bar.visible = starts.size() > 1
	_content.size = Vector2(maxf(_window.size.x, min_size.x), min_size.y)
	if initial_page > 0 and starts.size() > 1:
		page = initial_page
		initial_page = 0
	page = clampi(page, 0, starts.size() - 1)
	_apply()


func _apply() -> void:
	if _content == null or not is_instance_valid(_content) or _bar == null:
		return
	page = clampi(page, 0, _starts.size() - 1)
	var start := _starts[page]
	var length := minf(_ends[page] - start, _view) if _starts.size() > 1 else _view
	_clip.position = Vector2.ZERO
	_clip.size = Vector2(maxf(_window.size.x, _content.size.x), maxf(length, 0.0))
	_content.position = Vector2(0.0, -start)
	if _label:
		_label.text = "PÁGINA %d / %d" % [page + 1, _starts.size()]
		_prev.disabled = page <= 0
		_next.disabled = page >= _starts.size() - 1
	if _cycle:
		_cycle.text = "%d/%d" % [page + 1, _starts.size()]


## Onde cada página começa (altura no conteúdo), para páginas de `view` px.
func _page_starts(view: float, total: float) -> PackedFloat32Array:
	var atoms: Array = []
	_collect(_content, view * SPLIT_OVER, atoms)
	atoms.sort_custom(func(a: Vector3, b: Vector3) -> bool: return a.x < b.x)
	# Linhas: itens que se sobrepõem na altura formam uma só (os cartões lado a lado de uma grade)
	var bands: Array = []
	for a: Vector3 in atoms:
		if a.y - a.x < 0.5:
			continue
		if not bands.is_empty() and a.x < (bands[-1] as Vector3).y - 0.5:
			var last: Vector3 = bands[-1]
			bands[-1] = Vector3(last.x, maxf(last.y, a.y), minf(last.z, a.z))
		else:
			bands.append(a)
	var starts := PackedFloat32Array([0.0])
	var first := 0
	for i in bands.size():
		var band: Vector3 = bands[i]
		if band.y - starts[-1] > view and i > first:
			# Não cabe: a página nova começa nesta linha (ou no título de seção logo acima dela)
			var cut := i
			if (bands[i - 1] as Vector3).z > 0.5 and i - 1 > first:
				cut = i - 1
			var above: float = (bands[cut - 1] as Vector3).y
			var top: float = (bands[cut] as Vector3).x
			starts.append(maxf(top - minf((top - above) * 0.5, 4.0), starts[-1] + 1.0))
			first = cut
		# Uma linha mais alta que a página (texto muito longo): cortada de página em página
		while band.y - starts[-1] > view and band.y - (bands[first] as Vector3).x > view:
			starts.append(starts[-1] + view)
			first = i
			if starts.size() > 200:
				break
	if starts[-1] >= total - 1.0 and starts.size() > 1:
		starts.remove_at(starts.size() - 1)
	return starts


## Junta os itens do conteúdo: Vector3(topo, base, 1 se for só um rótulo). Um contêiner mais alto
## que `limit` é aberto (valem as linhas de dentro dele); o resto conta inteiro.
func _collect(node: Control, limit: float, out: Array) -> void:
	for child in node.get_children():
		var c := child as Control
		if c == null or not c.visible or c.is_queued_for_deletion():
			continue
		if c.size.y > limit and not (c is BaseButton) and _has_controls(c):
			_collect(c, limit, out)
		else:
			var top := _top(c)
			out.append(Vector3(top, top + c.size.y, 1.0 if c is Label else 0.0))


func _has_controls(node: Node) -> bool:
	for child in node.get_children():
		if child is Control and (child as Control).visible and not child.is_queued_for_deletion():
			return true
	return false
