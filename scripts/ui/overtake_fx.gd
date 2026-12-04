extends Control
## Ultrapassagem do jogador deste HUD: quando ele passa outro carro na pista, a torcida vibra — um
## grito curto que entra depressa e cai aos poucos — e as bordas da tela ganham um gradiente verde
## discreto, bem rente à borda (GLOW_BAND: 6% do menor lado da tela, com a força concentrada no
## começo da faixa), que some em seguida.
##
## Só vale ultrapassagem de verdade, na pista: os dois carros perto um do outro, nenhum nos boxes,
## fora da corrida ou já com a bandeirada. Ganhar a posição porque o outro parou, bateu longe ou
## entrou nos boxes não conta. Com dois carros lado a lado a posição pode ir e voltar: há um
## intervalo mínimo entre uma comemoração e outra (COOLDOWN) e por rival (RIVAL_COOLDOWN).
##
## O grito é uma das gravações da plateia (assets/audio/crowd/crowd_cheer_*.wav), tocada sem
## posição no canal "Crowd" (respeita o volume de ambiente das configurações), com o volume
## subindo em SWELL, ficando HOLD e caindo em FALL.
##
## Sem class_name: o HUD carrega com preload.

const ALERTS := preload("res://scripts/ui/hud_alerts.gd")
const CHEERS := ["res://assets/audio/crowd/crowd_cheer_1.wav", "res://assets/audio/crowd/crowd_cheer_2.wav"]
## Volume do grito no auge (dB) e os tempos (s) de subir, ficar e cair.
const CHEER_DB := -5.0
const SILENT_DB := -45.0
const SWELL := 0.25
const HOLD := 0.35
const FALL := 1.7
## Brilho verde: cor, opacidade no auge, largura da faixa (fração do menor lado da tela) e tempos
## (s) de entrar e de sumir.
const GLOW_COLOR := Color(0.25, 1.0, 0.45)
const GLOW_ALPHA := 0.16
const GLOW_BAND := 0.06
## Fração da faixa em que a opacidade já caiu para GLOW_MID da inicial (queda rápida a partir da
## borda, em vez de linear).
const GLOW_KNEE := 0.35
const GLOW_MID := 0.3
const GLOW_IN := 0.12
const GLOW_TIME := 1.8
## Distância máxima (m) entre os dois carros para a passagem contar, e a velocidade mínima (km/h).
const MAX_GAP := 32.0
const MIN_SPEED := 40.0
const COOLDOWN := 2.5
const RIVAL_COOLDOWN := 10.0

var hud: RaceModeHud
## Quantas ultrapassagens foram comemoradas (para os testes).
var count := 0
## Carros (RaceEntry.index) que estavam à frente na última conferência.
var _ahead := {}
var _primed := false
var _glow_t := 99.0
var _since := 99.0
var _clock := 0.0
var _rival_time := {}
var _players: Array[AudioStreamPlayer] = []
var _streams: Array[AudioStream] = []


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for path: String in CHEERS:
		var s: AudioStream = ALERTS.stream(path)
		if s:
			_streams.append(s)
	for k in 2:
		var p := AudioStreamPlayer.new()
		p.bus = &"Crowd" if AudioServer.get_bus_index(&"Crowd") >= 0 else &"Master"
		p.volume_db = SILENT_DB
		add_child(p)
		_players.append(p)


func _process(delta: float) -> void:
	_clock += delta
	_since += delta
	if _glow_t < GLOW_TIME:
		_glow_t += delta
		queue_redraw()
	var m := hud.manager
	var me := hud.my_entry()
	if me == null or me.car == null or m.state != RaceManager.State.RACING or me.finished or me.retired or me.in_pit:
		_primed = false
		return
	var now := {}
	for e in m.entries:
		if e != me and e.position < me.position:
			now[e.index] = true
	if _primed:
		for e in m.entries:
			if e == me or not _ahead.has(e.index) or now.has(e.index) or e.position <= me.position:
				continue
			if _counts(me, e) and _since >= COOLDOWN and _clock - float(_rival_time.get(e.index, -99.0)) >= RIVAL_COOLDOWN:
				_rival_time[e.index] = _clock
				celebrate()
				break
	_ahead = now
	_primed = true


## A posição ganha sobre `rival` foi uma ultrapassagem na pista?
func _counts(me: RaceEntry, rival: RaceEntry) -> bool:
	if rival.car == null or rival.in_pit or rival.retired or rival.finished:
		return false
	if me.car.speed_kmh < MIN_SPEED:
		return false
	return me.car.global_position.distance_to(rival.car.global_position) <= MAX_GAP


## A comemoração: grito da torcida que vem e cai aos poucos, e o brilho verde nas bordas.
func celebrate() -> void:
	count += 1
	_since = 0.0
	_glow_t = 0.0
	queue_redraw()
	if _streams.is_empty():
		return
	var p: AudioStreamPlayer = _players[count % _players.size()]
	p.stream = _streams[randi() % _streams.size()]
	p.pitch_scale = randf_range(0.95, 1.06)
	p.volume_db = SILENT_DB
	p.play()
	var tw := create_tween()
	tw.tween_property(p, "volume_db", CHEER_DB, SWELL).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw.tween_interval(HOLD)
	tw.tween_property(p, "volume_db", SILENT_DB, FALL).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw.tween_callback(p.stop)


## Opacidade do brilho agora (0 a GLOW_ALPHA).
func glow() -> float:
	if _glow_t >= GLOW_TIME:
		return 0.0
	return GLOW_ALPHA * smoothstep(0.0, GLOW_IN, _glow_t) * (1.0 - smoothstep(GLOW_IN * 2.0, GLOW_TIME, _glow_t))


func _draw() -> void:
	var a := glow()
	if a <= 0.001:
		return
	var w := size.x
	var h := size.y
	var band := minf(w, h) * GLOW_BAND
	var on := Color(GLOW_COLOR, a)
	var mid := Color(GLOW_COLOR, a * GLOW_MID)
	var off := Color(GLOW_COLOR, 0.0)
	var knee := band * GLOW_KNEE
	# Quatro faixas rentes à borda, cada uma em dois degraus: forte só no começo, depois bem fraca
	# até sumir
	for strip: Array in [[0.0, knee, on, mid], [knee, band, mid, off]]:
		var d0: float = strip[0]
		var d1: float = strip[1]
		var c0: Color = strip[2]
		var c1: Color = strip[3]
		var colors := PackedColorArray([c0, c0, c1, c1])
		draw_polygon(PackedVector2Array([Vector2(0, d0), Vector2(w, d0), Vector2(w, d1), Vector2(0, d1)]), colors)
		draw_polygon(PackedVector2Array([Vector2(0, h - d0), Vector2(w, h - d0), Vector2(w, h - d1), Vector2(0, h - d1)]), colors)
		draw_polygon(PackedVector2Array([Vector2(d0, 0), Vector2(d0, h), Vector2(d1, h), Vector2(d1, 0)]), colors)
		draw_polygon(PackedVector2Array([Vector2(w - d0, 0), Vector2(w - d0, h), Vector2(w - d1, h), Vector2(w - d1, 0)]), colors)
