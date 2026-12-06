extends Node
## Engenheiro de corrida no rádio: durante a prova, o engenheiro escolhido (assets/engineers, feito
## com tools/build_engineer.py) fala com o piloto nos momentos-chave. A voz passa por um filtro de
## rádio (canal de áudio "Radio": corta graves e agudos, satura e comprime, com o clique do botão e
## um chiado de fundo; as características vêm de "radio" no engineer.json, ajustadas na aba Rádio do
## estúdio dos engenheiros) e, do lado direito da tela, aparece o retrato na expressão da fala com a
## legenda em português (EngineerRadio).
##
## Quando fala:
## * Sempre (ALWAYS): início (grid, largada), fim (bandeirada, abandono, desclassificação) e
##   colisões (penalidade por colisão, toque, batida forte, peça perdida). Essas não esperam o
##   intervalo; se o engenheiro já está falando, entram na fila. As falas de cada evento se
##   alternam: nenhuma se repete antes de todas daquele evento terem sido ditas.
## * O resto são momentos-chave (ultrapassagem, liderança, volta mais rápida, última volta, pneus
##   gastos, pit stop, limites de pista, safety car…): só falam se o rádio está livre e depois do
##   intervalo sorteado de COOLDOWN (10 a 30 s) desde o fim da última fala.
## * Só o estado do carro e da corrida: o que o painel já avisa ao piloto (DRS liberado, bateria
##   cheia) não vira fala.
##
## Configurações › Engenheiro: para cada engenheiro, desligado / só a foto / só o áudio / foto e
## áudio; idioma da voz; volume. Com mais de um ligado, cada corrida sorteia um.
##
## Tutorial (scripts/race/tutorial.gd): `scripted` desliga as falas automáticas (o tutorial pede
## cada fala por id com `say_id`) e `forced` liga o engenheiro mesmo desligado nas configurações.
##
## Sem class_name: quem usa carrega com preload.

const RADIO_PANEL := preload("res://scripts/ui/engineer_radio.gd")
const INDEX := "res://assets/engineers/index.json"
const BUS := "Radio"
## Canal dos efeitos do rádio (clique, chiado, estalos, bipe): volume próprio.
const FX_BUS := "RadioFx"
const LANGUAGES := ["en", "ja"]
const COOLDOWN := Vector2(10.0, 30.0)
enum Mode { OFF, PHOTO, AUDIO, BOTH }
const MODE_NAMES := ["Desligado", "Só a foto", "Só o áudio", "Foto e áudio"]

## Eventos que falam todas as vezes (início, fim e colisão).
const ALWAYS := ["grid", "grid_pole", "lights_out", "finish_win", "finish_podium", "finish_mid", "finish_last", "retired",
	"disqualified", "collision_penalty", "contact_light", "crash_heavy", "part_lost", "part_lost_front_wing"]
## Falas que não esperam a vez: cortam a que está no ar (a largada não pode sair atrasada porque o
## engenheiro ainda falava do grid; o resultado vale mais que o assunto anterior).
const INTERRUPT := ["lights_out", "finish_win", "finish_podium", "finish_mid", "finish_last", "retired", "disqualified"]
## Colisões: intervalo mínimo entre duas falas de colisão (um toque contínuo gera muitas batidas).
const COLLISION_EVENTS := ["collision_penalty", "contact_light", "crash_heavy", "part_lost", "part_lost_front_wing"]
const COLLISION_GAP := 6.0
## Engenheiro sem fala para um evento: usa as de outro parecido (na ordem).
const FALLBACK := {
	"grid_pole": ["grid"], "part_lost_front_wing": ["part_lost", "crash_heavy"], "part_lost": ["crash_heavy", "contact_light"],
	"contact_light": ["collision_penalty"], "collision_penalty": ["contact_light", "crash_heavy"], "crash_heavy": ["contact_light"],
	"took_lead": ["overtake_made"], "personal_best": ["fastest_lap", "lap_complete"],
	"track_limits_warning": ["track_limits_last_warning"], "track_limits_penalty": ["track_limits_last_warning"],
	"cut_penalty": ["track_limits_last_warning"], "safety_car_out": ["yellow_flag"], "yellow_flag": ["safety_car_out"],
	"retired": ["crash_heavy"], "disqualified": ["finish_last"], "finish_podium": ["finish_win", "finish_mid"],
	"finish_last": ["finish_mid"], "start_loss": ["overtaken"], "start_gain": ["overtake_made"], "pit_call": ["tyres_worn"],
	"tyres_worn": ["pit_call"], "pit_mandatory_reminder": ["pit_call"], "tyre_medium": ["tyre_soft", "tyre_hard"],
	"quali_start": ["practice_start", "grid"], "practice_start": ["grid"], "quali_bad": ["finish_last"],
	"yellow_flag_ignored": ["yellow_flag"], "damage_report": ["crash_heavy"],
}

var manager: RaceManager
var data := {}
var mode := Mode.BOTH
var lang := "en"
## Falas ditas (ids), na ordem: para os testes.
var said: Array[String] = []
## Sem áudio nem espera de verdade (testes sem janela): a fala "dura" isto (s); < 0 = duração real.
var test_duration := -1.0
## Só fala o que pedirem por id (tutorial): nada de falas automáticas da corrida.
var scripted := false
## Liga mesmo com o engenheiro desligado nas configurações (foto e áudio).
var forced := false

var _lines := {}
var _bags := {}
var _last_line := {}
var _queue: Array = []
var _speak_left := 0.0
var _cooldown := 0.0
var _collision_wait := 0.0
var _voice: AudioStreamPlayer
var _fx: AudioStreamPlayer
var _hiss: AudioStreamPlayer
var _roger: AudioStreamPlayer
## Voz de rádio deste engenheiro (as características de RADIO_DEFAULT, já conferidas).
var radio := {}
var _on_air := false
var _panel: Control
var _tick := 0.0
var _clock := 0.0
var _silence := 0.0
# Acompanhamento do piloto
var _me: RaceEntry
var _state := -1
var _pos := 0
var _laps := 0
var _best := 0.0
var _start_check := -1.0
var _grid_pos := 0
var _finished := false
var _stint_said := {}
var _pit_count := 0
var _reminded := false
var _final_said := false
var _chase_time := 0.0
var _close_time := 0.0
var _chase_wait := 0.0
var _spin_wait := 0.0
var _yellow := false
var _control: RaceControl
var _damage: CarDamage
var _after_quali := false


# ---------------------------------------------------------------------------
# Engenheiros disponíveis e configurações
# ---------------------------------------------------------------------------
## [{id, name, data, portrait}] dos engenheiros que vieram com o jogo ([] se não há nenhum).
static func engineers() -> Array:
	if not FileAccess.file_exists(INDEX):
		return []
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(INDEX))
	var list: Variant = (parsed as Dictionary).get("engineers", []) if parsed is Dictionary else []
	return list if list is Array else []


static func _settings() -> GameSettings:
	return Engine.get_main_loop().root.get_node_or_null("Settings") as GameSettings if Engine.get_main_loop() else null


## Modo de um engenheiro nas configurações (padrão: foto e áudio).
static func mode_of(id: String) -> int:
	var s := _settings()
	var modes: Variant = s.get_value("engineer", "modes") if s else {}
	return clampi(int((modes as Dictionary).get(id, Mode.BOTH)), 0, 3) if modes is Dictionary else Mode.BOTH


static func set_mode(id: String, value: int, save := true) -> void:
	var s := _settings()
	if s == null:
		return
	var modes: Dictionary = (s.get_value("engineer", "modes") as Dictionary).duplicate()
	modes[id] = clampi(value, 0, 3)
	s.set_value("engineer", "modes", modes, save)


## Engenheiro desta corrida: sorteado entre os ligados ({} = nenhum).
static func pick() -> Dictionary:
	var on := engineers().filter(func(e: Dictionary) -> bool: return mode_of(str(e.get("id", ""))) != Mode.OFF)
	return on[randi() % on.size()] if not on.is_empty() else {}


static func load_data(entry: Dictionary) -> Dictionary:
	var path := str(entry.get("data", ""))
	if path == "" or not FileAccess.file_exists(path):
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return parsed if parsed is Dictionary else {}


## Voz de rádio: as características do som do rádio, ajustadas na aba Rádio do estúdio dos
## engenheiros e gravadas em "radio" no engineer.json. Os mesmos nomes, faixas e contas do preview
## do estúdio (tools/engineer_studio/radio.js) e de RADIO_SPEC em tools/build_engineer.py:
##   low_cut, high_cut      Hz   a banda que passa (corte de graves e corte de agudos)
##   body, mids, presence   dB   o timbre: 320 Hz (corpo), 1 kHz (médios) e 3,2 kHz (presença)
##   drive                  0–1  saturação do alto-falante pequeno
##   crush                  0–1  serrilhado do sinal digital (de 12 a 5 bits)
##   compress               0–1  compressão (a voz "colada" do rádio)
##   hiss, crackle          0–1  chiado de fundo e estalos enquanto o canal está aberto
##   click, beep            0–1  clique do botão e bipe de fim de transmissão (0 = sem)
##   gain                   dB   volume final
## O padrão é o "Rádio de equipe" do estúdio. (Até 2026-12-03 havia uma "máscara" única de 0 a 1,
## que fechava a banda até 720–2300 Hz com ressonância e realce em 3 kHz: soava aguda demais.)
const RADIO_DEFAULT := {
	"low_cut": 300.0, "high_cut": 3600.0, "body": 1.0, "mids": 4.0, "presence": -2.0, "drive": 0.3, "crush": 0.0,
	"compress": 0.6, "hiss": 0.35, "crackle": 0.15, "click": 0.6, "beep": 0.5, "gain": 0.0,
}
const RADIO_RANGE := {
	"low_cut": [60.0, 1000.0], "high_cut": [1800.0, 9000.0], "body": [-12.0, 9.0], "mids": [-9.0, 12.0],
	"presence": [-15.0, 9.0], "drive": [0.0, 1.0], "crush": [0.0, 1.0], "compress": [0.0, 1.0], "hiss": [0.0, 1.0],
	"crackle": [0.0, 1.0], "click": [0.0, 1.0], "beep": [0.0, 1.0], "gain": [-9.0, 9.0],
}
## Volume final (dB) da voz de rádio em uso no canal (o "gain" das características).
static var _bus_gain := 0.0


## As características de `source` (o "radio" do engineer.json) dentro das faixas; o que falta ou
## não é número fica no padrão.
static func radio_params(source: Variant) -> Dictionary:
	var out := RADIO_DEFAULT.duplicate()
	if source is Dictionary:
		for key: String in RADIO_RANGE:
			var v: Variant = (source as Dictionary).get(key)
			if v is float or v is int:
				out[key] = clampf(float(v), float(RADIO_RANGE[key][0]), float(RADIO_RANGE[key][1]))
	return out


## Canais do rádio, criados em código: "Radio" leva a voz e "RadioFx" os efeitos do rádio (clique do
## botão, chiado, estalos e bipe). Os dois passam pela mesma voz de rádio (`params`, ver
## RADIO_DEFAULT; vazio = só garante os canais e os volumes; na criação entra o padrão) e cada um
## segue o seu volume das configurações: "Volume da voz" (engineer.volume) e "Efeitos do rádio"
## (engineer.fx_volume). Devolve o índice do canal da voz.
static func ensure_bus(params := {}) -> int:
	var s := _settings()
	var out := -1
	for pair: Array in [[BUS, "volume"], [FX_BUS, "fx_volume"]]:
		var i := _ensure_one(str(pair[0]), params)
		var volume := float(s.get_value("engineer", str(pair[1]))) if s else 1.0
		AudioServer.set_bus_mute(i, volume <= 0.001)
		AudioServer.set_bus_volume_db(i, linear_to_db(maxf(volume, 0.001)) + 1.0 + _bus_gain)
		if out < 0:
			out = i
	return out


## Um canal com a cadeia de efeitos da voz de rádio (criado se não existe).
static func _ensure_one(bus_name: String, params: Dictionary) -> int:
	var i := AudioServer.get_bus_index(bus_name)
	var created := i < 0
	if created:
		AudioServer.add_bus()
		i = AudioServer.bus_count - 1
		AudioServer.set_bus_name(i, bus_name)
		AudioServer.set_bus_send(i, "Master")
		AudioServer.add_bus_effect(i, AudioEffectHighPassFilter.new())
		AudioServer.add_bus_effect(i, AudioEffectLowPassFilter.new())
		AudioServer.add_bus_effect(i, AudioEffectEQ6.new())
		AudioServer.add_bus_effect(i, AudioEffectDistortion.new())
		AudioServer.add_bus_effect(i, AudioEffectDistortion.new())
		AudioServer.add_bus_effect(i, AudioEffectCompressor.new())
		AudioServer.add_bus_effect(i, AudioEffectHardLimiter.new())
	if created or not params.is_empty():
		var p := radio_params(params)
		var low: float = p["low_cut"]
		var high: float = p["high_cut"]
		# A banda: sem ressonância (um pico no corte de agudos deixava a voz estridente)
		var hp := AudioServer.get_bus_effect(i, 0) as AudioEffectHighPassFilter
		hp.cutoff_hz = low
		hp.resonance = 0.5
		var lp := AudioServer.get_bus_effect(i, 1) as AudioEffectLowPassFilter
		lp.cutoff_hz = high
		lp.resonance = 0.5
		# Timbre nas bandas de 320, 1000 e 3200 Hz; as de 32, 100 e 10000 Hz acompanham os cortes
		var eq := AudioServer.get_bus_effect(i, 2) as AudioEffectEQ6
		eq.set_band_gain_db(0, -24.0 * clampf((low - 60.0) / 240.0, 0.0, 1.0))
		eq.set_band_gain_db(1, -12.0 * clampf((low - 120.0) / 380.0, 0.0, 1.0))
		eq.set_band_gain_db(2, float(p["body"]))
		eq.set_band_gain_db(3, float(p["mids"]))
		eq.set_band_gain_db(4, float(p["presence"]))
		eq.set_band_gain_db(5, -20.0 * clampf((8000.0 - high) / 4000.0, 0.0, 1.0))
		# Saturação do alto-falante pequeno (o ganho de entrada empurra a voz na curva do overdrive)
		var d: float = p["drive"]
		var drive := AudioServer.get_bus_effect(i, 3) as AudioEffectDistortion
		drive.mode = AudioEffectDistortion.MODE_OVERDRIVE
		drive.drive = 0.0
		drive.pre_gain = 12.0 * d
		drive.post_gain = -10.0 * d
		AudioServer.set_bus_effect_enabled(i, 3, d > 0.01)
		# Serrilhado do sinal digital: de 12 bits (quase nada) a 5 bits
		var c: float = p["crush"]
		var lofi := AudioServer.get_bus_effect(i, 4) as AudioEffectDistortion
		lofi.mode = AudioEffectDistortion.MODE_LOFI
		lofi.drive = 1.0 - (lerpf(12.0, 5.0, c) - 2.0) / 14.0
		lofi.pre_gain = 0.0
		lofi.post_gain = 0.0
		AudioServer.set_bus_effect_enabled(i, 4, c > 0.01)
		var k: float = p["compress"]
		var comp := AudioServer.get_bus_effect(i, 5) as AudioEffectCompressor
		comp.threshold = lerpf(-6.0, -32.0, k)
		comp.ratio = lerpf(2.0, 10.0, k)
		comp.attack_us = 800.0
		comp.release_ms = 120.0
		# (ganho depois do compressor: repõe o que ele tira)
		comp.gain = lerpf(0.0, 7.0, k)
		AudioServer.set_bus_effect_enabled(i, 5, k > 0.01)
		var limit := AudioServer.get_bus_effect(i, 6) as AudioEffectHardLimiter
		limit.ceiling_db = -1.5
		_bus_gain = float(p["gain"])
	return i


## Volume (dB) do chiado de fundo, do clique do botão e do bipe de fim para um nível de 0 a 1.
static func hiss_db(level: float) -> float:
	return lerpf(-52.0, -20.0, clampf(level, 0.0, 1.0))


static func click_db(level: float) -> float:
	return lerpf(-24.0, -4.0, clampf(level, 0.0, 1.0))


static func beep_db(level: float) -> float:
	return lerpf(-26.0, -8.0, clampf(level, 0.0, 1.0))


## Som carregado como recurso ou, se o editor ainda não o importou, direto do arquivo.
static func stream(path: String) -> AudioStream:
	if path == "":
		return null
	if ResourceLoader.exists(path):
		return load(path) as AudioStream
	var file := ProjectSettings.globalize_path(path)
	return AudioStreamWAV.load_from_file(file) if FileAccess.file_exists(file) else null


## Clique do botão do rádio (ruído curto) e chiado de fundo (em laço, com estalos de estática se
## `crackle` > 0), sintetizados.
static func _noise(seconds: float, loop: bool, level: float, crackle := 0.0) -> AudioStreamWAV:
	var rate := 22050
	var n := int(seconds * rate)
	var bytes := PackedByteArray()
	bytes.resize(n * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 91 if loop else 17
	var pop := 0.0
	for k in n:
		var env := 1.0 if loop else minf(float(k) / (rate * 0.006), 1.0) * pow(1.0 - float(k) / n, 1.6)
		var v := rng.randf_range(-1.0, 1.0) * level * env
		if crackle > 0.0:
			# Estalos: picos curtos que decaem, espalhados ao acaso
			if rng.randf() < crackle * 0.0009:
				pop = rng.randf_range(0.5, 1.0) * (1.0 if rng.randf() < 0.5 else -1.0)
			v += pop
			pop *= 0.82
		bytes.encode_s16(k * 2, int(clampf(v, -1.0, 1.0) * 32767.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.data = bytes
	if loop:
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_end = n
	return wav


## Bipe de fim de transmissão ("roger beep").
static func _beep(freq: float, seconds: float) -> AudioStreamWAV:
	var rate := 22050
	var n := int(seconds * rate)
	var bytes := PackedByteArray()
	bytes.resize(n * 2)
	for k in n:
		var env := minf(float(k) / (rate * 0.004), 1.0) * minf(float(n - k) / (rate * 0.012), 1.0)
		bytes.encode_s16(k * 2, int(sin(TAU * freq * k / rate) * 0.5 * env * 32767.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.data = bytes
	return wav


# ---------------------------------------------------------------------------
# Montagem
# ---------------------------------------------------------------------------
## Liga o engenheiro à corrida. `panel_parent` recebe o painel do retrato (o HUD). Devolve false se
## não há engenheiro ligado (nada é criado).
func setup(p_manager: RaceManager, panel_parent: Node, entry := {}) -> bool:
	manager = p_manager
	# (o HUD processa sempre; o rádio para com a pausa do jogo)
	process_mode = Node.PROCESS_MODE_PAUSABLE
	if entry.is_empty():
		entry = pick()
	data = load_data(entry)
	if data.is_empty():
		return false
	mode = mode_of(str(data.get("id", "")))
	if mode == Mode.OFF and forced:
		mode = Mode.BOTH
	if mode == Mode.OFF:
		return false
	var s := _settings()
	lang = LANGUAGES[clampi(int(s.get_value("engineer", "language")) if s else 0, 0, LANGUAGES.size() - 1)]
	for line: Dictionary in data.get("lines", []):
		var ev := str(line.get("event", ""))
		if not _lines.has(ev):
			_lines[ev] = []
		_lines[ev].append(line)
	# Voz de rádio do engenheiro (ajustada na aba Rádio do estúdio; sem ela, a padrão)
	radio = radio_params(data.get("radio"))
	ensure_bus(radio)
	_voice = AudioStreamPlayer.new()
	_voice.bus = BUS
	add_child(_voice)
	_fx = AudioStreamPlayer.new()
	_fx.bus = FX_BUS
	_fx.stream = _noise(0.09, false, 0.5)
	_fx.volume_db = click_db(float(radio["click"]))
	add_child(_fx)
	_hiss = AudioStreamPlayer.new()
	_hiss.bus = FX_BUS
	_hiss.stream = _noise(2.0, true, 0.35, float(radio["crackle"]))
	_hiss.volume_db = hiss_db(float(radio["hiss"]))
	add_child(_hiss)
	_roger = AudioStreamPlayer.new()
	_roger.bus = FX_BUS
	_roger.stream = _beep(1050.0, 0.07)
	_roger.volume_db = beep_db(float(radio["beep"]))
	add_child(_roger)
	if mode in [Mode.PHOTO, Mode.BOTH] and panel_parent:
		# Camada própria, acima da apresentação do grid (que esconde o HUD): o teste de rádio do
		# engenheiro aparece já durante a apresentação
		var layer := CanvasLayer.new()
		layer.name = "EngineerLayer"
		layer.layer = 7
		panel_parent.add_child(layer)
		_panel = RADIO_PANEL.new()
		_panel.name = "EngineerRadio"
		_panel.call("setup", data)
		_panel.process_mode = Node.PROCESS_MODE_PAUSABLE
		layer.add_child(_panel)
	manager.infraction.connect(_on_infraction)
	manager.state_changed.connect(_on_state)
	if s and not s.changed.is_connected(_on_setting):
		s.changed.connect(_on_setting)
	_on_state(manager.state)
	return true


func _on_setting(section: String, _key: String) -> void:
	if section == "engineer":
		ensure_bus(radio)


func _exit_tree() -> void:
	var s := _settings()
	if s and s.changed.is_connected(_on_setting):
		s.changed.disconnect(_on_setting)


# ---------------------------------------------------------------------------
# Falar
# ---------------------------------------------------------------------------
## O engenheiro tem alguma fala para o evento (dele ou de um parecido)?
func lines_for(event: String) -> Array:
	if _lines.has(event):
		return _lines[event]
	for other: String in FALLBACK.get(event, []):
		if _lines.has(other):
			return _lines[other]
	return []


## Próxima fala de um evento, alternando: nenhuma se repete antes de todas terem sido ditas, e a
## primeira de uma rodada nova não é a última da anterior.
func next_line(event: String) -> Dictionary:
	var pool := lines_for(event)
	if pool.is_empty():
		return {}
	var key := str(pool[0].get("event", event))
	var bag: Array = _bags.get(key, [])
	if bag.is_empty():
		bag = range(pool.size())
		bag.shuffle()
		if pool.size() > 1 and int(bag[0]) == int(_last_line.get(key, -1)):
			bag.push_back(bag.pop_front())
	var index: int = bag.pop_front()
	_bags[key] = bag
	_last_line[key] = index
	return pool[index]


## Pede uma fala. Devolve se ela foi dita (ou entrou na fila).
func say(event: String) -> bool:
	if data.is_empty():
		return false
	var always := event in ALWAYS
	if event in COLLISION_EVENTS:
		if _collision_wait > 0.0:
			return false
		_collision_wait = COLLISION_GAP
	if not always and (_speak_left > 0.0 or _cooldown > 0.0 or not _queue.is_empty()):
		return false
	var line := next_line(event)
	if line.is_empty():
		return false
	if _speak_left > 0.0 and event in INTERRUPT:
		_queue.clear()
		if _voice:
			_voice.stop()
		_speak_left = 0.0
	if _speak_left > 0.0:
		# Rádio ocupado: as falas obrigatórias esperam a vez (no máximo duas; a mais velha sai)
		_queue.append(line)
		if _queue.size() > 2:
			_queue.pop_front()
		return true
	_speak(line)
	return true


func speaking() -> bool:
	return _speak_left > 0.0


## Diz agora a fala de id `id` (corta a que estiver no ar e esvazia a fila). Devolve quanto ela dura
## (s; 0 = não existe).
func say_id(id: String) -> float:
	for line: Dictionary in data.get("lines", []):
		if str(line.get("id", "")) == id:
			_queue.clear()
			if _speak_left > 0.0 and _voice:
				_voice.stop()
			_speak_left = 0.0
			_cooldown = 0.0
			_speak(line)
			return _speak_left
	return 0.0


func _speak(line: Dictionary) -> void:
	said.append(str(line.get("id", "")))
	var audio: Dictionary = line.get("audio", {}) if line.get("audio") is Dictionary else {}
	var path := str(audio.get(lang, ""))
	if path == "":
		for other: String in LANGUAGES:
			if str(audio.get(other, "")) != "":
				path = str(audio[other])
				break
	var texts: Dictionary = line.get("text", {}) if line.get("text") is Dictionary else {}
	var text := str(texts.get("pt", texts.get("en", "")))
	var length := maxf(2.0, text.length() * 0.06)
	var with_audio := mode in [Mode.AUDIO, Mode.BOTH] and test_duration < 0.0
	if with_audio:
		var st := stream(path)
		if st:
			length = st.get_length()
			_voice.stream = st
			_on_air = true
			if float(radio["click"]) > 0.01:
				_fx.play()
			_voice.play()
			# (sem chiado, os estalos também não tocam: são parte do mesmo ruído de fundo)
			if float(radio["hiss"]) > 0.01:
				_hiss.play()
	if test_duration >= 0.0:
		length = test_duration
	_speak_left = length + 0.35
	_silence = 0.0
	if _panel:
		_panel.call("show_line", str(line.get("expression", data.get("default_expression", "neutral"))), text, _speak_left, with_audio)


func _end_line() -> void:
	_speak_left = 0.0
	if _on_air:
		_on_air = false
		if _hiss and _hiss.playing:
			_hiss.stop()
		# Fim da transmissão: o bipe e o clique de soltar o botão
		if float(radio["beep"]) > 0.01:
			_roger.play()
		if float(radio["click"]) > 0.01:
			_fx.play()
	if not _queue.is_empty():
		_speak(_queue.pop_front())
		return
	_cooldown = randf_range(COOLDOWN.x, COOLDOWN.y)


# ---------------------------------------------------------------------------
# A corrida
# ---------------------------------------------------------------------------
func _on_state(state: int) -> void:
	if state == _state or scripted:
		return
	var before := _state
	_state = state
	match state:
		RaceManager.State.GRID:
			_reset_race()
			_after_quali = before == RaceManager.State.QUALIFYING
			_grid_event.call_deferred()
		RaceManager.State.RACING:
			if before == RaceManager.State.GRID or before == -1:
				say("lights_out")
				_start_check = 9.0
		RaceManager.State.QUALIFYING:
			say("quali_start")
		RaceManager.State.PRACTICE:
			say("practice_start")


func _reset_race() -> void:
	_finished = false
	_final_said = false
	_reminded = false
	_stint_said = {}
	_laps = 0
	_best = 0.0
	_start_check = -1.0
	_chase_time = 0.0
	_close_time = 0.0


## Fala do grid: a da pole para quem larga na frente; às vezes, a da pista.
func _grid_event() -> void:
	var me := _player()
	if me == null:
		return
	_grid_pos = me.grid_slot + 1
	_pos = _grid_pos
	var total := manager.entries.size()
	if _after_quali and me.grid_slot == 0 and _lines.has("quali_pole"):
		_force("quali_pole")
	elif _after_quali and total > 3 and me.grid_slot >= total * 2 / 3 and _lines.has("quali_bad"):
		_force("quali_bad")
	elif me.grid_slot == 0 and not lines_for("grid_pole").is_empty():
		say("grid_pole")
	elif _lines.has("track_" + RaceSettings.track) and randf() < 0.4:
		# (a fala da pista entra no lugar da de grid: também é de início)
		_force("track_" + RaceSettings.track)
	else:
		say("grid")


## Fala de início que não está na lista ALWAYS (a da pista, a do resultado da classificatória):
## sai como as obrigatórias (na hora, ou na fila se o rádio está ocupado).
func _force(event: String) -> void:
	var line := next_line(event)
	if line.is_empty():
		return
	if _speak_left > 0.0:
		_queue.append(line)
	else:
		_speak(line)


func _player() -> RaceEntry:
	if manager == null or manager.split or (manager.observer and manager.player_entry == null):
		return null
	var me := manager.player_entry
	if me != _me:
		_me = me
		_watch_car()
	return me


## Batidas e peças do carro do jogador.
func _watch_car() -> void:
	if _damage and is_instance_valid(_damage):
		if _damage.hit_applied.is_connected(_on_hit):
			_damage.hit_applied.disconnect(_on_hit)
		if _damage.part_detached.is_connected(_on_part):
			_damage.part_detached.disconnect(_on_part)
	_damage = _me.car.get_node_or_null("Damage") as CarDamage if _me and _me.car else null
	if _damage:
		_damage.hit_applied.connect(_on_hit)
		_damage.part_detached.connect(_on_part)


func _on_hit(_local: Vector3, _dir: Vector3, severity: float) -> void:
	if scripted:
		return
	if _state != RaceManager.State.RACING and _state != RaceManager.State.QUALIFYING and _state != RaceManager.State.PRACTICE:
		return
	if severity >= 0.45:
		say("crash_heavy")
	elif severity >= 0.14:
		say("contact_light")


func _on_part(piece: String) -> void:
	if scripted:
		return
	# (a peça perdida vale mais que a fala da batida que a arrancou)
	_collision_wait = 0.0
	say("part_lost_front_wing" if piece.begins_with("front_wing") else "part_lost")


func _on_infraction(entry: RaceEntry, title: String, detail: String, is_penalty: bool) -> void:
	if scripted or entry != _player() or entry == null:
		return
	if title.begins_with("COLISÃO"):
		say("collision_penalty")
	elif title.begins_with("LIMITES DE PISTA"):
		if is_penalty:
			say("track_limits_penalty")
		else:
			say("track_limits_last_warning" if detail.contains("3/3") or detail.contains("2/3") else "track_limits_warning")
	elif title.begins_with("VANTAGEM INDEVIDA"):
		say("cut_penalty")
	elif title.begins_with("VELOCIDADE NOS BOXES"):
		say("pit_speeding")
	elif title.begins_with("LARGADA QUEIMADA"):
		say("jump_start")
	elif title.begins_with("DESCLASSIFICADO"):
		_finished = true
		say("disqualified")
	elif title.begins_with("ABANDONO"):
		_finished = true
		say("retired")
	elif title.begins_with("DEVOLVA A POSIÇÃO"):
		say("yellow_flag_ignored")
	elif title == "PIT STOP" and detail.contains("reparo"):
		# (entrou na vaga com peça quebrada para trocar)
		say("pit_repair")
	elif title.begins_with("PIT STOP  "):
		# (o aviso da saída do box, com o tempo da parada; parada com reparo demora por causa do
		# conserto, então não é "parada lenta": fala só dos pneus)
		var stop := entry.last_pit_time
		var repaired := stop > RaceManager.PIT_STOP_MAX + 0.5
		if repaired or not say("pit_stop_fast" if stop > 0.0 and stop < 3.0 else "pit_stop_slow"):
			var compound: int = entry.car.config.tyre_compound if entry.car and entry.car.config else 1
			say("tyre_" + ["soft", "medium", "hard"][clampi(compound, 0, 2)])


func _process(delta: float) -> void:
	if data.is_empty():
		return
	_clock += delta
	_collision_wait = maxf(_collision_wait - delta, 0.0)
	_chase_wait = maxf(_chase_wait - delta, 0.0)
	_spin_wait = maxf(_spin_wait - delta, 0.0)
	if _speak_left > 0.0:
		_speak_left -= delta
		if _speak_left <= 0.0:
			_end_line()
	elif _cooldown > 0.0:
		_cooldown -= delta
	else:
		_silence += delta
	if scripted:
		return
	_tick -= delta
	if _tick > 0.0:
		return
	var step := 0.3 - _tick
	_tick = 0.3
	_watch(step)


## Acompanha o piloto (a cada 0,3 s): posição, voltas, pneus, quem vem atrás, bandeira e chegada.
func _watch(step: float) -> void:
	var me := _player()
	if me == null or me.car == null:
		return
	if _control == null and manager.control:
		_control = manager.control
		_yellow = _control.yellow
	if _control and _control.yellow != _yellow:
		_yellow = _control.yellow
		say("safety_car_out" if _yellow else "safety_car_in")
	# Chegada (fim: fala sempre)
	if not _finished and (me.finished or me.retired or me.disqualified):
		_finished = true
		if me.disqualified:
			say("disqualified")
		elif me.retired:
			say("retired")
		else:
			var place := manager.final_classification().find(me) + 1
			var total := manager.entries.size()
			say("finish_win" if place == 1 else ("finish_podium" if place <= 3 else ("finish_last" if place >= total and total > 3 else "finish_mid")))
		return
	if _state != RaceManager.State.RACING or _finished:
		_pos = me.position
		return
	# Largada: ganhou ou perdeu posições nos primeiros segundos
	if _start_check > 0.0:
		_start_check -= step
		_pos = me.position
		if _start_check <= 0.0:
			if me.position < _grid_pos:
				say("start_gain")
			elif me.position > _grid_pos:
				say("start_loss")
		return
	# Posição (fora dos boxes e sem bandeira amarela)
	if me.position != _pos:
		if not me.in_pit and not me.in_pit_stop and not _yellow and _pos > 0:
			if me.position < _pos:
				say("took_lead" if me.position == 1 else "overtake_made")
			else:
				say("overtaken")
		_pos = me.position
	# Voltas
	var laps := me.laps_completed()
	if laps != _laps:
		_laps = laps
		if laps >= manager.laps - 1 and laps < manager.laps and not _final_said:
			_final_said = true
			say("final_lap")
		elif me.best_lap > 0.0 and (_best <= 0.0 or me.best_lap < _best - 0.001):
			say("fastest_lap" if manager.fastest_entry == me else "personal_best")
		elif randf() < 0.35:
			say("lap_complete")
		if me.best_lap > 0.0:
			_best = me.best_lap if _best <= 0.0 else minf(_best, me.best_lap)
		if not _reminded and manager.net == RaceManager.Net.OFF and RaceSettings.mandatory_pits > 0 and me.pit_count == 0 \
				and laps >= maxi(manager.laps / 2, 1) and laps < manager.laps - 1:
			_reminded = say("pit_mandatory_reminder")
	# Pneus (uma vez por jogo de pneus)
	if me.pit_count != _pit_count:
		_pit_count = me.pit_count
		_stint_said = {}
	var worst := 0.0
	for w in me.car.tire_wear:
		worst = maxf(worst, float(w))
	if worst > 0.8 and not _stint_said.has("pit"):
		if say("pit_call"):
			_stint_said["pit"] = true
	elif worst > 0.62 and not _stint_said.has("worn"):
		if say("tyres_worn"):
			_stint_said["worn"] = true
	# Quem vem colado atrás e quem está logo à frente
	var behind: RaceEntry = null
	var ahead: RaceEntry = null
	for e in manager.entries:
		if e.position == me.position + 1:
			behind = e
		elif e.position == me.position - 1:
			ahead = e
	var speed := maxf(me.car.speed_kmh / 3.6, 12.0)
	var chased := behind != null and not behind.in_pit and (me.progress - behind.progress) / speed < 0.6 and me.progress >= behind.progress
	_chase_time = _chase_time + step if chased else 0.0
	var close := ahead != null and not ahead.in_pit and (ahead.progress - me.progress) / speed < 0.8 and ahead.progress >= me.progress
	_close_time = _close_time + step if close else 0.0
	if _chase_wait <= 0.0 and not _yellow:
		if _chase_time > 6.0 and say("being_chased"):
			_chase_wait = 60.0
		elif _close_time > 5.0 and say("gap_closing"):
			_chase_wait = 60.0
	# Rodada
	if _spin_wait <= 0.0 and absf(me.car.angular_velocity.y) > 2.6 and me.car.speed_kmh > 40.0 and say("spin"):
		_spin_wait = 25.0
	# Muito tempo sem assunto
	if _silence > 75.0 and say("idle"):
		_silence = 0.0
