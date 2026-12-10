extends Node3D
## Efeitos extras equipáveis (itens "fx" das roletas: CarConfig.extra_fx, na cor CarConfig.extra_fx_color).
## Não são rastro: aparecem em momentos da pilotagem.
##  * "exhaust_fire" (Fogo de escapamento): duas chamas saindo da traseira, sempre em estouros (a chama
##    acende, some e pode acender de novo; nunca fica acesa direto), cada um com o estalo do
##    escapamento: nas trocas de marcha (para cima e para baixo), ao pisar fundo depois de aliviar, ao
##    aliviar em giro alto e, de tempos em tempos, enquanto o carro acelera no limite do giro (no fim
##    da marcha, em neutro com o motor girando no teto, ou parado em 1ª no giro de largada).
##  * "lightning" (Raios): arcos elétricos finos que saltam por cima da carroceria, de um lado do carro ao
##    outro e de trás para a frente (sobre o bico, os sidepods, a cobertura do motor e de roda a roda),
##    com faíscas no chão, só nas subidas de marcha e enquanto o carro acelera no limite da marcha.
## Os momentos saem do que todo carro tem (marcha, giro e acelerador), então valem também para os carros
## dos outros em rede, que recebem isso do servidor: ver Trigger.
## Na garagem do menu (carro com a meta "showcase") o efeito se repete sozinho, de amostra.
## Filho do Effects do carro (o servidor nem cria). Sem class_name: quem usa carrega com preload.

## id do efeito -> nome (o mesmo dos itens da loja).
const EFFECTS := {"exhaust_fire": "Fogo de escapamento", "lightning": "Raios"}
## Momentos (Trigger) que disparam cada efeito e a força do estouro de cada um (0 a 1).
const POPS := {
	"exhaust_fire": {"up": 1.0, "stomp": 0.85, "lift": 0.7, "down": 0.6},
	"lightning": {"up": 1.0},
}
## Quanto dura um estouro de força 1 (s).
const POP_TIME := {"exhaust_fire": 0.42, "lightning": 0.6}
## Estouro a partir do qual as chamas soltam fagulhas.
const SPARK_POP := 0.8

## Saída das chamas (a da esquerda; a outra é o espelho): dos lados da estrutura traseira, apontando
## para trás, um pouco para baixo e para fora (graus). Para baixo e não para cima: a câmera de
## perseguição olha de cima, e uma chama subindo ficaria de ponta para ela, sem comprimento.
const FLAME_POS := Vector3(0.15, 0.34, -2.5)
const FLAME_UP := -2.0
const FLAME_OUT := 8.0
## Raio e comprimento da chama (m): no mínimo e no estouro cheio.
const FLAME_RADIUS := Vector2(0.07, 0.15)
const FLAME_LENGTH := Vector2(0.2, 1.6)
const FLAME_SHADER := "res://shaders/car/car_exhaust_flame.gdshader"
const PARTICLE_SHADER := "res://shaders/car/car_particle.gdshader"

## Arcos dos raios: [x e z do meio do arco no carro, meia extensão, altura dos pés, altura do topo acima
## dos pés, quanto o arco anda fora da linha, direção] (m). Direção 0 = de um lado do carro ao outro (os
## dos eixos, de roda a roda), da traseira para a frente; 1 = de trás para a frente, ao longo do carro.
const ARCS := [
	[0.0, -2.5, 0.62, 0.55, 0.8, 0.12, 0],
	[0.0, -1.8, 0.98, 0.28, 1.15, 0.25, 0],
	[0.0, -1.0, 0.85, 0.36, 0.9, 0.3, 0],
	[0.0, -0.2, 0.62, 0.45, 0.72, 0.3, 0],
	[0.0, 0.5, 0.82, 0.32, 0.8, 0.3, 0],
	[0.0, 1.2, 0.62, 0.3, 0.55, 0.25, 0],
	[0.0, 1.8, 0.98, 0.28, 0.72, 0.25, 0],
	[0.0, -1.35, 0.95, 0.62, 0.42, 0.12, 1],
	[0.0, 1.55, 0.85, 0.32, 0.38, 0.12, 1],
	[0.62, -0.35, 1.25, 0.32, 0.5, 0.12, 1],
	[-0.62, -0.35, 1.25, 0.32, 0.5, 0.12, 1],
	[0.92, 0.0, 1.85, 0.22, 0.75, 0.1, 1],
	[-0.92, 0.0, 1.85, 0.22, 0.75, 0.1, 1],
]
## Largura da fita de cada arco (m): o risco claro ocupa o meio dela (menos de 2 cm).
const ARC_WIDTH := 0.11
## Segmentos da fita (o mesmo SEGMENTS do shader).
const ARC_SEGMENTS := 36
const ARC_SHADER := "res://shaders/car/car_lightning_arc.gdshader"

## Em neutro o motor gira solto até esta fração do giro máximo (o mesmo 0,97 do F1CarCore): é o teto ali.
const NEUTRAL_REV := 0.97
## Parado em 1ª (abaixo desta velocidade, km/h) a embreagem patina até o giro de largada: é o teto ali.
const STANDSTILL_KMH := 5.0
## Fogo: abaixo desta força um estouro está acabando e a chama se solta da saída; clarão na saída a
## cada estouro (s).
const DETACH := 0.35
const FLASH_TIME := 0.09
## Fogo no limite do giro: nunca fica aceso direto. Estoura com esta força, some e só volta a estourar
## depois de um descanso sorteado (s, contado com a chama já apagada).
const LIMIT_POP := 0.85
const LIMIT_REST := Vector2(0.25, 0.6)
## Entre duas chamas há sempre um instante apagado de pelo menos MIN_DARK s: um estouro pedido com a
## chama ainda acesa (ou apagada há menos que isso) não sai — a chama que estava ali já valeu por ele.
## Assim uma chama nunca emenda na outra e reduções em sequência não viram metralhadora.
const MIN_DARK := 0.15
## Estalo do escapamento a cada estouro do fogo (sons do CarAudio): volume (dB) do estouro mais fraco
## ao mais forte, e o giro acima do qual toca o estalo mais seco.
const BANG_DB := Vector2(-10.0, -5.0)
const BANG_HIGH_RPM := 11000.0

## Amostra da garagem: duração do ciclo (s), instantes dos estouros e o trecho "no limite da marcha".
const DEMO_PERIOD := 3.4
const DEMO_POPS := [[0.2, "up"], [2.2, "up"], [2.8, "down"]]
const DEMO_LIMIT := Vector2(1.3, 2.2)

var car: F1Car
var effect := ""
var _key := ""
var _poll := 0.0
var _time := 0.0
var _demo := 0.0
var _trigger := Trigger.new()
## Estouro em andamento (cai até 0) e o quanto o carro está no limite da marcha (0 a 1, suavizado).
var _burst := 0.0
var _sustain := 0.0
var _color := Color.WHITE
var _flames: Array[Dictionary] = []
var _glow_material: StandardMaterial3D
## Emissores que soltam tudo de uma vez num estouro (fagulhas das chamas; arcos e raios da troca).
var _bursts: Array[GPUParticles3D] = []
var _emitters: Array[GPUParticles3D] = []
## Arcos dos raios (um nó por arco de ARCS).
var _arcs: Array[MeshInstance3D] = []
var _light: OmniLight3D
var _light_energy := 0.0
## Clarão do estouro do fogo (1 no estouro, cai a 0 em FLASH_TIME).
var _flash := 0.0
## Fogo: há quanto tempo a chama está apagada (s) e quanto falta de descanso para o próximo estouro no
## limite do giro.
var _dark := 9.0
var _limit_rest := 0.0

static var _flame_shader: Shader
static var _particle_shader: Shader
static var _mesh: ArrayMesh
static var _arc_shader: Shader
static var _arc_mesh: ArrayMesh
static var _glow_texture: GradientTexture2D


## Momentos em que um efeito extra dispara, a partir da marcha, do giro e do acelerador de um carro.
class Trigger extends RefCounted:
	## Acelerador: solto abaixo de LIFT_PEDAL, a fundo acima de STOMP_PEDAL.
	const LIFT_PEDAL := 0.25
	const STOMP_PEDAL := 0.8
	## Pisada: quanto tempo o pé precisa ter ficado fora (s) para a pisada seguinte contar.
	const STOMP_LIFT := 0.25
	## Alívio: giro mínimo, e em quanto tempo o pedal precisa sair de pisado (HIGH_PEDAL) para solto (s).
	const LIFT_RPM := 8500.0
	const HIGH_PEDAL := 0.7
	const LIFT_WINDOW := 0.2
	## No limite do giro: acelerador mínimo e quanto falta (rpm) para o teto (o giro de troca, o corte ou,
	## em neutro e parado, o teto que quem chama informa).
	const LIMIT_PEDAL := 0.6
	const LIMIT_MARGIN := 600.0

	var gear := 0
	var _primed := false
	var _lift := 0.0
	var _since_high := 9.0
	var _lift_armed := false

	## Um passo. Devolve [momento, no limite]: momento = "up" (subiu a marcha), "down" (reduziu),
	## "stomp" (pisou fundo depois de aliviar), "lift" (aliviou em giro alto) ou "" (nada);
	## no limite = acelerando com o giro encostado em [param limit_rpm] (o giro de troca no
	## câmbio automático, o corte de giro no manual, o teto do motor solto em neutro). Só a ré fica de fora.
	func step(p_gear: int, rpm: float, throttle: float, limit_rpm: float, delta: float) -> Array:
		var kind := ""
		if not _primed:
			_primed = true
			gear = p_gear
		if p_gear != gear:
			if gear >= 1 and p_gear > gear:
				kind = "up"
			elif p_gear >= 1 and p_gear < gear:
				kind = "down"
			gear = p_gear
		if throttle > HIGH_PEDAL:
			_since_high = 0.0
			_lift_armed = true
		else:
			_since_high += delta
		if throttle < LIFT_PEDAL:
			if kind == "" and _lift_armed and _since_high <= LIFT_WINDOW and rpm > LIFT_RPM and p_gear >= 0:
				kind = "lift"
			_lift_armed = false
			_lift += delta
		elif throttle >= STOMP_PEDAL:
			if kind == "" and _lift >= STOMP_LIFT and p_gear >= 0:
				kind = "stomp"
			_lift = 0.0
		else:
			_lift = maxf(_lift - delta * 0.5, 0.0)
		var at_limit := p_gear >= 0 and throttle >= LIMIT_PEDAL and rpm >= limit_rpm - LIMIT_MARGIN
		return [kind, at_limit]


func _ready() -> void:
	if car == null:
		car = get_parent().get_parent() as F1Car if get_parent() else null
	_sync()


func _process(delta: float) -> void:
	if car == null:
		return
	_poll -= delta
	if _poll <= 0.0:
		_poll = 0.25
		_sync()
	if effect == "":
		return
	_time += delta
	var kind := ""
	var at_limit := false
	if car.get_meta("showcase", false):
		var before := _demo
		_demo = fmod(_demo + delta, DEMO_PERIOD)
		for p: Array in DEMO_POPS:
			if before < float(p[0]) and _demo >= float(p[0]):
				kind = str(p[1])
		at_limit = _demo >= DEMO_LIMIT.x and _demo < DEMO_LIMIT.y
	else:
		var r := _trigger.step(car.gear, car.rpm, car.throttle_input, rev_limit(car), delta)
		kind = r[0]
		at_limit = r[1]
	var pops: Dictionary = POPS[effect]
	if pops.has(kind):
		_pop(float(pops[kind]))
	_burst = maxf(_burst - delta / float(POP_TIME[effect]), 0.0)
	if effect == "exhaust_fire":
		# O fogo nunca fica aceso direto: no limite do giro ele estoura, some e, depois de um descanso
		# com a chama apagada, estoura de novo. Em cada estouro a chama sai comprida e, no fim,
		# solta-se da saída
		if not at_limit:
			_limit_rest = 0.0
		elif _burst > 0.0:
			if _limit_rest <= 0.0:
				_limit_rest = randf_range(LIMIT_REST.x, LIMIT_REST.y)
		else:
			_limit_rest -= delta
			if _limit_rest <= 0.0:
				_pop(LIMIT_POP)
		_dark = 0.0 if _burst > 0.0 else _dark + delta
		var gap := clampf(1.0 - _burst / DETACH, 0.0, 1.0) * 0.8 if _burst > 0.0 else 0.0
		_flash = maxf(_flash - delta / FLASH_TIME, 0.0)
		_update_fire(clampf(_burst, 0.0, 1.0), gap)
	else:
		_sustain = move_toward(_sustain, 1.0 if at_limit else 0.0, delta * (9.0 if at_limit else 4.5))
		_update_lightning(clampf(maxf(_burst, _sustain * 0.75), 0.0, 1.0), delta)


## Giro que conta como teto para o carro agora: o giro de troca (câmbio automático) ou o corte
## (manual); em neutro, o teto do motor girando solto; parado em 1ª, o giro de largada (a embreagem
## patina até ali).
static func rev_limit(target: F1Car) -> float:
	if target.gear == F1Car.GEAR_NEUTRAL:
		return target.max_rpm * NEUTRAL_REV
	var limit: float = minf(target.upshift_rpm, target.max_rpm) if target.automatic else target.max_rpm
	if target.gear == 1 and absf(target.speed_kmh) < STANDSTILL_KMH:
		limit = minf(limit, target.launch_rpm)
	return limit


## Força do efeito agora (0 a 1): para testes e capturas.
func level() -> float:
	return clampf(maxf(_burst, _sustain * 0.6), 0.0, 1.0)


## Dispara um estouro de força [param strength] (0 a 1). O fogo nunca emenda uma chama na outra: com a
## chama ainda acesa (ou apagada há menos de MIN_DARK s) o estouro não sai.
func _pop(strength: float) -> void:
	if effect == "exhaust_fire":
		if _burst > 0.0 or _dark < MIN_DARK:
			return
		_dark = 0.0
		_flash = maxf(_flash, strength)
		_bang(strength)
	_burst = maxf(_burst, strength)
	if effect == "lightning" or strength >= SPARK_POP:
		for e in _bursts:
			e.restart()
			e.emitting = true
	if effect == "lightning" and _light:
		_light_energy = 7.0


## Estalo do escapamento num estouro do fogo: um dos sons de estouro do CarAudio, na traseira do carro
## (os outros também ouvem). O carro da garagem não tem som.
func _bang(strength: float) -> void:
	var audio := car.get_node_or_null("Audio") if car else null
	if audio == null or not audio.has_method("play_shot"):
		return
	var shot := "backfire_3" if car.rpm > BANG_HIGH_RPM else "backfire_%d" % randi_range(1, 2)
	audio.call("play_shot", shot, Vector3(0, 0.4, FLAME_POS.z - 0.1), lerpf(BANG_DB.x, BANG_DB.y, clampf(strength, 0.0, 1.0)),
		randf_range(0.92, 1.08))


## Com o fogo equipado, os estalos do escapamento são os dos estouros dele (um por chama): os estalos
## avulsos do motor (ao aliviar em giro alto e em algumas trocas) ficam desligados para não dobrar.
func _own_backfires(on: bool) -> void:
	var audio := car.get_node_or_null("Audio") if car else null
	if audio and "backfires" in audio:
		audio.set("backfires", not on)


## Confere o efeito e a cor do carro e remonta se mudaram.
func _sync() -> void:
	var cfg := car.config if car else null
	var want: String = cfg.extra_fx if cfg and EFFECTS.has(cfg.extra_fx) else ""
	var key := want + (cfg.extra_fx_color.to_html(false) if want != "" else "")
	if key == _key:
		return
	_key = key
	_build(want, cfg.extra_fx_color if cfg else Color.WHITE)


func _build(id: String, color: Color) -> void:
	for c in get_children():
		remove_child(c)
		c.queue_free()
	_flames.clear()
	_emitters.clear()
	_bursts.clear()
	_arcs.clear()
	_light = null
	_glow_material = null
	_burst = 0.0
	_sustain = 0.0
	_limit_rest = 0.0
	_dark = 9.0
	_own_backfires(id == "exhaust_fire")
	effect = id
	_color = color
	if id == "" or car == null:
		return
	match id:
		"exhaust_fire":
			_build_fire()
		"lightning":
			_build_lightning()


# ---------------------------------------------------------------------------
# Fogo de escapamento
# ---------------------------------------------------------------------------
func _build_fire() -> void:
	if _flame_shader == null:
		_flame_shader = load(FLAME_SHADER)
	_glow_material = StandardMaterial3D.new()
	_glow_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_glow_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_glow_material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_glow_material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	_glow_material.billboard_keep_scale = true
	_glow_material.disable_fog = true
	_glow_material.albedo_texture = _glow()
	_glow_material.albedo_color = Color(_color, 0.0)
	for side: float in [1.0, -1.0]:
		var pivot := Node3D.new()
		pivot.name = "Flame" + ("L" if side > 0.0 else "R")
		pivot.position = Vector3(FLAME_POS.x * side, FLAME_POS.y, FLAME_POS.z)
		# (a malha aponta para -Z: girar em X levanta a ponta, em Y abre para o lado)
		pivot.rotation = Vector3(deg_to_rad(FLAME_UP), -side * deg_to_rad(FLAME_OUT), 0.0)
		pivot.visible = false
		add_child(pivot)
		var flame := {"pivot": pivot, "seed": 0.37 if side > 0.0 else 0.81}
		var mat := ShaderMaterial.new()
		mat.shader = _flame_shader
		mat.set_shader_parameter("tint", _color)
		mat.set_shader_parameter("seed", float(flame["seed"]))
		mat.set_shader_parameter("power", 0.0)
		var mi := MeshInstance3D.new()
		mi.name = "Outer"
		mi.mesh = _flame_mesh()
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.layers = CarAssembly.CAR_LAYER
		pivot.add_child(mi)
		flame["outer"] = mi
		flame["outer_mat"] = mat
		var glow := MeshInstance3D.new()
		glow.name = "Glow"
		var quad := QuadMesh.new()
		quad.size = Vector2.ONE
		glow.mesh = quad
		glow.material_override = _glow_material
		glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		glow.layers = CarAssembly.CAR_LAYER
		glow.position = Vector3(0, 0, -0.08)
		glow.scale = Vector3.ONE * 0.75
		pivot.add_child(glow)
		flame["glow"] = glow
		_flames.append(flame)
	# Fagulhas nos estouros fortes: saem das duas saídas, para trás e para cima
	var sparks := _burst_emitter(CarParticles.Shape.SPARK, CarParticles.Orient.VELOCITY, Vector2(0.05, 0.42), 30, 0.42)
	sparks.name = "FlameSparks"
	sparks.position = Vector3(0, FLAME_POS.y, FLAME_POS.z - 0.1)
	var pm := sparks.process_material as ParticleProcessMaterial
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(FLAME_POS.x + 0.04, 0.03, 0.05)
	pm.direction = Vector3(0, 0.3, -1).normalized()
	pm.spread = 28.0
	pm.initial_velocity_min = 5.0
	pm.initial_velocity_max = 12.0
	pm.gravity = Vector3(0, -9.8, 0)
	pm.particle_flag_align_y = true
	pm.scale_min = 0.7
	pm.scale_max = 1.4
	# (cores acima de 1: brilham mesmo de dia)
	pm.color_ramp = CarParticles._ramp([[0.0, Color(3.0, 2.9, 2.6)], [0.3, Color(_color.lightened(0.3) * 2.2, 1.0)],
		[1.0, Color(_color, 0.0)]])
	# Brasas saindo com a chama enquanto ela está acesa: pontos na cor do fogo que sobem e somem
	var embers := _emitter(CarParticles.Shape.EMBER, CarParticles.Orient.BILLBOARD, Vector2(0.13, 0.13), 26, 0.32, true)
	embers.name = "FlameEmbers"
	embers.position = Vector3(0, FLAME_POS.y, FLAME_POS.z - 0.35)
	var pe := _box(embers, Vector3(FLAME_POS.x + 0.08, 0.05, 0.25))
	pe.direction = Vector3(0, 0.2, -1).normalized()
	pe.spread = 22.0
	pe.initial_velocity_min = 2.5
	pe.initial_velocity_max = 6.0
	pe.gravity = Vector3(0, 2.0, 0)
	pe.scale_min = 0.5
	pe.scale_max = 1.3
	var hot := Color(minf(_color.r * 1.25 + 0.25, 1.0), minf(_color.g * 1.25 + 0.22, 1.0), minf(_color.b * 1.25, 1.0))
	pe.color_initial_ramp = CarParticles._palette([hot, _color, hot.lightened(0.4)])
	pe.color_ramp = CarParticles._alpha_ramp([[0.0, 1.0], [0.6, 0.9], [1.0, 0.0]])
	_emitters = [embers]
	_add_light(_color.lightened(0.2), Vector3(0, 0.45, FLAME_POS.z - 0.5), 5.0)


## [param strength] 0 a 1; [param gap] quanto da chama já se soltou da saída (fim de um estouro).
func _update_fire(strength: float, gap: float) -> void:
	var on := strength > 0.02
	for f in _flames:
		var pivot: Node3D = f["pivot"]
		if pivot.visible != on:
			pivot.visible = on
		if not on:
			continue
		var s: float = f["seed"]
		# Cada chama treme no comprimento por conta própria
		var jitter := 0.86 + 0.28 * absf(sin(_time * 37.0 + s * 9.0) * sin(_time * 23.0 + s * 4.0))
		# (no estouro a chama sai comprida e continua comprida enquanto esfria e se solta)
		var length := lerpf(FLAME_LENGTH.x, FLAME_LENGTH.y, pow(strength, 0.6)) * jitter
		var radius := lerpf(FLAME_RADIUS.x, FLAME_RADIUS.y, strength)
		# (o tamanho vai para o shader, não para a escala do nó: ver car_exhaust_flame.gdshader)
		var outer: ShaderMaterial = f["outer_mat"]
		outer.set_shader_parameter("size_radius", radius)
		outer.set_shader_parameter("size_length", length)
		outer.set_shader_parameter("power", clampf(0.4 + strength, 0.0, 1.0))
		outer.set_shader_parameter("gap", gap)
	for e in _emitters:
		if on and absf(e.amount_ratio - strength) > 0.01:
			e.amount_ratio = strength
		if e.emitting != on:
			e.emitting = on
	if _glow_material:
		_glow_material.albedo_color.a = minf(0.3 * strength + 0.55 * _flash, 1.0)
	if _light:
		_light.visible = on
		_light.light_energy = strength * 3.5 + _flash * 3.0


# ---------------------------------------------------------------------------
# Raios
# ---------------------------------------------------------------------------
func _build_lightning() -> void:
	var c := _color
	if _arc_shader == null:
		_arc_shader = load(ARC_SHADER)
	# Arcos de um lado ao outro do carro, por cima da carroceria: presos ao carro, cada um sorteando a
	# sua forma (e se aparece) várias vezes por segundo no shader
	for k in ARCS.size():
		var a: Array = ARCS[k]
		var mat := ShaderMaterial.new()
		mat.shader = _arc_shader
		mat.set_shader_parameter("tint", c)
		var along := int(a[6]) == 1
		mat.set_shader_parameter("span", float(a[2]))
		mat.set_shader_parameter("foot", float(a[3]))
		mat.set_shader_parameter("rise", float(a[4]))
		mat.set_shader_parameter("wander", float(a[5]))
		mat.set_shader_parameter("lengthwise", 1.0 if along else 0.0)
		# (ao longo do carro um pé quase não sai da linha do outro: o arco ficaria atravessado)
		mat.set_shader_parameter("skew", 0.2 if along else 1.0)
		mat.set_shader_parameter("width", ARC_WIDTH)
		mat.set_shader_parameter("seed", 0.137 + k * 0.618)
		mat.set_shader_parameter("power", 0.0)
		var arc := MeshInstance3D.new()
		arc.name = "Arc%d" % k
		arc.mesh = _arc_strip()
		arc.material_override = mat
		arc.position = Vector3(float(a[0]), 0, float(a[1]))
		arc.set_meta("along", along)
		arc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		arc.layers = CarAssembly.CAR_LAYER
		arc.visible = false
		add_child(arc)
		_arcs.append(arc)
	# Faíscas pulando do chão dos dois lados do carro, onde os arcos tocam
	var sparks := _emitter(CarParticles.Shape.SPARK, CarParticles.Orient.VELOCITY, Vector2(0.04, 0.4), 80, 0.4, true)
	sparks.name = "Sparks"
	_ground_sparks(sparks, c, 2.0, 5.0)
	_emitters = [sparks]
	# Na subida de marcha, um punhado a mais de faíscas de uma vez
	var burst := _burst_emitter(CarParticles.Shape.SPARK, CarParticles.Orient.VELOCITY, Vector2(0.04, 0.45), 40, 0.45)
	burst.name = "BurstSparks"
	_ground_sparks(burst, c, 3.0, 7.0)
	_add_light(c.lightened(0.3), Vector3(0, 0.9, -0.6), 8.0)


## Faíscas dos raios: nascem rente ao chão ao longo do carro e pulam para cima.
func _ground_sparks(e: GPUParticles3D, c: Color, vmin: float, vmax: float) -> void:
	e.position = Vector3(0, 0.1, -0.2)
	var pm := _box(e, Vector3(0.98, 0.05, 2.1))
	pm.direction = Vector3.UP
	pm.spread = 70.0
	pm.initial_velocity_min = vmin
	pm.initial_velocity_max = vmax
	pm.gravity = Vector3(0, -9.8, 0)
	pm.particle_flag_align_y = true
	pm.color_initial_ramp = CarParticles._palette([c.lightened(0.4), Color.WHITE])
	pm.color_ramp = CarParticles._alpha_ramp([[0.0, 1.0], [1.0, 0.0]])


func _update_lightning(strength: float, delta: float) -> void:
	var on := strength > 0.04
	# Quanto mais forte, mais arcos acesos ao mesmo tempo (o shader sorteia quais)
	for arc in _arcs:
		if arc.visible != on:
			arc.visible = on
		if on:
			(arc.material_override as ShaderMaterial).set_shader_parameter("power", strength)
	for e in _emitters:
		if on and absf(e.amount_ratio - strength) > 0.01:
			e.amount_ratio = strength
		if e.emitting != on:
			e.emitting = on
	if _light == null:
		return
	# Clarões curtos e aleatórios enquanto o efeito está aceso (um forte em cada estouro: _pop)
	if on and randf() < delta * 16.0 * strength:
		_light_energy = maxf(_light_energy, randf_range(3.0, 6.0) * strength)
	_light_energy = maxf(_light_energy - delta * 40.0, 0.0)
	_light.light_energy = _light_energy
	_light.visible = _light_energy > 0.01


# ---------------------------------------------------------------------------
# Montagem
# ---------------------------------------------------------------------------
## Emissor com as formas do shader das partículas do carro (CarParticles), preso ao carro.
func _emitter(shape: int, orient: int, size: Vector2, amount: int, life: float, local: bool) -> GPUParticles3D:
	if _particle_shader == null:
		_particle_shader = load(PARTICLE_SHADER)
	var mat := ShaderMaterial.new()
	mat.shader = _particle_shader
	mat.set_shader_parameter("shape", shape)
	mat.set_shader_parameter("orient", orient)
	var quad := QuadMesh.new()
	quad.size = size * CarParticles.SIZE
	quad.material = mat
	var e := GPUParticles3D.new()
	e.process_material = ParticleProcessMaterial.new()
	e.draw_pass_1 = quad
	e.amount = amount
	e.lifetime = life
	e.local_coords = local
	e.fixed_fps = 0
	e.emitting = false
	e.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	e.visibility_aabb = AABB(Vector3(-8, -3, -8), Vector3(16, 9, 16))
	e.layers = CarAssembly.CAR_LAYER
	add_child(e)
	return e


## Emissor que solta todas as partículas de uma vez a cada estouro (_pop).
func _burst_emitter(shape: int, orient: int, size: Vector2, amount: int, life: float) -> GPUParticles3D:
	var e := _emitter(shape, orient, size, amount, life, true)
	e.one_shot = true
	e.explosiveness = 0.9
	_bursts.append(e)
	return e


func _box(e: GPUParticles3D, extents: Vector3) -> ParticleProcessMaterial:
	var pm := e.process_material as ParticleProcessMaterial
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = extents
	pm.direction = Vector3.UP
	pm.spread = 0.0
	pm.initial_velocity_min = 0.0
	pm.initial_velocity_max = 0.0
	pm.gravity = Vector3.ZERO
	return pm


## Luz do efeito: clareia o chão e os outros carros, não a carroceria do próprio carro.
func _add_light(color: Color, pos: Vector3, reach: float) -> void:
	_light = OmniLight3D.new()
	_light.name = "FxLight"
	_light.light_color = color
	_light.position = pos
	_light.omni_range = reach
	_light.shadow_enabled = false
	_light.light_energy = 0.0
	_light.light_cull_mask = 0xFFFFF & ~CarAssembly.OWN_LAYERS
	_light.visible = false
	_light_energy = 0.0
	add_child(_light)


## Malha da chama: gota de revolução ao longo de -Z, de comprimento 1 e raio máximo 1 (o shader dá o
## tamanho). UV.x = volta em torno do eixo, UV.y = 0 na saída e 1 na ponta.
static func _flame_mesh() -> ArrayMesh:
	if _mesh:
		return _mesh
	var rings := 16
	var segments := 14
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	for i in rings + 1:
		var t := float(i) / rings
		var r := _flame_radius(t)
		var slope := (_flame_radius(minf(t + 0.01, 1.0)) - _flame_radius(maxf(t - 0.01, 0.0))) / 0.02
		for k in segments + 1:
			var a := TAU * k / segments
			verts.append(Vector3(cos(a) * r, sin(a) * r, -t))
			normals.append(Vector3(cos(a), sin(a), slope).normalized())
			uvs.append(Vector2(float(k) / segments, t))
	for i in rings:
		for k in segments:
			var a0 := i * (segments + 1) + k
			var b0 := a0 + segments + 1
			# (a face de fora é a da frente: o shader corta as de trás)
			indices.append_array([a0, a0 + 1, b0, a0 + 1, b0 + 1, b0])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	_mesh = ArrayMesh.new()
	_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	# (o shader dá o tamanho e desloca a ponta: a caixa cobre a chama no maior tamanho, com folga)
	_mesh.custom_aabb = AABB(Vector3(-0.5, -0.5, -2.4), Vector3(1.0, 1.0, 2.5))
	return _mesh


## Fita de um arco dos raios: ARC_SEGMENTS segmentos, só com UV (x = 0 num pé do arco e 1 no outro;
## y = 0 e 1 nas duas bordas). As posições saem do shader (car_lightning_arc.gdshader).
static func _arc_strip() -> ArrayMesh:
	if _arc_mesh:
		return _arc_mesh
	var verts := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	for i in ARC_SEGMENTS + 1:
		for edge in 2:
			verts.append(Vector3.ZERO)
			uvs.append(Vector2(float(i) / ARC_SEGMENTS, edge))
	for i in ARC_SEGMENTS:
		var k := i * 2
		indices.append_array([k, k + 1, k + 2, k + 2, k + 1, k + 3])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	_arc_mesh = ArrayMesh.new()
	_arc_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	# (as posições vêm do shader: a caixa cobre o maior arco, com o que ele anda e treme)
	_arc_mesh.custom_aabb = AABB(Vector3(-2.3, 0.0, -2.3), Vector3(4.6, 2.3, 4.6))
	return _arc_mesh


## Raio da gota em t (0 = saída, 1 = ponta): estreita na saída, abre logo depois e afina até a ponta.
static func _flame_radius(t: float) -> float:
	return (0.55 + 0.45 * smoothstep(0.0, 0.14, t)) * pow(maxf(1.0 - t, 0.0), 0.8)


static func _glow() -> GradientTexture2D:
	if _glow_texture:
		return _glow_texture
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.35, 1.0])
	grad.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.35), Color(1, 1, 1, 0)])
	_glow_texture = GradientTexture2D.new()
	_glow_texture.gradient = grad
	_glow_texture.fill = GradientTexture2D.FILL_RADIAL
	_glow_texture.fill_from = Vector2(0.5, 0.5)
	_glow_texture.fill_to = Vector2(1.0, 0.5)
	return _glow_texture
