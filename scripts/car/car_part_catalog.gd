@tool
class_name CarPartCatalog
extends RefCounted
## Catálogo das peças intercambiáveis do carro.
##
## Cada peça fica em res://assets/car/parts/<slot>/<variante>.glb (gerado por
## blender/build_f1_car.py). Todas compartilham a origem do carro, então montar é só instanciar.
## A primeira variante de cada lugar é o carro base (Fórmula 1); as outras, as ganháveis, são do
## tema supercarro futurista (pontões, coberturas das rodas, cockpit fechado de vidro, asas em aro e
## em V...). Os ids das variantes são antigos e ficam (estão nos perfis e nas contas): só os nomes
## acompanham a forma. Uma variante com "empty" não tem modelo (o padrão das coberturas das rodas é
## não ter): veja has_model().
##
## As ganháveis formam oito KITS, cada um desenhado a partir de um carro de referência
## (refs/highspeed_etoile/mapa_pecas.json): Vega, Sirius, Altair, Spica, Antares, Capella, Rigel e
## Polaris. Cada lugar do carro tem uma variante de cada kit, com o nome do kit e na mesma ordem;
## montar as oito peças de um kit dá o carro inteiro. Fora dos kits: Estelar (bico e asa traseira
## exclusivos) e o Aeroscreen.
## Pneus e rodas ficam em <slot>/<variante>_<front|rear>.glb, com origem no cubo da roda.
##
## "stats" são deltas aplicados à aerodinâmica do F1Car:
##   downforce -> ClA (m²), drag -> CdA (m²), balance -> fração de downforce no eixo dianteiro.

const PARTS_DIR := "res://assets/car/parts/"

const SLOTS := {
	"chassis": {"label": "Monocoque", "variants": {
		"standard": {"label": "Padrão"},
	}},
	"nose": {"label": "Bico", "variants": {
		"standard": {"label": "Padrão"},
		"pointed": {"label": "Vega", "stats": {"drag": -0.02, "downforce": -0.10, "balance": -0.01}},
		"hammer": {"label": "Sirius", "stats": {"drag": 0.02, "downforce": 0.05, "balance": 0.01}},
		"duckbill": {"label": "Altair", "stats": {"drag": 0.02, "downforce": 0.08, "balance": 0.01}},
		"drill": {"label": "Spica", "stats": {"drag": -0.02, "downforce": -0.03}},
		"tusks": {"label": "Antares", "stats": {"drag": 0.015}},
		"dragon_snout": {"label": "Capella", "stats": {"drag": 0.01}},
		"shark": {"label": "Rigel", "stats": {"drag": -0.03, "downforce": -0.05, "balance": -0.005}},
		"polaris": {"label": "Polaris", "stats": {"drag": 0.01}},
		"lance": {"label": "Estelar", "stats": {"drag": -0.025, "downforce": -0.06, "balance": -0.01}},
	}},
	"front_wing": {"label": "Asa dianteira", "variants": {
		"standard": {"label": "Alta carga (4 elementos)"},
		"gull": {"label": "Vega", "stats": {"drag": 0.02, "downforce": 0.15, "balance": 0.02}},
		"biplane": {"label": "Sirius", "stats": {"drag": 0.07, "downforce": 0.30, "balance": 0.04}},
		"bat": {"label": "Altair", "stats": {"drag": 0.03, "downforce": 0.10, "balance": 0.01}},
		"ring": {"label": "Spica", "stats": {"drag": -0.01, "downforce": 0.05}},
		"scales": {"label": "Antares", "stats": {"drag": 0.01}},
		"delta": {"label": "Capella", "stats": {"drag": -0.02, "downforce": 0.05, "balance": 0.01}},
		"lowdf": {"label": "Rigel", "stats": {"drag": -0.04, "downforce": -0.35, "balance": -0.03}},
		"polaris": {"label": "Polaris", "stats": {"drag": 0.03, "downforce": 0.10, "balance": 0.01}},
	}},
	"rear_wing": {"label": "Asa traseira", "variants": {
		"standard": {"label": "Média carga"},
		"lowdf": {"label": "Vega", "stats": {"drag": -0.12, "downforce": -0.60, "balance": 0.03}},
		"dragon": {"label": "Sirius", "stats": {"drag": 0.06, "downforce": 0.30, "balance": -0.02}},
		"omega": {"label": "Altair", "stats": {"drag": 0.06, "downforce": 0.30}},
		"highdf": {"label": "Spica", "stats": {"drag": 0.10, "downforce": 0.50, "balance": -0.03}},
		"twin": {"label": "Antares", "stats": {"drag": 0.20, "downforce": 0.85, "balance": -0.05}},
		"blade": {"label": "Capella", "stats": {"drag": -0.08, "downforce": -0.30, "balance": 0.02}},
		"phoenix": {"label": "Rigel", "stats": {"drag": 0.10, "downforce": 0.45, "balance": -0.03}},
		"butterfly": {"label": "Polaris", "stats": {"drag": 0.08, "downforce": 0.35, "balance": -0.02}},
		"royal": {"label": "Estelar", "stats": {"drag": 0.09, "downforce": 0.40, "balance": -0.025}},
	}},
	"sidepods": {"label": "Sidepods", "variants": {
		"downwash": {"label": "Downwash"},
		"gills": {"label": "Vega", "stats": {"drag": -0.01, "downforce": 0.04}},
		"bulge": {"label": "Sirius", "stats": {"drag": 0.04, "downforce": 0.06}},
		"slim": {"label": "Altair", "stats": {"drag": -0.03, "downforce": -0.10}},
		"periscope": {"label": "Spica", "stats": {"drag": 0.03, "downforce": 0.02}},
		"jet": {"label": "Antares", "stats": {"drag": 0.02, "downforce": 0.10}},
		"vents": {"label": "Capella", "stats": {"drag": -0.01}},
		"scales": {"label": "Rigel", "stats": {"drag": 0.01}},
		"polaris": {"label": "Polaris", "stats": {"drag": 0.01}},
	}},
	"engine_cover": {"label": "Cobertura do motor", "variants": {
		"standard": {"label": "Padrão"},
		"twin_airbox": {"label": "Vega", "stats": {"drag": 0.01}},
		"sharkfin": {"label": "Sirius", "stats": {"drag": 0.01, "balance": -0.01}},
		"spine": {"label": "Altair", "stats": {"drag": 0.01, "balance": -0.005}},
		"twing": {"label": "Spica", "stats": {"drag": 0.03, "downforce": 0.10, "balance": -0.01}},
		"antares": {"label": "Antares", "stats": {"drag": 0.01}},
		"exhaust": {"label": "Capella", "stats": {"drag": 0.01, "downforce": 0.02, "balance": -0.005}},
		"scales": {"label": "Rigel", "stats": {"drag": 0.01}},
		"horns": {"label": "Polaris", "stats": {"drag": 0.02}},
	}},
	"floor": {"label": "Assoalho", "variants": {"standard": {"label": "Efeito solo"}}},
	"halo": {"label": "Halo", "variants": {
		"standard": {"label": "Padrão"},
		# (cockpit_shift: com este canopy o piloto, o cockpit e os retrovisores avançam — veja COCKPIT_SHIFT)
		"winged": {"label": "Vega", "stats": {"drag": 0.01, "downforce": 0.03}, "cockpit_shift": true},
		"crown": {"label": "Sirius", "stats": {"drag": 0.01}, "cockpit_shift": true},
		"ribbed": {"label": "Altair", "stats": {"drag": 0.005}, "cockpit_shift": true},
		"horned": {"label": "Spica", "stats": {"drag": 0.01}},
		"antares": {"label": "Antares", "stats": {"drag": 0.01}, "cockpit_shift": true},
		"capella": {"label": "Capella", "stats": {"drag": 0.01}, "cockpit_shift": true},
		"rigel": {"label": "Rigel", "stats": {"drag": 0.005}, "cockpit_shift": true},
		"polaris": {"label": "Polaris", "stats": {"drag": 0.005}, "cockpit_shift": true},
		"airfoil": {"label": "Aeroscreen", "stats": {"drag": 0.015, "downforce": 0.04}},
	}},
	"mirrors": {"label": "Retrovisores", "variants": {
		"standard": {"label": "Padrão"},
		"bullet": {"label": "Cápsula", "stats": {"drag": -0.005}},
		"eye": {"label": "Câmera", "stats": {}},
		"fin": {"label": "Aleta", "stats": {"drag": 0.003}},
		"spiked": {"label": "Delta", "stats": {"drag": 0.005}},
		"winglet": {"label": "Asa", "stats": {"drag": 0.005, "downforce": 0.02}},
	}},
	# Coberturas das rodas (só visual, sem efeito na aerodinâmica): a dianteira e a traseira são
	# escolhidas à parte; a dianteira prende-se ao monocoque e a traseira ao ombro do sidepod (blender/build_f1_car.py)
	"fender_front": {"label": "Cobertura dianteira", "variants": {
		"none": {"label": "Sem cobertura", "empty": true},
		"petals": {"label": "Vega"},
		"sirius": {"label": "Sirius"},
		"shell": {"label": "Altair"},
		"drop": {"label": "Spica"},
		"ribbon": {"label": "Antares"},
		"wave": {"label": "Capella"},
		"rigel": {"label": "Rigel"},
		"polaris": {"label": "Polaris"},
	}},
	"fender_rear": {"label": "Cobertura traseira", "variants": {
		"none": {"label": "Sem cobertura", "empty": true},
		"petals": {"label": "Vega"},
		"sirius": {"label": "Sirius"},
		"shell": {"label": "Altair"},
		"drop": {"label": "Spica"},
		"ribbon": {"label": "Antares"},
		"wave": {"label": "Capella"},
		"rigel": {"label": "Rigel"},
		"polaris": {"label": "Polaris"},
	}},
	"suspension_front": {"label": "Suspensão dianteira", "variants": {"standard": {"label": "Pushrod"}}},
	"suspension_rear": {"label": "Suspensão traseira", "variants": {"standard": {"label": "Pullrod"}}},
	"cockpit": {"label": "Cockpit", "variants": {"standard": {"label": "Padrão"}}},
	# Os dois modelos têm o mesmo tamanho, esqueleto, peças e UV (blender/build_racers.py)
	"driver": {"label": "Piloto", "variants": {
		# palm: do pulso ao centro da pegada, ao longo da mão (m), para o IK do volante
		"racer_guy": {"label": "Piloto", "palm": 0.083},
		"racer_girl": {"label": "Pilota", "palm": 0.07},
	}},
}

## Aparência do piloto (tela "Piloto" da garagem). Não são peças do carro (não têm .glb: os
## desenhos são máscaras em assets/driver/designs/ e os formatos de capacete são montados em
## código, veja scripts/car/driver_look.gd), mas viajam junto com as peças (CarConfig.parts, perfil
## e rede) e valem como peças para has_variant/get_part/set_part. Ficam fora de all_slots(): não
## entram na montagem do carro, na loja nem nas roletas.
const LOOK_SLOTS := {
	"helmet_shape": {"label": "Formato do capacete", "variants": {
		"standard": {"label": "Liso"},
		"cat_ears": {"label": "Orelhas de gatinho"},
		"bunny_ears": {"label": "Orelhas de coelho"},
		"horns": {"label": "Chifres"},
		"viking": {"label": "Viking"},
		"gladiator": {"label": "Gladiador"},
		"mohawk": {"label": "Moicano"},
		"unicorn": {"label": "Unicórnio"},
		"halo": {"label": "Auréola"},
		"crown": {"label": "Coroa"},
	}},
	"helmet_skin": {"label": "Desenho do capacete", "variants": {
		"standard": {"label": "Clássico"},
		"stripe": {"label": "Faixa central"},
		"halves": {"label": "Metades"},
		"flames": {"label": "Chamas"},
		"stars": {"label": "Estrelas"},
		"checker": {"label": "Quadriculado"},
		"rings": {"label": "Anéis"},
		"lightning": {"label": "Raio"},
		"rays": {"label": "Gomos"},
	}},
	"suit_skin": {"label": "Desenho do macacão", "variants": {
		"standard": {"label": "Clássico"},
		"stripes": {"label": "Faixas"},
		"split": {"label": "Bicolor"},
		"chevron": {"label": "Flechas"},
		"flames": {"label": "Chamas"},
		"stars": {"label": "Estrelas"},
		"camo": {"label": "Camuflagem"},
		"checker": {"label": "Quadriculado"},
		"lightning": {"label": "Raio"},
		"stealth": {"label": "Furtivo"},
	}},
}

## Slots em que todas as variantes já são do jogador (não passam pela loja).
const FREE_SLOTS := ["driver", "helmet_shape", "helmet_skin", "suit_skin"]

const WHEEL_SLOTS := {
	"tyre": {"label": "Pneu", "variants": {
		"slick": {"label": "Slick"},
	}},
	"rim": {"label": "Roda", "variants": {
		"covered": {"label": "Com calota"},
		"spoked": {"label": "Raios de luz"},
		"turbine": {"label": "Turbina"},
		"star": {"label": "Estrela"},
		"mesh": {"label": "Hexa"},
		"yspoke": {"label": "Tri-lâmina"},
		"disc": {"label": "Disco aero"},
		"shuriken": {"label": "Shuriken"},
	}},
}


static func all_slots() -> Array:
	return SLOTS.keys() + WHEEL_SLOTS.keys()


static func is_wheel_slot(slot: String) -> bool:
	return WHEEL_SLOTS.has(slot)


static func look_slots() -> Array:
	return LOOK_SLOTS.keys()


static func slot_info(slot: String) -> Dictionary:
	if SLOTS.has(slot):
		return SLOTS[slot]
	if LOOK_SLOTS.has(slot):
		return LOOK_SLOTS[slot]
	return WHEEL_SLOTS.get(slot, {})


static func slot_label(slot: String) -> String:
	return slot_info(slot).get("label", slot)


static func variants(slot: String) -> Array:
	return slot_info(slot).get("variants", {}).keys()


static func has_variant(slot: String, variant: String) -> bool:
	return slot_info(slot).get("variants", {}).has(variant)


static func default_variant(slot: String) -> String:
	var list := variants(slot)
	return list[0] if not list.is_empty() else ""


static func variant_label(slot: String, variant: String) -> String:
	return slot_info(slot).get("variants", {}).get(variant, {}).get("label", variant)


## Cabine avançada: nos carros de referência a cabine fica mais à frente que num Fórmula 1. Com um
## canopy marcado com "cockpit_shift", o piloto, o cockpit (banco, volante), os retrovisores e as
## câmeras de bordo (piloto, capô e T-Cam) avançam esta distância (m), e o monocoque usado é o de abertura
## avançada (`chassis/forward.glb`, gerado com o mesmo valor em blender/build_f1_car.py). Só visual.
const COCKPIT_SHIFT := 0.45
## Peças que avançam junto com o piloto.
const COCKPIT_SHIFT_SLOTS := ["cockpit", "driver", "mirrors"]


static func cockpit_shift(halo_variant: String) -> float:
	return COCKPIT_SHIFT if bool(slot_info("halo").get("variants", {}).get(halo_variant, {}).get("cockpit_shift", false)) else 0.0


static func variant_stats(slot: String, variant: String) -> Dictionary:
	return slot_info(slot).get("variants", {}).get(variant, {}).get("stats", {})


## A variante tem modelo? (o padrão das coberturas das rodas, "none", é não ter peça nenhuma)
static func has_model(slot: String, variant: String) -> bool:
	return not bool(slot_info(slot).get("variants", {}).get(variant, {}).get("empty", false))


static func part_path(slot: String, variant: String) -> String:
	return PARTS_DIR + slot + "/" + variant + ".glb"


static func wheel_part_path(slot: String, variant: String, axle: String) -> String:
	return PARTS_DIR + slot + "/" + variant + "_" + axle + ".glb"
