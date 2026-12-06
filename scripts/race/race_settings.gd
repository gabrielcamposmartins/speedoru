class_name RaceSettings
extends RefCounted
## Configuração da corrida escolhida no menu (sobrevive ao recarregar a cena).

enum Mode { RACE, PRACTICE }

## Pistas disponíveis (id, nome, cena e categoria).
const TRACKS := [
	{"id": "monza", "name": "Monza", "scene": "res://scenes/tracks/monza.tscn", "category": "real"},
	{"id": "monaco", "name": "Mônaco", "scene": "res://scenes/tracks/monaco.tscn", "category": "real"},
	{"id": "suzuka", "name": "Suzuka", "scene": "res://scenes/tracks/suzuka.tscn", "category": "real"},
	{"id": "las_vegas", "name": "Las Vegas", "scene": "res://scenes/tracks/las_vegas.tscn", "category": "real"},
	{"id": "sky_aerobase", "name": "Sky Aerobase", "scene": "res://scenes/tracks/sky_aerobase.tscn", "category": "fantasy"},
	{"id": "atlantis_abyss", "name": "Atlantis Abyss", "scene": "res://scenes/tracks/atlantis_abyss.tscn", "category": "fantasy"},
	{"id": "rainbow_raceway", "name": "Rainbow Raceway", "scene": "res://scenes/tracks/rainbow_raceway.tscn", "category": "fantasy"},
	{"id": "vale_real", "name": "Circuito Vale Real", "scene": "res://scenes/tracks/vale_real.tscn", "category": "fantasy"},
]
## Categorias de pista (abas na escolha de pista): [id, nome]. "real" = circuitos de verdade,
## "fantasy" = pistas inventadas (no céu, no fundo do mar...).
const CATEGORIES := [["real", "Reais"], ["fantasy", "Fantasia"]]

enum Grid { POLE, MIDDLE, BACK }

static var mode := Mode.RACE
## Pista escolhida (id de TRACKS).
static var track := "monza"
static var laps := 10
static var opponents := 9
## 0 fácil, 1 médio, 2 difícil, 3 misto
static var difficulty := 1
static var grid := Grid.MIDDLE
static var mandatory_pits := 1
## Pular o menu ao carregar a cena (botão "correr de novo").
static var skip_menu := false

## Horário (DaylightPresets.TimeOfDay) e ambiente (DaylightPresets.Biome) da corrida.
static var time_of_day := 0
static var biome := 0
## Clima escolhido (scripts/race/weather.gd: 0 = padrão, 10% de chance de chuva; 1 = chuva) e o
## resultado para a corrida que está na pista (o RaceManager sorteia ao carregar a cena; em rede
## vem do servidor). `force_rain` fixa o resultado sem sorteio (testes e capturas: -1 = sorteia,
## 0 = seco, 1 = chuva da largada ao fim). `rain_plan` fixa quando a chuva começa e para, em fração
## do percurso ([início, fim]; fim acima de 1 = não para), para os testes de chuva no meio da
## corrida (vale com force_rain = 1; vazio = o plano normal).
static var weather := 0
static var rain := false
static var force_rain := -1
static var rain_plan: Array = []
## Jogo local: estoque de pneus do jogador ([macios, médios, duros]); vazio = sem limite, o normal
## (os pneus limitados são do torneio online). Só os testes e as capturas mudam.
static var tyre_stock: Array = []
## DRS: 0 = livre, 1 = só a até 1 s do carro da frente.
static var drs_rule := 0
## Volta de aquecimento antes da largada (scripts/race/formation_lap.gd).
static var formation_lap := false
## A sessão é o tutorial (botão TUTORIAL do menu): treino livre em Monza, sem bots, com as etapas de
## scripts/race/tutorial.gd. Volta a false ao sair para o menu.
static var tutorial := false
## Colisões no box: desligadas, nenhum carro colide com outro enquanto um dos dois está nos boxes.
static var pit_collisions := false
## Classificatória antes da corrida: voltas cronometradas (índice de QUALI_LAP_NAMES: 0 = sem,
## 1-3 voltas, QUALI_FREE = livres até o tempo acabar), se os carros colidem nela, tempo limite
## (índice de QUALI_TIMES) e se infrações (sair da pista, penalidades) anulam a volta.
static var quali_laps := 0
static var quali_collisions := true
static var quali_time := 0
static var quali_strict := true

const QUALI_LAP_NAMES := ["Sem", "1 volta", "2 voltas", "3 voltas", "Livres (até o tempo acabar)"]
const QUALI_FREE := 4
## Tempo limite da classificatória (min; 0 = sem limite).
const QUALI_TIMES := [0, 3, 5, 10, 15]
## "Automático" (índice 0): o tempo sai do tamanho da pista e das voltas (Qualifying.auto_limit).
const QUALI_TIME_NAMES := ["Automático", "3 min", "5 min", "10 min", "15 min"]
## Voltas livres sem tempo escolhido: a sessão dura isto (min).
const QUALI_FREE_MINUTES := 10

## Tela que o menu principal abre ao voltar de uma corrida ("" = inicial, "multiplayer" = sala).
static var return_to := ""


## Tela dividida: jogadores neste computador (1 = solo, 2 = tela dividida; só offline, em corrida).
static var local_players := 1
## Controle de cada jogador local (índice em LocalInput.SCHEMES: teclado WASD, teclado setas,
## controle 1, controle 2).
static var local_devices: Array[int] = [0, 2]
## Cena que divide a tela e põe a pista dentro da primeira metade (scripts/race/split_screen.gd).
const SPLIT_SCENE := "res://scenes/race/split_race.tscn"


## Cena a carregar para correr com as opções atuais (a da pista ou a da tela dividida).
static func race_scene() -> String:
	return SPLIT_SCENE if local_players > 1 and mode == Mode.RACE else track_scene(track)


static func track_index(id: String) -> int:
	for i in TRACKS.size():
		if TRACKS[i]["id"] == id:
			return i
	return 0


## Cena da pista (id desconhecido = a primeira).
static func track_scene(id: String) -> String:
	return TRACKS[track_index(id)]["scene"]


static func track_name(id: String) -> String:
	return TRACKS[track_index(id)]["name"]


## Voltas cronometradas da classificatória para o índice do menu (-1 = livres).
static func quali_lap_count(index: int) -> int:
	return -1 if index >= QUALI_FREE else maxi(index, 0)


## Tempo limite (s) da classificatória para os índices do menu (0 = sem limite).
static func quali_seconds(lap_index: int, time_index: int) -> float:
	var minutes: int = QUALI_TIMES[clampi(time_index, 0, QUALI_TIMES.size() - 1)]
	if minutes == 0 and lap_index >= QUALI_FREE:
		minutes = QUALI_FREE_MINUTES
	return minutes * 60.0


static func valid_track(id: String) -> String:
	return TRACKS[track_index(id)]["id"]


## Categoria da pista (id de CATEGORIES).
static func category_of(id: String) -> String:
	return TRACKS[track_index(id)].get("category", "real")


## Índices (em TRACKS) das pistas de uma categoria, na ordem da lista.
static func tracks_in(category: String) -> Array[int]:
	var out: Array[int] = []
	for i in TRACKS.size():
		if TRACKS[i].get("category", "real") == category:
			out.append(i)
	return out
