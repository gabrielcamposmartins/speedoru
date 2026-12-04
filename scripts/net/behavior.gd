extends RefCounted
## Pontuação de comportamento (0–100) da conta nas corridas online. Só o servidor escreve
## (account.counters["behavior"]); conta nova começa em START.
##
## * Perde: cada colisão em que o jogador foi o culpado (penalidade COLISÃO do diretor de prova),
##   mais se a vítima era outro jogador do que se era um bot, e mais ainda quando a batida arrancou
##   uma peça do outro jogador. No máximo MAX_LOSS por corrida.
## * Ganha: corrida completada sem nenhuma colisão por culpa dele (CLEAN_GAIN).
## * Efeito: a posição de largada nas corridas em rede.
##   - Sem classificatória: os jogadores largam por faixa de comportamento (as melhores na frente);
##     dentro da mesma faixa, sorteio (grid_order).
##   - Com classificatória: quem tem comportamento baixo perde posições no grid (grid_drop).
##
## Sem class_name: quem usa carrega com preload.

const START := 80
const MAX := 100
const LOSS_HUMAN := 6
const LOSS_BOT := 2
const LOSS_CRASH := 4
const MAX_LOSS := 30
const CLEAN_GAIN := 4
## Faixas: [mínimo, nome, token de cor do tema (Retro.c)], da melhor para a pior.
const BANDS := [[90, "Exemplar", "good"], [70, "Limpo", "accent_2"], [50, "Regular", "warn"], [30, "Agressivo", "bad"], [0, "Perigoso", "bad"]]
## Posições perdidas no grid depois da classificatória: [abaixo de, posições].
const GRID_DROPS := [[20, 3], [35, 2], [50, 1]]


## Pontuação guardada nos contadores da conta (START se a conta ainda não tem).
static func of(counters: Dictionary) -> int:
	return clampi(int(counters.get("behavior", START)), 0, MAX)


## Faixa (índice em BANDS; 0 = a melhor).
static func band(score: int) -> int:
	for k in BANDS.size():
		if score >= int(BANDS[k][0]):
			return k
	return BANDS.size() - 1


static func band_name(score: int) -> String:
	return str(BANDS[band(score)][1])


static func band_color_token(score: int) -> String:
	return str(BANDS[band(score)][2])


## Variação da pontuação por uma corrida online: colisões por culpa do jogador contra jogadores e
## contra bots, batidas fortes causadas (peça arrancada de outro jogador) e se completou a corrida.
static func delta(faults_humans: int, faults_bots: int, crashes: int, finished: bool, laps: int) -> int:
	var loss := faults_humans * LOSS_HUMAN + faults_bots * LOSS_BOT + crashes * LOSS_CRASH
	if loss > 0:
		return -mini(loss, MAX_LOSS)
	return CLEAN_GAIN if finished and laps > 0 else 0


static func apply(score: int, change: int) -> int:
	return clampi(score + change, 0, MAX)


## Ordem de largada sem classificatória: [param players] é [{id, behavior, ...}]; devolve a mesma
## lista com as melhores faixas na frente e sorteio dentro de cada faixa.
static func grid_order(players: Array, rng: RandomNumberGenerator = null) -> Array:
	var keyed := []
	for p: Dictionary in players:
		var roll := rng.randf() if rng else randf()
		keyed.append([band(int(p.get("behavior", START))), roll, p])
	keyed.sort_custom(func(a: Array, b: Array) -> bool:
		return a[0] < b[0] if a[0] != b[0] else a[1] < b[1])
	return keyed.map(func(k: Array) -> Dictionary: return k[2])


## Posições que o jogador perde no grid depois da classificatória.
static func grid_drop(score: int) -> int:
	for d in GRID_DROPS:
		if score < int(d[0]):
			return int(d[1])
	return 0


## Aplica as perdas de posição a uma ordem de grid (do primeiro ao último). [param drops] dá as
## posições perdidas por elemento (mesmo tamanho). Os penalizados descem a partir do fim do grid
## (quem já está atrás desce primeiro, para um não devolver a posição do outro). Devolve a ordem nova.
static func apply_drops(order: Array, drops: Array) -> Array:
	var out := order.duplicate()
	var left := {}
	for k in order.size():
		if int(drops[k]) > 0:
			left[order[k]] = int(drops[k])
	for k in range(order.size() - 1, -1, -1):
		var who: Variant = order[k]
		if not left.has(who):
			continue
		var at := out.find(who)
		var to := mini(at + int(left[who]), out.size() - 1)
		out.remove_at(at)
		out.insert(to, who)
	return out
