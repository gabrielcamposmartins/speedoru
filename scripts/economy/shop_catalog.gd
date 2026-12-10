class_name ShopCatalog
extends RefCounted
## Catálogo da economia (mesmo modelo de negócio do Pokeru, sem dinheiro real):
##
## * Moeda única: créditos, ganhos correndo (conta nova começa com 10.000).
## * Ticket = um giro numa roleta (2.500 créditos). Sem estoque, sem pacote, sem giro de 10, sem
##   desconto: cada giro é uma cobrança. Duas roletas temáticas, cada peça mora numa só.
## * As roletas sorteiam PEÇAS de desempenho, DECALQUES, as cores de luz (BRILHO DO BOOST e NEON),
##   RASTROS DE PARTÍCULAS (a aura: o carro solta bolhas, estrelas, fogo no chão…: CarParticles), os
##   EFEITOS EXTRAS (fogo de escapamento e raios, que aparecem nas trocas de marcha e no limite do
##   giro, na cor que o jogador escolher entre as de FX_COLORS: car_extra_fx.gd), os SONS do pedir
##   passagem (buzinas) e os ÍCONES e BANNERS do card de jogador (o cartão que aparece nas salas
##   online; arte desenhada em código: CardArt).
##   As outras cores (carro, capacete, macacão, rodas) são livres no Estúdio; as pinturas prontas
##   (PAINTS) são atalhos grátis.
## * Cada giro sorteia um DEGRAU de raridade com fatia fixa (RARITIES) e, dentro dele, uma peça
##   com chance igual. Sem pity, sem garantia: cada giro é independente.
## * Repetida vira créditos: 30% do preço de tabela (DUP_FRACTION). O giro nunca sai vazio.
## * O que vem com a conta (FREE) fica fora do sorteio. As paletas da interface vêm todas com o
##   jogo (só se troca, em Configurações).
## * A loja vende só tickets. Nenhum cosmético se compra diretamente.
## A Galeria e a Loja mostram as chances lidas daqui, as mesmas que o sorteio usa.

const CURRENCY := "créditos"
const START_CREDITS := 10000
const TICKET_PRICE := 2500
const DUP_FRACTION := 0.3

## Recompensa por volta completada, por dificuldade dos bots (fácil, médio, difícil, mista):
## 10 voltas = 2.000 / 3.000 / 4.000.
const REWARD_PER_LAP := [200, 300, 400, 300]

enum Rarity { COMMON, UNCOMMON, RARE, EPIC, LEGENDARY }
const RARITY_NAMES := ["Comum", "Incomum", "Raro", "Épico", "Lendário"]
## Fatia fixa de cada degrau (soma 100%).
const RARITY_WEIGHTS := [55.5, 26.0, 10.0, 6.0, 2.5]
const RARITY_COLORS := [Color("9aa4b2"), Color("3dfc9a"), Color("2f9bff"), Color("b14dff"), Color("ffb000")]
## Preço de tabela (base) por degrau; a devolução de repetida é 30% disso × multiplicador do tipo.
const RARITY_PRICE := [2000, 3000, 4500, 7000, 12000]

## Tipos colecionáveis (ordem da Galeria): [id, nome, multiplicador de preço].
const TYPES := [
	["part", "Peças", 1.2],
	["kit", "Body kits", 2.0],
	["decal", "Decalques", 1.0],
	["boost", "Brilho do boost", 1.0],
	["neon", "Neon", 1.1],
	["trail", "Aura", 1.3],
	["fx", "Efeitos extras", 1.3],
	["signal", "Sons", 1.2],
	["title", "Títulos", 1.5],
	["icon", "Ícones do card", 0.8],
	["banner", "Banners do card", 0.9],
]
## Campos de cor que só aceitam cores ganhas (itens desses tipos); os outros são livres.
const GACHA_COLORS := ["boost", "neon"]

const ROULETTES := {
	"neon": {"name": "Roleta Neon", "theme": "luz fria, sakura, cometa, raios e peças leves", "color": Color("05d9e8")},
	"inferno": {"name": "Roleta Dragão", "theme": "dragões, fogo no chão, garras, asas traseiras e rodas", "color": Color("ff4d2d")},
	# Não é vendida: prêmios de conquistas, do prêmio semanal das missões e da roleta do vencedor
	"exclusive": {"name": "Exclusivos", "theme": "conquistas, missões da semana e roleta do vencedor", "color": Color("ffd84d"), "hidden": true},
}

## Itens que saíram do catálogo: créditos devolvidos (uma vez) a quem tinha.
## As faíscas viraram efeito de todo carro (frenagem forte), fora da loja.
const RETIRED := {"trail_sparks": 780}

## Roleta do vencedor (fim de corrida online, 1º lugar): [prêmio, fatia %, créditos]. O servidor
## sorteia; a roleta da tela final desenha as mesmas fatias.
const WINNER_WHEEL := [["exclusive", 5.0, 0], ["credits", 50.0, 500], ["credits", 30.0, 1000], ["ticket", 15.0, 0]]
## Créditos no lugar do exclusivo quando a conta já tem todos.
const WINNER_ALL_OWNED := 2000


## Fatia da roleta do vencedor para um número uniforme em [0, 1).
static func winner_slice(roll: float) -> int:
	var x := roll * 100.0
	var acc := 0.0
	for k in WINNER_WHEEL.size():
		acc += float(WINNER_WHEEL[k][1])
		if x < acc:
			return k
	return WINNER_WHEEL.size() - 1


## Prêmios exclusivos sorteáveis (roleta do vencedor e prêmio da semana). A Sirene não entra: só
## sai pela conquista Interceptor.
const EXCLUSIVE_POOL := ["part_rear_wing_royal", "part_nose_lance", "title_storm", "title_phantom", "title_sovereign"]

## Pinturas prontas (grátis): combinações de três cores aplicadas de uma vez. As cores do carro são
## livres; as pinturas são só atalhos.
const PAINTS := {
	"livery_akane": {"name": "Akane Racing", "colors": ["d81e2c", "f1f2f6", "12a4e8"]},
	"livery_aurora": {"name": "Aurora Boreal", "colors": ["00e5c0", "1a1446", "ff3dd8"]},
	"livery_yume": {"name": "Yume Sakura", "colors": ["ffb7d5", "ffffff", "ff4f9a"]},
	"livery_glacial": {"name": "Glacial", "colors": ["bfe9ff", "0b2a4a", "5ff3ff"]},
	"livery_tokyo": {"name": "Céu de Tóquio", "colors": ["2f7bff", "f5f7ff", "ff2a6d"]},
	"livery_jade": {"name": "Jade", "colors": ["00a86b", "f2fff8", "0b3d2e"]},
	"livery_daylight": {"name": "Luz do dia", "colors": ["fff4c2", "2b2b2b", "ffb000"]},
	"livery_lavender": {"name": "Lavanda", "colors": ["b9a3ff", "2a1f4f", "ffffff"]},
	"livery_mint": {"name": "Menta", "colors": ["98ffcf", "1b3b33", "0bd9a6"]},
	"livery_pool": {"name": "Azul piscina", "colors": ["1ec8ff", "ffffff", "0a3d62"]},
	"livery_ice_white": {"name": "Branco gelo", "colors": ["f4f8ff", "9fb3c8", "2f7bff"]},
	"livery_classic_blue": {"name": "Azul clássico", "colors": ["1e4fd8", "ffffff", "ffd21f"]},
	"livery_clear_sky": {"name": "Céu limpo", "colors": ["8fd3ff", "1b2a41", "ffffff"]},
	"livery_crimson_dragon": {"name": "Dragão Carmesim", "colors": ["8b0000", "111111", "ffb000"]},
	"livery_eclipse": {"name": "Eclipse", "colors": ["0b0b10", "3a0ca3", "ff2d55"]},
	"livery_ember": {"name": "Brasa", "colors": ["ff4500", "1a1a1a", "ffd166"]},
	"livery_midnight": {"name": "Meia-noite", "colors": ["0d1b2a", "e0e1dd", "c1121f"]},
	"livery_bordeaux": {"name": "Bordô", "colors": ["7a1023", "f3e9dc", "d4af37"]},
	"livery_titanium": {"name": "Titânio", "colors": ["8a8f98", "1c1c1c", "ff5a1f"]},
	"livery_graphite": {"name": "Grafite", "colors": ["2b2d33", "ff3b30", "f2f2f2"]},
	"livery_volcano": {"name": "Laranja vulcão", "colors": ["ff7a00", "202020", "ffffff"]},
	"livery_wine": {"name": "Vinho", "colors": ["5a0f2e", "f2d0a4", "ff6b6b"]},
	"livery_classic_red": {"name": "Vermelho clássico", "colors": ["c8102e", "ffffff", "1a1a1a"]},
	"livery_matte_black": {"name": "Preto fosco", "colors": ["1c1c1c", "8a8a8a", "e10600"]},
	"livery_steel": {"name": "Cinza aço", "colors": ["6b7280", "111827", "f97316"]},
}
const DEFAULT_PAINT := "livery_akane"
## Pinturas dos body kits, exclusivas de quem tem o kit (o item "kit_<nome>"): as três cores do carro de
## referência de cada kit. Aplicadas com o esquema Clássico, caem nos mesmos lugares que na referência —
## as peças do kit já são pintadas assim (cor 1 no corpo, cor 2 e cor 3 onde a referência as tem). Marcas,
## adesivos e texturas ficam de fora. (as mesmas cores das prévias: SET_COLORS em build_f1_car.py e
## tests/capture_parts.gd)
const KIT_PAINTS := {
	"livery_kit_vega": {"name": "Vega", "kit": "vega", "colors": ["e97aa2", "fbdcec", "4fd9a3"]},
	"livery_kit_sirius": {"name": "Sirius", "kit": "sirius", "colors": ["3f5fe0", "eef3f8", "f0502a"]},
	"livery_kit_altair": {"name": "Altair", "kit": "altair", "colors": ["6cbfe2", "1d3a52", "c6ee1a"]},
	"livery_kit_spica": {"name": "Spica", "kit": "spica", "colors": ["f3f0e6", "cfcec8", "a7a59d"]},
	"livery_kit_antares": {"name": "Antares", "kit": "antares", "colors": ["a48bd6", "f1e9f6", "e0458f"]},
	"livery_kit_capella": {"name": "Capella", "kit": "capella", "colors": ["3f9a48", "1b1d1c", "ecd24a"]},
	"livery_kit_rigel": {"name": "Rigel", "kit": "rigel", "colors": ["3f6b5a", "1c3a31", "8fe3a8"]},
	"livery_kit_polaris": {"name": "Polaris", "kit": "polaris", "colors": ["d5303f", "efece4", "ffd21f"]},
}


## Item do body kit dono de uma pintura exclusiva ("" = não é pintura de kit).
static func paint_kit(id: String) -> String:
	return "kit_" + str(KIT_PAINTS[id]["kit"]) if KIT_PAINTS.has(id) else ""

## Cores de opção dos efeitos que têm cor — os efeitos extras (itens "fx") e a aura Raios no chão (o
## item é o efeito e a cor se escolhe no Estúdio): efeito -> [[nome, cor], …]; a primeira é a padrão.
const BOLT_COLORS := [["Azul elétrico", "8fd8ff"], ["Violeta", "b48cff"], ["Amarelo", "ffe14d"], ["Vermelho", "ff5a4d"],
	["Verde", "5dff9a"], ["Rosa", "ff7ad9"], ["Laranja", "ffa23d"], ["Branco", "ffffff"]]
const FX_COLORS := {
	"exhaust_fire": [["Chama", "ff7a1a"], ["Azul", "3a8dff"], ["Roxo", "b14dff"], ["Verde", "3dff7a"], ["Rosa", "ff4fa3"],
		["Vermelho", "ff2a2a"], ["Dourado", "ffd23d"], ["Gelo", "c8f4ff"]],
	"lightning": BOLT_COLORS,
	# (aura, id do CarParticles: os raios no chão, com as mesmas cores dos Raios)
	"volt": BOLT_COLORS,
}


## Cores de opção de um efeito ([[nome, cor], …]; vazio = o efeito não tem cor para escolher).
static func fx_colors(effect: String) -> Array:
	return FX_COLORS.get(effect, [])


## Cor de um efeito extra: a pedida ("rrggbb"), se for uma das opções dele; senão a padrão.
static func fx_color(effect: String, wanted: String) -> Color:
	var options := fx_colors(effect)
	if options.is_empty():
		return Color.WHITE
	if Color.html_is_valid(wanted):
		for o: Array in options:
			if Color(str(o[1])).to_html(false) == Color(wanted).to_html(false):
				return Color(str(o[1]))
	return Color(str(options[0][1]))


## Sugestões de cor por campo (nome, cor) — o seletor do Estúdio aceita qualquer cor (boost e neon
## não: só as cores ganhas).
const COLOR_SUGGESTIONS := {
	"helmet": [["Amarelo Akane", "ffd21f"], ["Cristal", "9ff0ff"], ["Flor de cerejeira", "ffc1e3"], ["Céu", "6ec6ff"], ["Lilás", "c8a2ff"], ["Branco", "f5f5f5"], ["Azul", "2f6bff"], ["Ouro", "d4af37"], ["Obsidiana", "1a1a1f"], ["Laranja", "ff8c1a"], ["Vermelho", "e01e37"], ["Preto", "101010"], ["Carmim", "c8102e"]],
	"suit": [["Vermelho Akane", "d81e2c"], ["Céu noturno", "1d2b64"], ["Gelo", "dff6ff"], ["Rosa", "ff8fc7"], ["Azul-marinho", "1b2a6b"], ["Branco", "f2f2f2"], ["Bordô", "6d0f1f"], ["Preto", "161616"], ["Laranja", "ff7a1a"], ["Cinza", "5b5f66"], ["Vermelho", "b5121b"]],
	"rim": [["Grafite escuro", "1b1c22"], ["Prata polida", "c9d2e0"], ["Branco perolado", "f4f1ea"], ["Azul elétrico", "1f6bff"], ["Rosa", "ff6fb5"], ["Grafite", "3a3d46"], ["Ouro", "c9a227"], ["Cobre", "b87333"], ["Vermelho", "c1121f"], ["Bronze", "8c6239"], ["Preto", "0e0e10"]],
}
## Cor padrão de cada campo (conta nova). Neon: nenhum (desligado até ganhar um).
const DEFAULT_COLORS := {"helmet": "ffd21f", "suit": "d81e2c", "rim": "1b1c22", "boost": "38f2ff", "neon": ""}

## Itens que vêm com a conta (fora do sorteio): os decalques básicos e o boost ciano.
const FREE := {
	"boost_akane": {"type": "boost", "name": "Ciano", "color": "38f2ff"},
	"decal_estrela": {"type": "decal", "name": "Estrela", "decal": "estrela"},
	"decal_alvo": {"type": "decal", "name": "Disco de número", "decal": "alvo"},
	"icon_helmet": {"type": "icon", "name": "Capacete", "art": "helmet"},
	"banner_grid": {"type": "banner", "name": "Grade neon", "art": "grid"},
}
## Ícone e banner do card de quem não escolheu nenhum.
const DEFAULT_ICON := "icon_helmet"
const DEFAULT_BANNER := "banner_grid"

## Itens das roletas: id -> {type, name, rarity, roulette, (slot+variant | decal | color)}.
## Peças de desempenho trocam uma coisa por outra (nunca são melhores em tudo).
## Body kits: as oito peças de cada kit (um por carro de referência; veja "O carro" no README). Um item do
## tipo "kit" é o carro inteiro: quem ganha um ganha também as oito peças dele (PlayerProfile._give).
const KITS := {
	"vega": {"nose": "pointed", "front_wing": "gull", "fender_front": "petals", "sidepods": "gills", "halo": "winged", "engine_cover": "twin_airbox", "fender_rear": "petals", "rear_wing": "lowdf"},
	"sirius": {"nose": "hammer", "front_wing": "biplane", "fender_front": "sirius", "sidepods": "bulge", "halo": "crown", "engine_cover": "sharkfin", "fender_rear": "sirius", "rear_wing": "dragon"},
	"altair": {"nose": "duckbill", "front_wing": "bat", "fender_front": "shell", "sidepods": "slim", "halo": "ribbed", "engine_cover": "spine", "fender_rear": "shell", "rear_wing": "omega"},
	"spica": {"nose": "drill", "front_wing": "ring", "fender_front": "drop", "sidepods": "periscope", "halo": "horned", "engine_cover": "twing", "fender_rear": "drop", "rear_wing": "highdf"},
	"antares": {"nose": "tusks", "front_wing": "scales", "fender_front": "ribbon", "sidepods": "jet", "halo": "antares", "engine_cover": "antares", "fender_rear": "ribbon", "rear_wing": "twin"},
	"capella": {"nose": "dragon_snout", "front_wing": "delta", "fender_front": "wave", "sidepods": "vents", "halo": "capella", "engine_cover": "exhaust", "fender_rear": "wave", "rear_wing": "blade"},
	"rigel": {"nose": "shark", "front_wing": "lowdf", "fender_front": "rigel", "sidepods": "scales", "halo": "rigel", "engine_cover": "scales", "fender_rear": "rigel", "rear_wing": "phoenix"},
	"polaris": {"nose": "polaris", "front_wing": "polaris", "fender_front": "polaris", "sidepods": "polaris", "halo": "polaris", "engine_cover": "horns", "fender_rear": "polaris", "rear_wing": "butterfly"},
}

const ITEMS := {
	# --- Body kits: o carro inteiro de um kit (todos lendários; metade em cada roleta) ----------
	"kit_vega": {"type": "kit", "name": "Body kit Vega", "rarity": 4, "roulette": "neon", "kit": "vega"},
	"kit_sirius": {"type": "kit", "name": "Body kit Sirius", "rarity": 4, "roulette": "inferno", "kit": "sirius"},
	"kit_altair": {"type": "kit", "name": "Body kit Altair", "rarity": 4, "roulette": "neon", "kit": "altair"},
	"kit_spica": {"type": "kit", "name": "Body kit Spica", "rarity": 4, "roulette": "inferno", "kit": "spica"},
	"kit_antares": {"type": "kit", "name": "Body kit Antares", "rarity": 4, "roulette": "neon", "kit": "antares"},
	"kit_capella": {"type": "kit", "name": "Body kit Capella", "rarity": 4, "roulette": "inferno", "kit": "capella"},
	"kit_rigel": {"type": "kit", "name": "Body kit Rigel", "rarity": 4, "roulette": "neon", "kit": "rigel"},
	"kit_polaris": {"type": "kit", "name": "Body kit Polaris", "rarity": 4, "roulette": "inferno", "kit": "polaris"},
	# --- Roleta Neon -------------------------------------------------------------
	"part_front_wing_lowdf": {"type": "part", "name": "Asa dianteira Rigel", "rarity": 3, "roulette": "neon", "slot": "front_wing", "variant": "lowdf"},
	"part_nose_pointed": {"type": "part", "name": "Bico Vega", "rarity": 3, "roulette": "neon", "slot": "nose", "variant": "pointed"},
	"part_sidepods_slim": {"type": "part", "name": "Sidepods Altair", "rarity": 2, "roulette": "neon", "slot": "sidepods", "variant": "slim"},
	"decal_sakura": {"type": "decal", "name": "Sakura", "rarity": 4, "roulette": "neon", "decal": "sakura"},
	"decal_asas": {"type": "decal", "name": "Asas", "rarity": 3, "roulette": "neon", "decal": "asas"},
	"decal_cometa": {"type": "decal", "name": "Cometa", "rarity": 2, "roulette": "neon", "decal": "cometa"},
	"decal_coracao": {"type": "decal", "name": "Coração", "rarity": 1, "roulette": "neon", "decal": "coracao"},
	"decal_onda": {"type": "decal", "name": "Onda", "rarity": 1, "roulette": "neon", "decal": "onda"},
	"decal_listras": {"type": "decal", "name": "Listras de velocidade", "rarity": 0, "roulette": "neon", "decal": "listras"},
	"decal_raio": {"type": "decal", "name": "Raio", "rarity": 0, "roulette": "neon", "decal": "raio"},
	"boost_hyperlight": {"type": "boost", "name": "Hiperluz", "rarity": 4, "roulette": "neon", "color": "f0f8ff"},
	"neon_aurora": {"type": "neon", "name": "Aurora", "rarity": 4, "roulette": "neon", "color": "3dffb5"},
	"boost_ice": {"type": "boost", "name": "Gelo", "rarity": 2, "roulette": "neon", "color": "7df9ff"},
	"neon_cyan": {"type": "neon", "name": "Ciano", "rarity": 2, "roulette": "neon", "color": "00e5ff"},
	"boost_hot_pink": {"type": "boost", "name": "Rosa choque", "rarity": 1, "roulette": "neon", "color": "ff3d9a"},
	"neon_sakura": {"type": "neon", "name": "Sakura", "rarity": 1, "roulette": "neon", "color": "ff3dd8"},
	"boost_violet": {"type": "boost", "name": "Violeta", "rarity": 0, "roulette": "neon", "color": "b14dff"},
	"part_sidepods_jet": {"type": "part", "name": "Sidepods Antares", "rarity": 4, "roulette": "neon", "slot": "sidepods", "variant": "jet"},
	"part_front_wing_gull": {"type": "part", "name": "Asa dianteira Vega", "rarity": 3, "roulette": "neon", "slot": "front_wing", "variant": "gull"},
	"part_rim_turbine": {"type": "part", "name": "Rodas Turbina", "rarity": 2, "roulette": "neon", "slot": "rim", "variant": "turbine"},
	"part_halo_winged": {"type": "part", "name": "Canopy Vega", "rarity": 2, "roulette": "neon", "slot": "halo", "variant": "winged"},
	"part_nose_duckbill": {"type": "part", "name": "Bico Altair", "rarity": 1, "roulette": "neon", "slot": "nose", "variant": "duckbill"},
	"part_engine_cover_twing": {"type": "part", "name": "Cobertura do motor Spica", "rarity": 1, "roulette": "neon", "slot": "engine_cover", "variant": "twing"},
	"part_mirrors_bullet": {"type": "part", "name": "Retrovisores Cápsula", "rarity": 0, "roulette": "neon", "slot": "mirrors", "variant": "bullet"},
	"part_rear_wing_butterfly": {"type": "part", "name": "Asa traseira Polaris", "rarity": 4, "roulette": "neon", "slot": "rear_wing", "variant": "butterfly"},
	"part_front_wing_ring": {"type": "part", "name": "Asa dianteira Spica", "rarity": 3, "roulette": "neon", "slot": "front_wing", "variant": "ring"},
	"part_rear_wing_omega": {"type": "part", "name": "Asa traseira Altair", "rarity": 3, "roulette": "neon", "slot": "rear_wing", "variant": "omega"},
	"part_nose_hammer": {"type": "part", "name": "Bico Sirius", "rarity": 2, "roulette": "neon", "slot": "nose", "variant": "hammer"},
	"part_front_wing_delta": {"type": "part", "name": "Asa dianteira Capella", "rarity": 2, "roulette": "neon", "slot": "front_wing", "variant": "delta"},
	"part_sidepods_periscope": {"type": "part", "name": "Sidepods Spica", "rarity": 2, "roulette": "neon", "slot": "sidepods", "variant": "periscope"},
	"part_engine_cover_twin_airbox": {"type": "part", "name": "Cobertura do motor Vega", "rarity": 2, "roulette": "neon", "slot": "engine_cover", "variant": "twin_airbox"},
	"part_nose_drill": {"type": "part", "name": "Bico Spica", "rarity": 1, "roulette": "neon", "slot": "nose", "variant": "drill"},
	"part_sidepods_vents": {"type": "part", "name": "Sidepods Capella", "rarity": 1, "roulette": "neon", "slot": "sidepods", "variant": "vents"},
	"part_engine_cover_exhaust": {"type": "part", "name": "Cobertura do motor Capella", "rarity": 1, "roulette": "neon", "slot": "engine_cover", "variant": "exhaust"},
	"part_halo_airfoil": {"type": "part", "name": "Aeroscreen", "rarity": 1, "roulette": "neon", "slot": "halo", "variant": "airfoil"},
	"part_mirrors_fin": {"type": "part", "name": "Retrovisores Aleta", "rarity": 1, "roulette": "neon", "slot": "mirrors", "variant": "fin"},
	"part_rim_mesh": {"type": "part", "name": "Rodas Hexa", "rarity": 1, "roulette": "neon", "slot": "rim", "variant": "mesh"},
	"part_halo_ribbed": {"type": "part", "name": "Canopy Altair", "rarity": 0, "roulette": "neon", "slot": "halo", "variant": "ribbed"},
	"part_mirrors_eye": {"type": "part", "name": "Retrovisores Câmera", "rarity": 0, "roulette": "neon", "slot": "mirrors", "variant": "eye"},
	"part_rim_disc": {"type": "part", "name": "Rodas Disco aero", "rarity": 0, "roulette": "neon", "slot": "rim", "variant": "disc"},
	"part_fender_rear_rigel": {"type": "part", "name": "Cobertura traseira Rigel", "rarity": 2, "roulette": "neon", "slot": "fender_rear", "variant": "rigel"},
	"part_fender_rear_sirius": {"type": "part", "name": "Cobertura traseira Sirius", "rarity": 2, "roulette": "neon", "slot": "fender_rear", "variant": "sirius"},
	"part_fender_front_sirius": {"type": "part", "name": "Cobertura dianteira Sirius", "rarity": 2, "roulette": "neon", "slot": "fender_front", "variant": "sirius"},
	"part_halo_capella": {"type": "part", "name": "Canopy Capella", "rarity": 3, "roulette": "neon", "slot": "halo", "variant": "capella"},
	"part_halo_antares": {"type": "part", "name": "Canopy Antares", "rarity": 2, "roulette": "neon", "slot": "halo", "variant": "antares"},
	"part_engine_cover_antares": {"type": "part", "name": "Cobertura do motor Antares", "rarity": 2, "roulette": "neon", "slot": "engine_cover", "variant": "antares"},
	"part_fender_front_petals": {"type": "part", "name": "Cobertura dianteira Vega", "rarity": 4, "roulette": "neon", "slot": "fender_front", "variant": "petals"},
	"part_fender_front_shell": {"type": "part", "name": "Cobertura dianteira Altair", "rarity": 3, "roulette": "neon", "slot": "fender_front", "variant": "shell"},
	"part_fender_rear_wave": {"type": "part", "name": "Cobertura traseira Capella", "rarity": 3, "roulette": "neon", "slot": "fender_rear", "variant": "wave"},
	"part_fender_front_drop": {"type": "part", "name": "Cobertura dianteira Spica", "rarity": 2, "roulette": "neon", "slot": "fender_front", "variant": "drop"},
	"part_fender_rear_ribbon": {"type": "part", "name": "Cobertura traseira Antares", "rarity": 1, "roulette": "neon", "slot": "fender_rear", "variant": "ribbon"},
	# (os Raios eram aura e viraram efeito extra: o id antigo fica, está nos perfis e no servidor)
	"trail_lightning": {"type": "fx", "name": "Raios", "rarity": 4, "roulette": "neon", "effect": "lightning"},
	"signal_horn": {"type": "signal", "name": "Buzina clássica", "rarity": 1, "roulette": "neon", "signal": "horn"},
	"trail_sakura": {"type": "trail", "name": "Pétalas de sakura", "rarity": 3, "roulette": "neon", "effect": "sakura"},
	"trail_stars": {"type": "trail", "name": "Estrelinhas", "rarity": 2, "roulette": "neon", "effect": "stars"},
	"trail_bubbles": {"type": "trail", "name": "Bolhas de sabão", "rarity": 1, "roulette": "neon", "effect": "bubbles"},
	"trail_snow": {"type": "trail", "name": "Flocos de neve", "rarity": 0, "roulette": "neon", "effect": "snow"},
	"trail_rainbow": {"type": "trail", "name": "Arco-íris", "rarity": 3, "roulette": "neon", "effect": "rainbow"},
	"trail_volt": {"type": "trail", "name": "Raios no chão", "rarity": 4, "roulette": "neon", "effect": "volt"},
	"icon_star": {"type": "icon", "name": "Estrela", "rarity": 0, "roulette": "neon", "art": "star"},
	"icon_bolt": {"type": "icon", "name": "Raio", "rarity": 0, "roulette": "neon", "art": "bolt"},
	"icon_moon": {"type": "icon", "name": "Lua", "rarity": 1, "roulette": "neon", "art": "moon"},
	"icon_cat": {"type": "icon", "name": "Gatinho", "rarity": 1, "roulette": "neon", "art": "cat"},
	"icon_sakura": {"type": "icon", "name": "Flor de cerejeira", "rarity": 2, "roulette": "neon", "art": "sakura"},
	"icon_comet": {"type": "icon", "name": "Cometa", "rarity": 2, "roulette": "neon", "art": "comet"},
	"icon_ghost": {"type": "icon", "name": "Fantasminha", "rarity": 3, "roulette": "neon", "art": "ghost"},
	"icon_gem": {"type": "icon", "name": "Diamante", "rarity": 4, "roulette": "neon", "art": "gem"},
	"banner_stripes": {"type": "banner", "name": "Listras neon", "rarity": 0, "roulette": "neon", "art": "stripes"},
	"banner_waves": {"type": "banner", "name": "Ondas", "rarity": 1, "roulette": "neon", "art": "waves"},
	"banner_city": {"type": "banner", "name": "Cidade neon", "rarity": 2, "roulette": "neon", "art": "city"},
	"banner_stars": {"type": "banner", "name": "Céu estrelado", "rarity": 2, "roulette": "neon", "art": "stars"},
	"banner_sakura": {"type": "banner", "name": "Chuva de pétalas", "rarity": 3, "roulette": "neon", "art": "sakura"},
	"banner_aurora": {"type": "banner", "name": "Aurora", "rarity": 4, "roulette": "neon", "art": "aurora"},
	# --- Roleta Dragão (id "inferno", o nome antigo, que fica nos perfis e no servidor) --------
	"part_rear_wing_lowdf": {"type": "part", "name": "Asa traseira Vega", "rarity": 3, "roulette": "inferno", "slot": "rear_wing", "variant": "lowdf"},
	"part_rear_wing_highdf": {"type": "part", "name": "Asa traseira Spica", "rarity": 3, "roulette": "inferno", "slot": "rear_wing", "variant": "highdf"},
	"part_engine_cover_sharkfin": {"type": "part", "name": "Cobertura do motor Sirius", "rarity": 2, "roulette": "inferno", "slot": "engine_cover", "variant": "sharkfin"},
	"part_rim_spoked": {"type": "part", "name": "Rodas Raios de luz", "rarity": 1, "roulette": "inferno", "slot": "rim", "variant": "spoked"},
	"decal_chamas": {"type": "decal", "name": "Chamas", "rarity": 4, "roulette": "inferno", "decal": "chamas"},
	"decal_garras": {"type": "decal", "name": "Garras", "rarity": 3, "roulette": "inferno", "decal": "garras"},
	"decal_logo_s": {"type": "decal", "name": "Logo S", "rarity": 2, "roulette": "inferno", "decal": "logo_s"},
	"decal_xadrez": {"type": "decal", "name": "Bandeira quadriculada", "rarity": 1, "roulette": "inferno", "decal": "xadrez"},
	"decal_shuriken": {"type": "decal", "name": "Shuriken", "rarity": 0, "roulette": "inferno", "decal": "shuriken"},
	"decal_faixa_dupla": {"type": "decal", "name": "Faixas duplas", "rarity": 0, "roulette": "inferno", "decal": "faixa_dupla"},
	"boost_solar_flame": {"type": "boost", "name": "Chama solar", "rarity": 4, "roulette": "inferno", "color": "ff6a00"},
	"neon_lava": {"type": "neon", "name": "Lava", "rarity": 4, "roulette": "inferno", "color": "ff3300"},
	"boost_ruby": {"type": "boost", "name": "Rubi", "rarity": 2, "roulette": "inferno", "color": "ff1744"},
	"neon_amber": {"type": "neon", "name": "Âmbar", "rarity": 2, "roulette": "inferno", "color": "ffb000"},
	"boost_gold": {"type": "boost", "name": "Ouro", "rarity": 1, "roulette": "inferno", "color": "ffd166"},
	"neon_crimson": {"type": "neon", "name": "Carmesim", "rarity": 1, "roulette": "inferno", "color": "c1121f"},
	"neon_violet": {"type": "neon", "name": "Violeta", "rarity": 0, "roulette": "inferno", "color": "8a3df0"},
	"part_rear_wing_dragon": {"type": "part", "name": "Asa traseira Sirius", "rarity": 4, "roulette": "inferno", "slot": "rear_wing", "variant": "dragon"},
	"part_nose_shark": {"type": "part", "name": "Bico Rigel", "rarity": 3, "roulette": "inferno", "slot": "nose", "variant": "shark"},
	"part_rear_wing_twin": {"type": "part", "name": "Asa traseira Antares", "rarity": 3, "roulette": "inferno", "slot": "rear_wing", "variant": "twin"},
	"part_front_wing_biplane": {"type": "part", "name": "Asa dianteira Sirius", "rarity": 2, "roulette": "inferno", "slot": "front_wing", "variant": "biplane"},
	"part_engine_cover_spine": {"type": "part", "name": "Cobertura do motor Altair", "rarity": 2, "roulette": "inferno", "slot": "engine_cover", "variant": "spine"},
	"part_sidepods_gills": {"type": "part", "name": "Sidepods Vega", "rarity": 1, "roulette": "inferno", "slot": "sidepods", "variant": "gills"},
	"part_rim_star": {"type": "part", "name": "Rodas Estrela", "rarity": 0, "roulette": "inferno", "slot": "rim", "variant": "star"},
	"part_rear_wing_phoenix": {"type": "part", "name": "Asa traseira Rigel", "rarity": 4, "roulette": "inferno", "slot": "rear_wing", "variant": "phoenix"},
	"part_nose_dragon_snout": {"type": "part", "name": "Bico Capella", "rarity": 3, "roulette": "inferno", "slot": "nose", "variant": "dragon_snout"},
	"part_front_wing_bat": {"type": "part", "name": "Asa dianteira Altair", "rarity": 3, "roulette": "inferno", "slot": "front_wing", "variant": "bat"},
	"part_sidepods_scales": {"type": "part", "name": "Sidepods Rigel", "rarity": 3, "roulette": "inferno", "slot": "sidepods", "variant": "scales"},
	"part_engine_cover_horns": {"type": "part", "name": "Cobertura do motor Polaris", "rarity": 3, "roulette": "inferno", "slot": "engine_cover", "variant": "horns"},
	"part_rear_wing_blade": {"type": "part", "name": "Asa traseira Capella", "rarity": 2, "roulette": "inferno", "slot": "rear_wing", "variant": "blade"},
	"part_engine_cover_scales": {"type": "part", "name": "Cobertura do motor Rigel", "rarity": 2, "roulette": "inferno", "slot": "engine_cover", "variant": "scales"},
	"part_halo_crown": {"type": "part", "name": "Canopy Sirius", "rarity": 2, "roulette": "inferno", "slot": "halo", "variant": "crown"},
	"part_rim_shuriken": {"type": "part", "name": "Rodas Shuriken", "rarity": 2, "roulette": "inferno", "slot": "rim", "variant": "shuriken"},
	"part_nose_tusks": {"type": "part", "name": "Bico Antares", "rarity": 1, "roulette": "inferno", "slot": "nose", "variant": "tusks"},
	"part_front_wing_scales": {"type": "part", "name": "Asa dianteira Antares", "rarity": 1, "roulette": "inferno", "slot": "front_wing", "variant": "scales"},
	"part_halo_horned": {"type": "part", "name": "Canopy Spica", "rarity": 1, "roulette": "inferno", "slot": "halo", "variant": "horned"},
	"part_mirrors_winglet": {"type": "part", "name": "Retrovisores Asa", "rarity": 1, "roulette": "inferno", "slot": "mirrors", "variant": "winglet"},
	"part_sidepods_bulge": {"type": "part", "name": "Sidepods Sirius", "rarity": 0, "roulette": "inferno", "slot": "sidepods", "variant": "bulge"},
	"part_mirrors_spiked": {"type": "part", "name": "Retrovisores Delta", "rarity": 0, "roulette": "inferno", "slot": "mirrors", "variant": "spiked"},
	"part_rim_yspoke": {"type": "part", "name": "Rodas Tri-lâmina", "rarity": 0, "roulette": "inferno", "slot": "rim", "variant": "yspoke"},
	"part_fender_rear_polaris": {"type": "part", "name": "Cobertura traseira Polaris", "rarity": 4, "roulette": "inferno", "slot": "fender_rear", "variant": "polaris"},
	"part_fender_front_polaris": {"type": "part", "name": "Cobertura dianteira Polaris", "rarity": 3, "roulette": "inferno", "slot": "fender_front", "variant": "polaris"},
	"part_fender_front_rigel": {"type": "part", "name": "Cobertura dianteira Rigel", "rarity": 2, "roulette": "inferno", "slot": "fender_front", "variant": "rigel"},
	"part_halo_polaris": {"type": "part", "name": "Canopy Polaris", "rarity": 3, "roulette": "inferno", "slot": "halo", "variant": "polaris"},
	"part_halo_rigel": {"type": "part", "name": "Canopy Rigel", "rarity": 2, "roulette": "inferno", "slot": "halo", "variant": "rigel"},
	"part_sidepods_polaris": {"type": "part", "name": "Sidepods Polaris", "rarity": 2, "roulette": "inferno", "slot": "sidepods", "variant": "polaris"},
	"part_front_wing_polaris": {"type": "part", "name": "Asa dianteira Polaris", "rarity": 3, "roulette": "inferno", "slot": "front_wing", "variant": "polaris"},
	"part_nose_polaris": {"type": "part", "name": "Bico Polaris", "rarity": 3, "roulette": "inferno", "slot": "nose", "variant": "polaris"},
	"part_fender_rear_petals": {"type": "part", "name": "Cobertura traseira Vega", "rarity": 4, "roulette": "inferno", "slot": "fender_rear", "variant": "petals"},
	"part_fender_rear_shell": {"type": "part", "name": "Cobertura traseira Altair", "rarity": 3, "roulette": "inferno", "slot": "fender_rear", "variant": "shell"},
	"part_fender_front_wave": {"type": "part", "name": "Cobertura dianteira Capella", "rarity": 3, "roulette": "inferno", "slot": "fender_front", "variant": "wave"},
	"part_fender_rear_drop": {"type": "part", "name": "Cobertura traseira Spica", "rarity": 2, "roulette": "inferno", "slot": "fender_rear", "variant": "drop"},
	"part_fender_front_ribbon": {"type": "part", "name": "Cobertura dianteira Antares", "rarity": 1, "roulette": "inferno", "slot": "fender_front", "variant": "ribbon"},
	"trail_fire": {"type": "trail", "name": "Fogo no chão", "rarity": 4, "roulette": "inferno", "effect": "fire"},
	"trail_embers": {"type": "trail", "name": "Brasas", "rarity": 3, "roulette": "inferno", "effect": "embers"},
	"trail_coins": {"type": "trail", "name": "Chuva de moedas", "rarity": 2, "roulette": "inferno", "effect": "coins"},
	"trail_smoke": {"type": "trail", "name": "Fumaça colorida", "rarity": 1, "roulette": "inferno", "effect": "smoke"},
	"fx_exhaust_fire": {"type": "fx", "name": "Fogo de escapamento", "rarity": 3, "roulette": "inferno", "effect": "exhaust_fire"},
	"signal_airhorn": {"type": "signal", "name": "Buzina a ar", "rarity": 2, "roulette": "inferno", "signal": "airhorn"},
	"icon_tyre": {"type": "icon", "name": "Pneu", "rarity": 0, "roulette": "inferno", "art": "tyre"},
	"icon_flag": {"type": "icon", "name": "Bandeira quadriculada", "rarity": 0, "roulette": "inferno", "art": "flag"},
	"icon_wrench": {"type": "icon", "name": "Chave inglesa", "rarity": 1, "roulette": "inferno", "art": "wrench"},
	"icon_flame": {"type": "icon", "name": "Chama", "rarity": 1, "roulette": "inferno", "art": "flame"},
	"icon_trophy": {"type": "icon", "name": "Troféu", "rarity": 2, "roulette": "inferno", "art": "trophy"},
	"icon_skull": {"type": "icon", "name": "Caveira", "rarity": 2, "roulette": "inferno", "art": "skull"},
	"icon_crown": {"type": "icon", "name": "Coroa", "rarity": 3, "roulette": "inferno", "art": "crown"},
	"icon_dragon_eye": {"type": "icon", "name": "Olho de dragão", "rarity": 4, "roulette": "inferno", "art": "dragon_eye"},
	"banner_checker": {"type": "banner", "name": "Quadriculado", "rarity": 0, "roulette": "inferno", "art": "checker"},
	"banner_speed": {"type": "banner", "name": "Linhas de velocidade", "rarity": 1, "roulette": "inferno", "art": "speed"},
	"banner_carbon": {"type": "banner", "name": "Fibra de carbono", "rarity": 1, "roulette": "inferno", "art": "carbon"},
	"banner_sunset": {"type": "banner", "name": "Pôr do sol", "rarity": 2, "roulette": "inferno", "art": "sunset"},
	"banner_scales": {"type": "banner", "name": "Escamas de dragão", "rarity": 3, "roulette": "inferno", "art": "scales"},
	"banner_flames": {"type": "banner", "name": "Chamas", "rarity": 3, "roulette": "inferno", "art": "flames"},
	"banner_magma": {"type": "banner", "name": "Magma", "rarity": 4, "roulette": "inferno", "art": "magma"},
	# --- Exclusivos (fora da loja) ------------------------------------------------
	"signal_police": {"type": "signal", "name": "Sirene", "rarity": 4, "roulette": "exclusive", "signal": "police"},
	"part_rear_wing_royal": {"type": "part", "name": "Asa traseira Estelar", "rarity": 4, "roulette": "exclusive", "slot": "rear_wing", "variant": "royal"},
	"part_nose_lance": {"type": "part", "name": "Bico Estelar", "rarity": 4, "roulette": "exclusive", "slot": "nose", "variant": "lance"},
	"title_storm": {"type": "title", "name": "Título: Tempestade", "rarity": 4, "roulette": "exclusive", "title": "Tempestade"},
	"title_phantom": {"type": "title", "name": "Título: Fantasma", "rarity": 4, "roulette": "exclusive", "title": "Fantasma"},
	"title_sovereign": {"type": "title", "name": "Título: Soberano do Céu", "rarity": 4, "roulette": "exclusive", "title": "Soberano do Céu"},
}


# ---------------------------------------------------------------------------
static func item(id: String) -> Dictionary:
	if ITEMS.has(id):
		return ITEMS[id]
	return FREE.get(id, {})


static func is_free(id: String) -> bool:
	return FREE.has(id)


## Roleta que não é vendida (prêmios exclusivos).
static func is_hidden(roulette: String) -> bool:
	return bool(ROULETTES.get(roulette, {}).get("hidden", false))


## Roletas da loja (as que se pode girar com ticket).
static func shop_roulettes() -> Array[String]:
	var out: Array[String] = []
	for rid in ROULETTES:
		if not is_hidden(rid):
			out.append(rid)
	return out


## Item exclusivo (só sai como prêmio).
static func is_exclusive(id: String) -> bool:
	return is_hidden(str(item(id).get("roulette", "")))


## Título de um item do tipo "title" ("" se não é).
static func title_of(id: String) -> String:
	return str(item(id).get("title", ""))


## Arte (id do CardArt) de um item do tipo "icon" ou "banner"; id vazio ou de outro tipo = a arte
## padrão daquele tipo.
static func card_art(id: String, type: String) -> String:
	var it := item(id)
	if str(it.get("type", "")) != type:
		it = item(DEFAULT_ICON if type == "icon" else DEFAULT_BANNER)
	return str(it.get("art", ""))


## Raridade de um item do card (-1 = o padrão, grátis).
static func card_rarity(id: String) -> int:
	return int(ITEMS[id]["rarity"]) if ITEMS.has(id) else -1


## Som (e luz) do pedir passagem de um item do tipo "signal": "police" = sirene, com os LEDs em
## vermelho e azul; "horn" e "airhorn" = buzinas, com o pisca âmbar; "" = o pisca âmbar padrão.
static func signal_of(id: String) -> String:
	return str(item(id).get("signal", ""))


## As peças ({lugar: variante}) de um item do tipo "kit" ({} para os outros).
static func kit_parts(id: String) -> Dictionary:
	return KITS.get(str(item(id).get("kit", "")), {})


static func type_info(type: String) -> Array:
	for t in TYPES:
		if t[0] == type:
			return t
	return ["", type, 1.0]


## Preço de tabela de uma peça (base da devolução de repetidas).
static func table_price(id: String) -> int:
	var it := item(id)
	if it.is_empty() or is_free(id):
		return 0
	return int(round(RARITY_PRICE[it["rarity"]] * float(type_info(it["type"])[2]) / 50.0) * 50)


static func refund_of(id: String) -> int:
	return int(round(table_price(id) * DUP_FRACTION))


## Peças de uma roleta num degrau.
static func drops(roulette: String, rarity: int) -> Array[String]:
	var out: Array[String] = []
	for id in ITEMS:
		if ITEMS[id]["roulette"] == roulette and ITEMS[id]["rarity"] == rarity:
			out.append(id)
	return out


## Chance exata (0–1) de uma peça sair num giro da roleta dela.
static func chance_of(id: String) -> float:
	var it := item(id)
	if it.is_empty() or is_free(id):
		return 0.0
	var n := drops(it["roulette"], it["rarity"]).size()
	return RARITY_WEIGHTS[it["rarity"]] / 100.0 / maxf(n, 1)


## Sorteio: um degrau pela fatia fixa e, dentro dele, uma peça com chance igual. [param roll]
## é um número uniforme em [0, 1) (o Profile usa um gerador criptográfico).
static func draw(roulette: String, roll: float) -> String:
	var total := 0.0
	for w in RARITY_WEIGHTS:
		total += w
	var x := roll * total
	var rarity := RARITY_WEIGHTS.size() - 1
	var acc := 0.0
	for k in RARITY_WEIGHTS.size():
		acc += RARITY_WEIGHTS[k]
		if x < acc:
			rarity = k
			break
	var pool := drops(roulette, rarity)
	# Posição dentro do degrau: a parte fracionária do mesmo número (uniforme dentro da fatia)
	var within: float = (x - (acc - RARITY_WEIGHTS[rarity])) / RARITY_WEIGHTS[rarity]
	return pool[mini(int(within * pool.size()), pool.size() - 1)]


## Todas as peças de um tipo (gratuitas primeiro, depois das roletas por raridade decrescente).
static func items_of_type(type: String) -> Array[String]:
	var out: Array[String] = []
	for id in FREE:
		if FREE[id]["type"] == type:
			out.append(id)
	var rest: Array[String] = []
	for id in ITEMS:
		if ITEMS[id]["type"] == type:
			rest.append(id)
	rest.sort_custom(func(a: String, b: String) -> bool:
		return ITEMS[a]["rarity"] > ITEMS[b]["rarity"] if ITEMS[a]["rarity"] != ITEMS[b]["rarity"] else ITEMS[a]["name"] < ITEMS[b]["name"])
	out.append_array(rest)
	return out


## Cores de uma pintura pronta (3) ou de um item com cor.
static func colors_of(id: String) -> Array[Color]:
	var it: Dictionary = PAINTS.get(id, KIT_PAINTS.get(id, item(id)))
	var out: Array[Color] = []
	if it.has("colors"):
		for c in it["colors"]:
			out.append(Color(c))
	elif it.has("color"):
		out.append(Color(it["color"]))
	return out


## Decalque (id do CarDecals) de um item do tipo "decal".
static func decal_of(id: String) -> String:
	return str(item(id).get("decal", ""))


## Efeito de um item do tipo "trail" (id do CarParticles) ou "fx" (id do car_extra_fx.gd).
static func effect_of(id: String) -> String:
	return str(item(id).get("effect", ""))


## Id do item de um decalque padrão ("" se não existe).
static func decal_item(decal: String) -> String:
	var id := "decal_" + decal
	return id if ITEMS.has(id) or FREE.has(id) else ""


## Quantos itens das roletas (do catálogo atual) estão na lista: a coleção para as conquistas.
## Itens de versões antigas (pinturas, capacetes, macacões e rodas, que agora são livres) não contam.
static func count_collectible(ids: Array) -> int:
	var n := 0
	for id in ids:
		if ITEMS.has(str(id)):
			n += 1
	return n


static func roulette_items(roulette: String) -> Array[String]:
	var out: Array[String] = []
	for rarity in range(RARITY_WEIGHTS.size() - 1, -1, -1):
		out.append_array(drops(roulette, rarity))
	return out
