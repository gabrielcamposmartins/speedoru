class_name CarSignalSounds
extends RefCounted
## Sons do pisca dos retrovisores (pedir passagem), gerados por código e guardados depois do primeiro
## uso:
## * relay(on): o relé do pisca âmbar — um "tic" seco ao acender e um "tac" mais grave ao apagar;
## * siren(): a sirene da luz Sirene, em loop — "yelp" de viatura, subindo de ~650 a ~1.450 Hz
##   quase três vezes por segundo, com harmônicos de corneta;
## * horn(estilo): as buzinas (itens de som), tocadas uma vez — a clássica ("bi-biip") e a buzina
##   a ar, grave e comprida.

const RATE := 44100
## Varreduras por segundo e faixa de frequência da sirene.
const SIREN_SWEEPS := 2.8
const SIREN_LOW := 650.0
const SIREN_HIGH := 1450.0

static var _cache := {}


static func relay(on: bool) -> AudioStreamWAV:
	var key := "relay_on" if on else "relay_off"
	if not _cache.has(key):
		var rng := RandomNumberGenerator.new()
		rng.seed = 7 if on else 8
		var body := 2600.0 if on else 1500.0
		var lp := [0.0]
		_cache[key] = UiSounds._synth(0.03, func(t: float) -> float:
			lp[0] += 0.35 * (rng.randf_range(-1.0, 1.0) - lp[0])
			var attack := minf(t / 0.0006, 1.0)
			return (lp[0] * 2.2 * exp(-t * 700.0) + sin(TAU * body * t) * exp(-t * 450.0) * 0.5) * attack)
	return _cache[key]


## Loop da sirene: começa e termina num cruzamento do zero subindo (sem estalo ao repetir).
static func siren() -> AudioStreamWAV:
	if _cache.has("siren"):
		return _cache["siren"]
	var period := 1.0 / SIREN_SWEEPS
	var cycles := 3
	var n := int(RATE * period * cycles)
	var samples := PackedFloat32Array()
	samples.resize(n + RATE / 50)
	var phase := 0.0
	var end := samples.size()
	for i in samples.size():
		var t := float(i) / RATE
		samples[i] = 0.55 * sin(phase) + 0.25 * sin(2.0 * phase) + 0.12 * sin(3.0 * phase) + 0.06 * sin(5.0 * phase)
		# Sobe devagar e cai rápido (yelp): dente de serra suavizado
		var u := fmod(t / period, 1.0)
		var shape := u / 0.85 if u < 0.85 else 1.0 - (u - 0.85) / 0.15
		var f := lerpf(SIREN_LOW, SIREN_HIGH, smoothstep(0.0, 1.0, shape))
		var next := phase + TAU * f / RATE
		# Depois das varreduras inteiras, corta quando a fase completa uma volta: a amostra seguinte
		# seria a fase 0 de novo, igual ao começo do loop
		if i >= n and floorf(next / TAU) > floorf(phase / TAU):
			end = i + 1
			break
		phase = next
	var data := PackedByteArray()
	data.resize(end * 2)
	for i in end:
		data.encode_s16(i * 2, int(clampf(samples[i] * 0.8, -1.0, 1.0) * 32000.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.stereo = false
	wav.data = data
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_begin = 0
	wav.loop_end = end
	_cache["siren"] = wav
	return wav


# ---------------------------------------------------------------------------
# Buzinas (itens de som do pedir passagem)
# ---------------------------------------------------------------------------
## Estilos de buzina (CarConfig.pass_light).
const HORNS := ["horn", "airhorn"]
## Amostras por segundo das buzinas e amostras de um período do timbre.
const HORN_RATE := 22050
const TABLE := 2048
## Cada buzina: duração (s), notas (Hz), peso de cada harmônico do timbre (o primeiro é a
## fundamental), volume ao longo do tempo e tom ao longo do tempo ([[t, valor], …]), saturação e chiado.
## * "horn": buzina clássica de carro — duas cornetas de disco (420 e 525 Hz, timbre áspero, forte
##   de 1 a 4 kHz), um toque curto e um mais comprido ("bi-biip");
## * "airhorn": buzina a ar — três cornetas graves (185, 233 e 277 Hz) que entram subindo o tom com
##   a pressão do ar e saem caindo, com um pouco de chiado de ar ("fooom").
const HORN_SPECS := {
	"horn": {
		"seconds": 0.64, "notes": [420.0, 525.0],
		"harmonics": [0.6, 0.8, 1.0, 0.9, 0.9, 0.8, 0.7, 0.6, 0.45, 0.35, 0.25, 0.18],
		"volume": [[0.0, 0.0], [0.006, 1.0], [0.095, 1.0], [0.115, 0.0], [0.18, 0.0], [0.186, 1.0], [0.585, 1.0], [0.62, 0.0]],
		"pitch": [[0.0, 0.985], [0.02, 1.0], [0.64, 1.0]],
		"drive": 1.6, "breath": 0.0,
	},
	"airhorn": {
		"seconds": 1.74, "notes": [185.0, 233.1, 277.2],
		"harmonics": [1.0, 0.95, 0.85, 0.75, 0.6, 0.5, 0.4, 0.32, 0.25, 0.18, 0.12, 0.09, 0.06, 0.04],
		"volume": [[0.0, 0.0], [0.07, 0.85], [0.16, 1.0], [1.35, 1.0], [1.55, 0.55], [1.72, 0.0]],
		"pitch": [[0.0, 0.93], [0.12, 1.0], [1.35, 1.0], [1.72, 0.955]],
		"drive": 1.3, "breath": 0.02,
	},
}


## Buzina [param style] (HORN_SPECS), para tocar uma vez (sem loop). Estilo desconhecido = a clássica.
static func horn(style: String) -> AudioStreamWAV:
	if not HORN_SPECS.has(style):
		style = "horn"
	var key := "horn_" + style
	if _cache.has(key):
		return _cache[key]
	var spec: Dictionary = HORN_SPECS[style]
	var notes: Array = spec["notes"]
	var table := _table(spec["harmonics"])
	var n := int(HORN_RATE * float(spec["seconds"]))
	var data := PackedByteArray()
	data.resize(n * 2)
	# Cada corneta com a sua fase (e um fio de desafinação: as notas batem uma na outra)
	var phases := PackedFloat64Array()
	var steps := PackedFloat64Array()
	for j in notes.size():
		phases.append(fmod(j * 371.0, TABLE))
		steps.append(float(notes[j]) * (1.0 + 0.002 * (j - 1)) * TABLE / HORN_RATE)
	var drive: float = spec["drive"]
	var breath: float = spec["breath"]
	var gain := drive / notes.size()
	var top := 1.0 / tanh(drive)
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	# Volume e tom lidos da curva a cada bloco (o volume vai em rampa dentro do bloco: sem degrau)
	var block := 16
	var v0 := _curve(spec["volume"], 0.0)
	var i := 0
	while i < n:
		var v1 := _curve(spec["volume"], float(i + block) / HORN_RATE)
		var bend := _curve(spec["pitch"], float(i) / HORN_RATE)
		for q in mini(block, n - i):
			var x := 0.0
			for j in notes.size():
				var ph := phases[j]
				x += table[int(ph)]
				ph += steps[j] * bend
				if ph >= TABLE:
					ph -= TABLE
				phases[j] = ph
			x = tanh(x * gain) * top
			if breath > 0.0:
				x += rng.randf_range(-breath, breath)
			data.encode_s16((i + q) * 2, int(clampf(x * lerpf(v0, v1, float(q) / block), -1.0, 1.0) * 26000.0))
		v0 = v1
		i += block
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = HORN_RATE
	wav.stereo = false
	wav.data = data
	_cache[key] = wav
	return wav


## Um período (TABLE amostras) do timbre com os pesos [param weights] por harmônico, com pico 1.
static func _table(weights: Array) -> PackedFloat32Array:
	var table := PackedFloat32Array()
	table.resize(TABLE)
	var peak := 0.0
	for i in TABLE:
		var v := 0.0
		for h in weights.size():
			v += float(weights[h]) * sin(TAU * (h + 1) * i / TABLE)
		table[i] = v
		peak = maxf(peak, absf(v))
	for i in TABLE:
		table[i] /= peak
	return table


## Valor em [param t] de uma curva de pontos [[t, valor], …] em ordem (reta entre um ponto e o seguinte).
static func _curve(points: Array, t: float) -> float:
	if t <= float(points[0][0]):
		return float(points[0][1])
	for k in range(1, points.size()):
		if t <= float(points[k][0]):
			var a: Array = points[k - 1]
			var b: Array = points[k]
			return lerpf(float(a[1]), float(b[1]), (t - float(a[0])) / maxf(float(b[0]) - float(a[0]), 1e-6))
	return float(points[points.size() - 1][1])
