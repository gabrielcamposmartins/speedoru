extends Control
## Nome dos outros jogadores acima do carro (só corridas em rede).
##
## Aparece quando o carro de outro jogador (nunca bot, nunca o próprio) está a menos de GAP_S
## segundos do carro que este HUD acompanha, na frente ou atrás: a distância pela pista entre os
## dois dividida pela velocidade de quem vem atrás (é o tempo que ele leva para chegar onde o
## outro está). Some aos poucos ao passar disso (FADE_S antes do limite já começa a apagar) e
## também com o carro escondido ou atrás da câmera.
##
## Desenhado em 2D por cima da cena (a posição vem da câmera), embaixo dos painéis do HUD: só as
## letras, com uma borda escura fina para dar contraste sobre pista clara ou escura (sem caixa nem
## pílula atrás), e uma bolinha com a cor do carro antes do nome.
## Sem class_name: o HUD carrega com preload.

## Distância em tempo (s) a partir da qual o nome não aparece, e a faixa em que ele vai sumindo.
const GAP_S := 2.0
const FADE_S := 0.4
## Parado ou quase (grid, box), a conta usa pelo menos esta velocidade (m/s): 2 s = 30 m.
const MIN_SPEED := 15.0
## Altura do rótulo acima da origem do carro (m): acima do santantônio e dos enfeites do capacete.
const HEIGHT := 1.55
## Velocidade de aparecer/sumir (1/s).
const FADE_RATE := 5.0
## Cor da borda das letras (e do aro da bolinha).
const OUTLINE := Color(0.03, 0.02, 0.07)

var hud: RaceModeHud
## RaceEntry → opacidade atual (0..1).
var _alpha := {}


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)


## Distância em segundos entre dois carros na pista (quem vem atrás até onde o outro está).
static func gap_seconds(me: RaceEntry, other: RaceEntry, track_length: float) -> float:
	if me == null or other == null or me.car == null or other.car == null:
		return INF
	var ds := track_delta(me.s, other.s, track_length)
	var behind := me if ds >= 0.0 else other
	return gap_time(ds, behind.car.speed_kmh / 3.6)


## Diferença de posição na pista (m), pelo caminho mais curto (a pista é fechada): + = à frente.
static func track_delta(my_s: float, other_s: float, track_length: float) -> float:
	var ds := other_s - my_s
	if track_length > 0.0:
		ds = fposmod(ds + track_length * 0.5, track_length) - track_length * 0.5
	return ds


## Tempo (s) para quem vem atrás, na velocidade dada (m/s), percorrer a distância ds (m).
static func gap_time(ds: float, behind_speed: float) -> float:
	return absf(ds) / maxf(behind_speed, MIN_SPEED)


## Opacidade que o rótulo deve ter para uma distância em segundos (0 a partir de GAP_S).
static func alpha_for(gap: float) -> float:
	return 1.0 - smoothstep(GAP_S - FADE_S, GAP_S, gap)


## Largura (px) da borda escura das letras para o tamanho de letra `fs`: fina, mas o bastante para
## o nome se ler sobre asfalto claro, grama, céu e pista noturna.
static func outline_size(fs: int) -> int:
	return clampi(int(round(fs * 0.26)), 3, 5)


## Só carros de outros jogadores de uma corrida em rede (net_id), nunca bots nem o próprio.
static func wants_tag(me: RaceEntry, other: RaceEntry) -> bool:
	return other != null and other != me and other.net_id != "" and not other.is_player \
		and other.car != null and not other.retired


func _process(delta: float) -> void:
	if hud == null or hud.manager == null:
		return
	# (no pódio e na tela de resultados os carros ficam lado a lado: sem nomes)
	var me: RaceEntry = null if is_instance_valid(hud._podium) or is_instance_valid(hud.results) else hud.my_entry()
	var length: float = hud.manager.track.path.length if hud.manager.track and hud.manager.track.path else 0.0
	var any := false
	# (em rede a lista é o roster; fora dela, entries — onde ninguém tem net_id, então nada aparece)
	var list: Array[RaceEntry] = hud.manager.roster if not hud.manager.roster.is_empty() else hud.manager.entries
	for e: RaceEntry in list:
		var want := 0.0
		if me != null and wants_tag(me, e) and e.car.is_visible_in_tree():
			want = alpha_for(gap_seconds(me, e, length))
		var a := move_toward(float(_alpha.get(e, 0.0)), want, FADE_RATE * delta)
		if a > 0.0:
			_alpha[e] = a
			any = true
		else:
			_alpha.erase(e)
	if any or _was_drawing:
		queue_redraw()
	_was_drawing = any


var _was_drawing := false


func _draw() -> void:
	if _alpha.is_empty():
		return
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var font := Retro.display(700)
	var view := get_viewport_rect().size
	# Do mais perto para o mais longe: quando dois nomes cairiam um em cima do outro (carros
	# alinhados na reta), o de trás sobe
	var items := []
	for e: RaceEntry in _alpha:
		if not is_instance_valid(e.car):
			continue
		var at := e.car.get_global_transform_interpolated().origin + Vector3.UP * HEIGHT
		if cam.is_position_behind(at):
			continue
		var p := cam.unproject_position(at)
		if p.x < -80.0 or p.x > view.x + 80.0 or p.y < -40.0 or p.y > view.y + 40.0:
			continue
		items.append([cam.global_position.distance_to(at), e, p])
	items.sort_custom(func(x: Array, y: Array) -> bool: return x[0] < y[0])
	var placed: Array[Rect2] = []
	for it: Array in items:
		var e: RaceEntry = it[1]
		var p: Vector2 = it[2]
		var a := float(_alpha[e])
		# Perto o rótulo é um pouco maior; longe, menor (mas sempre legível)
		var fs := int(round(lerpf(16.0, 11.0, clampf((float(it[0]) - 8.0) / 60.0, 0.0, 1.0))))
		var text := e.name if e.name != "" else e.code
		var ts := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
		var chip := fs * 0.42
		var gap := fs * 0.3
		# Borda fina: de 3 px no nome pequeno a 4 px no grande
		var edge := outline_size(fs)
		var box := Rect2(p - Vector2((ts.x + chip + gap) * 0.5, ts.y + 5.0), Vector2(ts.x + chip + gap, ts.y))
		for tries in 5:
			var hit := false
			for other in placed:
				hit = hit or other.grow(2.0).intersects(box)
			if not hit:
				break
			box.position.y -= box.size.y + 4.0
		placed.append(box)
		# Cor do carro (bolinha com aro escuro) e o nome, só letras com a borda escura
		var dot := box.position + Vector2(chip * 0.5, box.size.y * 0.52)
		draw_circle(dot, chip * 0.5 + edge * 0.5, Color(OUTLINE, a))
		draw_circle(dot, chip * 0.5, Color(e.color, a))
		var at := box.position + Vector2(chip + gap, font.get_ascent(fs))
		draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, edge, Color(OUTLINE, a))
		draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1, 1, 1, a))
		# Sem a setinha: o nome fica logo acima do carro. Só quando ele subiu para não cobrir outro
		# nome entra um fio fino até o carro
		if box.end.y < p.y - 8.0:
			draw_line(Vector2(p.x, box.end.y + 2.0), Vector2(p.x, p.y - 1.0), Color(OUTLINE, 0.5 * a), 3.0)
			draw_line(Vector2(p.x, box.end.y + 2.0), Vector2(p.x, p.y - 1.0), Color(e.color, 0.8 * a), 1.0)
