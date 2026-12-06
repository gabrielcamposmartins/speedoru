extends Node
## Volta de aquecimento (opção da corrida: RaceSettings.formation_lap; na sala online, "formation"):
## antes da largada os carros saem em fila, na ordem do grid, de bem antes da linha (DISTANCE
## metros antes das vagas), andam devagar até as suas vagas e param nelas. Serve para aquecer os
## pneus: nesse trecho o pneu esquenta (FORMATION_HEAT vezes mais depressa, no modelo de pneus) e
## NÃO se gasta. A volta sempre acaba na linha de largada: quando todos estão nas vagas começa a
## largada de sempre (a apresentação dos carros e o semáforo). Durante a volta o seletor de pneus
## fica aberto, como no grid.
##
## Regras, garantidas pelo jogo (não há penalidade: o carro simplesmente não consegue):
##   * limite de velocidade igual ao dos boxes (80 km/h): o limitador fica ligado;
##   * ninguém segura ninguém: durante a volta os carros se atravessam (sem colisão entre eles) e
##     um jogador lento não freia quem vem atrás — nem os bots nem os outros jogadores. Só os bots
##     guardam distância do bot da frente (MIN_GAP), e um jogador não passa um bot (os bots andam
##     sempre no mesmo ritmo e param nas vagas da frente);
##   * o corte é feito tirando a tração do motor (F1Car.damage_power, a mesma potência que o dano
##     do motor reduz) perto do limite, e só o que sobrar é freado à força. Frear à força com o
##     motor empurrando fazia as rodas patinarem o tempo todo (fumaça, marcas e pneu "piscando");
##   * cada um vai até a sua vaga: perto dela a velocidade máxima cai, e quem para dentro dela OU
##     chega à altura dela (mesmo andando, mesmo torto ou na outra coluna) é colocado na vaga,
##     alinhado de frente para a pista, e preso até a largada. Só quem não chegou até o fim
##     (END_WAIT segundos depois de todos os outros estarem nas vagas, ou TIMEOUT no total) é
##     levado para a vaga.
##
## Os bots vão "nos trilhos": seguem a pista na coluna da vaga deles, na velocidade de cruzeiro,
## respeitando o bot da frente, e freiam até parar na vaga (sem IA nem colisão entre eles); os
## pneus deles chegam ao começo da janela ideal, como se tivessem aquecido. Só os carros dos
## jogadores são dirigidos de verdade. O trilho é seguido pela VELOCIDADE do carro (apontada para
## um ponto à frente no trilho, com o giro acompanhando), não reposicionando o carro a cada passo:
## reposicionar um VehicleBody3D faz a suspensão regravar as rodas a partir da posição anterior —
## era a tremedeira dos pneus dos bots na volta de aquecimento.
##
## No online roda no servidor (RaceManager.net_go); o cliente só recebe o estado FORMATION, as
## vagas (evento "formation") e as posições.
##
## Sem class_name: o RaceManager carrega com preload.

signal finished

const TYRES := preload("res://scripts/car/tyre_model.gd")
## Limite de velocidade (m/s), o dos boxes, e a velocidade de cruzeiro dos bots.
const SPEED_LIMIT := 80.0 / 3.6
const CRUISE := 76.0 / 3.6
## Trilho dos bots: quanto à frente fica o ponto para onde o carro aponta (m), ganhos do giro e da
## correção ao longo do trilho.
const LOOK_AHEAD := 8.0
const YAW_GAIN := 4.0
const YAW_MAX := 2.2
const ALONG_GAIN := 2.0
## Jogadores: a tração some nesta faixa (m/s) antes do limite de velocidade do momento.
const POWER_BAND := 1.6
## Quanto antes das vagas a fila começa (m), limitado a esta fração da pista.
const DISTANCE := 650.0
const MAX_TRACK_FRACTION := 0.42
## Bots nos trilhos: aceleração e frenagem (m/s²).
const ACCEL := 3.2
const BRAKE := 4.5
## Distância mínima (m, ao longo da pista) para o carro que larga logo à frente, e a faixa em que
## a velocidade vai sendo igualada à dele.
const MIN_GAP := 6.5
const GAP_BLEND := 7.0
## Corte de velocidade dos jogadores (m/s²) e a frenagem com que o limite cai perto da vaga.
const GOVERNOR := 16.0
const SLOT_BRAKE := 7.0
## Vaga: raio (m) e velocidade (m/s) para valer como parado nela; quanto dá para passar dela (m).
const PARK_RADIUS := 2.4
const PARK_SPEED := 0.8
const OVERSHOOT := 2.0
## Espera pelos jogadores que ainda não chegaram depois que todos os outros estão nas vagas (s) e o
## tempo máximo da volta (s).
const END_WAIT := 20.0
const TIMEOUT := 110.0
## Os pneus dos bots chegam a tantos °C acima do começo da janela.
const BOT_WINDOW_MARGIN := 3.0

var manager: RaceManager
var elapsed := 0.0
## Distância real da fila até as vagas (m).
var distance := DISTANCE
## Carros na ordem do grid.
var order: Array[RaceEntry] = []
var _slot := {}
var _left := {}
var _speed := {}
var _parked := {}
## Potência do motor de cada carro de jogador antes da volta (o corte de tração mexe nela).
var _power := {}
var _bots_done_at := -1.0
var _running := false
## Pares de carros que a volta pôs para se atravessar (desfeitos no fim).
var _ghosted: Array = []


func setup(m: RaceManager) -> void:
	manager = m
	var path := m.track.path
	distance = minf(DISTANCE, path.length * MAX_TRACK_FRACTION)
	order.assign(m.entries)
	order.sort_custom(func(a: RaceEntry, b: RaceEntry) -> bool: return a.grid_slot < b.grid_slot)
	for e in order:
		var xf := m.track.get_grid_transform(e.grid_slot)
		var pr := path.project(xf.origin)
		var on_path := path.frame_at(pr.x, pr.y, 0.0)
		# [vaga, s, lateral, altura sobre a pista]
		_slot[e] = [xf, pr.x, pr.y, (xf.origin - on_path.origin).dot(on_path.basis.y)]
		_left[e] = distance
		_speed[e] = 0.0


## É um carro dirigido por um jogador (os outros vão nos trilhos)?
func driven(e: RaceEntry) -> bool:
	return e.is_player or e.is_human


## Metros que faltam para a vaga deste carro (negativo = passou dela).
func distance_left(e: RaceEntry) -> float:
	return float(_left.get(e, 0.0))


func parked(e: RaceEntry) -> bool:
	return _parked.has(e)


## Posição ao longo da pista em relação à vaga do pole (negativa antes dela), para comparar carros.
func _along(e: RaceEntry) -> float:
	var path := manager.track.path
	var first: Array = _slot[order[0]]
	var mine: Array = _slot[e]
	return wrapf(float(mine[1]) - float(first[1]), -path.length * 0.5, path.length * 0.5) - float(_left[e])


## Coloca a fila na pista e roda a volta; termina com todos parados nas vagas.
func run() -> void:
	var path := manager.track.path
	manager.state = RaceManager.State.FORMATION
	for e in order:
		var slot: Array = _slot[e]
		var xf := path.frame_at(float(slot[1]) - distance, float(slot[2]), float(slot[3]))
		e.car.global_transform = xf
		e.car.linear_velocity = Vector3.ZERO
		e.car.angular_velocity = Vector3.ZERO
		e.car.reset_physics_interpolation()
		e.car.formation = true
		# Ninguém fica preso: os bots rolam soltos (sem IA: ainda não foram liberados) e são levados
		# pela velocidade
		e.car.hold = false
		if driven(e):
			e.car.limiter_on = true
			_power[e] = e.car.damage_power
		_refresh_tyres(e.car)
	_ghost_all(true)
	manager.state_changed.emit(manager.state)
	_running = true
	await finished
	_running = false
	_ghost_all(false)
	for e in order:
		e.car.formation = false
		if driven(e):
			e.car.limiter_on = false
			e.car.damage_power = float(_power.get(e, 1.0))
		_refresh_tyres(e.car)


## Sem colisão entre os carros durante a volta (`on`), ou desfaz isso (só os pares que ela criou:
## os "fantasmas" da largada entre bots continuam como estavam).
func _ghost_all(on: bool) -> void:
	if not on:
		for pair in _ghosted:
			var a: RaceEntry = pair[0]
			var b: RaceEntry = pair[1]
			if is_instance_valid(a.car) and is_instance_valid(b.car):
				a.car.remove_collision_exception_with(b.car)
		_ghosted.clear()
		return
	for i in order.size():
		for j in range(i + 1, order.size()):
			var a := order[i]
			var b := order[j]
			if not a.car.get_collision_exceptions().has(b.car):
				a.car.add_collision_exception_with(b.car)
				_ghosted.append([a, b])


func _refresh_tyres(car: F1Car) -> void:
	var tyres := car.get_node_or_null("Tyres")
	if tyres:
		tyres.call("_update_wear_rate")


func _physics_process(delta: float) -> void:
	if not _running or get_tree().paused:
		return
	elapsed += delta
	var bots_done := true
	var all_done := true
	# O carro que segura cada um é só o bot mais próximo à frente no grid (jogador não segura
	# ninguém: os carros se atravessam)
	var rail_ahead: RaceEntry = null
	for k in order.size():
		var e := order[k]
		if not _parked.has(e):
			all_done = false
			if driven(e):
				_step_driven(e, rail_ahead, delta)
			else:
				bots_done = false
				_step_rail(e, rail_ahead, delta)
		if not driven(e):
			rail_ahead = e
	if bots_done and _bots_done_at < 0.0:
		_bots_done_at = elapsed
	if all_done or elapsed > TIMEOUT or (_bots_done_at >= 0.0 and elapsed - _bots_done_at > END_WAIT):
		for e in order:
			if not _parked.has(e):
				_park(e, true)
		finished.emit()


## Velocidade máxima (m/s) por causa do carro que larga logo à frente: livre com folga, igualada à
## dele chegando perto e menor que a dele dentro da distância mínima.
func _gap_cap(e: RaceEntry, ahead: RaceEntry) -> float:
	if ahead == null:
		return INF
	var gap := _along(ahead) - _along(e)
	var v: float = _speed.get(ahead, 0.0)
	if gap < MIN_GAP:
		return maxf(v - (MIN_GAP - gap) * 3.0, 0.0)
	if gap < MIN_GAP + GAP_BLEND:
		return v + (gap - MIN_GAP) * 1.6
	return INF


## Bot nos trilhos: anda pela pista na coluna da vaga e para nela.
func _step_rail(e: RaceEntry, ahead: RaceEntry, delta: float) -> void:
	var path := manager.track.path
	var slot: Array = _slot[e]
	var left: float = _left[e]
	var v: float = _speed[e]
	var cap := minf(minf(CRUISE, sqrt(2.0 * BRAKE * maxf(left, 0.0))), _gap_cap(e, ahead))
	v = move_toward(v, cap, (ACCEL if cap > v else BRAKE * 2.0) * delta)
	left -= v * delta
	_left[e] = left
	_speed[e] = v
	if left <= 0.05:
		_park(e, false)
		return
	# O carro segue o ponto do trilho pela velocidade: aponta para um ponto à frente, na coluna da
	# vaga, e o giro acompanha (as rodas rolam no chão de verdade)
	var s := float(slot[1]) - left
	var car := e.car
	var here := path.frame_at(s, float(slot[2]), float(slot[3]))
	var aim := path.frame_at(s + LOOK_AHEAD, float(slot[2]), float(slot[3])).origin
	var up := here.basis.y
	var to_aim := aim - car.global_position
	to_aim -= up * to_aim.dot(up)
	var dir := to_aim.normalized() if to_aim.length() > 0.5 else here.basis.z
	var behind := (here.origin - car.global_position).dot(here.basis.z)
	var speed := maxf(v + clampf(behind * ALONG_GAIN, -3.0, 3.0), 0.0)
	var velocity := car.linear_velocity
	car.linear_velocity = dir * speed + up * velocity.dot(up)
	var facing := car.global_basis.z
	facing -= up * facing.dot(up)
	var yaw := facing.normalized().signed_angle_to(dir, up) if facing.length() > 0.01 else 0.0
	var spin := car.angular_velocity
	car.angular_velocity = spin - up * spin.dot(up) + up * clampf(yaw * YAW_GAIN, -YAW_MAX, YAW_MAX)
	# Pneus: vão do cobertor ao começo da janela ideal ao longo da volta (postos direto: o bot não
	# faz zigue-zague, e o modelo sozinho os deixaria mornos)
	var compound: int = e.car.config.tyre_compound if e.car.config else 1
	var goal: float = maxf((TYRES.WINDOW[clampi(compound, 0, TYRES.WINDOW.size() - 1)] as Vector2).x + BOT_WINDOW_MARGIN, TYRES.BLANKET)
	var warm := lerpf(TYRES.BLANKET, goal, clampf(1.0 - left / maxf(distance, 1.0), 0.0, 1.0))
	var temps := e.car.tire_temp
	for i in temps.size():
		temps[i] = maxf(temps[i], warm)
	e.car.tire_temp = temps


## Carro de jogador: dirigido de verdade, com a velocidade cortada pelo limite, pelo carro da
## frente e pela vaga; parado nela, fica pronto.
func _step_driven(e: RaceEntry, ahead: RaceEntry, delta: float) -> void:
	var path := manager.track.path
	var car := e.car
	var slot: Array = _slot[e]
	car.limiter_on = true
	var s := path.project(car.global_position).x
	var left := wrapf(float(slot[1]) - s, -path.length * 0.5, path.length * 0.5)
	_left[e] = left
	var velocity := car.linear_velocity
	var speed := velocity.length()
	_speed[e] = speed
	var cap := minf(SPEED_LIMIT, _gap_cap(e, ahead))
	# Perto da vaga o limite cai: dá para chegar nela devagar, não para passar direto
	cap = minf(cap, sqrt(2.0 * SLOT_BRAKE * maxf(left + OVERSHOOT, 0.0)))
	# Primeiro some a tração do motor chegando ao limite (sem patinar); só o que passar é freado
	car.damage_power = float(_power.get(e, 1.0)) * clampf((cap - speed) / POWER_BAND, 0.0, 1.0)
	if speed > cap + 0.2 and velocity.dot(car.global_basis.z) > 0.0:
		var slower := maxf(cap, speed - GOVERNOR * delta)
		car.linear_velocity = velocity * (slower / speed)
		_speed[e] = slower
	# Chegou: parado dentro da vaga, ou já na altura dela (a volta acaba ali, na linha de largada)
	if elapsed > 2.0 and ((speed < PARK_SPEED and absf(left) < PARK_RADIUS) or left <= 0.0):
		_park(e, false)


## Alinha o carro na vaga e o prende até a largada (`forced`: não parou a tempo).
func _park(e: RaceEntry, forced: bool) -> void:
	var slot: Array = _slot[e]
	_parked[e] = true
	_left[e] = 0.0
	_speed[e] = 0.0
	if not driven(e):
		# (o bot chega com os pneus no começo da janela, mesmo que tenha sido colocado na vaga)
		var compound: int = e.car.config.tyre_compound if e.car.config else 1
		var goal: float = maxf((TYRES.WINDOW[clampi(compound, 0, TYRES.WINDOW.size() - 1)] as Vector2).x + BOT_WINDOW_MARGIN, TYRES.BLANKET)
		var temps := e.car.tire_temp
		for i in temps.size():
			temps[i] = maxf(temps[i], goal)
		e.car.tire_temp = temps
	e.car.global_transform = slot[0]
	e.car.linear_velocity = Vector3.ZERO
	e.car.angular_velocity = Vector3.ZERO
	e.car.reset_physics_interpolation()
	e.car.hold = true
	if driven(e):
		e.car.damage_power = float(_power.get(e, 1.0))
		manager.notify_entry(e, "NA VAGA", "Você foi colocado na sua vaga para a largada" if forced else "Pneus aquecidos · aguarde a largada", false)
