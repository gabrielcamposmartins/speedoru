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
## Sem class_name: quem usa carrega com preload.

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


static func points_for(pos: int, scored: bool) -> int:
	if not scored or pos < 1 or pos > POINTS.size():
		return 0
	return int(POINTS[pos - 1])


## Estado novo de um torneio: {tracks, round (corridas já disputadas), rows: {chave: linha}}.
static func new_state(tracks: Array) -> Dictionary:
	return {"tracks": tracks.duplicate(), "round": 0, "rows": {}, "bots": []}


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
