extends Node
## Temperatura e desgaste dos pneus (um nó "Tyres" em cada F1Car; o F1Car carrega com preload).
##
## O desgaste roda a roda já é do código nativo (F1CarCore.update_tires): a potência dissipada no
## contato — carga do pneu × (quanto ele desliza + o esforço pedido × a velocidade) — vezes o
## composto (macio 1,55, médio 1,0, duro 0,68) e `tyre_wear_rate`. Aqui ficam:
##
## * **Ritmo do desgaste** (`tyre_wear_rate`): BASE_WEAR × duração da corrida. Corrida curta gasta
##   mais depressa (race_scale: 3 voltas 300%, 5 voltas 200%, 10 voltas ou mais 100%, em linha
##   reta entre esses pontos), para um jogo de pneus durar uma fração parecida de qualquer
##   corrida: até ~65% de desgaste (16% a menos de aderência), o macio dura cerca de 40% da
##   corrida, o médio 65% e o duro quase ela toda (no ritmo dos bots; quem escorrega e trava
##   rodas gasta mais).
## * **Temperatura** de cada pneu (F1Car.tire_temp, °C): esquenta com a mesma potência do desgaste
##   (escorregar de lado, frear e tracionar forte, patinar, travar; pneu mais carregado esquenta
##   mais) e esfria para o ambiente, mais depressa em velocidade. Pneu novo sai do cobertor a
##   BLANKET. Cada composto tem a sua janela ideal (WINDOW), o quanto esquenta com o mesmo esforço
##   (HEAT_GAIN) e a sua inércia (THERMAL_MASS): no ritmo dos bots em Monza, o macio rende o que
##   tem em ~30 s, o médio em ~45 s e o duro só depois de mais de um minuto; o macio passa da
##   janela fácil quando abusado e o duro precisa de direção forte para ficar nela.
## * **Ritmo do aquecimento** (`warmup_rate`): o mesmo multiplicador do desgaste (race_scale).
##   Esses tempos valem para corridas de 10 voltas ou mais; numa corrida curta o pneu que está
##   ABAIXO da janela esquenta mais depressa na mesma proporção em que se gasta — 5 voltas 2×,
##   3 voltas 3× —, para ele entrar na janela na mesma fração da vida do jogo em qualquer corrida
##   (senão, na corrida curta, o pneu já estava gasto quando enfim esquentava). Só o aquecimento
##   abaixo da janela é acelerado (some nos últimos WARMUP_BLEND °C antes dela): esfriar, e tudo o
##   que acontece dentro e acima da janela, fica igual — o pneu não perde o calor do cobertor mais
##   depressa na largada nem superaquece mais nas curvas. Efeito colateral desejado: na corrida
##   curta o pneu pouco exigido (os dianteiros em Monza) fica mais perto da janela.
## * **Aderência** pela temperatura (wheel_grip de cada roda, junto com o dano da suspensão): 100%
##   dentro da janela; frio perde até COLD_LOSS (a COLD_SPAN °C abaixo dela) e superaquecido até
##   HOT_LOSS (a HOT_SPAN °C acima). Acima da janela o pneu também se gasta mais depressa (até
##   +HOT_WEAR).
##
## * **Volta de aquecimento** (F1Car.formation, scripts/race/formation_lap.gd): o pneu esquenta
##   FORMATION_HEAT vezes mais depressa e o desgaste fica parado (tyre_wear_rate 0).
## * **Chuva** (F1Car.track_wet = 1, posto pelo RaceManager; contas em scripts/race/weather.gd): a
##   pista molhada tira aderência dos compostos de seco e quase nada do pneu de chuva, a água
##   esfria os pneus (os de seco ficam abaixo da janela) e, no seco, o pneu de chuva esquenta
##   demais e se desmancha.
##
## Vale igual no jogo solo, na tela dividida e em rede: o servidor simula e manda desgaste e
## temperatura no instantâneo (NetSnapshot); o cliente roda o mesmo modelo no carro previsto,
## entre um instantâneo e outro. Carros dos outros (puppets) só recebem os valores.
##
## Sem class_name (o editor do jogador fica aberto): use F1Car.TYRES.

const WEATHER := preload("res://scripts/race/weather.gd")

## Temperatura do ambiente/asfalto e a dos pneus novos (cobertor), em °C.
const AMBIENT := 30.0
const BLANKET := 70.0
## Por composto (CarConfig.TyreCompound: macio, médio, duro, intermediário, chuva).
## Janela ideal (°C): de x a y a aderência é total.
const WINDOW := [Vector2(85, 105), Vector2(90, 112), Vector2(92, 118), Vector2(60, 85), Vector2(45, 70)]
## Quanto esquenta com o mesmo esforço (1 = o médio, que anda no meio da janela em ritmo de corrida).
const HEAT_GAIN := [1.06, 1.0, 1.0, 0.72, 0.56]
## Inércia térmica: maior = demora mais para esquentar e para esfriar.
const THERMAL_MASS := [0.6, 1.0, 1.6, 0.9, 0.9]
## Aquecimento: HEAT × potência do contato ^ HEAT_EXP, em °C/s (o expoente abaixo de 1 aproxima os
## pneus entre si — numa pista de curvas para um lado só, o de fora trabalha o dobro do de dentro —
## e amansa os picos das freadas). Resfriamento: 1/s parado e a mais por m/s; acima da janela o
## pneu perde calor mais depressa (OVER_COOL por °C acima), para não disparar.
const HEAT := 1.7
const HEAT_EXP := 0.5
const COOL_STILL := 1.0 / 110.0
const COOL_SPEED := 0.00019
const OVER_COOL := 0.04
## Potência do contato (a mesma conta do desgaste nativo): deslizamento e esforço × velocidade.
const SLIDE_POWER := 0.6
const WORK_POWER := 0.012
## Perda de aderência fora da janela.
const COLD_LOSS := 0.10
const COLD_SPAN := 40.0
const HOT_LOSS := 0.12
const HOT_SPAN := 30.0
## Desgaste a mais com o pneu acima da janela (a HOT_SPAN °C acima: +40%).
const HOT_WEAR := 0.4
## Aderência perdida com o pneu 100% gasto (worn_grip_loss do carro; o código nativo vinha com
## 0,32: agora que o desgaste chega ao fim em qualquer corrida, o pneu acabado ainda é dirigível).
const WORN_GRIP_LOSS := 0.26
## Aquecimento acelerado da corrida curta (warmup_rate): vale abaixo da janela e some nestes
## últimos graus antes dela.
const WARMUP_BLEND := 8.0
## Volta de aquecimento (F1Car.formation): o pneu esquenta tantas vezes mais depressa (a volta é
## curta e a 80 km/h), só até o topo da janela ideal, e não se gasta. Nela o pneu também não
## esfria (não perde o calor do cobertor andando devagar) e, abaixo da janela, ganha um pouco de
## calor só de rodar (FORMATION_ROLL °C/s a 80 km/h, para o médio): quem anda reto chega morno, e
## quem faz zigue-zague e freia chega na janela.
const FORMATION_HEAT := 3.0
const FORMATION_ROLL := 0.3
## Limites da temperatura (°C).
const TEMP_MIN := 20.0
const TEMP_MAX := 160.0
## tyre_wear_rate numa corrida de 10 voltas ou mais. Com 0,95 um jogo de médios no ritmo dos bots
## difíceis gasta por volta, na média dos quatro pneus (e no pneu mais exigido): 7,5% (10%) em
## Monza, 10% (12%) no Vale Real e 12% (15%) em Suzuka.
const BASE_WEAR := 0.95
## Duração da corrida → multiplicador do desgaste: [voltas, multiplicador], em linha reta entre os pontos.
const RACE_SCALE := [Vector2(3, 3.0), Vector2(5, 2.0), Vector2(10, 1.0)]
## Perda de aderência do pneu gasto (as mesmas contas do código nativo: worn_grip_loss × desgaste^1,6).
const WEAR_EXP := 1.6

var car: F1Car
var _prev_wear := PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
var _compound := -1
var _scale_timer := 0.0
## Quanto o pneu abaixo da janela esquenta mais depressa: o multiplicador da duração da corrida,
## o mesmo do desgaste (_update_wear_rate). 1 = corrida de 10 voltas ou mais.
var warmup_rate := 1.0
## Passos de física por passo do modelo, o contador (cada carro começa num passo diferente) e o
## tempo somado.
const EVERY := 4
var _tick := 0
var _acc := 0.0
## Medidas para calibrar e para os testes: soma do aquecimento (potência ^ HEAT_EXP) de cada pneu,
## soma do coeficiente de resfriamento e o tempo somado (stats_reset zera; mean_power dá a média).
var power_sum := PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
var cooling_sum := 0.0
var stats_time := 0.0


func _ready() -> void:
	car = get_parent() as F1Car
	if car:
		_tick = int(car.get_instance_id() % EVERY)
		reset_temps()
		_update_wear_rate()


## Pneus novos: todos na temperatura do cobertor.
func reset_temps() -> void:
	car.tire_temp = PackedFloat32Array([BLANKET, BLANKET, BLANKET, BLANKET])
	_prev_wear = car.tire_wear.duplicate()
	_compound = car.config.tyre_compound if car.config else 1


# ---------------------------------------------------------------------------
# Contas (estáticas: usadas também pelo HUD, pelos bots e pelos testes)
# ---------------------------------------------------------------------------
## Multiplicador do desgaste pela duração da corrida (3 voltas 3,0; 5 voltas 2,0; 10 ou mais 1,0).
static func race_scale(laps: int) -> float:
	var first: Vector2 = RACE_SCALE[0]
	if laps <= first.x:
		return first.y
	for k in range(1, RACE_SCALE.size()):
		var a: Vector2 = RACE_SCALE[k - 1]
		var b: Vector2 = RACE_SCALE[k]
		if laps <= b.x:
			return lerpf(a.y, b.y, (laps - a.x) / (b.x - a.x))
	return (RACE_SCALE[-1] as Vector2).y


## Aderência (0..1) de um pneu pela temperatura, para o composto.
static func temp_grip(temp: float, compound: int) -> float:
	var w: Vector2 = WINDOW[clampi(compound, 0, WINDOW.size() - 1)]
	if temp < w.x:
		return 1.0 - COLD_LOSS * smoothstep(0.0, COLD_SPAN, w.x - temp)
	if temp > w.y:
		return 1.0 - HOT_LOSS * smoothstep(0.0, HOT_SPAN, temp - w.y)
	return 1.0


## Aderência (0..1) de um pneu pelo desgaste (igual ao código nativo).
static func wear_grip(wear: float, worn_grip_loss: float) -> float:
	return 1.0 - worn_grip_loss * pow(clampf(wear, 0.0, 1.0), WEAR_EXP)


## Posição da temperatura em relação à janela do composto: -1 = gelado (COLD_SPAN abaixo), 0 =
## dentro da janela, +1 = superaquecido (HOT_SPAN acima).
static func temp_level(temp: float, compound: int) -> float:
	var w: Vector2 = WINDOW[clampi(compound, 0, WINDOW.size() - 1)]
	if temp < w.x:
		return -clampf((w.x - temp) / COLD_SPAN, 0.0, 1.0)
	if temp > w.y:
		return clampf((temp - w.y) / HOT_SPAN, 0.0, 1.0)
	return 0.0


## Cor do medidor: branco (gelado) → azul (frio) → amarelo (na janela ideal) → laranja (quente)
## → vermelho (superaquecido).
static func temp_color(temp: float, compound: int) -> Color:
	var level := temp_level(temp, compound)
	var white := Color(0.94, 0.97, 1.0)
	var blue := Color(0.25, 0.62, 1.0)
	var yellow := Color(1.0, 0.86, 0.2)
	var orange := Color(1.0, 0.55, 0.12)
	var red := Color(1.0, 0.2, 0.16)
	if level <= -0.6:
		return white.lerp(blue, (level + 1.0) / 0.4)
	if level < 0.0:
		return blue.lerp(yellow, (level + 0.6) / 0.6)
	if level <= 0.0:
		return yellow
	if level < 0.5:
		return yellow.lerp(orange, level / 0.5)
	return orange.lerp(red, (level - 0.5) / 0.5)


## Nome do estado térmico (manual, dicas): gelado, frio, ideal, quente, superaquecido.
static func temp_name(temp: float, compound: int) -> String:
	var level := temp_level(temp, compound)
	if level <= -0.6:
		return "gelado"
	if level < 0.0:
		return "frio"
	if level <= 0.0:
		return "ideal"
	if level < 0.5:
		return "quente"
	return "superaquecido"


## Aderência do carro pelos pneus (composto × desgaste × temperatura), em relação a um jogo de
## médios novos na janela: a do eixo pior (dianteiro: rodas 0 e 1; traseiro: 2 e 3), porque é ele
## que faz o carro sair de frente ou de traseira. Os bots ajustam o ritmo por ela.
static func car_grip(target: F1Car) -> float:
	var compound: int = target.config.tyre_compound if target.config else 1
	var wear := target.tire_wear
	var temp := target.tire_temp
	var loss := target.worn_grip_loss
	var front := 0.0
	var rear := 0.0
	for i in 4:
		var g := wear_grip(wear[i], loss) * temp_grip(temp[i], compound)
		if i < 2:
			front += g * 0.5
		else:
			rear += g * 0.5
	return minf(front, rear) * CarConfig.COMPOUND_GRIP[compound] * WEATHER.surface_grip(compound, target.track_wet)


# ---------------------------------------------------------------------------
# Passo de física (depois do passo do carro: lê o que os pneus fizeram neste passo)
# ---------------------------------------------------------------------------
func _physics_process(step: float) -> void:
	if car == null or car.puppet or car.freeze:
		return
	# Um passo do modelo a cada EVERY passos de física (com o tempo somado): a temperatura muda
	# devagar, e são muitos carros
	_acc += step
	_tick += 1
	if _tick % EVERY != 0:
		return
	var delta := _acc
	_acc = 0.0
	_scale_timer -= delta
	if _scale_timer <= 0.0:
		_scale_timer = 0.5
		_update_wear_rate()
	var compound: int = car.config.tyre_compound if car.config else 1
	var wear := car.tire_wear
	# Pneus novos (pit stop, conserto, troca de composto): o desgaste caiu ou o composto mudou
	var fresh := compound != _compound
	for i in 4:
		fresh = fresh or wear[i] < _prev_wear[i] - 0.02
	if fresh:
		reset_temps()
	var temp := car.tire_temp
	var grip := car.wheel_grip
	var speed := absf(car.forward_speed)
	var gain: float = HEAT_GAIN[compound]
	var mass: float = THERMAL_MASS[compound]
	var cooling := COOL_STILL + COOL_SPEED * speed
	# Chuva: a água esfria o pneu e o asfalto; pneu de chuva no seco esquenta e se gasta a mais
	var wet := clampf(car.track_wet, 0.0, 1.0)
	var ambient := lerpf(AMBIENT, WEATHER.WET_AMBIENT, wet)
	cooling *= lerpf(1.0, WEATHER.WET_COOLING, wet)
	var surface: float = WEATHER.surface_grip(compound, wet)
	var dry_abuse := (1.0 - wet) if WEATHER.is_wet_tyre(compound) else 0.0
	var wet_save := wet if WEATHER.is_wet_tyre(compound) else 0.0
	gain *= lerpf(1.0, WEATHER.DRY_HEAT, dry_abuse)
	var w: Vector2 = WINDOW[compound]
	var touched := false
	var states := car.tire_state
	var slips := car.tire_slip_deg
	var usages := car.tire_usage
	var loads := car.tire_load
	var damage_grip := car.wheel_damage_grip
	var nominal := car.nominal_load
	# Carro segurado (grid, pit stop): os pneus ficam como estão
	if car.hold:
		return
	for i in 4:
		var power := 0.0
		var state := states[i]
		if state != F1Car.TireState.AIR:
			var slide := speed * absf(sin(deg_to_rad(slips[i])))
			if state == F1Car.TireState.LOCK:
				slide += speed
			elif state == F1Car.TireState.SPIN:
				# Patinando: o pneu esfrega no chão mesmo com o carro quase parado
				slide += maxf(speed, 8.0)
			var usage := minf(usages[i], 1.0)
			power = (slide * SLIDE_POWER + usage * usage * speed * WORK_POWER) * loads[i] / nominal
		var heat := pow(power, HEAT_EXP)
		power_sum[i] += heat * delta
		var cool := cooling * (1.0 + OVER_COOL * maxf(temp[i] - w.y, 0.0))
		var net := heat * gain * HEAT - (temp[i] - ambient) * cool
		# Corrida curta: abaixo da janela o pneu esquenta na proporção em que se gasta
		if net > 0.0 and temp[i] < w.x and warmup_rate > 1.0:
			net *= lerpf(warmup_rate, 1.0, smoothstep(w.x - WARMUP_BLEND, w.x, temp[i]))
		# Volta de aquecimento: é para isso que ela serve. O reforço some dentro da janela e o
		# pneu não passa do topo dela (patinar contra o limite de velocidade não o superaquece)
		if car.formation:
			net = maxf(net, 0.0) * FORMATION_HEAT * (1.0 - smoothstep(w.x, w.y, temp[i]))
			if temp[i] < w.x:
				net += FORMATION_ROLL * minf(speed / 22.2, 1.0)
		var t := temp[i] + net / mass * delta
		temp[i] = clampf(t, minf(TEMP_MIN, ambient), TEMP_MAX)
		# Acima da janela o pneu se desmancha mais depressa (e o de chuva no asfalto seco, sempre)
		var d := wear[i] - _prev_wear[i]
		if d > 0.0:
			var extra := 0.0
			if temp[i] > w.y:
				extra += HOT_WEAR * clampf((temp[i] - w.y) / HOT_SPAN, 0.0, 1.0)
			extra += (WEATHER.DRY_WEAR - 1.0) * dry_abuse
			# (e na pista molhada o pneu de chuva dura mais: a água poupa a borracha)
			extra += (WEATHER.WET_TRACK_WEAR - 1.0) * wet_save
			if not is_zero_approx(extra):
				wear[i] = clampf(wear[i] + d * extra, _prev_wear[i], 1.0)
				touched = true
		_prev_wear[i] = wear[i]
		grip[i] = damage_grip[i] * temp_grip(temp[i], compound) * surface
	cooling_sum += cooling * delta
	stats_time += delta
	car.tire_temp = temp
	car.wheel_grip = grip
	if touched:
		car.tire_wear = wear


## Potência média do contato de cada pneu e resfriamento médio (1/s) desde o último stats_reset.
func mean_power() -> PackedFloat32Array:
	var out := PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
	for i in 4:
		out[i] = power_sum[i] / maxf(stats_time, 0.001)
	return out


func mean_cooling() -> float:
	return cooling_sum / maxf(stats_time, 0.001)


func stats_reset() -> void:
	power_sum.fill(0.0)
	cooling_sum = 0.0
	stats_time = 0.0


## tyre_wear_rate do carro e o ritmo do aquecimento abaixo da janela: pela duração da corrida (do RaceManager ao
## lado do carro; sem corrida vale 1, e F1Car.tyre_wear_scale posto à mão manda).
func _update_wear_rate() -> void:
	var scale := car.tyre_wear_scale
	if scale <= 0.0:
		scale = 1.0
		var rm := car.get_parent().get_node_or_null("RaceManager") if car.get_parent() else null
		if rm:
			scale = race_scale(int(rm.get("laps")))
	# (na volta de aquecimento o pneu não se gasta)
	car.tyre_wear_rate = 0.0 if car.formation else BASE_WEAR * scale
	warmup_rate = maxf(scale, 1.0)
	car.worn_grip_loss = WORN_GRIP_LOSS
