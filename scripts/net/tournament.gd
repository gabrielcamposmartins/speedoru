extends RefCounted
## Torneio (salas Custom): várias pistas corridas em sequência com a mesma sala. Quando a corrida
## acaba para todos, o servidor soma os pontos, manda o placar (tela entre corridas, igual para
## todos) e larga a próxima pista depois do intervalo. No fim, o campeão.
##
## Pontos por corrida: POINTS pela posição final (quem abandonou ou foi desclassificado não pontua)
## e FASTEST_BONUS para a volta mais rápida, se terminou entre os que pontuam. Bots contam (ficam com
## o mesmo nome e nível o torneio inteiro). Desempate: mais vitórias, depois o melhor resultado mais
## recente.
##
## Cada pista do torneio tem o seu horário, ambiente e clima ("mood": {time_of_day, biome,
## weather}), escolhidos pelo anfitrião na lista de pistas da sala e conferidos pelo servidor
## (clean_moods). Mensagem ou sala antiga, sem esses campos, cai no padrão (dia, ambiente da pista,
## clima padrão).
##
## Pneus limitados: veja scripts/net/tyre_stock.gd (o estoque de cada conta fica em state["tyres"]).
##
## Sem class_name: quem usa carrega com preload.

const Weather := preload("res://scripts/race/weather.gd")
const TyreStock := preload("res://scripts/net/tyre_stock.gd")

const MIN_TRACKS := 2
const MAX_TRACKS := 8
const POINTS := [25, 18, 15, 12, 10, 8, 6, 4, 2, 1]
const FASTEST_BONUS := 1
## Intervalo entre as corridas (s): o placar fica na tela e a próxima pista larga sozinha.
const BREAK_TIME := 24.0
## Tempo (s) depois do fim da corrida antes de o placar aparecer (pódio).
const PODIUM_TIME := 9.0
## Créditos do torneio por pista disputada: campeão, 2º e 3º (só jogadores).
const PRIZE_PER_TRACK := [400, 250, 150]


## Lista de pistas válida para um torneio: ids conhecidos, entre MIN_TRACKS e MAX_TRACKS (repetir
## pista pode). Lista inválida ou curta demais = [] (sem torneio).
static func clean_tracks(list: Variant) -> Array:
	var out := []
	if not list is Array:
		return out
	for t: Variant in list:
		var id := str(t)
		if RaceSettings.valid_track(id) == id:
			out.append(id)
		if out.size() >= MAX_TRACKS:
			break
	return out if out.size() >= MIN_TRACKS else []


static func _num(v: Variant, default := 0) -> int:
	return int(v) if (v is int or v is float) else default


## Horário, ambiente e clima válidos para uma pista, a partir de um dado recebido (o que faltar ou
## vier errado usa `fallback`, e sem ele o padrão).
static func clean_mood(mood: Variant, track_id: String, fallback: Dictionary = {}) -> Dictionary:
	var d: Dictionary = mood if mood is Dictionary else {}
	return {
		"time_of_day": clampi(_num(d.get("time_of_day"), _num(fallback.get("time_of_day"))), 0, DaylightPresets.TIME_NAMES.size() - 1),
		"biome": clampi(_num(d.get("biome"), _num(fallback.get("biome"))), 0, DaylightPresets.BIOME_NAMES.size() - 1),
		"weather": Weather.clean(_num(d.get("weather"), _num(fallback.get("weather"))), track_id),
	}


## Um mood por pista de `tracks`, na mesma ordem (o que faltar em `moods` usa `fallback`).
static func clean_moods(moods: Variant, tracks: Array, fallback: Dictionary = {}) -> Array:
	var list: Array = moods if moods is Array else []
	var out := []
	for k in tracks.size():
		out.append(clean_mood(list[k] if k < list.size() else null, str(tracks[k]), fallback))
	return out


## A lista de pistas mudou sem os moods junto (cliente antigo, ou pista adicionada/tirada): cada
## pista que continua leva o seu mood; as novas usam `fallback`.
static func remap_moods(old_tracks: Array, old_moods: Array, tracks: Array, fallback: Dictionary = {}) -> Array:
	var taken := {}
	var out := []
	for k in tracks.size():
		var found: Variant = null
		# De preferência a mesma posição; senão a primeira ocorrência ainda não usada
		if k < old_tracks.size() and k < old_moods.size() and str(old_tracks[k]) == str(tracks[k]) and not taken.has(k):
			found = old_moods[k]
			taken[k] = true
		else:
			for j in mini(old_tracks.size(), old_moods.size()):
				if not taken.has(j) and str(old_tracks[j]) == str(tracks[k]):
					found = old_moods[j]
					taken[j] = true
					break
		out.append(clean_mood(found, str(tracks[k]), fallback))
	return out


## O mood da corrida `index` (0 = a primeira) de um torneio em andamento.
static func mood_at(state: Dictionary, index: int) -> Dictionary:
	var tracks: Array = state["tracks"]
	var moods: Array = state.get("moods", [])
	var k := clampi(index, 0, tracks.size() - 1)
	return clean_mood(moods[k] if k < moods.size() else null, str(tracks[k]))


## Chove na corrida `index`? Sorteado uma vez por corrida (state["rain"]) pelo clima da pista: o
## placar antes da corrida já mostra, e uma corrida recomeçada mantém o mesmo clima.
static func rain_at(state: Dictionary, index: int, rng: RandomNumberGenerator = null) -> bool:
	if not state.has("rain"):
		state["rain"] = []
	var drawn: Array = state["rain"]
	var tracks: Array = state["tracks"]
	while drawn.size() <= index and drawn.size() < tracks.size():
		var k := drawn.size()
		drawn.append(Weather.draw(int(mood_at(state, k)["weather"]), str(tracks[k]), rng))
	return bool(drawn[index]) if index < drawn.size() else false


## Estoque de pneus da conta no torneio (criado na primeira vez: um jogo de cada composto por
## pista que ainda falta correr).
static func tyres_of(state: Dictionary, key: String) -> Array:
	if not state.has("tyres"):
		state["tyres"] = {}
	var all: Dictionary = state["tyres"]
	if not all.has(key):
		all[key] = TyreStock.new_stock((state["tracks"] as Array).size() - int(state["round"]))
	return all[key]


static func points_for(pos: int, scored: bool) -> int:
	if not scored or pos < 1 or pos > POINTS.size():
		return 0
	return int(POINTS[pos - 1])


## Estado novo de um torneio: {tracks, moods (horário, ambiente e clima de cada pista), round
## (corridas já disputadas), rows: {chave: linha}, bots, rain (clima sorteado de cada corrida),
## tyres ({conta: estoque de pneus})}.
static func new_state(tracks: Array, moods: Array = []) -> Dictionary:
	return {"tracks": tracks.duplicate(), "moods": clean_moods(moods, tracks), "round": 0, "rows": {}, "bots": [],
		"rain": [], "tyres": {}}


## Soma uma corrida ao torneio. [param results]: a classificação final, do 1º ao último:
## [{key, name, bot, pos, scored (terminou, sem DSQ), fastest}]. Devolve as linhas do placar em
## ordem, cada uma com {key, name, bot, points, gained, prev_points, pos, prev_pos, wins, fastest,
## last_pos, left}.
static func apply_round(state: Dictionary, results: Array) -> Array:
	var rows: Dictionary = state["rows"]
	# Quem entra agora no placar começa com zero (antes de somar esta corrida)
	for r: Dictionary in results:
		if not rows.has(str(r["key"])):
			rows[str(r["key"])] = {"key": str(r["key"]), "name": str(r.get("name", "")), "bot": bool(r.get("bot", false)), "points": 0, "gained": 0,
				"prev_points": 0, "wins": 0, "fastest": false, "last_pos": 0, "best": 99, "left": false}
	var before := standings(state)
	var prev_pos := {}
	for k in before.size():
		prev_pos[before[k]["key"]] = k + 1
	for key in rows:
		rows[key]["gained"] = 0
		rows[key]["fastest"] = false
		rows[key]["prev_points"] = int(rows[key]["points"])
		rows[key]["last_pos"] = 0
	for r: Dictionary in results:
		var key := str(r["key"])
		var row: Dictionary = rows[key]
		row["name"] = str(r.get("name", row["name"]))
		var pos := int(r.get("pos", 0))
		var scored := bool(r.get("scored", false))
		var pts := points_for(pos, scored)
		if bool(r.get("fastest", false)) and pts > 0:
			pts += FASTEST_BONUS
			row["fastest"] = true
		row["gained"] = pts
		row["points"] = int(row["points"]) + pts
		row["last_pos"] = pos if scored else 0
		if scored and pos == 1:
			row["wins"] = int(row["wins"]) + 1
		if scored:
			row["best"] = mini(int(row["best"]), pos)
	state["round"] = int(state["round"]) + 1
	var out := standings(state)
	for k in out.size():
		out[k]["pos"] = k + 1
		out[k]["prev_pos"] = int(prev_pos.get(out[k]["key"], out.size()))
	return out


## Placar em ordem: pontos, vitórias, melhor resultado, e por fim o nome (ordem estável).
static func standings(state: Dictionary) -> Array:
	var out := []
	for key in state["rows"]:
		out.append((state["rows"][key] as Dictionary).duplicate())
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if int(a["points"]) != int(b["points"]):
			return int(a["points"]) > int(b["points"])
		if int(a["wins"]) != int(b["wins"]):
			return int(a["wins"]) > int(b["wins"])
		if int(a["best"]) != int(b["best"]):
			return int(a["best"]) < int(b["best"])
		return str(a["name"]) < str(b["name"]))
	return out


## Créditos do torneio para a posição final no placar (1 = campeão), pelo número de pistas. Só
## para quem pontuou (`points` > 0): largar um torneio e sair de todas as corridas não paga.
static func prize(place: int, tracks: int, points := 1) -> int:
	if place < 1 or place > PRIZE_PER_TRACK.size() or points <= 0:
		return 0
	return int(PRIZE_PER_TRACK[place - 1]) * tracks
