extends RefCounted
## Clima da corrida: um eixo próprio, ao lado do horário e do ambiente (combina com qualquer um).
##
## A opção escolhida (corrida local, sala online, cada pista do torneio) é uma de Setting:
## * AUTO ("Padrão"): qualquer corrida tem RAIN_CHANCE (10%) de chance de chover;
## * RAIN ("Chuva"): chove sempre.
## O resultado do sorteio (chove ou não nesta corrida) fica em RaceSettings.rain no jogo local e no
## RaceManager.rain em qualquer modo; em rede quem sorteia é o servidor e todos recebem o mesmo.
##
## Pistas onde chuva não faz sentido ficam fora do sorteio e da opção (NO_RAIN): a Atlantis Abyss é
## debaixo d'água, a Sky Aerobase fica acima das nuvens e a Rainbow Raceway é feita de nuvens.
##
## Na chuva (wet = 1 no carro, F1Car.track_wet):
## * os compostos de seco perdem bastante aderência (GRIP_WET) e não esquentam; o pneu de chuva é
##   claramente o melhor;
## * no seco o pneu de chuva é lento, esquenta demais e se gasta depressa (DRY_HEAT, DRY_WEAR);
## * os bots largam e param com o pneu de chuva e têm o ritmo recalculado pela aderência, com folga (BOT_PACE; RaceManager._update_bot_tyres).
## O pneu de chuva não tem limite de jogos no torneio (scripts/net/tyre_stock.gd).
##
## Sem class_name: quem usa carrega com preload.

enum Setting { AUTO, RAIN }

const NAMES := ["Padrão (10% de chance de chuva)", "Chuva"]
const SHORT_NAMES := ["Padrão", "Chuva"]
## Chance de chover numa corrida com o clima no padrão.
const RAIN_CHANCE := 0.1
## Pistas sem chuva (ids de RaceSettings.TRACKS).
const NO_RAIN := ["atlantis_abyss", "sky_aerobase", "rainbow_raceway"]

## Aderência na pista molhada, por composto (CarConfig.TyreCompound: macio, médio, duro,
## intermediário, chuva): multiplica a aderência do pneu. Com os valores do composto no seco
## (CarConfig.COMPOUND_GRIP), na chuva ficam: macio 0,66, médio 0,61, duro 0,56 e chuva 0,87 de um
## jogo de médios no seco.
const GRIP_WET := [0.62, 0.61, 0.59, 1.0, 1.12]
## Na chuva a água esfria o pneu: resfriamento multiplicado e temperatura do asfalto (°C).
const WET_COOLING := 1.5
const WET_AMBIENT := 24.0
## Pneu de chuva (e intermediário) no seco: esquenta tanto a mais e se gasta tanto a mais.
const DRY_HEAT := 2.4
const DRY_WEAR := 2.2
## Pneu de chuva (e intermediário) na pista molhada: a água poupa a borracha, e o desgaste é esta
## fração do que o mesmo esforço daria (dura mais ou menos como um duro no seco).
const WET_TRACK_WEAR := 0.55
## Folga dos bots na chuva: o perfil de velocidade deles usa esta fração da aderência que os pneus
## têm (freiam um pouco antes e contornam um pouco mais devagar do que a pista molhada permite).
const BOT_PACE := 0.95


## A pista pode ter chuva?
static func allows(track_id: String) -> bool:
	return not track_id in NO_RAIN


## Opção válida para a pista: fora da faixa vira o padrão; pista sem chuva fica sempre no padrão.
static func clean(setting: Variant, track_id := "") -> int:
	var s := clampi(int(setting) if (setting is int or setting is float) else 0, 0, Setting.size() - 1)
	return s if track_id == "" or allows(track_id) else Setting.AUTO


## Chove? `roll` é um número sorteado de 0 a 1 (abaixo de RAIN_CHANCE = chuva no padrão).
static func resolve(setting: int, track_id: String, roll: float) -> bool:
	if not allows(track_id):
		return false
	if setting == Setting.RAIN:
		return true
	return roll < RAIN_CHANCE


## Sorteia o clima de uma corrida (com `rng` para sorteios que se repetem; sem ele, o global).
static func draw(setting: int, track_id: String, rng: RandomNumberGenerator = null) -> bool:
	return resolve(setting, track_id, rng.randf() if rng else randf())


## Texto curto do clima escolhido para uma pista ("Padrão", "Chuva" ou "Sem chuva" onde não chove).
static func label(setting: int, track_id: String) -> String:
	if not allows(track_id):
		return "Sem chuva"
	return SHORT_NAMES[clampi(setting, 0, SHORT_NAMES.size() - 1)]


## O composto é de pista molhada (chuva ou intermediário)?
static func is_wet_tyre(compound: int) -> bool:
	return compound == CarConfig.TyreCompound.WET or compound == CarConfig.TyreCompound.INTERMEDIATE


## Multiplicador da aderência do pneu pelo estado da pista (`wet` de 0 a 1).
static func surface_grip(compound: int, wet: float) -> float:
	return lerpf(1.0, float(GRIP_WET[clampi(compound, 0, GRIP_WET.size() - 1)]), clampf(wet, 0.0, 1.0))


## Aderência do composto novo e na temperatura certa, em relação a um jogo de médios no seco.
static func compound_pace(compound: int, wet: float) -> float:
	var c := clampi(compound, 0, GRIP_WET.size() - 1)
	return float(CarConfig.COMPOUND_GRIP[c]) * surface_grip(c, wet)


## Melhor composto para largar/parar no estado da pista, entre os permitidos (`allowed` vazio = todos).
static func best_compound(wet: float, allowed: Array = []) -> int:
	var options: Array = allowed if not allowed.is_empty() else [CarConfig.TyreCompound.SOFT, CarConfig.TyreCompound.MEDIUM,
		CarConfig.TyreCompound.HARD, CarConfig.TyreCompound.WET]
	var best := int(options[0])
	for c: int in options:
		if compound_pace(c, wet) > compound_pace(best, wet):
			best = c
	return best
