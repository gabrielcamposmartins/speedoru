class_name Ranking
extends RefCounted
## Ranking (regras do documento do Pokeru, adaptadas para corridas), montado pelo servidor a partir
## de todas as contas salvas:
##
## * Abas: Vitórias (1º lugar em qualquer corrida), Ganhos (créditos ganhos desde sempre), Volta
##   mais rápida (menor é melhor; uma lista por pista: "best_lap" é a de Monza e "lap_<pista>" as
##   das outras, ver lap_tab) e Geral.
##   O recorde de Monza fica em best_lap da conta e os das outras pistas nos contadores
##   (best_lap_<pista>); records() junta tudo num dicionário {pista: tempo}.
## * Geral: cada aba vale até 1.000 pontos; a conta recebe a fração do líder daquela aba
##   (round(valor / líder × 1000); na volta, round(líder / valor × 1000)). Na volta mais rápida
##   vale a de Monza (as listas das outras pistas não entram no Geral).
## * Entra quem tem valor acima de zero; ordem pelo valor, empates pelo nome e depois pelo id;
##   empatados dividem a posição (1, 2, 2, 4); até 50 linhas, e quem fica de fora vê a própria
##   posição numa linha "você". Sem temporadas.

## [id, nome, unidade, menor é melhor]
const TABS := [
	["geral", "Geral", "pontos", false],
	["wins", "Vitórias", "vitórias", false],
	["earned", "Ganhos", "créditos", false],
	["best_lap", "Volta mais rápida", "", true],
]


## Prefixo das listas de volta mais rápida das pistas que não são Monza.
const LAP_PREFIX := "lap_"


## Nome da lista de volta mais rápida de uma pista.
static func lap_tab(track: String) -> String:
	return "best_lap" if track == "monza" else LAP_PREFIX + track


## Recordes de uma conta por pista: {id da pista: melhor volta (s)}, só as pistas com tempo.
static func records(best_monza: float, counters: Dictionary) -> Dictionary:
	var out := {}
	for t: Dictionary in RaceSettings.TRACKS:
		var id: String = t["id"]
		var v := best_monza if id == "monza" else float(counters.get("best_lap_" + id, 0.0))
		if v > 0.0:
			out[id] = v
	return out


static func value_of(tab: String, row: Dictionary) -> float:
	if tab.begins_with(LAP_PREFIX):
		return float(row["counters"].get("best_" + tab, 0.0))
	match tab:
		"wins":
			return float(row["counters"].get("wins", 0))
		"earned":
			return float(row["counters"].get("earned", 0))
		"best_lap":
			return float(row.get("best_lap", 0.0))
	return 0.0


## Monta todas as abas. rows = [{id, name, counters, best_lap}]
## Devolve {tab: [{pos, id, name, value, detail}]} ordenado e sem corte.
static func build(rows: Array) -> Dictionary:
	var out := {}
	var leaders := {}
	for t in TABS:
		if t[0] == "geral":
			continue
		var lower: bool = t[3]
		var best := 0.0
		for r in rows:
			var v := value_of(t[0], r)
			if v > 0.0 and (best == 0.0 or (v < best if lower else v > best)):
				best = v
		leaders[t[0]] = best
	for t in TABS:
		var list := []
		for r in rows:
			var v := 0.0
			var detail := {}
			if t[0] == "geral":
				for t2 in TABS:
					if t2[0] == "geral":
						continue
					var x := value_of(t2[0], r)
					var lead: float = leaders[t2[0]]
					var pts := 0
					if x > 0.0 and lead > 0.0:
						pts = roundi((lead / x if t2[3] else x / lead) * NetProtocol.RANKING_TAB_POINTS)
					detail[t2[0]] = pts
					v += pts
			else:
				v = value_of(t[0], r)
				if t[0] == "wins":
					detail["races"] = int(r["counters"].get("races", 0))
			if v > 0.0:
				list.append({"id": r["id"], "name": r["name"], "value": v, "detail": detail})
		var lower: bool = t[3]
		list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			if a["value"] != b["value"]:
				return a["value"] < b["value"] if lower else a["value"] > b["value"]
			if a["name"] != b["name"]:
				return a["name"] < b["name"]
			return a["id"] < b["id"])
		_positions(list)
		out[t[0]] = list
	# Volta mais rápida das outras pistas (a de Monza é a aba "best_lap")
	for t: Dictionary in RaceSettings.TRACKS:
		var tab := lap_tab(str(t["id"]))
		if out.has(tab):
			continue
		var list := []
		for r in rows:
			var v := value_of(tab, r)
			if v > 0.0:
				list.append({"id": r["id"], "name": r["name"], "value": v, "detail": {}})
		list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			if a["value"] != b["value"]:
				return a["value"] < b["value"]
			if a["name"] != b["name"]:
				return a["name"] < b["name"]
			return a["id"] < b["id"])
		_positions(list)
		out[tab] = list
	return out


## Empatados dividem a posição (1, 2, 2, 4).
static func _positions(list: Array) -> void:
	for k in list.size():
		list[k]["pos"] = k + 1 if k == 0 or list[k]["value"] != list[k - 1]["value"] else list[k - 1]["pos"]


## Visão de uma conta: até 50 linhas por aba + a própria linha ("you") se ficou de fora.
static func view_for(full: Dictionary, account_id: String) -> Dictionary:
	var out := {}
	for tab in full:
		var list: Array = full[tab]
		var top := list.slice(0, NetProtocol.RANKING_ROWS)
		var you: Variant = null
		for k in list.size():
			if list[k]["id"] == account_id:
				if k >= NetProtocol.RANKING_ROWS:
					you = list[k]
				break
		out[tab] = {"rows": top, "you": you}
	return out
