extends Control
## Painel do rádio do engenheiro (lado direito da tela, embaixo dos avisos da corrida): enquanto
## ele fala, entra a transcrição da fala (legenda em português) à esquerda e, à direita dela, o
## monitor antigo do box (shaders/ui/crt_portrait.gdshader) com o engenheiro SAINDO dele: o retrato
## na expressão da fala é desenhado com o dobro do tamanho da tela (FIGURE_SCALE), centrado nela e
## por cima da moldura — a cabeça e os ombros passam do topo do monitor e os braços dos lados —,
## some na borda de baixo da tela (como quem sai de dentro dela) e projeta uma sombra no painel
## atrás (shaders/ui/engineer_popout.gdshader). O monitor e o painel continuam do mesmo tamanho; a
## coluna da legenda ficou mais estreita para não passar por baixo dele. Ao entrar, a figura sobe
## de dentro do monitor.
##
## Cara de rádio: cabeçalho "RÁDIO DA EQUIPE" com a luz de transmissão piscando e o medidor de
## sinal, o texto em caixa alta sendo "digitado" enquanto a fala toca (com o cursor no fim), linhas
## de varredura por cima do painel e as barrinhas que acompanham o volume da voz no canal "Radio".
## Quando a fala acaba, o painel sai.
##
## Sem class_name: quem usa carrega com preload (RaceEngineer).

const CRT := preload("res://shaders/ui/crt_portrait.gdshader")
const POPOUT := preload("res://shaders/ui/engineer_popout.gdshader")
const WIDTH := 514.0
const HEIGHT := 212.0
## Tela do monitor (a moldura): 20% maior que a primeira (132×164).
const PORTRAIT := Vector2(158.0, 197.0)
## A figura do engenheiro em relação à tela (2 = o dobro: sai do monitor) e quantos pixels dela
## ficam escondidos abaixo da borda de baixo da tela (ele sai de dentro, a cintura não aparece).
const FIGURE_SCALE := 2.0
const FIGURE_HIDDEN := 100.0
## Ao entrar, a figura sobe isto (px) de dentro do monitor.
const FIGURE_RISE := 46.0
## Sombra projetada atrás dele, no painel: deslocamento (px) e opacidade.
const SHADOW_OFFSET := Vector2(-24.0, 14.0)
const SHADOW_ALPHA := 0.8
## Cor da tela do monitor atrás dele: acesa o bastante para a sombra aparecer nela.
const SCREEN_GLOW := Color(0.1, 0.26, 0.3)
## Margem de cima do painel a partir do meio da tela (desceu para a cabeça dele não cobrir os
## avisos da corrida, que ficam logo acima).
const TOP := 60.0
## Coluna da legenda (largura, px) e até onde vai o cabeçalho: à esquerda da figura.
const TEXT_WIDTH := 258.0
const HEADER_END := 322.0
## Força do efeito de monitor antigo no retrato (0 = imagem limpa, 1 = o efeito inteiro, como era
## até a 0.18.0): pela metade, o rosto fica nítido e ainda parece um monitor de box.
const CRT_STRENGTH := 0.45
## Letras por segundo da transcrição.
const TYPE_SPEED := 42.0

var data := {}
var _textures := {}
var _expression := "neutral"
var _left := 0.0
var _total := 0.0
var _elapsed := 0.0
var _audio := true
var _shown := 0.0
var _label: Label
var _screen: TextureRect
var _material: ShaderMaterial
var _figure: TextureRect
var _shadow: TextureRect
var _figure_material: ShaderMaterial
var _shadow_material: ShaderMaterial
var _t := 0.0
var _text := ""


func setup(engineer: Dictionary) -> void:
	data = engineer


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Preso ao meio da borda direita, logo abaixo dos avisos da corrida (margens a partir da âncora)
	set_anchors_preset(Control.PRESET_CENTER_RIGHT)
	offset_left = -WIDTH - 22.0
	offset_right = -22.0
	offset_top = TOP
	offset_bottom = TOP + HEIGHT
	visible = false
	# Transcrição (à esquerda): caixa alta, letra técnica com espaçamento, "digitada" aos poucos
	_label = Label.new()
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_label.position = Vector2(16.0, 42.0)
	_label.size = Vector2(TEXT_WIDTH, HEIGHT - 62.0)
	_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var font := FontVariation.new()
	font.base_font = Retro.CHAKRA[600]
	font.spacing_glyph = 1
	_label.add_theme_font_override("font", font)
	_label.add_theme_font_size_override("font_size", 16)
	_label.add_theme_constant_override("line_spacing", 2)
	_label.add_theme_constant_override("outline_size", 6)
	_label.clip_text = false
	add_child(_label)
	# Monitor antigo (à direita): a tela vazia, acesa; o engenheiro é desenhado por cima, saindo dela
	_screen = TextureRect.new()
	_screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_screen.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_screen.stretch_mode = TextureRect.STRETCH_SCALE
	_screen.position = Vector2(WIDTH - PORTRAIT.x - 10.0, 7.0)
	_screen.size = PORTRAIT
	var blank := Image.create(2, 2, false, Image.FORMAT_RGBA8)
	blank.fill(Color(0, 0, 0, 0))
	_screen.texture = ImageTexture.create_from_image(blank)
	_material = ShaderMaterial.new()
	_material.shader = CRT
	_material.set_shader_parameter("strength", CRT_STRENGTH)
	_material.set_shader_parameter("screen_bg", SCREEN_GLOW)
	_screen.material = _material
	add_child(_screen)
	# A sombra projetada no painel e, por cima de tudo, a figura (as duas com a mesma textura)
	_shadow = _figure_rect(true)
	_figure = _figure_rect(false)
	_shadow_material = _shadow.material
	_figure_material = _figure.material
	_restyle()
	Retro.events.changed.connect(_restyle)


## Um retângulo da figura (ou da sombra dela): o retrato inteiro, com o dobro do tamanho da tela.
func _figure_rect(as_shadow: bool) -> TextureRect:
	var rect := TextureRect.new()
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_SCALE
	rect.size = PORTRAIT * FIGURE_SCALE
	var mat := ShaderMaterial.new()
	mat.shader = POPOUT
	mat.set_shader_parameter("shadow", as_shadow)
	mat.set_shader_parameter("shadow_alpha", SHADOW_ALPHA)
	mat.set_shader_parameter("strength", CRT_STRENGTH)
	rect.material = mat
	add_child(rect)
	return rect


## Canto de cima à esquerda da figura dentro do painel, com `rise` px ainda dentro do monitor:
## centrada na tela, com FIGURE_HIDDEN px abaixo da borda de baixo dela.
func figure_origin(rise := 0.0) -> Vector2:
	var size := PORTRAIT * FIGURE_SCALE
	return Vector2(WIDTH - PORTRAIT.x - 10.0 + (PORTRAIT.x - size.x) * 0.5, 7.0 + PORTRAIT.y + FIGURE_HIDDEN - size.y + rise)


func _accent() -> Color:
	var palette: Array = data.get("palette", []) if data.get("palette") is Array else []
	return Color(str(palette[3])) if palette.size() > 3 and Color.html_is_valid(str(palette[3])) else Retro.c("accent")


func _restyle() -> void:
	var accent := _accent()
	# Texto de fósforo: quase branco puxado para a cor do engenheiro, com um halo dela
	_label.add_theme_color_override("font_color", Color(1, 1, 1).lerp(accent, 0.18))
	_label.add_theme_color_override("font_outline_color", Color(accent, 0.22))
	queue_redraw()


## Retrato de uma expressão (recurso importado ou, se ainda não foi, direto do arquivo).
func _texture(expression: String) -> Texture2D:
	if _textures.has(expression):
		return _textures[expression]
	var portraits: Dictionary = data.get("portraits", {}) if data.get("portraits") is Dictionary else {}
	var path := str(portraits.get(expression, portraits.get(str(data.get("default_expression", "neutral")), "")))
	var tex: Texture2D = null
	if path != "":
		if ResourceLoader.exists(path):
			tex = load(path) as Texture2D
		else:
			var file := ProjectSettings.globalize_path(path)
			if FileAccess.file_exists(file):
				var img := Image.load_from_file(file)
				if img:
					img.generate_mipmaps()
					tex = ImageTexture.create_from_image(img)
	_textures[expression] = tex
	return tex


## Mostra uma fala: a expressão, a legenda e por quanto tempo (s). `with_audio`: as barrinhas seguem
## a voz (senão, só pulsam).
func show_line(expression: String, text: String, seconds: float, with_audio := true) -> void:
	_expression = expression
	_left = seconds
	_total = seconds
	_elapsed = 0.0
	_audio = with_audio
	_text = text
	_label.text = text.to_upper()
	_label.visible_characters = 0
	# Legenda longa: letra um pouco menor para caber
	_label.add_theme_font_size_override("font_size", 16 if text.length() < 70 else (14 if text.length() < 120 else 12))
	visible = true
	var tex := _texture(expression)
	_figure.texture = tex
	_shadow.texture = tex
	queue_redraw()


func showing() -> bool:
	return _left > 0.0


func expression() -> String:
	return _expression


## Legenda da fala no ar (como veio, sem a caixa alta).
func caption() -> String:
	return _text


func _process(delta: float) -> void:
	_t += delta
	if _left > 0.0:
		_left -= delta
		_elapsed += delta
		_shown = minf(_shown + delta / 0.22, 1.0)
		# Digita no ritmo da fala: termina antes do fim dela (no máximo em 60% da duração)
		var speed := maxf(TYPE_SPEED, _label.text.length() / maxf(_total * 0.6, 0.3))
		_label.visible_characters = mini(int(_elapsed * speed), _label.text.length())
	else:
		_shown = maxf(_shown - delta / 0.3, 0.0)
		if _shown <= 0.0 and visible:
			visible = false
	if visible:
		_label.modulate.a = _shown
		_screen.modulate.a = _shown
		_figure.modulate.a = _shown
		_shadow.modulate.a = _shown
		var level := _voice_level()
		_material.set_shader_parameter("level", level)
		_figure_material.set_shader_parameter("level", level)
		queue_redraw()


func _draw() -> void:
	if _shown <= 0.0:
		return
	var slide := (1.0 - ease(_shown, 0.35)) * (WIDTH + 40.0)
	var r := Rect2(slide, 0.0, WIDTH, HEIGHT)
	_label.position.x = 16.0 + slide
	_screen.position.x = WIDTH - PORTRAIT.x - 10.0 + slide
	# A figura: sobe de dentro do monitor ao entrar e some na borda de baixo dele; a sombra, atrás,
	# só sobre o painel
	var size := PORTRAIT * FIGURE_SCALE
	var origin := figure_origin((1.0 - ease(_shown, 0.4)) * FIGURE_RISE) + Vector2(slide, 0.0)
	var screen_bottom := 7.0 + PORTRAIT.y
	_figure.position = origin
	_shadow.position = origin + SHADOW_OFFSET
	_figure_material.set_shader_parameter("clip_v", (screen_bottom - origin.y) / size.y)
	_figure_material.set_shader_parameter("screen_v", (7.0 - origin.y) / size.y)
	_shadow_material.set_shader_parameter("clip_v", (HEIGHT - _shadow.position.y) / size.y)
	_shadow_material.set_shader_parameter("shadow_top_v", (0.0 - _shadow.position.y) / size.y)
	_shadow_material.set_shader_parameter("shadow_right_u", (r.end.x - _shadow.position.x) / size.x)
	var accent := _accent()
	var level := _voice_level()
	Retro.draw_panel(self, r, 0.9 * _shown, false)
	draw_rect(Rect2(r.position, Vector2(4.0, HEIGHT)), Color(accent, _shown))
	var text_end := r.position.x + HEADER_END
	# Cabeçalho: luz de transmissão piscando, RÁDIO DA EQUIPE, o nome e o medidor de sinal
	var f := Retro.display(800)
	var x := r.position.x + 16.0
	var blink := 0.35 + 0.65 * (1.0 if fmod(_t, 0.9) < 0.55 else 0.0)
	draw_circle(Vector2(x + 4.0, r.position.y + 17.0), 4.0, Color(Retro.c("bad"), _shown * blink))
	draw_string(f, Vector2(x + 14.0, r.position.y + 22.0), "RÁDIO DA EQUIPE", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(accent, _shown))
	var rw := f.get_string_size("RÁDIO DA EQUIPE", HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
	draw_string(f, Vector2(x + 24.0 + rw, r.position.y + 22.0), "› " + str(data.get("name", "")).to_upper(), HORIZONTAL_ALIGNMENT_LEFT,
		text_end - (x + 24.0 + rw) - 46.0, 13, Color(Retro.c("text"), _shown))
	for k in 5:
		var h := 4.0 + 12.0 * clampf(level * (0.6 + 0.4 * sin(_t * (9.0 + k * 2.3) + k)), 0.0, 1.0)
		draw_rect(Rect2(text_end - 30.0 + k * 6.0, r.position.y + 24.0 - h, 4.0, h), Color(accent, _shown))
	draw_line(Vector2(x, r.position.y + 31.0), Vector2(text_end, r.position.y + 31.0), Color(accent, 0.55 * _shown), 1.0)
	# Cursor no fim do texto enquanto ele é digitado (e piscando depois)
	if _label.text != "" and _left > 0.0:
		var typing := _label.visible_characters < _label.text.length()
		if typing or fmod(_t, 0.7) < 0.4:
			draw_rect(Rect2(x, r.end.y - 23.0, 9.0, 3.0), Color(accent, _shown * (1.0 if typing else 0.7)))
	# Rodapé: canal e o tempo da fala
	var small := Retro.display(700)
	draw_string(small, Vector2(x + 16.0, r.end.y - 9.0), "CANAL 1 · AO VIVO", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(Retro.c("muted"), _shown))
	if _total > 0.0:
		var frac := clampf(_left / _total, 0.0, 1.0)
		draw_rect(Rect2(x + 130.0, r.end.y - 13.0, (text_end - x - 130.0) * frac, 2.0), Color(accent, 0.7 * _shown))
	# Linhas de varredura e chuvisco de sinal por cima da área do texto
	var area := Rect2(r.position.x + 5.0, r.position.y + 33.0, text_end - r.position.x - 5.0, HEIGHT - 52.0)
	var y := area.position.y + fmod(_t * 14.0, 4.0)
	while y < area.end.y:
		draw_line(Vector2(area.position.x, y), Vector2(area.end.x, y), Color(0, 0, 0, 0.16 * _shown), 1.0)
		y += 4.0
	var rng := RandomNumberGenerator.new()
	rng.seed = int(_t * 20.0)
	for k in 5:
		var gy := area.position.y + rng.randf() * area.size.y
		var gx := area.position.x + rng.randf() * area.size.x * 0.8
		draw_rect(Rect2(gx, gy, rng.randf_range(10.0, 46.0), 1.0), Color(accent, 0.16 * _shown * (0.4 + level)))
	# Moldura do monitor
	var frame := Rect2(Vector2(_screen.position.x, r.position.y + 7.0), PORTRAIT)
	draw_rect(frame.grow(2.0), Color(0.02, 0.03, 0.04, _shown), false, 4.0)
	draw_rect(frame.grow(4.0), Color(accent, _shown), false, 1.5)


## Volume da voz agora (0–1): do canal "Radio", ou um pulso quando não há áudio.
func _voice_level() -> float:
	if _left <= 0.0:
		return 0.0
	if _audio:
		var i := AudioServer.get_bus_index("Radio")
		if i >= 0:
			var db := maxf(AudioServer.get_bus_peak_volume_left_db(i, 0), AudioServer.get_bus_peak_volume_right_db(i, 0))
			return clampf((db + 40.0) / 34.0, 0.0, 1.0)
	return 0.45 + 0.35 * sin(_t * 7.0)
