class_name RaceManager
extends RaceManagerCore
## Modo de jogo: corrida (N voltas, pit obrigatório, bots) ou treino livre.
##
## * Grid e largada: carros no grid, luzes de largada; bots largam com tempo de reação da
##   dificuldade; o jogador que se mexer antes de as luzes apagarem leva penalidade.
## * Voltas: conta as passagens pela linha, tempos de volta, volta mais rápida, intervalos
##   (por marcas de progresso a cada CHECKPOINT m), posições e chegada.
## * Boxes: detecta a pista dos boxes, velocidade máxima de 80 km/h, pit stop no box da equipe
##   (pneus novos com o composto escolhido com 1/2/3), equipe de mecânicos em volta do carro.
## * Penalidades (todas registradas em RaceEntry.penalties e mostradas no HUD):
##   limites de pista (3 avisos, depois +5 s), cortar a pista e ganhar vantagem (+5 s),
##   colisão causada (+5/+10 s), largada queimada (+10 s), excesso de velocidade nos boxes
##   (+5 s), pit stop obrigatório não cumprido (desclassificação).
## O HUD da corrida (RaceModeHud) lê tudo daqui.
##
## A cada passo de física, o código nativo (RaceManagerCore, native/src/manager.rs) atualiza cada
## carro (posição na pista, voltas, marcas de progresso, boxes, limites de pista, contramão), os
## carros-fantasma, as posições, a regra do DRS e as colisões punidas; daqui ficam as regras que só
## acontecem às vezes (_on_line_crossed, _penalize, _notify, pit stop do jogador), chamadas de lá.
##
## Rede (servidor autoritativo): no servidor dedicado (net = SERVER) a corrida roda inteira aqui,
## com os carros dos humanos comandados pelas entradas que chegam pela rede (RaceSession); no
## cliente (net = CLIENT) nada é simulado: os carros são marionetes (NetRaceClient) e o estado da
## prova (voltas, posições, penalidades, bandeiras) vem do servidor.

signal infraction(entry: RaceEntry, title: String, detail: String, is_penalty: bool)
signal race_finished
signal state_changed(state: int)
## Rede (servidor): grid montado (o RaceSession manda a lista de carros e espera os clientes).
signal net_grid_ready
## Rede (servidor): acontecimento para mandar aos clientes (luzes, peça arrancada…).
signal net_event(data: Dictionary)
## O primeiro recebeu a bandeirada (offline, no servidor e, pelo evento, nos clientes).
signal leader_flag(entry: RaceEntry)
## Online: os três primeiros chegaram; quem ainda corre pode sair e recebe os créditos da corrida
## (no servidor e, pelo estado, nos clientes).
signal may_leave
## O servidor pagou a corrida do jogador: {reward, extras: {missions, week, achievements, spin}}.
signal reward_received(data: Dictionary)
## Tela dividida: os carros, as entradas e os controles dos jogadores locais estão prontos.
signal local_ready
## Pneu escolhido no seletor (grid ou box): `accepted` falso = composto esgotado (HUD: animação e som).
signal tyre_choice(entry: RaceEntry, compound: int, accepted: bool)

enum Net { OFF, SERVER, CLIENT }

## (FORMATION: a volta de aquecimento antes do grid, scripts/race/formation_lap.gd)
enum State { MENU, PRACTICE, GRID, RACING, FINISHED, QUALIFYING, FORMATION }

const CHECKPOINT := 25.0
## Duração sorteada de cada pit stop (s): o tempo normal. A parada só passa disto quando falta
## alguma peça no carro (arrancada numa batida): aí soma PART_SWAP_TIME para recolocá-la (ou o
## tempo que o RaceControl manda, quando o carro foi levado ao box depois de uma batida).
const PIT_STOP_MIN := 2.0
const PIT_STOP_MAX := 4.0
const PART_SWAP_TIME := 5.0
## Seletor de pneus no controle: o analógico direito para o lado passa de um pneu a outro. Vale um
## toque quando passa de TYRE_STICK_PRESS e só vale outro depois de voltar abaixo de TYRE_STICK_RELEASE.
const TYRE_STICK_PRESS := 0.6
const TYRE_STICK_RELEASE := 0.3
const PIT_LIMIT := 80.0 / 3.6
const DRIVERS := [
	["Hikari Sato", "SAT"], ["Ren Kuroda", "KUR"], ["Mio Takahashi", "TAK"], ["Luna Rossi", "ROS"],
	["Theo Bianchi", "BIA"], ["Yuki Morita", "MOR"], ["Diego Alves", "ALV"], ["Emma Laurent", "LAU"],
	["Kai Müller", "MUL"], ["Aiko Fujimoto", "FUJ"], ["Nina Petrova", "PET"], ["Leo Costa", "COS"],
	["Hana Kimura", "KIM"], ["Max Weber", "WEB"], ["Rina Sasaki", "SAS"], ["Oscar Lind", "LIN"],
	["Yui Ogawa", "OGA"], ["Sora Ishikawa", "ISH"], ["Kenji Nakamura", "NAK"],
]

@export var car_scene: PackedScene = preload("res://scenes/car/f1_car.tscn")
const LocalInput := preload("res://scripts/race/local_input.gd")
const Behavior := preload("res://scripts/net/behavior.gd")
const Weather := preload("res://scripts/race/weather.gd")
const RainFx := preload("res://scripts/world/rain_fx.gd")
const TyreStock := preload("res://scripts/net/tyre_stock.gd")

var state := State.MENU
var track: RaceTrack
var player: F1Car
var entries: Array[RaceEntry] = []
var player_entry: RaceEntry
## Tela dividida (dois jogadores neste computador, RaceSettings.local_players; só offline, em
## corrida e dentro da cena que divide a tela): as entradas dos jogadores locais, na ordem. O
## primeiro continua sendo `player` / `player_entry` (garagem, prêmio e HUD principal).
var split := false
var local_entries: Array[RaceEntry] = []
var line: RacingLine
var race_time := 0.0
var laps := 10
## Clima da corrida (scripts/race/weather.gd); em rede o servidor decide e todos recebem o mesmo.
## * `rain_planned`: o sorteio deu chuva nesta corrida (em algum momento dela), feito ao carregar a
##   cena pelo clima escolhido;
## * `rain_plan`: [início, fim] da chuva em fração do percurso (vazio sem chuva e no cliente);
## * `rain`: está chovendo agora;
## * `rain_level` (0 a 1): quanto chove agora (céu, riscos de chuva e som);
## * `wet` (0 a 1): quanto a pista está molhada agora. É o que vale para a física de todos os
##   carros (F1Car.track_wet), o brilho do asfalto e o spray.
var rain := false
var rain_planned := false
var rain_plan: Array = []
var rain_level := 0.0
var wet := 0.0
var fastest_lap := 0.0
var fastest_entry: RaceEntry
var leader_finished := false
## Quantos precisam chegar para quem ainda corre poder sair sem perder os créditos (online).
const PODIUM_SIZE := 3
## Os três primeiros (ou todos, com menos carros) já chegaram.
var podium_done := false
## Composto escolhido para o próximo pit stop do jogador.
var pit_compound := CarConfig.TyreCompound.HARD
var player_pit_timer := 0.0
var hud: RaceModeHud

var _profiles := {}
var _grid_positions := {}
const PIT_CREW := preload("res://scripts/race/pit_crew.gd")
const FORMATION_LAP := preload("res://scripts/race/formation_lap.gd")
const TUTORIAL := preload("res://scripts/race/tutorial.gd")
var _crew_cars := {}
var _box_marker: MeshInstance3D
## Lado em que o analógico direito está agora (-1, 0, +1), para valer um toque por movimento.
var _tyre_stick := 0
var _loading_base := -1.0
## Linha ideal (setas no chão) do jogador.
var line_guide: RacingLineGuide
## A sala permite a guia de linha ideal? (opção do anfitrião na sala online; fora do online, sim).
## Desligada, a guia nem é criada: não aparece para nenhum jogador, e a tecla dela não faz nada.
var line_guide_allowed := true
## Bandeira amarela, safety car e regras sob amarela.
var control: RaceControl
## Pista no céu: quedas da plataforma (volta pelos boxes). Nulo nas outras pistas.
var fall_watch: FallWatch
## Créditos pagos ao jogador nesta corrida (-1 = ainda não pagou).
var player_reward := -1
## O que veio junto com o prêmio (servidor): missões e conquistas completas, prêmio da semana e se
## ganhou a roleta do vencedor.
var player_reward_extras := {}
## Servidor: quem liderava ao entrar na reta final da última volta (Nightmare) e início da reta.
var _final_leader: RaceEntry
var _final_straight := -1.0
## Servidor: culpa de colisão e batida forte recentes por vítima (Winged Death): [culpado, hora] e hora.
var _blame := {}
var _crash_at := {}

## Rede: OFF (solo), SERVER (servidor dedicado) ou CLIENT (espelho do servidor).
var net := Net.OFF
## Regra do DRS: 0 = livre, 1 = só a até DRS_GAP s do carro da frente.
var drs_rule := 0
## Classificatória em andamento (ou a última que rodou).
var quali: Qualifying
## Volta de aquecimento em andamento (offline e no servidor; null fora dela).
var formation: Node
## Tutorial (scripts/race/tutorial.gd) quando a sessão é o tutorial (RaceSettings.tutorial).
var tutorial: Node
## Pneus de cada carro no fim da volta de aquecimento, guardados para a corrida que recomeça
## (Reiniciar / Correr de novo; online, a votação de recomeçar): ela larga direto do grid com eles,
## sem repetir a volta. {chave da corrida: {track, rain, cars: {chave do carro: {c: composto, t:
## [temperaturas]}}}}; a chave da corrida é a sala no servidor e "local" fora dele.
static var formation_saved := {}
## Offline: a próxima corrida a carregar é um reinício (armado por restart(true)).
static var formation_restore := false
## Rede (cliente): race_time em que o tempo da classificatória acaba (0 = sem limite).
var quali_end := 0.0
## Rede (cliente): votação aberta ({kind, yes, needed, until, voters}; vazio = nenhuma) e o meu voto.
var vote_state := {}
var my_vote := false
## Rede (cliente): corrida pausada pelo servidor (votação) e quando retoma (race_time; < 0 = sem contagem).
var net_paused := false
var net_pause_max := 0.0
var net_resume_at := -1.0
var _pause_clock := 0.0
## Cliente: a sala está pausada (os menus do jogo, que não pausam em rede, não despausam a árvore).
static var net_hold := false

const VOTE_NAMES := {"restart": "RECOMEÇAR A CORRIDA", "pause": "PAUSAR A CORRIDA", "resume": "RETOMAR A CORRIDA"}
const DRS_GAP := 1.0
## Configuração da corrida em rede, definida antes de a cena entrar na árvore. Servidor:
## {laps, difficulty, bots, players: [{id, name, profile}]}; cliente: {me, roster, settings}.
var net_setup := {}
## Cliente: configuração da próxima corrida em rede (o Net guarda aqui antes de trocar de cena).
static var client_setup := {}
## Há uma corrida em rede aberta neste cliente (menus não pausam o jogo).
static var online_race := false
## Cliente: entrou na corrida só como observador (sem carro; o modo espectador fica ligado).
var observer := false
## Servidor: entries dos humanos por id de conta.
var humans := {}
## Todos os carros na ordem fixa (índice da rede), ao contrário de entries (ordenada por posição).
var roster: Array[RaceEntry] = []
var net_client: Node


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	var scene := get_parent()
	track = scene.get_node("Track") as RaceTrack
	player = scene.get_node("F1Car") as F1Car
	if not net_setup.is_empty():
		net = Net.SERVER
	elif not client_setup.is_empty():
		net = Net.CLIENT
		net_setup = client_setup
		client_setup = {}
	online_race = net == Net.CLIENT
	split = net == Net.OFF and RaceSettings.local_players > 1 and RaceSettings.mode == RaceSettings.Mode.RACE \
		and get_tree().get_first_node_in_group("split_screen") != null
	match net:
		Net.OFF:
			drs_rule = RaceSettings.drs_rule
			pit_collisions = RaceSettings.pit_collisions
		Net.SERVER:
			drs_rule = int(net_setup.get("drs", 0))
			pit_collisions = bool(net_setup.get("pit_collisions", false))
		Net.CLIENT:
			drs_rule = int((net_setup.get("settings", {}) as Dictionary).get("drs", 0))
			pit_collisions = bool((net_setup.get("settings", {}) as Dictionary).get("pit_collisions", false))
	# Clima (com o menu da própria pista aberto, só ao iniciar: o jogador ainda pode trocar)
	if net != Net.OFF or RaceSettings.skip_menu:
		_draw_weather()
	# O carro do jogador corre com o que está equipado na garagem (na rede, com o que o servidor manda)
	var profile := get_node_or_null("/root/Profile") as PlayerProfile
	if profile and player.config and net == Net.OFF:
		profile.apply_to_config(player.config)
		profile.apply_setup(player)
	# Horário e ambiente escolhidos antes da corrida
	var daylight := get_tree().get_first_node_in_group("daylight") as Daylight
	if daylight and net != Net.SERVER:
		daylight.time_of_day = RaceSettings.time_of_day as DaylightPresets.TimeOfDay
		daylight.biome = RaceSettings.biome as DaylightPresets.Biome
	if not track.is_built:
		await track.built
	if net == Net.SERVER:
		_build_net_grid.call_deferred()
		return
	hud = RaceModeHud.new()
	hud.name = "RaceHud"
	hud.manager = self
	scene.add_child.call_deferred(hud)
	# Vento do vácuo (pista visual) no carro seguido pela câmera
	var fx := SlipstreamFx.new()
	fx.name = "SlipstreamFx"
	fx.car = player
	scene.add_child.call_deferred(fx)
	if net == Net.CLIENT:
		_start_net_client.call_deferred()
		return
	if RaceSettings.skip_menu:
		RaceSettings.skip_menu = false
		_start.call_deferred()
	else:
		state = State.MENU
		get_tree().paused = true
		state_changed.emit.call_deferred(state)
		LoadingScreen.done()


func _exit_tree() -> void:
	if net == Net.CLIENT:
		online_race = false
		if net_hold:
			net_hold = false
			get_tree().paused = false


## Decide o clima desta corrida, uma vez: no jogo local sorteia pelo clima escolhido (o padrão tem
## 10% de chance de chuva; "Chuva" força; RaceSettings.force_rain fixa); em rede usa o que o
## servidor sorteou. Com chuva, faz o plano dela (Weather.timing: no padrão ela começa durante a
## corrida e pode parar antes do fim; com "Chuva" vai da largada ao fim) e deixa o efeito de chuva
## pronto (montado no carregamento, para não travar quando ela chega).
func _draw_weather() -> void:
	if _weather_done:
		return
	_weather_done = true
	var drawn := false
	var setting := int(Weather.Setting.AUTO)
	# Plano fixado (testes): RaceSettings.rain_plan no jogo local, SPEEDORU_RAIN_PLAN no servidor
	var fixed: Array = []
	match net:
		Net.OFF:
			fixed = RaceSettings.rain_plan
			drawn = RaceSettings.force_rain == 1 if RaceSettings.force_rain >= 0 else Weather.draw(RaceSettings.weather, "")
			# (chuva fixada por testes e capturas: da largada ao fim, salvo RaceSettings.rain_plan)
			setting = int(Weather.Setting.RAIN) if RaceSettings.force_rain == 1 else RaceSettings.weather
		Net.SERVER:
			drawn = bool(net_setup.get("rain", false))
			setting = int(net_setup.get("weather", 0))
			fixed = net_setup.get("rain_plan", []) if net_setup.get("rain_plan") is Array else []
		Net.CLIENT:
			var st := net_setup.get("settings", {}) as Dictionary
			drawn = bool(st.get("rain", false))
			setting = int(st.get("weather", 0))
	rain_planned = drawn and rain_allowed()
	rain_plan = []
	if rain_planned and net != Net.CLIENT:
		rain_plan = [float(fixed[0]), float(fixed[1])] if fixed.size() >= 2 else Weather.timing(setting)
	if net != Net.SERVER:
		RaceSettings.rain = rain_planned
	# Chove desde a largada: já começa com tudo molhado. No cliente o plano é do servidor: com o
	# clima "Chuva" ele já começa molhado; no padrão, seco até o estado da prova dizer outra coisa.
	var from_start := rain_planned and (setting == Weather.Setting.RAIN if net == Net.CLIENT else float(rain_plan[0]) <= 0.0)
	set_weather(from_start, 1.0 if from_start else 0.0, 1.0 if from_start else 0.0)


var _weather_done := false
var _rain_fx: Node


## Põe o clima de uma vez, sem transição: chuva forte com a pista toda molhada, ou tempo seco. O
## plano de chuva da corrida deixa de valer (usado pelos testes e capturas).
func set_rain(on: bool) -> void:
	rain_plan = []
	set_weather(on, 1.0 if on else 0.0, 1.0 if on else 0.0)


## O clima de agora: chove?, quanto chove (0 a 1) e quanto a pista está molhada (0 a 1).
func set_weather(raining: bool, level: float, wetness: float) -> void:
	rain = raining
	rain_level = clampf(level, 0.0, 1.0)
	wet = clampf(wetness, 0.0, 1.0)
	_apply_weather()


## Leva o clima de agora para tudo: física dos carros, céu, asfalto e efeito de chuva.
func _apply_weather() -> void:
	if player:
		player.track_wet = wet
	for e in roster:
		if e.car:
			e.car.track_wet = wet
	if net == Net.SERVER or not is_inside_tree():
		return
	var daylight := get_tree().get_first_node_in_group("daylight") as Daylight
	if daylight:
		daylight.rain_amount = rain_level
	Daylight.set_wet(wet)
	var needed := rain_planned or rain_level > 0.0 or wet > 0.0
	if not is_instance_valid(_rain_fx):
		_rain_fx = null
	if _rain_fx == null and needed and DisplayServer.get_name() != "headless":
		_rain_fx = RainFx.new()
		_rain_fx.name = "RainFx"
		get_parent().add_child.call_deferred(_rain_fx)
	elif _rain_fx and not needed:
		_rain_fx.queue_free()
		_rain_fx = null
	if _rain_fx:
		_rain_fx.set("level", rain_level)
		_rain_fx.set("wet", wet)


## Quanto da corrida já passou (0 a 1, pelo carro mais adiantado); no treino livre, pelo tempo.
## -1 fora da corrida (grid, classificatória, depois da bandeirada): o clima fica como está.
func _race_fraction() -> float:
	if state == State.PRACTICE:
		return minf(race_time / Weather.PRACTICE_SPAN, 1.0)
	if state != State.RACING or track == null or laps <= 0:
		return -1.0
	var lead := 0.0
	for e in entries:
		if not e.retired:
			lead = maxf(lead, e.progress)
	return clampf(lead / (laps * track.path.length), 0.0, 1.0)


## A cada passo de física. No jogo local e no servidor a chuva começa e para pelo plano; em todos
## (o cliente também, entre um estado e outro do servidor) a chuva engrossa ou afina e a pista
## molha ou seca aos poucos.
func _update_weather(delta: float) -> void:
	if net != Net.CLIENT and rain_plan.size() >= 2:
		var fraction := _race_fraction()
		if fraction >= 0.0 and Weather.raining_at(rain_plan, fraction) != rain:
			rain = not rain
			_weather_turned()
	var level := Weather.next_level(rain_level, rain, delta)
	var wetness := Weather.next_wet(wet, level, delta)
	if level != rain_level or wetness != wet:
		rain_level = level
		wet = wetness
		_apply_weather()
	elif net != Net.SERVER and not is_equal_approx(Daylight.current_wet, wet):
		# (o Daylight da cena ainda não estava pronto quando o clima foi posto)
		_apply_weather()


## A chuva começou ou parou: avisa os pilotos (em rede o aviso chega do servidor) e troca o pneu
## marcado para o próximo pit stop de cada um (o de chuva, ou o de seco; ele pode escolher outro).
## Os bots reveem a parada em _review_weather_pits.
func _weather_turned() -> void:
	for e in entries:
		if not e.is_player or e.finished or e.retired:
			continue
		if net != Net.CLIENT:
			if rain:
				_notify(e, "COMEÇOU A CHOVER", "A pista vai molhar: pneus de chuva no próximo pit stop", false)
			else:
				_notify(e, "A CHUVA PAROU", "A pista vai secar: pneus de seco no próximo pit stop", false)
		_set_pit_compound(e, _default_pit_compound(e))


## Cliente: o clima que veio no estado da prova. Entre um estado e outro o cliente anda sozinho
## (_update_weather); aqui só acerta o que estiver diferente.
func _net_weather(raining: bool, level: float, wetness: float) -> void:
	var turned := raining != rain
	rain = raining
	if absf(level - rain_level) > 0.04 or absf(wetness - wet) > 0.04 or ((level <= 0.0 or level >= 1.0) and level != rain_level) \
			or ((wetness <= 0.0 or wetness >= 1.0) and wetness != wet):
		rain_level = clampf(level, 0.0, 1.0)
		wet = clampf(wetness, 0.0, 1.0)
		_apply_weather()
	if turned:
		_weather_turned()


## Bots e a mudança do tempo. O plano de parada do bot (uma parada, na volta pit_lap) é do código
## nativo e só vale para a primeira parada. Quando o tempo vira quem manda o bot ao box é o
## RaceManager: marca o composto certo (pit_compound) e, na aproximação da entrada dos boxes, põe
## o bot no modo de entrada, como o código nativo faz na volta planejada. Com chuva vão buscar o
## pneu de chuva já (uma parte só na volta seguinte, para não irem todos juntos: de pneu de seco na
## pista molhada o bot anda devagar, mas anda). Sem chuva voltam ao de seco assim que a pista cai
## abaixo de BOT_DRY_LINE, todos na primeira passagem pela entrada: o pneu de chuva numa pista que
## seca esquenta e acaba em uma volta, e o de seco numa pista ainda úmida só perde um pouco.
## _weather_pits: RaceEntry → cruzamentos da linha a partir dos quais ele entra.
const BOT_DRY_LINE := 0.7
var _weather_pits := {}


func _review_weather_pits() -> void:
	if state != State.RACING or track == null:
		return
	# (a chuva parou e a pista ainda está molhada: quem está de pneu de chuva espera secar)
	var drying := not rain and wet >= BOT_DRY_LINE
	for e in entries:
		if e.bot == null or e.car == null or e.car.config == null or e.finished or e.retired:
			_weather_pits.erase(e)
			continue
		var compound: int = CarConfig.TyreCompound.WET if rain else _bot_dry_compound(e)
		# O pneu da parada que o bot ainda vai fazer acompanha o tempo
		if Weather.is_wet_tyre(int(e.bot.pit_compound)) != rain:
			e.bot.pit_compound = compound
		if Weather.is_wet_tyre(e.car.config.tyre_compound) == rain or drying:
			_weather_pits.erase(e)
		elif not _weather_pits.has(e):
			_weather_pits[e] = e.crossings + (0 if not rain or randf() < 0.65 else 1)


## Pneu de seco para um bot que para agora: pelo que falta de corrida.
func _bot_dry_compound(e: RaceEntry) -> int:
	var left := 1.0 - clampf(e.progress / (maxf(laps, 1.0) * track.path.length), 0.0, 1.0)
	if left < 0.35:
		return CarConfig.TyreCompound.SOFT
	return CarConfig.TyreCompound.MEDIUM if left < 0.65 else CarConfig.TyreCompound.HARD


## A cada passo de física: os bots marcados entram nos boxes na próxima passagem pela entrada.
func _send_weather_pits() -> void:
	if _weather_pits.is_empty() or state != State.RACING:
		return
	var length := track.path.length
	for e: RaceEntry in _weather_pits.keys():
		if e.bot == null or e.finished or e.retired:
			_weather_pits.erase(e)
			continue
		# Na última volta não adianta mais parar
		if laps - e.laps_completed() <= 1:
			_weather_pits.erase(e)
			continue
		if int(e.bot.mode) != BotDriver.Mode.RACE or e.crossings < int(_weather_pits[e]) or e.in_pit or (control and control.is_involved(e)):
			continue
		var to_entry := fposmod(track.layout.pit_entry_s - e.s, length)
		if to_entry > 30.0 and to_entry < 260.0:
			e.bot.mode = BotDriver.Mode.PIT_IN
			_weather_pits.erase(e)


## Esta pista pode ter chuva? As de fantasia que ficam debaixo d'água, acima das nuvens ou em cima
## delas não (as mesmas de Weather.NO_RAIN, vistas pela própria pista).
func rain_allowed() -> bool:
	var layout := track.layout if track else null
	return layout == null or not (layout.sky or layout.undersea or layout.clouds)


## Chamado pelo menu (ou direto ao recomeçar).
func _start() -> void:
	get_tree().paused = false
	laps = RaceSettings.laps
	# Horário, ambiente e clima escolhidos no menu da própria pista
	var daylight := get_tree().get_first_node_in_group("daylight") as Daylight
	if daylight:
		if int(daylight.time_of_day) != RaceSettings.time_of_day:
			daylight.time_of_day = RaceSettings.time_of_day as DaylightPresets.TimeOfDay
		if int(daylight.biome) != RaceSettings.biome:
			daylight.biome = RaceSettings.biome as DaylightPresets.Biome
	_draw_weather()
	if RaceSettings.mode == RaceSettings.Mode.RACE:
		# Montar o grid (linha ideal, 9 carros) leva um tempo: mostra a tela de carregamento
		# (ou continua a da cena, se ainda estiver aberta), com a árvore pausada até o fim
		if not LoadingScreen.is_loading():
			LoadingScreen.start("Preparando a corrida")
		get_tree().paused = LoadingScreen.is_loading()
		await _loading_step(0.0, "Linha ideal e estratégia")
	line = RacingLine.build(track, track.layout.raceline)
	if RaceSettings.mode == RaceSettings.Mode.PRACTICE:
		_start_practice()
		LoadingScreen.done()
	else:
		await _start_race()


const MAIN_MENU := "res://scenes/menu/main_menu.tscn"
## Nenhuma volta leva menos que isto (s): um cruzamento da linha tão cedo, dentro dos boxes, é o
## mesmo carro passando de novo pela linha ao sair da vaga (_on_line_crossed).
const MIN_LAP_TIME := 20.0


## Corrida de torneio (online)? {round, total} desta corrida; vazio fora de torneio.
func tournament_info() -> Dictionary:
	if net != Net.CLIENT:
		return {}
	var settings: Variant = net_setup.get("settings")
	var tour: Variant = (settings as Dictionary).get("tour") if settings is Dictionary else null
	return tour if tour is Dictionary else {}


## Há carros que ainda não terminaram a corrida (nem abandonaram)?
func others_racing() -> bool:
	if state != State.RACING and state != State.FINISHED:
		return false
	for e in entries:
		if e != player_entry and not e.finished and not e.retired and not e.disqualified:
			return true
	return false


## skip_menu = true: corre de novo com as mesmas opções; false: volta ao menu principal (garagem).
func restart(skip_menu: bool) -> void:
	if net == Net.CLIENT:
		# Rede: sai da corrida (se ainda está correndo, abandona) e volta para a sala
		var n := get_node_or_null("/root/Net")
		if n and state != State.FINISHED:
			n.send_to_server("race_cmd", {"cmd": "quit"})
		online_race = false
		skip_menu = false
		RaceSettings.return_to = "multiplayer"
	RaceSettings.skip_menu = skip_menu
	if not skip_menu:
		RaceSettings.tutorial = false
	# Reinício: se houve volta de aquecimento, a corrida nova larga do grid com os pneus dela
	RaceManager.formation_restore = skip_menu and net == Net.OFF
	get_tree().paused = false
	var path := get_tree().current_scene.scene_file_path if skip_menu else MAIN_MENU
	var loading := get_node_or_null("/root/Loading") as LoadingScreen
	if loading and not path.is_empty():
		loading.change_scene(path)
	elif skip_menu:
		get_tree().reload_current_scene()
	else:
		get_tree().change_scene_to_file(path)


## Avança a tela de carregamento (se aberta) até [param fraction] do que falta e espera um
## quadro ser desenhado, para o texto/porcentagem aparecerem antes do próximo passo pesado.
func _loading_step(fraction: float, text: String) -> void:
	if not LoadingScreen.is_loading():
		return
	var base := _loading_base if _loading_base >= 0.0 else LoadingScreen.instance.progress
	if _loading_base < 0.0:
		_loading_base = base
	LoadingScreen.report_progress(lerpf(base, 1.0, fraction), text)
	await RenderingServer.frame_post_draw


# ---------------------------------------------------------------------------
# Montagem
# ---------------------------------------------------------------------------
## Setas da linha ideal à frente do jogador (perfil de velocidade do bot difícil).
func _make_line_guide() -> void:
	if net == Net.CLIENT:
		var room_settings: Variant = net_setup.get("settings")
		line_guide_allowed = bool((room_settings as Dictionary).get("line_guide", true)) if room_settings is Dictionary else true
	if line_guide or line == null or not line_guide_allowed:
		return
	line_guide = RacingLineGuide.new()
	line_guide.name = "RacingLineGuide"
	get_parent().add_child(line_guide)
	line_guide.setup(player, line, _profile(BotDriver.Difficulty.HARD))
	var settings := get_node_or_null("/root/Settings") as GameSettings
	if settings:
		line_guide.mode = int(settings.get_value("gameplay", "racing_line"))
		settings.changed.connect(_on_settings_changed)


func _on_settings_changed(section: String, _key: String) -> void:
	if section == "gameplay" and line_guide:
		line_guide.mode = int((get_node("/root/Settings") as GameSettings).get_value("gameplay", "racing_line"))


func _start_practice() -> void:
	state = State.PRACTICE
	player_entry = _make_entry(player, true, 0, 0)
	_make_line_guide()
	_make_box_marker()
	player.global_transform = track.get_grid_transform(0)
	player.reset_physics_interpolation()
	player_entry.crossings = 0
	_init_position(player_entry)
	_local_stock()
	_grid_tyres()
	if track.start_lights:
		track.start_lights.run_sequence()
	state_changed.emit(state)
	_announce_rain()
	if RaceSettings.tutorial and net == Net.OFF and not split:
		_start_tutorial.call_deferred()


## Tutorial: o treino livre vira as etapas do tutorial, com o Gerald no rádio.
func _start_tutorial() -> void:
	# Sem chuva no tutorial (o clima sorteado do treino fica de fora)
	set_rain(false)
	tutorial = TUTORIAL.new()
	tutorial.name = "Tutorial"
	add_child(tutorial)
	tutorial.call("setup", self)


func _start_race() -> void:
	state = State.GRID
	# Corrida: horário/ambiente ficam como escolhidos (N/B só no treino)
	var daylight := get_tree().get_first_node_in_group("daylight") as Daylight
	if daylight:
		daylight.allow_cycle = false
	player.allow_quick_repair = false
	var opponents := RaceSettings.opponents
	if split:
		# Um box para cada carro: os dois jogadores ficam com o primeiro e o último
		opponents = mini(opponents, track.layout.garage_count - 2)
	var count := opponents + (2 if split else 1)
	var player_slot := 0
	match RaceSettings.grid:
		RaceSettings.Grid.MIDDLE:
			player_slot = count / 2
		RaceSettings.Grid.BACK:
			player_slot = count - 1
	# Tela dividida: o segundo jogador larga ao lado do primeiro
	var second_slot := -1
	if split:
		second_slot = player_slot + 1 if player_slot + 1 < count else player_slot - 1
	# Bots: mais rápidos na frente (dificuldade mista)
	var bot_levels: Array[int] = []
	for k in opponents:
		var level := RaceSettings.difficulty
		if level == 3:
			level = [BotDriver.Difficulty.HARD, BotDriver.Difficulty.MEDIUM, BotDriver.Difficulty.EASY][k * 3 / maxi(opponents, 1)]
		bot_levels.append(level)
	bot_levels.sort_custom(func(a: int, b: int) -> bool: return a > b)
	var names := DRIVERS.duplicate()
	names.shuffle()
	var bot_index := 0
	for slot in count:
		if slot == player_slot:
			player_entry = _make_entry(player, true, slot, 0)
			continue
		if slot == second_slot:
			_spawn_local_player(1, slot, opponents + 1)
			continue
		bot_index += 1
		await _loading_step(0.1 + 0.85 * bot_index / maxf(opponents, 1.0), "Carros no grid %d/%d" % [bot_index, opponents])
		var level: int = bot_levels[bot_index - 1]
		var car := _spawn_bot(bot_index, names[bot_index - 1], level)
		var entry := _make_entry(car, false, slot, bot_index)
		entry.name = names[bot_index - 1][0]
		entry.code = names[bot_index - 1][1]
		entry.difficulty = level
		var bot := BotDriver.new()
		bot.name = "Bot"
		car.add_child(bot)
		bot.setup(car, track, line, _profile(level), level, entry, self)
		_plan_bot_pit(bot, car)
		entry.bot = bot
	_make_box_marker()
	_make_line_guide()
	control = RaceControl.new()
	control.name = "RaceControl"
	add_child(control)
	control.setup(self)
	if split:
		_setup_local_players()
	# Largada: bots atravessam uns aos outros até a saída da 1ª chicane (evita engavetamentos);
	# o jogador colide com todos normalmente.
	for a in entries:
		for b in entries:
			if a.is_player or b.is_player or a.get_instance_id() >= b.get_instance_id():
				continue
			a.car.add_collision_exception_with(b.car)
			_add_ghost_pair(a, b)
	_local_stock()
	_grid_tyres()
	if RaceSettings.quali_laps > 0 and not split:
		if LoadingScreen.is_loading():
			await _loading_step(1.0, "Pronto")
			get_tree().paused = false
			LoadingScreen.done()
		await _run_qualifying(RaceSettings.quali_lap_count(RaceSettings.quali_laps), RaceSettings.quali_collisions,
			RaceSettings.quali_seconds(RaceSettings.quali_laps, RaceSettings.quali_time), RaceSettings.quali_strict)
	# Volta de aquecimento; num reinício ela não se repete: os pneus guardados voltam no grid
	var warm_restart := RaceSettings.formation_lap and RaceManager.formation_restore and _formation_saved_ok()
	RaceManager.formation_restore = false
	if RaceSettings.formation_lap and not warm_restart:
		if LoadingScreen.is_loading():
			await _loading_step(1.0, "Pronto")
			get_tree().paused = false
			LoadingScreen.done()
		await _run_formation()
	for entry in entries:
		entry.car.global_transform = track.get_grid_transform(entry.grid_slot)
		entry.car.linear_velocity = Vector3.ZERO
		entry.car.angular_velocity = Vector3.ZERO
		entry.car.reset_physics_interpolation()
		entry.car.hold = not entry.is_player
		_init_position(entry)
	if RaceSettings.quali_laps > 0 and not split:
		_grid_tyres()
	if warm_restart:
		_restore_formation_tyres()
	if LoadingScreen.is_loading():
		await _loading_step(1.0, "Pronto")
		get_tree().paused = false
		LoadingScreen.done()
	state_changed.emit(state)
	_announce_rain()
	# Apresentação dos carros e órbita no seu (o carro fica parado até ela acabar)
	if IntroDirector.enabled(get_tree()) and not split:
		player_entry.car.hold = true
		await _play_intro()
		player_entry.car.hold = false
		await get_tree().create_timer(1.0, false).timeout
	else:
		await get_tree().create_timer(2.5, false).timeout
	for entry in entries:
		_grid_positions[entry] = entry.car.global_position
	if track.start_lights:
		track.start_lights.lights_out.connect(_on_lights_out, CONNECT_ONE_SHOT)
		track.start_lights.run_sequence()
	else:
		_on_lights_out()


## Tela dividida: o carro de outro jogador deste computador (o primeiro é o `player` da cena), com
## pintura própria e os retrovisores/display (como o do jogador); os comandos vêm do LocalInput.
func _spawn_local_player(index: int, slot: int, garage: int) -> RaceEntry:
	var car := car_scene.instantiate() as F1Car
	car.name = "F1Car%d" % (index + 1)
	car.player_controlled = false
	CarSetup.human_steering(car)
	var cfg := CarConfig.new()
	cfg.primary_color = Color(0.08, 0.72, 0.95)
	cfg.secondary_color = Color(0.97, 0.97, 1.0)
	cfg.accent_color = Color(1.0, 0.82, 0.15)
	cfg.paint_scheme = 3 % CarConfig.PAINT_SCHEMES.size()
	cfg.helmet_color = Color(1.0, 0.25, 0.7)
	cfg.suit_color = Color(0.08, 0.72, 0.95)
	cfg.rim_color = Color(0.12, 0.12, 0.15)
	cfg.car_name = "Jogador %d" % (index + 1)
	cfg.tyre_compound = player.config.tyre_compound if player.config else CarConfig.TyreCompound.MEDIUM
	car.config = cfg
	car.allow_quick_repair = false
	get_parent().add_child(car)
	# O som 3D é ouvido da câmera do primeiro jogador: o motor deste toca sem atenuação nem lado,
	# um pouco mais baixo, para o dono ouvir o próprio carro mesmo longe do outro
	var audio := car.get_node_or_null("Audio") as CarAudio
	if audio:
		audio.engine_db -= 4.0
		audio.effects_db -= 4.0
		for node in audio.find_children("*", "AudioStreamPlayer3D", false, false):
			var sound := node as AudioStreamPlayer3D
			sound.attenuation_model = AudioStreamPlayer3D.ATTENUATION_DISABLED
			sound.panning_strength = 0.0
	var e := _make_entry(car, true, slot, garage)
	e.name = "Jogador %d" % (index + 1)
	e.code = "P%d" % (index + 1)
	return e


## Tela dividida: os jogadores locais na ordem (1, 2), cada um com o seu leitor de controles
## (LocalInput: os dois carros deixam de ler o mapa de ações) e o nome "Jogador N".
func _setup_local_players() -> void:
	local_entries.clear()
	local_entries.append(player_entry)
	for e in entries:
		if e.is_player and e != player_entry:
			local_entries.append(e)
	player_entry.name = "Jogador 1"
	player_entry.code = "P1"
	for k in local_entries.size():
		var e := local_entries[k]
		var input: Node = LocalInput.new()
		input.name = "LocalInput"
		e.car.add_child(input)
		var devices := RaceSettings.local_devices
		input.call("setup", e.car, devices[k] if k < devices.size() else k, e, self)
	local_ready.emit()


## Todos os jogadores deste computador já terminaram (ou abandonaram)? Solo: sempre (só há um, e
## quem pergunta é a chegada dele).
func _locals_done() -> bool:
	for e in local_entries:
		if not (e.finished or e.retired):
			return false
	return true


func _make_entry(car: F1Car, is_player: bool, slot: int, garage: int) -> RaceEntry:
	var e := RaceEntry.new()
	e.index = roster.size()
	roster.append(e)
	e.car = car
	e.is_player = is_player
	e.grid_slot = slot
	e.garage = garage
	car.track_wet = wet
	if is_player:
		e.name = "Você"
		# Conectado ao servidor: o título equipado da conta
		var net := get_node_or_null("/root/Net")
		if net and net.online:
			e.title = str((net.account as Dictionary).get("title", ""))
		var n := car.config.car_name if car.config else "VOC"
		e.code = n.substr(0, 3).to_upper() if n.length() >= 3 else "VOC"
		e.color = car.config.primary_color if car.config else Color.RED
	else:
		e.color = track.layout.team_colors[(garage / 2) % track.layout.team_colors.size()]
	e.compounds_used.append(car.config.tyre_compound if car.config else 1)
	# (o impulso volta para a escala do carro de 880 kg: as penalidades por batida do código
	# nativo, 2600 e 7000 N·s, continuam valendo as mesmas velocidades de aproximação)
	car.car_contact.connect(func(other: VehicleBody3D, impulse: float) -> void:
		_on_car_contact(other, impulse / F1Car.MASS_SCALE, e))
	# Longe da câmera o carro vira um modelo só (CarFarModel; nada sem janela)
	CarFarModel.attach(car)
	entries.append(e)
	return e


func _spawn_bot(index: int, driver: Array, level: int) -> F1Car:
	var car := car_scene.instantiate() as F1Car
	car.name = "Bot%d" % index
	car.player_controlled = false
	_strip_server_visuals(car)
	# Bots não precisam dos retrovisores/display (SubViewports caros)
	var onboard := car.get_node_or_null("Onboard")
	if onboard:
		car.remove_child(onboard)
		onboard.free()
	var cfg := CarConfig.new()
	var team: Color = track.layout.team_colors[(index / 2) % track.layout.team_colors.size()]
	cfg.primary_color = team
	cfg.secondary_color = Color.WHITE if team.get_luminance() < 0.7 else Color(0.12, 0.12, 0.16)
	cfg.accent_color = Color.from_hsv(fposmod(team.h + 0.45, 1.0), 0.7, 0.95)
	# Cada equipe com um esquema de pintura (os dois carros iguais)
	cfg.paint_scheme = (index / 2 * 5 + 2) % CarConfig.PAINT_SCHEMES.size()
	cfg.helmet_color = Color.from_hsv(randf(), 0.7, 0.95)
	cfg.suit_color = team
	# Pilotos e pilotas no grid (pelo número do carro: igual em todos os clientes)
	cfg.set_part("driver", "racer_girl" if index % 3 == 1 else "racer_guy")
	cfg.rim_color = Color(0.12, 0.12, 0.15)
	cfg.car_name = driver[0]
	cfg.tyre_compound = CarConfig.TyreCompound.MEDIUM if randf() < 0.7 else CarConfig.TyreCompound.SOFT
	if rain:
		cfg.tyre_compound = CarConfig.TyreCompound.WET
	car.config = cfg
	get_parent().add_child(car)
	var audio := car.get_node_or_null("Audio") as CarAudio
	if audio:
		audio.make_rival()
	return car


func _profile(level: int) -> PackedFloat32Array:
	if not _profiles.has(level):
		var preset: Array = BotDriver.PRESETS[level]
		var pace := track.layout.bot_pace
		_profiles[level] = line.speed_profile(preset[0] * pace, preset[1] * pace, preset[2])
	return _profiles[level]


## Parada dos bots pelos pneus: o desgaste é proporcional à corrida (F1Car.TYRES), então a parada
## é uma fração dela. Quem larga de macio para cedo (30–45% da corrida) e põe duro; quem larga de
## médio para perto da metade (45–65%) e põe duro ou, com pouca corrida pela frente, macio.
## pit_lap conta cruzamentos da linha (voltas completadas + 1); nunca nas duas últimas voltas.
func _plan_bot_pit(bot: BotDriver, car: F1Car) -> void:
	var soft := car.config != null and car.config.tyre_compound == CarConfig.TyreCompound.SOFT
	var frac := randf_range(0.3, 0.45) if soft else randf_range(0.45, 0.65)
	var done := clampi(roundi(laps * frac), 1, maxi(laps - 3, 1))
	bot.pit_lap = done + 1
	var left := 1.0 - float(done) / maxf(laps, 1.0)
	if soft or left > 0.5 or randf() < 0.6:
		bot.pit_compound = CarConfig.TyreCompound.HARD
	else:
		bot.pit_compound = CarConfig.TyreCompound.SOFT
	# Chuva: o pneu de chuva dura a corrida quase toda; a parada (obrigatória) é perto da metade
	if rain:
		bot.pit_lap = clampi(roundi(laps * randf_range(0.4, 0.6)), 1, maxi(laps - 3, 1)) + 1
		bot.pit_compound = CarConfig.TyreCompound.WET


## Ritmo dos bots pelos pneus: o perfil de velocidade de cada bot acompanha a aderência que os
## pneus dele têm agora (composto × desgaste × temperatura, F1Car.TYRES.car_grip), em degraus de
## TYRE_STEP, com os perfis guardados por (dificuldade, degrau). Pneu frio na largada e depois do
## safety car, ou gasto no fim do jogo de pneus: o bot freia mais cedo e contorna mais devagar,
## em vez de passar reto. Fora da corrida (classificação, depois da bandeirada) não mexe.
const TYRE_STEP := 0.025
const TYRE_CHECK := 1.0
var _tyre_profiles := {}
var _tyre_step_of := {}
var _tyre_timer := 0.0


func _update_bot_tyres(delta: float) -> void:
	_tyre_timer -= delta
	if _tyre_timer > 0.0 or not (state == State.RACING or state == State.GRID) or line == null:
		return
	_tyre_timer = TYRE_CHECK
	_review_weather_pits()
	for e in entries:
		if e.bot == null or e.car == null or e.finished or e.retired:
			continue
		# (a dificuldade é a do próprio bot: vale também para um bot posto no carro do jogador)
		var level := int(e.bot.difficulty)
		if not BotDriver.PRESETS.has(level):
			continue
		# (na pista molhada, ou de pneu de chuva numa pista que secou, com uma folga: Weather.BOT_PACE.
		# Sem ela, com a aderência baixa, eles erravam a freada da Parabolica)
		var odd := 1.0 if e.car.config and Weather.is_wet_tyre(e.car.config.tyre_compound) else wet
		var pace_grip: float = F1Car.TYRES.car_grip(e.car) * lerpf(1.0, Weather.BOT_PACE, odd)
		# (o piso é 0,4: de pneu de seco na chuva, ou de chuva gasto no seco, a aderência passa de 0,5
		# para baixo, e com o perfil preso em 0,5 o bot errava as freadas)
		var step := clampi(roundi(pace_grip / TYRE_STEP), roundi(0.4 / TYRE_STEP), roundi(1.1 / TYRE_STEP))
		if int(_tyre_step_of.get(e, roundi(1.0 / TYRE_STEP))) == step:
			continue
		_tyre_step_of[e] = step
		e.bot.profile = _tyre_profile(level, step)


func _tyre_profile(level: int, step: int) -> PackedFloat32Array:
	var grip := step * TYRE_STEP
	if is_equal_approx(grip, 1.0):
		return _profile(level)
	var key := Vector2i(level, step)
	if not _tyre_profiles.has(key):
		var preset: Array = BotDriver.PRESETS[level]
		var pace := track.layout.bot_pace
		_tyre_profiles[key] = line.speed_profile(preset[0] * pace * grip, preset[1] * pace * grip, preset[2])
	return _tyre_profiles[key]


func _init_position(entry: RaceEntry) -> void:
	var pr := track.path.project(entry.car.global_position)
	entry.s = pr.x
	entry.lateral = pr.y
	entry.crossings = 0 if pr.x > track.path.length * 0.5 else 1
	entry.progress = (entry.crossings - 1) * track.path.length + entry.s


## Plateia (CrowdAudio de todas as arquibancadas): "start" ou "finish".
func _crowd(kind: String) -> void:
	get_tree().call_group("crowd_audio", "on_race_event", kind)


func _on_lights_out() -> void:
	state = State.RACING
	race_time = 0.0
	_crowd("start")
	for entry in entries:
		entry.lap_start = 0.0
		if not entry.is_player:
			_release_bot.call_deferred(entry, entry.bot.reaction_time() + entry.grid_slot * 0.04)
		elif entry.car.global_position.distance_to(_grid_positions.get(entry, entry.car.global_position)) > 0.8:
			_penalize(entry, 10.0, "LARGADA QUEIMADA", "Se moveu antes de as luzes apagarem")
	_start_sets()
	state_changed.emit(state)


func _release_bot(entry: RaceEntry, delay: float) -> void:
	await get_tree().create_timer(delay, false).timeout
	entry.car.hold = false
	entry.bot.released = true


# ---------------------------------------------------------------------------
# A cada passo de física
# ---------------------------------------------------------------------------
func _physics_process(delta: float) -> void:
	if state == State.MENU or entries.is_empty():
		return
	_update_crews()
	if net == Net.CLIENT:
		_client_physics(delta)
		return
	var racing := state == State.RACING or state == State.FINISHED or state == State.PRACTICE or state == State.QUALIFYING
	if racing:
		race_time += delta
	# Posição na pista, voltas, boxes, limites de pista e contramão de cada carro (código nativo)
	_native_update_entries(delta, racing)
	if fall_watch == null and track and track.layout and track.layout.sky and track.is_built:
		fall_watch = FallWatch.new(self)
	if fall_watch and state != State.GRID:
		fall_watch.physics_update(delta)
	if state == State.GRID:
		_check_jump_start()
	if state == State.QUALIFYING:
		quali.physics_update(delta)
	else:
		_native_update_ghosts()
	_native_update_positions()
	_native_update_drs_rule()
	_update_give_backs()
	if net == Net.SERVER and state == State.RACING and not leader_finished and _final_leader == null:
		_track_final_straight()
	Slipstream.update_all(_cars(), delta)
	_update_weather(delta)
	_update_bot_tyres(delta)
	_send_weather_pits()
	if control:
		control.physics_update(delta)
	_restored.clear()


func _on_line_crossed(e: RaceEntry) -> void:
	if state == State.QUALIFYING:
		quali.on_cross(e)
		return
	if e.lap_restart:
		# Saindo do box depois da ida rápida: a mesma volta começa de novo aqui (não é completada)
		e.lap_restart = false
		e.lap_start = race_time
		e.lap_invalid = false
		return
	# Box em cima da linha de chegada: o carro cruza a linha entrando, é alinhado na vaga (um pouco
	# antes dela) e cruza de novo ao sair do pit stop. O segundo cruzamento não é uma volta (contava
	# uma volta a mais e uma "melhor volta" de poucos segundos).
	if e.in_pit and e.crossings >= 2 and race_time - e.lap_start < MIN_LAP_TIME:
		e.crossings -= 1
		return
	if e.crossings >= 2 and not e.finished:
		var lap := race_time - e.lap_start
		e.last_lap = lap
		e.lap_times.append(lap)
		if not e.lap_invalid:
			if e.best_lap <= 0.0 or lap < e.best_lap:
				e.best_lap = lap
			if fastest_lap <= 0.0 or lap < fastest_lap:
				fastest_lap = lap
				fastest_entry = e
	e.lap_invalid = false
	e.lap_start = race_time
	if state == State.PRACTICE:
		return
	if not e.finished and (e.laps_completed() >= laps or leader_finished):
		var first := not leader_finished
		e.finish_laps = e.laps_completed()
		e.finished = true
		e.finish_time = race_time
		leader_finished = true
		if first:
			_on_leader_flag(e)
		if e.pit_count < RaceSettings.mandatory_pits:
			e.disqualified = true
			e.dsq_reason = "Pit stop obrigatório não cumprido"
			_notify(e, "DESCLASSIFICADO", e.dsq_reason, true)
		if e.bot:
			e.bot.profile = _slow_profile(e.bot.profile)
		if e.is_player and net == Net.OFF:
			# (o prêmio é do perfil deste computador: o do primeiro jogador)
			if e == player_entry:
				_pay_player()
			_crowd("finish")
		if not podium_done and _finished_count() >= mini(PODIUM_SIZE, entries.size()):
			podium_done = true
			may_leave.emit()
		if (e.is_player and net == Net.OFF and _locals_done()) or _all_finished() or (net == Net.SERVER and _humans_done()):
			state = State.FINISHED
			state_changed.emit(state)
			race_finished.emit()


## Créditos da corrida (uma vez): por volta completada, pela dificuldade dos bots.
func _pay_player() -> void:
	var profile := get_node_or_null("/root/Profile") as PlayerProfile
	if net != Net.OFF or player_reward >= 0 or profile == null or player_entry == null or state == State.PRACTICE:
		return
	var e := player_entry
	if profile.mode == "remote":
		_report_solo_result(e)
		return
	# Offline não há créditos: eles são da conta no servidor (o resultado mostra como ganhar)
	player_reward = 0


## Conectado ao servidor: a economia é dele. Manda o resultado (ele confere e paga) e mostra o valor.
func _report_solo_result(e: RaceEntry) -> void:
	player_reward = 0
	var n := get_node_or_null("/root/Net")
	if n == null:
		return
	var res: Dictionary = await n.request("solo_result", {
		"laps": e.laps_completed(), "laps_total": laps, "difficulty": RaceSettings.difficulty,
		"race_time": e.finish_time if e.finished else race_time, "best_lap": e.best_lap, "finished": e.finished and not e.retired,
		"dsq": e.disqualified, "pos": final_classification().find(e) + 1, "total": entries.size(), "grid": e.grid_slot + 1,
		"penalty": e.penalty_seconds, "lap_times": Array(e.lap_times), "fastest": fastest_entry == e,
		"track": RaceSettings.track, "time_of_day": RaceSettings.time_of_day,
	})
	if res.get("ok", false):
		player_reward = int(res.get("reward", 0))
		player_reward_extras = res.get("extras", {}) if res.get("extras") is Dictionary else {}
		reward_received.emit(res)
	else:
		notify_entry(e, "SERVIDOR", str(res.get("error", "Resultado não registrado")), false)


## Servidor: todos os humanos terminaram, abandonaram ou saíram.
func _humans_done() -> bool:
	for id in humans:
		var e: RaceEntry = humans[id]
		if not e.finished and not e.retired:
			return false
	return true


func _slow_profile(profile: PackedFloat32Array) -> PackedFloat32Array:
	var out := profile.duplicate()
	for i in out.size():
		out[i] = minf(out[i] * 0.7, 45.0)
	return out


func _all_finished() -> bool:
	for e in entries:
		if not e.finished and not e.retired:
			return false
	return true


func drs_gap_ok(e: RaceEntry) -> bool:
	if e.position <= 1 or e.in_pit or e.retired or e.position - 2 >= entries.size():
		return false
	var ahead := entries[e.position - 2]
	if ahead.retired:
		return false
	var index := mini(e.checkpoint_times.size(), ahead.checkpoint_times.size()) - 1
	if index < 0:
		return false
	var gap := e.checkpoint_times[index] - ahead.checkpoint_times[index]
	return gap >= 0.0 and gap <= DRS_GAP


## Intervalo (texto) para o carro da frente.
func interval_text(e: RaceEntry) -> String:
	if net == Net.CLIENT:
		return e.net_interval
	if e.retired:
		return "DNF"
	if e.position <= 1:
		return "LÍDER" if state != State.FINISHED or not e.finished else "VENCEDOR"
	var ahead: RaceEntry = entries[e.position - 2]
	var length := track.path.length
	if e.finished and ahead.finished:
		var down := ahead.laps_completed() - e.laps_completed()
		if down >= 1:
			return _laps_down_text(down)
		return "+%.3f" % (e.finish_time - ahead.finish_time)
	if e.finished:
		# O da frente ainda corre com pelo menos as mesmas voltas: vai completar mais uma
		return _laps_down_text(maxi(ahead.laps_completed() + 1 - e.laps_completed(), 1))
	# Quem já terminou conta até a linha (depois da bandeirada o progresso segue a volta de desaceleração)
	var ahead_progress := ahead.laps_completed() * length if ahead.finished else ahead.progress
	var lap_diff := int(floor((ahead_progress - e.progress) / length))
	if lap_diff >= 1:
		return _laps_down_text(lap_diff)
	var index := mini(e.checkpoint_times.size() - 1, ahead.checkpoint_times.size() - 1)
	if index < 0:
		return "--"
	var gap := e.time_at_checkpoint(index) - ahead.time_at_checkpoint(index)
	return "+%.3f" % maxf(gap, 0.0)


static func _laps_down_text(n: int) -> String:
	return "+%d VOLTA%s" % [n, "S" if n > 1 else ""]


# ---------------------------------------------------------------------------
# Boxes
# ---------------------------------------------------------------------------
## Coluna de luz sobre o box do jogador (aparece na pista dos boxes).
## Vaga do jogador nos boxes: o retângulo pintado ganha uma borda luminosa discreta (linha no chão e
## um véu baixo de luz, pulsando), visível ao entrar nos boxes.
func _make_box_marker() -> void:
	const LENGTH := 6.7
	const WIDTH := 3.7
	const VEIL := 0.45
	const LINE := 0.14
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var corners := [Vector3(-WIDTH, 0, -LENGTH), Vector3(WIDTH, 0, -LENGTH), Vector3(WIDTH, 0, LENGTH), Vector3(-WIDTH, 0, LENGTH)]
	for k in 4:
		var a: Vector3 = corners[k] * 0.5
		var b: Vector3 = corners[(k + 1) % 4] * 0.5
		var inward := -(a + b).normalized() * Vector3(1, 0, 1)
		# Véu vertical
		for v in [[a, 0.0], [b, 0.0], [b + Vector3.UP * VEIL, 1.0], [a, 0.0], [b + Vector3.UP * VEIL, 1.0], [a + Vector3.UP * VEIL, 1.0]]:
			st.set_uv(Vector2(0.0, v[1]))
			st.add_vertex(v[0] + Vector3.UP * 0.03)
		# Linha no chão (por dentro da borda)
		var ai: Vector3 = a + inward.normalized() * LINE
		var bi: Vector3 = b + inward.normalized() * LINE
		for v in [a, b, bi, a, bi, ai]:
			st.set_uv(Vector2(0.0, 0.0))
			st.add_vertex(v + Vector3.UP * 0.03)
	var mesh := st.commit()
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/track/pit_box_glow.gdshader")
	mesh.surface_set_material(0, mat)
	_box_marker = MeshInstance3D.new()
	_box_marker.name = "PlayerBoxMarker"
	_box_marker.mesh = mesh
	_box_marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_box_marker.visible = false
	get_parent().add_child(_box_marker)
	var xf := track.get_pit_box_transform(player_entry.garage if player_entry else 0)
	_box_marker.global_transform = Transform3D(xf.basis, xf.origin - xf.basis.y * 0.05)


func _begin_player_pit(e: RaceEntry) -> void:
	begin_player_pit(e, 0.0)


## Pit stop do jogador. A parada dura o tempo normal (sorteado entre PIT_STOP_MIN e PIT_STOP_MAX)
## e só passa disso quando falta alguma peça no carro (CarDamage.missing_parts): aí soma o tempo
## de recolocá-la — [param repair_time], quando o carro foi levado ao box depois de uma batida
## (RaceControl), senão PART_SWAP_TIME. Peça só amassada é consertada dentro do tempo normal.
func begin_player_pit(e: RaceEntry, repair_time: float) -> void:
	e.in_pit_stop = true
	e.car.hold = true
	# O limitador fica como o jogador deixou (só ele desliga)
	var damage := e.car.get_node_or_null("Damage") as CarDamage
	var repair := repair_time > 0.0 or (damage != null and damage.get_overall() < 0.97)
	e.pit_timer = randf_range(PIT_STOP_MIN, PIT_STOP_MAX) + (maxf(repair_time, PART_SWAP_TIME) if _missing_parts(e) else 0.0)
	e.pit_stop_start = race_time
	player_pit_timer = e.pit_timer
	_show_crew(e, true)
	_notify(e, "PIT STOP", "Pneus %s%s" % [CarConfig.COMPOUND_NAMES[e.pit_compound], " + reparo" if repair else ""], false)


## Teletransporte para o box da equipe (voltar aos boxes, batida, queda da pista no céu).
## `at`: outro lugar na pista dos boxes (vaga livre ao lado, quando o box está ocupado).
func teleport_to_box(e: RaceEntry, at := Transform3D()) -> void:
	var car := e.car
	var box := track.get_pit_box_transform(e.garage) if at == Transform3D() else at
	car.global_transform = box
	car.linear_velocity = Vector3.ZERO
	car.angular_velocity = Vector3.ZERO
	car.reset_physics_interpolation()
	# Recomeça a volta em andamento. O box fica antes da linha: volta um cruzamento, e o próximo
	# (saindo do box) só marca o novo início da mesma volta. Se ficasse depois, recomeçaria já.
	var length := track.path.length
	var pr := track.path.project(car.global_position)
	e.s = pr.x
	e.lateral = pr.y
	if e.s > length * 0.5:
		e.crossings -= 1
		e.lap_restart = true
	e.progress = (e.crossings - 1) * length + e.s
	e.lap_start = race_time
	e.lap_invalid = false
	# Marcas de progresso (intervalos) da parte que vai ser refeita são apagadas
	var index := int(floor((e.progress + length) / CHECKPOINT))
	if index < e.checkpoint_times.size():
		e.checkpoint_times = e.checkpoint_times.slice(0, maxi(index + 1, 0))


func _end_player_pit(e: RaceEntry) -> void:
	e.pit_served = true
	var damage := e.car.get_node_or_null("Damage") as CarDamage
	if (damage != null and damage.get_overall() < 0.97) or (control and control.is_involved(e)):
		_repair(e)
	# (no torneio, o composto pode ter acabado entre a escolha e a parada: entra o melhor que resta)
	var fitted := TyreStock.pick(e.tyre_stock, e.pit_compound, rain)
	e.car.change_tyres(fitted)
	_spend_set(e, fitted)
	e.car.hold = false
	e.in_pit_stop = false
	e.pit_count += 1
	e.compounds_used.append(fitted)
	_pit_time_notice(e)
	_show_crew(e, false)
	if control:
		control.on_pit_done(e)


## O jogador pode voltar aos boxes agora? (No cliente a decisão final é do servidor.)
func can_return_to_pit() -> bool:
	var e := player_entry
	if e == null or e.retired or e.finished or e.in_pit_stop or (e.bot != null):
		return false
	if net == Net.CLIENT:
		return state in [State.RACING, State.QUALIFYING, State.PRACTICE] and not net_paused
	return control != null and control.can_return_to_pit(e)


## Confirmado no popup: teletransporte para o box (veja RaceControl.return_to_pit).
func return_to_pit() -> void:
	if not can_return_to_pit():
		return
	if net == Net.CLIENT:
		_net_cmd({"cmd": "go_to_pit"})
	else:
		control.return_to_pit(player_entry)


## Conserto no box. Na rede os clientes reconstroem o carro também (peças arrancadas voltam).
func _repair(e: RaceEntry) -> void:
	e.car.repair()
	net_event.emit({"event": "repair", "idx": e.index})


## Carro destruído: sai da corrida (DNF) e é tirado da pista depois de alguns segundos.
## Carros que já receberam a bandeirada (sem os que abandonaram).
func _finished_count() -> int:
	var n := 0
	for e in entries:
		if e.finished and not e.retired:
			n += 1
	return n


## Online: saiu da corrida depois que os três primeiros chegaram. Conta como chegada com as voltas
## que tinha (recebe os créditos da corrida, sem a metade do abandono) e o carro sai da pista.
func leave_after_podium(e: RaceEntry) -> void:
	if e.finished or e.retired:
		return
	e.finish_laps = e.laps_completed()
	e.finished = true
	e.finish_time = race_time
	# Como na bandeirada: sem o pit stop obrigatório não vale
	if e.pit_count < RaceSettings.mandatory_pits:
		e.disqualified = true
		e.dsq_reason = "Pit stop obrigatório não cumprido"
	_park(e)


## Desistir da corrida (botão da pausa): só depois que o primeiro recebeu a bandeirada, para quem
## ainda corre. Conta como chegada com as voltas completadas (como quem leva volta), sem precisar
## fechar a última volta; o carro sai da pista.
func can_give_up(e: RaceEntry) -> bool:
	return e != null and leader_finished and state == State.RACING and not e.finished and not e.retired \
		and not e.disqualified and not (net == Net.CLIENT and net_paused)


func give_up(e: RaceEntry) -> void:
	if not can_give_up(e):
		return
	if net == Net.CLIENT:
		_net_cmd({"cmd": "give_up"})
		return
	leave_after_podium(e)
	_notify(e, "DESISTIU DA CORRIDA", "Classificado com %d %s" % [e.finish_laps, "volta" if e.finish_laps == 1 else "voltas"], false)
	if e == player_entry and net == Net.OFF:
		_pay_player()
	if not podium_done and _finished_count() >= mini(PODIUM_SIZE, entries.size()):
		podium_done = true
		may_leave.emit()
	if (e.is_player and net == Net.OFF and _locals_done()) or _all_finished() or (net == Net.SERVER and _humans_done()):
		state = State.FINISHED
		state_changed.emit(state)
		race_finished.emit()


func retire(e: RaceEntry) -> void:
	if e.retired:
		return
	e.retired = true
	e.car.hold = true
	if e == player_entry and net == Net.OFF:
		_pay_player()
	# Tela dividida: o outro jogador já tinha terminado e este abandonou — a corrida acaba
	if split and state == State.RACING and e.is_player and _locals_done() and leader_finished:
		state = State.FINISHED
		state_changed.emit(state)
		race_finished.emit()
	_notify(e, "ABANDONO", "%s está fora da corrida" % e.name, false)
	await get_tree().create_timer(4.0, false).timeout
	_park(e)


## Tira o carro da pista: some, sem colisão nem física.
func _park(e: RaceEntry) -> void:
	if is_instance_valid(e.car):
		e.car.hold = true
		e.car.visible = false
		e.car.process_mode = Node.PROCESS_MODE_DISABLED
		e.car.collision_layer = 0
		e.car.collision_mask = 0
		e.car.freeze = true


## Falta alguma peça neste carro (arrancada numa batida)? É o que faz o pit stop demorar mais.
func _missing_parts(e: RaceEntry) -> bool:
	var damage := e.car.get_node_or_null("Damage") as CarDamage if is_instance_valid(e.car) else null
	return damage != null and damage.missing_parts() > 0


## Chamados pelo BotDriver.
func begin_pit_stop(e: RaceEntry) -> void:
	e.in_pit_stop = true
	e.pit_stop_start = race_time
	# Falta peça no carro do bot: a parada dele também soma o tempo de recolocá-la (a que vem de uma
	# batida, RaceControl.send_to_pit, já chega com esse tempo somado)
	if e.bot != null and _missing_parts(e):
		var planned := float(e.bot.get("_stop_timer"))
		if planned <= PIT_STOP_MAX + 0.01:
			e.bot.set("_stop_timer", planned + PART_SWAP_TIME)
	_show_crew(e, true)


## Tempo parado no box (da parada até a liberação), mostrado ao sair.
func _pit_time_notice(e: RaceEntry) -> void:
	e.last_pit_time = race_time - e.pit_stop_start
	_notify(e, "PIT STOP  %s s" % ("%.1f" % e.last_pit_time).replace(".", ","),
		"Tempo parado no box · pneus %s" % CarConfig.COMPOUND_NAMES[e.pit_compound if e.is_player else e.car.config.tyre_compound], false)


func end_pit_stop(e: RaceEntry) -> void:
	e.in_pit_stop = false
	var damage := e.car.get_node_or_null("Damage") as CarDamage
	if (damage != null and damage.get_overall() < 0.97) or (control and control.is_involved(e)):
		_repair(e)
	e.pit_count += 1
	e.compounds_used.append(e.car.config.tyre_compound)
	_pit_time_notice(e)
	_show_crew(e, false)
	if control:
		control.on_pit_done(e)


func _ahead(target_s: float, s: float) -> float:
	var length := track.path.length
	return fposmod(target_s - s + length * 0.5, length) - length * 0.5


## Equipe de pit stop (scripts/race/pit_crew.gd: 21 pessoas animadas, com o uniforme nas cores do
## carro) do box de cada carro. show: o carro parou (a equipe começa o trabalho); sem show: foi
## liberado (a equipe abre caminho e depois volta à posição).
func _show_crew(e: RaceEntry, show: bool) -> void:
	var crew: Node = _crew_cars.get(e)
	if not is_instance_valid(crew):
		if not show or not _crews_enabled() or track == null or not track.layout.has_pit:
			return
		crew = _spawn_crew(e, track.get_pit_box_transform(e.garage))
	if show:
		crew.call("start", _pit_duration(e))
	else:
		crew.call("release")


## Quanto vai durar a parada que começou (0 = não se sabe): a equipe acerta o ritmo por ela.
func _pit_duration(e: RaceEntry) -> float:
	if e.bot != null:
		var t := float(e.bot.get("_stop_timer"))
		if t > 0.5:
			return t
	return e.pit_timer if e.pit_timer > 0.5 else 0.0


## Sem janela (servidor, testes) não há equipe: é só visual.
func _crews_enabled() -> bool:
	return DisplayServer.get_name() != "headless"


func _spawn_crew(e: RaceEntry, at: Transform3D) -> Node:
	var crew := PIT_CREW.new() as Node3D
	crew.name = "PitCrew"
	get_parent().add_child(crew)
	crew.call("setup", e.car, at, _garage_side(at))
	_crew_cars[e] = crew
	return crew


## De que lado do box ficam as garagens (+1: lado +X do carro parado; -1: o outro). A placa, os
## reservas e a saída do macaco dianteiro vão para esse lado, longe da pista dos boxes.
func _garage_side(box: Transform3D) -> float:
	var pr := track.path.project(box.origin)
	var beyond := track.path.frame_at(pr.x, pr.y + signf(pr.y) * 4.0, 0.0).origin
	var side := (box.affine_inverse() * beyond).x
	return 1.0 if side >= 0.0 else -1.0


## As equipes já ficam prontas no box de cada carro desde o começo (uma é montada por passo de
## física, para não pesar num quadro só): ninguém aparece nem some durante a corrida.
func _update_crews() -> void:
	if not _crews_enabled() or track == null or not track.layout.has_pit:
		return
	for e in entries:
		if is_instance_valid(e.car) and not is_instance_valid(_crew_cars.get(e)):
			_spawn_crew(e, track.get_pit_box_transform(e.garage))
			return


# ---------------------------------------------------------------------------
# Penalidades
# ---------------------------------------------------------------------------
func _check_jump_start() -> void:
	for e in entries:
		if e.is_player and _grid_positions.has(e) and not e.penalties.has("LARGADA QUEIMADA"):
			if e.car.global_position.distance_to(_grid_positions[e]) > 0.8:
				_penalize(e, 10.0, "LARGADA QUEIMADA", "Se moveu antes de as luzes apagarem")


## O primeiro recebeu a bandeirada: avisa todos e confere o Nightmare (venceu passando o líder
## humano na reta final da última volta).
func _on_leader_flag(e: RaceEntry) -> void:
	if net == Net.SERVER:
		if _final_leader and _final_leader != e and _final_leader.is_human and e.is_human:
			e.nightmare = true
		net_event.emit({"event": "leader_finished", "idx": e.index})
	leader_flag.emit(e)


## Servidor: anota quem lidera quando ele entra na reta final da última volta.
func _track_final_straight() -> void:
	if _final_straight < 0.0:
		_final_straight = track.final_straight_s() if track else 0.0
	var leader: RaceEntry = null
	for e in entries:
		if not e.retired and (leader == null or e.progress > leader.progress):
			leader = e
	if leader and leader.laps_completed() == laps - 1 and leader.s >= _final_straight:
		_final_leader = leader


## Servidor: batida forte (peça arrancada) de [param victim]; com a culpa de uma colisão de outro
## jogador logo antes (ou logo depois), conta para quem causou.
func note_crash(victim: RaceEntry) -> void:
	if net != Net.SERVER:
		return
	_crash_at[victim] = race_time
	_match_crash(victim)


func _match_crash(victim: RaceEntry) -> void:
	if not _blame.has(victim) or not _crash_at.has(victim):
		return
	var culprit: RaceEntry = _blame[victim][0]
	if absf(float(_blame[victim][1]) - float(_crash_at[victim])) <= 2.0:
		if culprit.is_human and victim.is_human and culprit != victim:
			culprit.crashes_caused += 1
		_blame.erase(victim)
		_crash_at.erase(victim)


func _entry_by_code(code: String) -> RaceEntry:
	for e in entries:
		if e.code == code:
			return e
	return null


func _penalize(e: RaceEntry, seconds: float, title: String, detail: String) -> void:
	if net == Net.SERVER and title == "COLISÃO" and detail.begins_with("Causou um acidente com "):
		var victim := _entry_by_code(detail.trim_prefix("Causou um acidente com "))
		if victim:
			_blame[victim] = [e, race_time]
			_match_crash(victim)
		# Comportamento: colisão por culpa dele (vale também na classificatória)
		if victim and victim.is_human and victim != e:
			e.faults_humans += 1
		else:
			e.faults_bots += 1
	if state == State.QUALIFYING:
		# Na classificatória a penalidade só anula a volta
		quali.invalidate(e, title)
		return
	if state == State.PRACTICE:
		_notify(e, title, detail + " (treino: sem penalidade)", false)
		return
	e.penalty_seconds += seconds
	e.penalties.append(title)
	e.penalty_log.append([title, seconds, detail, e.laps_completed() + 1])
	_notify(e, "%s  +%ds" % [title, roundi(seconds)], detail, true)


func notify_entry(e: RaceEntry, title: String, detail: String, is_penalty: bool) -> void:
	_notify(e, title, detail, is_penalty)


func penalize_entry(e: RaceEntry, seconds: float, title: String, detail: String) -> void:
	_penalize(e, seconds, title, detail)


func _notify(e: RaceEntry, title: String, detail: String, is_penalty: bool) -> void:
	infraction.emit(e, title, detail, is_penalty)


# ---------------------------------------------------------------------------
# Resultado
# ---------------------------------------------------------------------------
## Classificação final: terminaram (por voltas e tempo + penalidades), não terminaram, desclassificados.
## Classificação final: desclassificados e abandonos no fim; os outros pelas voltas completadas (quem
## levou volta e já recebeu a bandeirada fica atrás de quem completou mais, mesmo que esse ainda não
## tenha cruzado a linha). Com as mesmas voltas: entre os que terminaram, o menor tempo total (com
## as penalidades); quem ainda corre está na volta seguinte (à frente de quem já terminou); entre os
## que correm, a distância percorrida.
func final_classification() -> Array[RaceEntry]:
	var out: Array[RaceEntry] = entries.duplicate()
	out.sort_custom(func(a: RaceEntry, b: RaceEntry) -> bool:
		if a.disqualified != b.disqualified:
			return b.disqualified
		if a.retired != b.retired:
			return b.retired
		if a.laps_completed() != b.laps_completed():
			return a.laps_completed() > b.laps_completed()
		if a.finished and b.finished:
			return a.total_time() < b.total_time()
		if a.finished != b.finished:
			return b.finished
		return a.progress > b.progress)
	return out


## Controle: com o seletor de pneus aberto (grid ou box), o analógico direito para a direita passa
## para o próximo pneu e para a esquerda volta ao anterior — um pneu por movimento (o analógico
## precisa voltar ao centro para valer de novo). O botão da câmera continua trocando a câmera.
## (Na tela dividida cada jogador faz isto pelo seu LocalInput, que lê o controle dele.)
func _input(event: InputEvent) -> void:
	if split or not (event is InputEventJoypadMotion) or (event as InputEventJoypadMotion).axis != JOY_AXIS_RIGHT_X:
		return
	var side := stick_side((event as InputEventJoypadMotion).axis_value, _tyre_stick)
	if side == _tyre_stick:
		return
	_tyre_stick = side
	if side != 0 and player_entry and tyre_select_mode(player_entry) != "" and not get_tree().paused:
		cycle_compound(player_entry, side)
		get_viewport().set_input_as_handled()


## Lado do analógico (-1 esquerda, 0 centro, +1 direita) com folga: passa a valer acima de
## TYRE_STICK_PRESS e só solta abaixo de TYRE_STICK_RELEASE (entre os dois fica como estava).
static func stick_side(value: float, before: int) -> int:
	if absf(value) > TYRE_STICK_PRESS:
		return 1 if value > 0.0 else -1
	if absf(value) < TYRE_STICK_RELEASE:
		return 0
	return before


func _unhandled_input(event: InputEvent) -> void:
	if net == Net.SERVER:
		return
	# Select/K: voltar aos boxes, sempre com confirmação (o HUD pergunta e chama return_to_pit)
	# (na tela dividida cada jogador volta aos boxes pelo seu LocalInput: a ação global é de um só)
	if event.is_action_pressed("go_to_pit") and can_return_to_pit() and hud and not split:
		hud.ask_return_to_pit()
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("toggle_racing_line"):
		var settings := get_node_or_null("/root/Settings") as GameSettings
		if settings:
			settings.set_value("gameplay", "racing_line", (int(settings.get_value("gameplay", "racing_line")) + 1) % 3)
			var names := ["Linha ideal desligada", "Linha ideal: frenagens e curvas", "Linha ideal completa"]
			if player_entry:
				_notify(player_entry, "LINHA IDEAL", names[int(settings.get_value("gameplay", "racing_line"))], false)
	var chosen := -1
	if event.is_action_pressed("pit_soft"):
		chosen = CarConfig.TyreCompound.SOFT
	elif event.is_action_pressed("pit_medium"):
		chosen = CarConfig.TyreCompound.MEDIUM
	elif event.is_action_pressed("pit_hard"):
		chosen = CarConfig.TyreCompound.HARD
	elif event.is_action_pressed("pit_wet"):
		chosen = CarConfig.TyreCompound.WET
	# Tela dividida: o segundo jogador escolhe o pneu nas teclas 8 / 9 / 0 / - (macio, médio, duro,
	# chuva); quem está no controle troca com o analógico direito para os lados (LocalInput)
	if split and local_entries.size() > 1 and event is InputEventKey and event.pressed and not event.echo:
		var k2 := [KEY_8, KEY_9, KEY_0, KEY_MINUS].find((event as InputEventKey).physical_keycode)
		if k2 >= 0:
			var c2: int = TyreStock.CHOICES[k2]
			if choose_compound(local_entries[1], c2) and tyre_select_mode(local_entries[1]) == "":
				_notify(local_entries[1], "PNEU DO PIT STOP", CarConfig.COMPOUND_NAMES[c2], false)
	if chosen >= 0 and player_entry:
		choose_compound(player_entry, chosen)


# ---------------------------------------------------------------------------
# Pneus: escolha na largada e no box, e o estoque do torneio (TyreStock)
# ---------------------------------------------------------------------------
## Jogo local: estoque de pneus dos jogadores (RaceSettings.tyre_stock; normalmente sem limite: o
## torneio é online. Os testes e as capturas usam para ver o seletor com compostos esgotados).
func _local_stock() -> void:
	for e in entries:
		if e.is_player:
			e.tyre_stock = TyreStock.clean(RaceSettings.tyre_stock)


## Seletor de pneus aberto para este piloto: "grid" (até as luzes apagarem: o pneu da largada),
## "pit" (nos boxes: o do pit stop) ou "" (fechado).
func tyre_select_mode(e: RaceEntry) -> String:
	if e == null or e.car == null or e.retired or e.finished or observer:
		return ""
	if state == State.GRID or state == State.FORMATION:
		return "grid"
	if e.in_pit and state != State.MENU:
		return "pit"
	return ""


## O composto marcado no seletor deste piloto.
func selected_compound(e: RaceEntry) -> int:
	if tyre_select_mode(e) == "grid":
		if e.start_compound >= 0:
			return e.start_compound
		return e.car.config.tyre_compound if e.car.config else CarConfig.TyreCompound.MEDIUM
	return e.pit_compound


## Escolhe um composto no seletor aberto (fora do grid e do box vale para o próximo pit stop).
## Devolve falso se o composto não pode ser usado (esgotado no torneio).
func choose_compound(e: RaceEntry, compound: int) -> bool:
	var ok := choose_start_compound(e, compound) if tyre_select_mode(e) == "grid" else choose_pit_compound(e, compound)
	tyre_choice.emit(e, compound, ok)
	return ok


## Passa para o próximo composto que o piloto pode usar (analógico direito do controle para a
## direita) ou, com `direction` negativo, para o anterior (para a esquerda).
func cycle_compound(e: RaceEntry, direction := 1) -> void:
	var choices: Array = TyreStock.CHOICES
	var at := choices.find(selected_compound(e))
	var dir := -1 if direction < 0 else 1
	for step in range(1, choices.size() + 1):
		var c: int = choices[posmod(at + step * dir, choices.size())]
		if TyreStock.can_use(e.tyre_stock, c):
			choose_compound(e, c)
			return


## Pneu da largada: vale até as luzes apagarem (em rede, quem troca o pneu do carro é o servidor).
func choose_start_compound(e: RaceEntry, compound: int) -> bool:
	if (state != State.GRID and state != State.FORMATION) or not TyreStock.can_use(e.tyre_stock, compound):
		return false
	e.start_compound = compound
	if net == Net.CLIENT:
		_net_cmd({"cmd": "start_compound", "value": compound})
	elif e.car.config == null or e.car.config.tyre_compound != compound:
		e.car.change_tyres(compound)
	return true


## Pneu do próximo pit stop.
func choose_pit_compound(e: RaceEntry, compound: int) -> bool:
	if not TyreStock.can_use(e.tyre_stock, compound):
		return false
	_set_pit_compound(e, compound)
	if net == Net.CLIENT:
		_net_cmd({"cmd": "pit_compound", "value": compound})
	return true


func _set_pit_compound(e: RaceEntry, compound: int) -> void:
	e.pit_compound = compound as CarConfig.TyreCompound
	if e == player_entry or (player_entry == null and e.car == player):
		pit_compound = e.pit_compound


## O pneu de pit stop com que o piloto começa (e o que fica marcado quando o tempo vira): o de
## chuva se está chovendo; sem chuva, o duro (ou o melhor que ele ainda tem no torneio).
func _default_pit_compound(e: RaceEntry) -> int:
	if rain:
		return CarConfig.TyreCompound.WET
	var wanted: int = CarConfig.TyreCompound.HARD if Weather.is_wet_tyre(e.pit_compound) else e.pit_compound
	return TyreStock.pick(e.tyre_stock, wanted, false)


## Pneus de todos os carros ao formar o grid (e antes da classificatória e do treino): jogo novo
## para todos. Os jogadores começam com o composto do carro deles; na chuva, com o de chuva; sem
## jogos daquele composto no torneio, com o melhor que resta. No grid cada um troca à vontade até
## as luzes apagarem (choose_start_compound).
func _grid_tyres() -> void:
	for e in entries:
		var compound: int = e.car.config.tyre_compound if e.car.config else CarConfig.TyreCompound.MEDIUM
		if e.is_player:
			if rain:
				compound = CarConfig.TyreCompound.WET
			elif Weather.is_wet_tyre(compound):
				compound = CarConfig.TyreCompound.MEDIUM
			compound = TyreStock.pick(e.tyre_stock, compound, rain)
			e.start_compound = -1
			_set_pit_compound(e, _default_pit_compound(e))
		e.car.change_tyres(compound)


## Chove: avisa cada jogador no grid (ou ao sair para o treino), antes de ele escolher o pneu.
func _announce_rain() -> void:
	if not rain and not rain_planned:
		return
	for e in entries:
		if not e.is_player:
			continue
		if rain:
			_notify(e, "CHUVA", "Pista molhada: o carro está com pneus de chuva", false)
		else:
			# (o sorteio deu chuva, mas ela só chega durante a corrida)
			_notify(e, "PREVISÃO DE CHUVA", "Pode chover durante a corrida", false)


## As luzes apagaram: o jogo de pneus que está em cada carro passa a valer. No torneio, gasta um
## jogo do estoque do piloto.
func _start_sets() -> void:
	for e in entries:
		var compound: int = e.car.config.tyre_compound if e.car.config else CarConfig.TyreCompound.MEDIUM
		e.compounds_used.clear()
		e.compounds_used.append(compound)
		e.start_compound = -1
		if e.is_player:
			_spend_set(e, compound)


## Um jogo de pneus novo entrou no carro (largada ou pit stop): desconta do estoque do torneio e
## avisa os clientes. Sem jogos de nenhum composto de seco, entra o jogo usado (já gasto).
func _spend_set(e: RaceEntry, compound: int) -> void:
	# (o pneu de chuva não tem limite: nada a descontar nem a avisar)
	if not TyreStock.limited(e.tyre_stock) or not TyreStock.is_dry(compound):
		return
	var wear := TyreStock.spend(e.tyre_stock, compound)
	if wear > 0.0:
		var worn := e.car.tire_wear
		worn.fill(wear)
		e.car.tire_wear = worn
		if e.car.tyres:
			e.car.tyres.reset_temps()
		_notify(e, "JOGO DE PNEUS USADO", "Seus pneus de seco acabaram: médios já com %d%% de desgaste" % roundi(wear * 100.0), false)
	if not TyreStock.can_use(e.tyre_stock, e.pit_compound):
		_set_pit_compound(e, TyreStock.pick(e.tyre_stock, e.pit_compound, rain))
	net_event.emit({"event": "tyres", "idx": e.index, "stock": e.tyre_stock.duplicate()})


## Servidor: os pneus que restam a cada jogador ({conta: estoque}), para o torneio guardar.
func net_tyres() -> Dictionary:
	var out := {}
	for id: String in humans:
		var e: RaceEntry = humans[id]
		if TyreStock.limited(e.tyre_stock):
			out[id] = e.tyre_stock.duplicate()
	return out


## Rede (cliente): vota numa votação ("restart", "pause", "resume"), ou retira o voto.
func vote(kind: String, yes: bool) -> void:
	if net != Net.CLIENT:
		return
	my_vote = yes
	_net_cmd({"cmd": "vote", "kind": kind, "yes": yes})


## Atalho de voto (sem abrir o menu): sim/retira na votação aberta; pausado e sem votação, abre a de
## retomar. Devolve se fez algo.
func vote_hotkey() -> bool:
	if net != Net.CLIENT or state == State.FINISHED:
		return false
	if not vote_state.is_empty() and vote_left() > 0.0:
		vote(str(vote_state["kind"]), not my_vote)
		return true
	if net_paused and net_resume_at < 0.0:
		vote("resume", true)
		return true
	return false


## Votação que o jogador pode responder agora: a aberta ou, com a corrida pausada e sem votação,
## a de retomar ("" = nenhuma).
func vote_pending() -> String:
	if net != Net.CLIENT or state == State.FINISHED:
		return ""
	if not vote_state.is_empty() and vote_left() > 0.0:
		return str(vote_state["kind"])
	if net_paused and net_resume_at < 0.0:
		return "resume"
	return ""


## Votação aberta: segundos que faltam (0 = nenhuma). Conta pelo relógio da pausa quando pausado.
func vote_left() -> float:
	return maxf(float(vote_state.get("until", 0.0)) - _vote_clock(), 0.0) if not vote_state.is_empty() else 0.0


func _vote_clock() -> float:
	return race_time + _pause_clock


## Rede (cliente): a sala pausou ou voltou. O cliente congela junto com o servidor (carros, motores,
## chuva, efeitos, semáforo, rádio e música): a árvore pausa; a rede, o HUD e os menus continuam.
func _apply_net_pause() -> void:
	net_hold = net_paused
	if not LoadingScreen.is_loading():
		get_tree().paused = net_paused


## Rede (cliente): o relógio da pausa (chamado pelo NetRaceClient, que roda com a árvore pausada).
func tick_pause(delta: float) -> void:
	if net_paused:
		_pause_clock += delta


## Pausa: segundos até retomar sozinha (ou a contagem final, se já começou).
func pause_left() -> float:
	if net_resume_at >= 0.0:
		return maxf(net_resume_at - _pause_clock, 0.0)
	return maxf(net_pause_max - _pause_clock, 0.0)


func _net_cmd(data: Dictionary) -> void:
	var n := get_node_or_null("/root/Net")
	if n:
		n.send_to_server("race_cmd", data)


static func format_time(t: float) -> String:
	if t <= 0.0:
		return "--:--.---"
	var m := int(t / 60.0)
	return "%d:%06.3f" % [m, t - m * 60.0]


## Apresentação dos carros (IntroDirector); termina quando ela acaba (ou é pulada).
func _play_intro() -> void:
	var intro := IntroDirector.new()
	intro.name = "Intro"
	add_child(intro)
	intro.play.call_deferred(self)
	await intro.finished


# ---------------------------------------------------------------------------
# Rede: servidor
# ---------------------------------------------------------------------------
## Monta o grid da corrida em rede: humanos na frente (por faixa de comportamento, as melhores
## primeiro, com sorteio dentro da faixa: Behavior.grid_order), bots completando até 10 (se a sala
## usa bots; num torneio, os mesmos bots em todas as pistas: net_setup["bot_roster"]). Os carros dos
## humanos usam o perfil da conta (visual e engenharia), que só o servidor conhece de verdade.
## Depois espera o RaceSession chamar net_go().
func _build_net_grid() -> void:
	var t0 := Time.get_ticks_usec()
	laps = int(net_setup.get("laps", 5))
	line = RacingLine.build(track, track.layout.raceline)
	var t_line := Time.get_ticks_usec()
	state = State.GRID
	player.allow_quick_repair = false
	var players: Array = Behavior.grid_order(net_setup.get("players", []))
	var count := players.size()
	if bool(net_setup.get("bots", true)):
		count = maxi(count, clampi(int(net_setup.get("cars", NetProtocol.MAX_ROOM_PLAYERS)), 2, NetProtocol.MAX_GRID))
	var difficulty := clampi(int(net_setup.get("difficulty", 1)), 0, 3)
	var bot_count := count - players.size()
	var bot_levels: Array[int] = []
	for k in bot_count:
		var level := difficulty
		if level == 3:
			level = [BotDriver.Difficulty.HARD, BotDriver.Difficulty.MEDIUM, BotDriver.Difficulty.EASY][k * 3 / maxi(bot_count, 1)]
		bot_levels.append(level)
	bot_levels.sort_custom(func(a: int, b: int) -> bool: return a > b)
	var names := DRIVERS.duplicate()
	names.shuffle()
	# Torneio: os bots da primeira pista continuam (nome, sigla e nível), na mesma ordem
	var kept: Array = net_setup.get("bot_roster", []) if net_setup.get("bot_roster") is Array else []
	for k in mini(kept.size(), bot_count):
		var b: Array = kept[k]
		names.erase(names.filter(func(n: Array) -> bool: return n[1] == str(b[1])).front())
		names.insert(k, [str(b[0]), str(b[1])])
		bot_levels[k] = clampi(int(b[2]), 0, 2)
	for slot in count:
		# Um carro por quadro (cada um já no seu lugar do grid): montar os 10 de uma vez prendia a
		# thread principal e congelava as corridas das outras salas
		if slot > 0:
			var prev: RaceEntry = roster[-1]
			prev.car.global_transform = track.get_grid_transform(prev.grid_slot)
			prev.car.linear_velocity = Vector3.ZERO
			await get_tree().process_frame
		if slot < players.size():
			var p: Dictionary = players[slot]
			var car := player if slot == 0 else _spawn_net_car("Human%d" % slot)
			car.player_controlled = false
			_apply_profile(car, p.get("profile", {}), true)
			var entry := _make_entry(car, true, slot, slot)
			entry.is_human = true
			entry.net_id = str(p["id"])
			entry.name = str(p.get("name", "Jogador"))
			entry.title = str(p.get("title", ""))
			entry.behavior = int(p.get("behavior", Behavior.START))
			entry.code = _code_of(entry.name)
			# Torneio: os jogos de pneus que restam a esta conta
			var stocks: Dictionary = net_setup.get("tyres", {}) if net_setup.get("tyres") is Dictionary else {}
			entry.tyre_stock = TyreStock.clean(stocks.get(entry.net_id))
			humans[entry.net_id] = entry
			continue
		var k := slot - players.size()
		var level: int = bot_levels[k]
		var car := _spawn_bot(slot, names[k], level)
		var entry := _make_entry(car, false, slot, slot)
		entry.name = names[k][0]
		entry.code = names[k][1]
		entry.difficulty = level
		var bot := BotDriver.new()
		bot.name = "Bot"
		car.add_child(bot)
		bot.setup(car, track, line, _profile(level), level, entry, self)
		_plan_bot_pit(bot, car)
		entry.bot = bot
	# Servidor não desenha nem toca nada: tira o que só serve para isso
	for e in entries:
		for n in ["Audio", "Onboard"]:
			var node := e.car.get_node_or_null(n)
			if node:
				node.queue_free()
	control = RaceControl.new()
	control.name = "RaceControl"
	add_child(control)
	control.setup(self)
	for e in entries:
		var damage := e.car.get_node_or_null("Damage") as CarDamage
		if damage:
			damage.part_detached.connect(func(piece: String) -> void:
				net_event.emit({"event": "detach", "idx": e.index, "piece": piece}))
			# Cada batida vai para todos: amassado no lugar certo e o dano no HUD de quem bateu
			damage.hit_applied.connect(func(local: Vector3, dir: Vector3, severity: float) -> void:
				var h := {}
				for piece in damage.health:
					h[piece] = snappedf(float(damage.health[piece]), 0.01)
				net_event.emit({"event": "hit", "idx": e.index, "l": [local.x, local.y, local.z],
					"d": [dir.x, dir.y, dir.z], "s": snappedf(severity, 0.001), "h": h}))
	for a in entries:
		for b in entries:
			if a.is_player or b.is_player or a.get_instance_id() >= b.get_instance_id():
				continue
			a.car.add_collision_exception_with(b.car)
			_add_ghost_pair(a, b)
	for entry in entries:
		entry.car.global_transform = track.get_grid_transform(entry.grid_slot)
		entry.car.linear_velocity = Vector3.ZERO
		entry.car.angular_velocity = Vector3.ZERO
		entry.car.reset_physics_interpolation()
		entry.car.hold = not entry.is_player
		_init_position(entry)
	_grid_tyres()
	print("Servidor: grid de %d carros montado em %d ms (linha ideal %d ms)" % [entries.size(),
		(Time.get_ticks_usec() - t0) / 1000, (t_line - t0) / 1000])
	net_grid_ready.emit()


## Largada da corrida em rede (todos carregaram ou o tempo de espera acabou).
func net_go() -> void:
	var q_laps := int(net_setup.get("quali_laps", 0))
	if q_laps > 0:
		var q_time := RaceSettings.quali_seconds(q_laps, int(net_setup.get("quali_time", 0)))
		if q_time <= 0.0:
			# "Automático": pelo tamanho da pista (o cliente recebe o mesmo relógio)
			q_time = Qualifying.auto_limit(track.path.length, RaceSettings.quali_lap_count(q_laps))
		net_event.emit({"event": "quali", "end": q_time})
		await _run_qualifying(RaceSettings.quali_lap_count(q_laps), bool(net_setup.get("quali_collisions", true)),
			q_time, bool(net_setup.get("quali_strict", true)))
		_apply_behavior_drops()
		for entry in entries:
			entry.car.global_transform = track.get_grid_transform(entry.grid_slot)
			entry.car.linear_velocity = Vector3.ZERO
			entry.car.angular_velocity = Vector3.ZERO
			entry.car.reset_physics_interpolation()
			entry.car.hold = not entry.is_player
			_init_position(entry)
		_grid_tyres()
	if bool(net_setup.get("formation", false)) and bool(net_setup.get("formation_restore", false)) and _formation_saved_ok():
		# Corrida recomeçada por votação: sem repetir a volta, com os pneus que ela deixou
		_restore_formation_tyres()
	elif bool(net_setup.get("formation", false)):
		net_event.emit({"event": "formation", "slots": roster.map(func(e: RaceEntry) -> int: return e.grid_slot)})
		await _run_formation()
		for entry in entries:
			entry.car.global_transform = track.get_grid_transform(entry.grid_slot)
			entry.car.linear_velocity = Vector3.ZERO
			entry.car.angular_velocity = Vector3.ZERO
			entry.car.reset_physics_interpolation()
			entry.car.hold = not entry.is_player
			_init_position(entry)
	state_changed.emit(state)
	_announce_rain()
	net_event.emit({"event": "grid"})
	# Tempo da apresentação dos clientes (todos largam juntos); os humanos ficam parados
	for id in humans:
		humans[id].car.hold = true
	await get_tree().create_timer(IntroDirector.length(roster.size()) + 1.0, false).timeout
	for id in humans:
		humans[id].car.hold = false
	for entry in entries:
		_grid_positions[entry] = entry.car.global_position
	var hold_time := randf_range(0.2, 3.0)
	net_event.emit({"event": "lights", "hold": hold_time})
	if track.start_lights:
		track.start_lights.lights_out.connect(_on_lights_out, CONNECT_ONE_SHOT)
		track.start_lights.run_sequence(hold_time)
	else:
		_on_lights_out()


## Servidor, depois da classificatória: jogadores com comportamento baixo perdem posições no grid
## (Behavior.grid_drop) e são avisados.
func _apply_behavior_drops() -> void:
	var order: Array = entries.duplicate()
	order.sort_custom(func(a: RaceEntry, b: RaceEntry) -> bool: return a.grid_slot < b.grid_slot)
	var drops := order.map(func(e: RaceEntry) -> int: return Behavior.grid_drop(e.behavior) if e.is_human else 0)
	if not drops.any(func(d: int) -> bool: return d > 0):
		return
	var after := Behavior.apply_drops(order, drops)
	for k in after.size():
		var e: RaceEntry = after[k]
		var lost: int = k - e.grid_slot
		e.grid_slot = k
		if e.is_human and Behavior.grid_drop(e.behavior) > 0 and lost > 0:
			_notify(e, "COMPORTAMENTO: −%d NO GRID" % lost, "Pontuação %d (%s): você larga em P%d" % [
				e.behavior, Behavior.band_name(e.behavior), k + 1], true)


## Servidor: os bots desta corrida ([nome, sigla, nível]), para o torneio repetir nas próximas.
func net_bots() -> Array:
	var out := []
	for e in roster:
		if not e.is_human:
			out.append([e.name, e.code, e.difficulty])
	return out


## Lista de carros para os clientes montarem a mesma corrida.
func net_roster() -> Array:
	var out := []
	for e in roster:
		var cfg := e.car.config
		var d := {"idx": e.index, "id": e.net_id, "name": e.name, "code": e.code, "slot": e.grid_slot, "garage": e.garage,
			"color": e.color.to_html(), "difficulty": e.difficulty}
		if e.is_human:
			d["profile"] = _profile_for(e)
			d["title"] = e.title
		elif cfg:
			d["colors"] = [cfg.primary_color.to_html(), cfg.secondary_color.to_html(), cfg.accent_color.to_html(),
				cfg.helmet_color.to_html(), cfg.suit_color.to_html(), cfg.rim_color.to_html()]
			d["compound"] = cfg.tyre_compound
		out.append(d)
	return out


func _profile_for(e: RaceEntry) -> Dictionary:
	for p in net_setup.get("players", []):
		if str(p["id"]) == e.net_id:
			return p.get("profile", {})
	return {}


static func _code_of(text: String) -> String:
	var letters := ""
	for ch in text.to_upper():
		if ch >= "A" and ch <= "Z":
			letters += ch
	return (letters + "XXX").substr(0, 3)


## Carro extra (outro humano na rede): sem retrovisores; no cliente, sem som de motor alto.
## Servidor: o carro nasce sem o que só serve para desenhar ou tocar (som, efeitos, piloto
## animado, retrovisores), antes de entrar na árvore (o _ready deles custa tempo na largada).
func _strip_server_visuals(car: F1Car) -> void:
	if net != Net.SERVER:
		return
	for n in ["Audio", "Effects", "DriverRig", "Onboard"]:
		var node := car.get_node_or_null(n)
		if node:
			car.remove_child(node)
			node.free()


func _spawn_net_car(node_name: String) -> F1Car:
	var car := car_scene.instantiate() as F1Car
	car.name = node_name
	car.player_controlled = false
	_strip_server_visuals(car)
	var onboard := car.get_node_or_null("Onboard")
	if onboard:
		car.remove_child(onboard)
		onboard.free()
	car.config = CarConfig.new()
	get_parent().add_child(car)
	var audio := car.get_node_or_null("Audio") as CarAudio
	if audio:
		audio.make_rival()
	return car


## Visual (e, no servidor, a engenharia) de um carro a partir do perfil da conta.
func _apply_profile(car: F1Car, profile_dict: Dictionary, with_setup: bool) -> void:
	if car.config == null:
		car.config = CarConfig.new()
	var p := PlayerProfile.new()
	p.mode = "server"
	p.from_dict(profile_dict)
	p.apply_to_config(car.config)
	if with_setup:
		p.apply_setup(car)
	car.config.changed.emit()
	p.free()


## Estado da prova para os clientes (5 vezes por segundo).
func net_state() -> Dictionary:
	var list := []
	for e in roster:
		list.append([e.position, e.crossings, e.progress, e.last_lap, e.best_lap, e.finished, e.finish_time,
			e.penalty_seconds, e.penalty_log.map(func(x: Array) -> String: return "%s|%s|%s|%d" % [x[0], x[1], x[2], x[3]]), e.retired, e.disqualified, e.pit_count, e.in_pit, e.in_pit_stop,
			interval_text(e), e.lap_start, e.track_limit_warnings, e.pit_timer, e.lap_invalid, e.lap_restart, e.car.drs_allowed,
			e.finish_laps])
	var inv := {}
	if control:
		for e: RaceEntry in control.involved:
			inv[e.index] = [control.involved[e]["time_left"], control.involved[e]["in_box"]]
	return {
		"state": state, "race_time": race_time, "laps": laps, "entries": list,
		"fastest": fastest_entry.index if fastest_entry else -1, "fastest_lap": fastest_lap, "leader_finished": leader_finished, "podium_done": podium_done,
		"yellow": control.yellow if control else false, "involved": inv,
		"sc": [control.safety_car.progress, control.safety_car.speed, control.yellow_min_left()] if control and control.safety_car else [],
		# Contagem até o safety car entrar (s; 0 = sem contagem)
		"sc_in": snappedf(control.sc_countdown, 0.01) if control else 0.0,
		# Clima de agora: chove?, quanto chove e quanto a pista está molhada
		"wx": [1 if rain else 0, snappedf(rain_level, 0.01), snappedf(wet, 0.01)],
	}


# ---------------------------------------------------------------------------
# Rede: cliente
# ---------------------------------------------------------------------------
## Monta a mesma corrida que o servidor: todos os carros são marionetes (sem física própria).
func _start_net_client() -> void:
	get_tree().paused = false
	var settings: Dictionary = net_setup.get("settings", {})
	laps = int(settings.get("laps", 5))
	if not LoadingScreen.is_loading():
		LoadingScreen.start("Preparando a corrida")
	await _loading_step(0.0, "Linha ideal")
	line = RacingLine.build(track, track.layout.raceline)
	state = State.GRID
	player.allow_quick_repair = false
	var daylight := get_tree().get_first_node_in_group("daylight") as Daylight
	if daylight:
		daylight.allow_cycle = false
	var me := str(net_setup.get("me", ""))
	observer = bool(net_setup.get("spectator", false)) or me == ""
	var list: Array = net_setup.get("roster", [])
	var own_used := false
	for k in list.size():
		var d: Dictionary = list[k]
		await _loading_step(0.1 + 0.85 * (k + 1) / maxf(list.size(), 1.0), "Carros no grid %d/%d" % [k + 1, list.size()])
		var mine := str(d.get("id", "")) == me and me != "" and not own_used
		var car: F1Car
		if mine:
			car = player
			own_used = true
		else:
			car = _spawn_net_car("Car%d" % int(d["idx"]))
		if d.has("profile"):
			# O próprio carro roda a física aqui (predição): com a engenharia da conta, como no servidor
			_apply_profile(car, d["profile"], mine)
		elif d.has("colors"):
			var c: Array = d["colors"]
			var cfg := car.config
			cfg.primary_color = Color.html(c[0])
			cfg.secondary_color = Color.html(c[1])
			cfg.accent_color = Color.html(c[2])
			cfg.helmet_color = Color.html(c[3])
			cfg.suit_color = Color.html(c[4])
			cfg.rim_color = Color.html(c[5])
			cfg.car_name = str(d["name"])
			cfg.tyre_compound = int(d.get("compound", 1)) as CarConfig.TyreCompound
			cfg.changed.emit()
		if mine:
			car.player_controlled = false
		else:
			car.set_puppet(true)
		var entry := _make_entry(car, mine, int(d["slot"]), int(d["garage"]))
		entry.is_human = str(d.get("id", "")) != ""
		entry.net_id = str(d.get("id", ""))
		entry.name = "Você" if mine else str(d["name"])
		entry.title = str(d.get("title", ""))
		entry.code = str(d["code"])
		entry.color = Color.html(str(d["color"]))
		entry.difficulty = int(d.get("difficulty", -1))
		if mine:
			player_entry = entry
		car.global_transform = track.get_grid_transform(entry.grid_slot)
		car.reset_physics_interpolation()
		_init_position(entry)
	if player_entry:
		# Torneio: os jogos de pneus que restam (o servidor confere e avisa a cada mudança)
		player_entry.tyre_stock = TyreStock.clean(settings.get("tyres"))
		_set_pit_compound(player_entry, _default_pit_compound(player_entry))
	if player_entry == null:
		# Sem carro próprio (observador da sala): esconde o carro da cena
		player.visible = false
		player.set_puppet(true)
		player.freeze = true
	control = RaceControl.new()
	control.name = "RaceControl"
	control.mirror = true
	add_child(control)
	control.setup(self)
	_make_box_marker()
	_make_line_guide()
	net_client = NetRaceClient.new()
	net_client.name = "NetRaceClient"
	add_child(net_client)
	net_client.setup(self)
	if LoadingScreen.is_loading():
		await _loading_step(1.0, "Esperando os outros pilotos")
		LoadingScreen.done()
	state_changed.emit(state)
	_net_cmd({"cmd": "loaded"})
	if observer and hud and hud.spectator:
		hud.spectator.enter_observer()


func _client_physics(delta: float) -> void:
	# O relógio da pausa anda em tick_pause: com a sala pausada a árvore pausa e isto não roda
	if not net_paused and (state == State.RACING or state == State.FINISHED):
		race_time += delta
	# Vácuo só para o visual (a física é do servidor)
	Slipstream.update_all(_cars(), delta)
	var p := track.path
	for e in roster:
		var pr := p.project(e.car.global_position)
		e.s = pr.x
		e.lateral = pr.y
		e.race_time = race_time
	# Sem colisões no box: o carro previsto também atravessa os outros nos boxes (como no servidor)
	if not pit_collisions:
		_native_update_ghosts()
	if not net_paused:
		_update_weather(delta)
	if control:
		control.mirror_update(delta)
	if _box_marker and player_entry:
		_box_marker.visible = player_entry.in_pit and not player_entry.in_pit_stop


## Aplica o estado da prova que veio do servidor.
func apply_net_state(d: Dictionary) -> void:
	var new_state := int(d.get("state", state))
	race_time = float(d.get("race_time", race_time))
	laps = int(d.get("laps", laps))
	var list: Array = d.get("entries", [])
	for k in mini(list.size(), roster.size()):
		var e := roster[k]
		var v: Array = list[k]
		e.position = int(v[0])
		var crossings := int(v[1])
		if crossings != e.crossings and int(v[1]) >= 2 and v[3] > 0.0 and e.lap_times.size() < crossings - 1:
			e.lap_times.append(float(v[3]))
		e.crossings = crossings
		e.progress = float(v[2])
		e.last_lap = float(v[3])
		e.best_lap = float(v[4])
		# Voltas na bandeirada (servidor antigo não manda: as que tinha quando chegou a notícia)
		if v.size() > 21:
			e.finish_laps = int(v[21])
		elif bool(v[5]) and not e.finished:
			e.finish_laps = maxi(crossings - 1, 0)
		e.finished = bool(v[5])
		e.finish_time = float(v[6])
		e.penalty_seconds = float(v[7])
		e.penalties.clear()
		e.penalty_log.clear()
		for item in v[8]:
			var parts := str(item).split("|")
			e.penalties.append(parts[0])
			e.penalty_log.append([parts[0], float(parts[1]) if parts.size() > 1 else 0.0, parts[2] if parts.size() > 2 else "",
				int(parts[3]) if parts.size() > 3 else 0])
		e.retired = bool(v[9])
		e.disqualified = bool(v[10])
		e.pit_count = int(v[11])
		e.in_pit = bool(v[12])
		var was_stop := e.in_pit_stop
		e.in_pit_stop = bool(v[13])
		if was_stop != e.in_pit_stop:
			_show_crew(e, e.in_pit_stop)
		e.net_interval = str(v[14])
		e.lap_start = float(v[15])
		e.track_limit_warnings = int(v[16])
		e.pit_timer = float(v[17])
		e.lap_invalid = bool(v[18])
		e.lap_restart = bool(v[19]) if v.size() > 19 else false
		e.car.drs_rule_active = drs_rule == 1 and state != State.PRACTICE
		e.car.drs_allowed = bool(v[20]) if v.size() > 20 else true
		if e.is_player:
			player_pit_timer = e.pit_timer
	var fi := int(d.get("fastest", -1))
	fastest_entry = roster[fi] if fi >= 0 and fi < roster.size() else null
	fastest_lap = float(d.get("fastest_lap", 0.0))
	leader_finished = bool(d.get("leader_finished", false))
	if bool(d.get("podium_done", false)) and not podium_done:
		podium_done = true
		may_leave.emit()
	var sorted := roster.duplicate()
	sorted.sort_custom(func(a: RaceEntry, b: RaceEntry) -> bool: return a.position < b.position)
	entries.assign(sorted)
	if control:
		control.apply_mirror(d, roster)
	var wx: Array = d.get("wx", [])
	if wx.size() >= 3:
		_net_weather(int(wx[0]) != 0, float(wx[1]), float(wx[2]))
	# Quem já terminou vê a corrida como encerrada (resultado) mesmo com outros ainda correndo
	if player_entry and player_entry.finished and new_state == State.RACING:
		new_state = State.FINISHED
	# (a volta de aquecimento acabou: o pneu do carro previsto volta a se gastar, e o carro vai
	# direto para a vaga, de frente: o servidor já o pôs lá, e a correção aos poucos da predição
	# podia deixá-lo torto por um tempo)
	if player_entry and player_entry.car and player_entry.car.formation and new_state != State.FORMATION:
		player_entry.car.formation = false
		_mark_grid_slot(false)
		if net_client and net_client.prediction:
			net_client.prediction.reset_to(track.get_grid_transform(player_entry.grid_slot))
	if new_state != state:
		if new_state == State.RACING:
			_crowd("start")
		elif new_state == State.FINISHED and player_entry and player_entry.finished:
			_crowd("finish")
		state = new_state as State
		state_changed.emit(state)
		if state == State.FINISHED:
			race_finished.emit()


## Acontecimentos que o servidor manda na hora (luzes, peça arrancada, aviso para este jogador).
func apply_net_event(d: Dictionary) -> void:
	match str(d.get("event", "")):
		"quali":
			# Classificatória antes do grid: sem apresentação agora (ela vem no "grid")
			quali_end = float(d.get("end", 0.0))
			state = State.QUALIFYING
			state_changed.emit(state)
		"formation":
			# Volta de aquecimento: as vagas de cada carro (a classificatória pode ter mudado o grid)
			var slots: Array = d.get("slots", []) if d.get("slots") is Array else []
			for i in mini(slots.size(), roster.size()):
				roster[i].grid_slot = int(slots[i])
			state = State.FORMATION
			state_changed.emit(state)
			if player_entry:
				player_entry.car.formation = true
				_mark_grid_slot(true)
				_notify(player_entry, "VOLTA DE AQUECIMENTO", "Aqueça os pneus: limite de 80 km/h; a volta acaba na sua vaga, na linha de largada", false)
		"grid":
			if IntroDirector.enabled(get_tree()) and player_entry:
				_play_intro()
			if player_entry and not line_guide_allowed:
				_notify(player_entry, "SEM LINHA IDEAL", "O anfitrião desligou a guia de linha ideal nesta sala", false)
			# Torneio: qual corrida é esta
			var tour: Variant = (net_setup.get("settings", {}) as Dictionary).get("tour")
			if tour is Dictionary and player_entry:
				_notify(player_entry, "TORNEIO · CORRIDA %d DE %d" % [int(tour.get("round", 1)), int(tour.get("total", 1))],
					RaceSettings.track_name(RaceSettings.track), false)
		"tyres":
			# Torneio: um jogo de pneus foi gasto (largada ou pit stop)
			var ti := int(d.get("idx", -1))
			if ti >= 0 and ti < roster.size():
				var te := roster[ti]
				te.tyre_stock = TyreStock.clean(d.get("stock"))
				if te == player_entry and not TyreStock.can_use(te.tyre_stock, te.pit_compound):
					_set_pit_compound(te, TyreStock.pick(te.tyre_stock, te.pit_compound, rain))
		"lights":
			var intro := get_node_or_null("Intro") as IntroDirector
			if intro:
				intro.skip()
			if track.start_lights:
				track.start_lights.run_sequence(float(d.get("hold", 1.0)))
		"detach":
			var idx := int(d.get("idx", -1))
			if idx >= 0 and idx < roster.size():
				var damage := roster[idx].car.get_node_or_null("Damage") as CarDamage
				if damage:
					damage.detach_piece(str(d.get("piece", "")))
		"hit":
			var hi := int(d.get("idx", -1))
			var l: Array = d.get("l", [0, 0, 0])
			var dv: Array = d.get("d", [0, 0, 1])
			if hi >= 0 and hi < roster.size() and l.size() == 3 and dv.size() == 3:
				var hd := roster[hi].car.get_node_or_null("Damage") as CarDamage
				if hd:
					hd.remote_hit(Vector3(l[0], l[1], l[2]), Vector3(dv[0], dv[1], dv[2]), float(d.get("s", 0.0)),
						d.get("h", {}))
		"repair":
			var ri := int(d.get("idx", -1))
			if ri >= 0 and ri < roster.size():
				roster[ri].car.repair()
		"notice":
			if player_entry:
				_notify(player_entry, str(d.get("title", "")), str(d.get("detail", "")), bool(d.get("penalty", false)))
		"reward":
			player_reward = int(d.get("reward", 0))
			player_reward_extras = d.get("extras", {}) if d.get("extras") is Dictionary else {}
			reward_received.emit(d)
		"leader_finished":
			var li := int(d.get("idx", -1))
			if li >= 0 and li < roster.size():
				leader_flag.emit(roster[li])
		"give_back":
			if player_entry and int(d.get("idx", -1)) == player_entry.index:
				_client_give_back = {"target": str(d.get("target", "")), "until": race_time + float(d.get("left", GIVE_BACK_TIME)),
					"seconds": float(d.get("seconds", 10.0))}
		"vote":
			if bool(d.get("closed", false)):
				vote_state = {}
				my_vote = false
			else:
				var opening := vote_state.is_empty()
				vote_state = {"kind": str(d.get("kind", "restart")), "yes": int(d.get("yes", 0)), "needed": int(d.get("needed", 1)),
					"until": _vote_clock() + float(d.get("left", 0.0)), "voters": d.get("voters", [])}
				var n := get_node_or_null("/root/Net")
				if n:
					my_vote = str(n.account.get("id", "")) in (d.get("ids", []) as Array)
				if opening and not my_vote and player_entry:
					_notify(player_entry, "VOTAÇÃO: %s" % VOTE_NAMES.get(vote_state["kind"], ""), "%d/%d votos · %s vota sim" % [
						vote_state["yes"], vote_state["needed"], RaceControl.key_label("vote_yes")], false)
		"paused":
			net_paused = bool(d.get("paused", false))
			net_pause_max = float(d.get("max", 180.0))
			net_resume_at = -1.0
			_pause_clock = 0.0
			_apply_net_pause()
			if player_entry:
				_notify(player_entry, "CORRIDA PAUSADA" if net_paused else "CORRIDA RETOMADA",
					"Votação aprovada · %s vota para retomar" % RaceControl.key_label("vote_yes") if net_paused else "Valendo!", false)
		"resuming":
			net_resume_at = _pause_clock + float(d.get("in", 3.0))
		"restarting":
			vote_state = {}
			my_vote = false
			if player_entry:
				_notify(player_entry, "RECOMEÇANDO A CORRIDA", "Votação aprovada · carregando o grid de novo", false)
		"give_back_end":
			if player_entry and int(d.get("idx", -1)) == player_entry.index:
				_client_give_back = {}
		"closed":
			# O servidor encerrou a corrida: quem ainda corria vê o resultado
			if state != State.FINISHED:
				state = State.FINISHED
				state_changed.emit(state)
				race_finished.emit()


# ---------------------------------------------------------------------------
# Devolver a posição
# ---------------------------------------------------------------------------
## Prazo (s) para devolver uma posição ganha de forma irregular.
const GIVE_BACK_TIME := 12.0
## entry -> {target, until, seconds, title, detail}
var give_backs := {}
var _restored := {}
## Cliente: o "devolva a posição" do jogador espelhado do servidor.
var _client_give_back := {}


## Posição que a entrada `e` deve devolver agora (tela dividida: cada jogador com o seu aviso).
func give_back_for(e: RaceEntry) -> Dictionary:
	if e == null or e == player_entry:
		return player_give_back()
	if not give_backs.has(e):
		return {}
	var d: Dictionary = give_backs[e]
	return {"target": (d["target"] as RaceEntry).code, "left": maxf(float(d["until"]) - race_time, 0.0), "seconds": d["seconds"]}


## Posição que o jogador deve devolver agora: {target (código), left (s), seconds} ou vazio.
func player_give_back() -> Dictionary:
	if player_entry == null:
		return {}
	if net == Net.CLIENT:
		if _client_give_back.is_empty():
			return {}
		return {"target": _client_give_back["target"], "left": maxf(float(_client_give_back["until"]) - race_time, 0.0),
			"seconds": _client_give_back["seconds"]}
	if not give_backs.has(player_entry):
		return {}
	var d: Dictionary = give_backs[player_entry]
	return {"target": (d["target"] as RaceEntry).code, "left": maxf(float(d["until"]) - race_time, 0.0), "seconds": d["seconds"]}


## O jogador ganhou a posição de `target` de forma irregular: aviso para devolvê-la; se não devolver
## no prazo, leva a penalidade.
func request_give_back(e: RaceEntry, target: RaceEntry, seconds: float, title: String, detail: String) -> void:
	if state == State.QUALIFYING:
		quali.invalidate(e, title)
		return
	if give_backs.has(e):
		# Já devendo uma posição: a nova infração vale direto
		_penalize(e, seconds, title, detail)
		return
	give_backs[e] = {"target": target, "until": race_time + GIVE_BACK_TIME, "seconds": seconds, "title": title, "detail": detail}
	_notify(e, "DEVOLVA A POSIÇÃO", "%s · deixe %s passar em %d s ou leve +%ds" % [detail, target.code, int(GIVE_BACK_TIME), roundi(seconds)], true)
	net_event.emit({"event": "give_back", "idx": e.index, "target": target.code, "left": GIVE_BACK_TIME, "seconds": seconds})


## `passer` voltou à frente de `e`: se era a posição que `e` devia, está resolvido (true).
func give_back_restored(e: RaceEntry, passer: RaceEntry) -> bool:
	if give_backs.has(e) and give_backs[e]["target"] == passer:
		give_backs.erase(e)
		net_event.emit({"event": "give_back_end", "idx": e.index})
		_restored[e] = passer
		_notify(e, "POSIÇÃO DEVOLVIDA", "Sem penalidade", false)
		if passer.is_player or passer.is_human:
			_notify(passer, "POSIÇÃO DEVOLVIDA", "%s devolveu a sua posição" % e.code, false)
		return true
	# Já resolvido neste passo (a troca de volta não é uma ultrapassagem irregular de quem recebeu)
	if _restored.get(e) == passer:
		_restored.erase(e)
		return true
	return false


func _update_give_backs() -> void:
	for e: RaceEntry in give_backs.keys():
		var d: Dictionary = give_backs[e]
		var target: RaceEntry = d["target"]
		if target.retired or target.in_pit or e.retired or e.finished:
			give_backs.erase(e)
			net_event.emit({"event": "give_back_end", "idx": e.index})
		elif target.progress > e.progress + 2.0:
			give_back_restored(e, target)
		elif race_time > float(d["until"]):
			give_backs.erase(e)
			net_event.emit({"event": "give_back_end", "idx": e.index})
			_penalize(e, d["seconds"], d["title"], d["detail"] + " (não devolveu a posição)")


## Classificatória (solo ou servidor): ao voltar, entries[].grid_slot é o grid novo e o estado volta a GRID.
func _run_qualifying(q_laps: int, collisions: bool, time_limit := 0.0, strict := true) -> void:
	quali = Qualifying.new()
	quali.name = "Qualifying"
	add_child(quali)
	quali.setup(self, q_laps, collisions, time_limit, strict)
	await quali.run()
	state = State.GRID
	race_time = 0.0
	leader_finished = false


## Volta de aquecimento: a fila sai de antes do grid, anda devagar e para nas vagas (os pneus
## esquentam e não se gastam). Volta com todos nas vagas e o estado no grid.
func _run_formation() -> void:
	formation = FORMATION_LAP.new()
	formation.name = "FormationLap"
	add_child(formation)
	formation.call("setup", self)
	# (um reinício no meio da volta não pode usar pneus de outra corrida)
	RaceManager.formation_saved.erase(_formation_room())
	_mark_grid_slot(true)
	for e in entries:
		if e.is_player or e.is_human:
			_notify(e, "VOLTA DE AQUECIMENTO", "Aqueça os pneus: limite de 80 km/h; a volta acaba na sua vaga, na linha de largada", false)
	await formation.call("run")
	formation.queue_free()
	formation = null
	_mark_grid_slot(false)
	_save_formation_tyres()
	state = State.GRID


## Chave desta corrida para os pneus guardados: a sala (servidor) ou "local".
func _formation_room() -> String:
	return str(net_setup.get("formation_key", "sala")) if net == Net.SERVER else "local"


## Chave de um carro nos pneus guardados: a conta do jogador (servidor), o jogador local ou a vaga
## do bot no grid.
func _formation_car(e: RaceEntry) -> String:
	if net == Net.SERVER:
		for id: String in humans:
			if humans[id] == e:
				return "conta:" + id
	elif e.is_player:
		return "local:%d" % maxi(local_entries.find(e), 0)
	return "bot:%d" % e.grid_slot


## Guarda os pneus de todos os carros (composto e temperatura) no fim da volta de aquecimento.
func _save_formation_tyres() -> void:
	var cars := {}
	for e in entries:
		cars[_formation_car(e)] = {"c": int(e.car.config.tyre_compound) if e.car.config else 1, "t": Array(e.car.tire_temp)}
	# (o servidor guarda uma entrada por sala: sem deixar a lista crescer para sempre)
	if RaceManager.formation_saved.size() > 64:
		RaceManager.formation_saved.clear()
	RaceManager.formation_saved[_formation_room()] = {"track": RaceSettings.track, "rain": rain, "cars": cars}


## Há pneus guardados que servem para esta corrida (mesma pista, mesmo clima)?
func _formation_saved_ok() -> bool:
	var saved: Variant = RaceManager.formation_saved.get(_formation_room())
	return saved is Dictionary and str(saved.get("track", "")) == RaceSettings.track and bool(saved.get("rain", false)) == rain


## Reinício depois de uma volta de aquecimento: cada carro volta ao grid com o composto e a
## temperatura que tinha no fim dela (composto que o piloto não tem mais fica como está).
func _restore_formation_tyres() -> void:
	var saved: Dictionary = RaceManager.formation_saved.get(_formation_room(), {})
	var cars: Dictionary = saved.get("cars", {})
	for e in entries:
		var kept: Variant = cars.get(_formation_car(e))
		if not kept is Dictionary or e.car.config == null:
			continue
		var compound := int(kept.get("c", e.car.config.tyre_compound))
		if e.car.config.tyre_compound != compound:
			if not TyreStock.can_use(e.tyre_stock, compound):
				continue
			e.car.change_tyres(compound)
			if e.is_player or e.is_human:
				e.start_compound = compound
		var temps: Array = kept.get("t", [])
		if temps.size() != 4:
			continue
		# (o modelo dos pneus zera a temperatura quando vê um composto novo: avisa antes)
		var tyres := e.car.get_node_or_null("Tyres")
		if tyres:
			tyres.call("reset_temps")
		e.car.tire_temp = PackedFloat32Array(temps)
		if e.is_player or e.is_human:
			_notify(e, "PNEUS AQUECIDOS", "A corrida recomeçou: os pneus estão como no fim da volta de aquecimento", false)


## Volta de aquecimento: a vaga do jogador no grid fica marcada no chão (a mesma moldura que marca
## o box dele nos boxes), para ele saber onde parar.
func _mark_grid_slot(on: bool) -> void:
	var marker := get_parent().get_node_or_null("PlayerSlotMarker") as MeshInstance3D
	if not on:
		if marker:
			marker.queue_free()
		return
	if marker or _box_marker == null or player_entry == null or track == null or net == Net.SERVER:
		return
	marker = MeshInstance3D.new()
	marker.name = "PlayerSlotMarker"
	marker.mesh = _box_marker.mesh
	marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	get_parent().add_child(marker)
	var xf := track.get_grid_transform(player_entry.grid_slot)
	marker.global_transform = Transform3D(xf.basis, xf.origin - xf.basis.y * 0.05)


## Volta de aquecimento: metros que faltam para a vaga deste carro (no cliente, em linha reta).
func formation_distance(e: RaceEntry) -> float:
	if formation:
		return float(formation.call("distance_left", e))
	if e == null or e.car == null or track == null:
		return 0.0
	return e.car.global_position.distance_to(track.get_grid_transform(e.grid_slot).origin)


## Segundos que faltam da classificatória (-1 = sem limite ou fora dela).
func quali_time_left() -> float:
	if state != State.QUALIFYING:
		return -1.0
	if quali:
		return quali.time_left()
	return maxf(quali_end - race_time, 0.0) if quali_end > 0.0 else -1.0


## Carros na pista (para o vácuo).
func _cars() -> Array:
	var out := []
	for e in entries:
		if e.car and not e.retired:
			out.append(e.car)
	return out
