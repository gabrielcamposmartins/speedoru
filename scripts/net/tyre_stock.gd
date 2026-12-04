extends RefCounted
## Pneus limitados do torneio: num torneio de N pistas cada piloto recebe N jogos de cada composto
## de seco (macio, médio e duro) para o torneio inteiro. O que sobra de uma pista vale nas outras.
##
## * O estoque de um piloto é [macios, médios, duros]; lista vazia = sem limite (fora de torneio).
## * O pneu de chuva não tem limite (e só serve na chuva).
## * Um jogo é gasto no momento da largada (o composto que está no carro quando as luzes apagam) e
##   a cada jogo novo colocado num pit stop. Até a largada o piloto troca à vontade sem gastar.
## * Composto sem jogos não pode ser escolhido (aparece como esgotado no grid e no box).
## * Para ninguém ficar sem opção de seco: com os três compostos esgotados, o piloto ainda pode
##   colocar um jogo de médios USADO (começa com USED_WEAR de desgaste), quantas vezes precisar.
## * Quem entra num torneio já começado recebe um jogo de cada composto por pista que ainda falta.
## * Os bots não têm estoque: a estratégia deles usa no máximo um jogo de cada composto por corrida,
##   o que já cabe no limite.
##
## Online quem guarda e confere é o servidor (GameServer: room["tour"]["tyres"], por conta; a
## corrida trabalha numa cópia e o servidor grava o que sobrou quando ela termina, então uma corrida
## recomeçada por votação devolve os jogos). O cliente recebe o estoque na largada, a cada mudança
## (evento "tyres") e no placar do torneio.
##
## Sem class_name: quem usa carrega com preload.

const SOFT := 0
const MEDIUM := 1
const HARD := 2
const WET := 4
## Compostos que o piloto escolhe, na ordem dos cartões do seletor.
const CHOICES := [SOFT, MEDIUM, HARD, WET]
## Jogo usado (quando os três compostos de seco acabaram): composto e desgaste inicial (0 a 1).
const USED_COMPOUND := MEDIUM
const USED_WEAR := 0.4


## Estoque de quem começa um torneio com `tracks` pistas pela frente.
static func new_stock(tracks: int) -> Array:
	var n := maxi(tracks, 1)
	return [n, n, n]


## Estoque válido a partir de um dado recebido ([] = sem limite).
static func clean(stock: Variant) -> Array:
	if not stock is Array or (stock as Array).size() != 3:
		return []
	var out := []
	for v: Variant in stock:
		out.append(clampi(int(v) if (v is int or v is float) else 0, 0, 99))
	return out


static func limited(stock: Array) -> bool:
	return stock.size() == 3


static func is_dry(compound: int) -> bool:
	return compound >= SOFT and compound <= HARD


## Jogos que restam do composto (-1 = sem limite: chuva, ou fora de torneio).
static func left(stock: Array, compound: int) -> int:
	if not limited(stock) or not is_dry(compound):
		return -1
	return int(stock[compound])


## Os três compostos de seco acabaram?
static func all_out(stock: Array) -> bool:
	return limited(stock) and int(stock[SOFT]) <= 0 and int(stock[MEDIUM]) <= 0 and int(stock[HARD]) <= 0


## Colocar este composto agora seria o jogo usado (sem gastar estoque)?
static func is_used_set(stock: Array, compound: int) -> bool:
	return all_out(stock) and compound == USED_COMPOUND


## O piloto pode escolher este composto?
static func can_use(stock: Array, compound: int) -> bool:
	if compound == WET:
		return true
	if not is_dry(compound):
		return false
	if not limited(stock):
		return true
	return int(stock[compound]) > 0 or is_used_set(stock, compound)


## Gasta um jogo do composto (largada ou pit stop). Devolve o desgaste com que o jogo começa:
## 0 para um jogo novo, USED_WEAR para o jogo usado.
static func spend(stock: Array, compound: int) -> float:
	if not limited(stock) or not is_dry(compound):
		return 0.0
	if int(stock[compound]) > 0:
		stock[compound] = int(stock[compound]) - 1
		return 0.0
	return USED_WEAR


## O composto a usar quando o desejado não pode: o próprio, se pode; senão o melhor disponível
## para a pista (seca ou molhada). Sempre devolve um composto que can_use aceita.
static func pick(stock: Array, wanted: int, wet: bool) -> int:
	if can_use(stock, wanted):
		return wanted
	if wet:
		return WET
	# Seco: o mais próximo do desejado entre os que restam (médio primeiro, depois duro e macio)
	for c: int in [MEDIUM, HARD, SOFT]:
		if can_use(stock, c):
			return c
	return USED_COMPOUND


## Texto do estoque para listas e placares: "Macio 2 · Médio 1 · Duro 3".
static func text(stock: Array) -> String:
	if not limited(stock):
		return ""
	return "Macio %d · Médio %d · Duro %d" % [int(stock[SOFT]), int(stock[MEDIUM]), int(stock[HARD])]
