extends Button
## Botão "?" redondo: o do manual do jogo (canto da tela inicial) e o das instruções da Skin (garagem).
## `diameter` antes de entrar na árvore muda o tamanho (o padrão é o do manual).
##
## Sem class_name: quem usa carrega com preload.

var diameter := 58.0


func _ready() -> void:
	custom_minimum_size = Vector2(diameter, diameter)
	size = custom_minimum_size
	flat = true
	mouse_entered.connect(queue_redraw)
	mouse_exited.connect(queue_redraw)
	focus_entered.connect(queue_redraw)
	focus_exited.connect(queue_redraw)


func _draw() -> void:
	var c := size * 0.5
	var r := minf(size.x, size.y) * 0.5
	var hot := is_hovered() or has_focus()
	draw_circle(c, r - 2.0, Color(Retro.c("bg"), 0.9))
	draw_arc(c, r - 3.0, 0, TAU, 40, Retro.c("accent_2") if hot else Retro.c("accent"), 3.0 if hot else 2.0, true)
	var fs := int(r * 1.18)
	draw_string(Retro.display(900), Vector2(0, c.y + fs * 0.375), "?", HORIZONTAL_ALIGNMENT_CENTER, size.x, fs,
		Retro.c("accent_2") if hot else Retro.c("text"))
