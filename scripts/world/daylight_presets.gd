class_name DaylightPresets
extends RefCounted
## Presets de período do dia e de ambiente usados pelo Daylight.
## Cores em sRGB (o Daylight converte para linear quando vão para uniforms globais).

enum TimeOfDay { DAY, SUNSET, NIGHT }
enum Biome { SUMMER, AUTUMN, SAKURA, FANTASY }

const TIME_NAMES := ["Dia", "Entardecer", "Noite"]
const BIOME_NAMES := ["Verão", "Outono", "Sakura", "Fantasia"]

## Por período: sol/lua, ambiente, neblina, céu, nuvens e luzes de três pontos.
const TIMES := {
	TimeOfDay.DAY: {
		"sun_elevation": 42.0, "sun_azimuth": 125.0, "sun_energy": 1.0, "sun_color": Color(1.0, 0.97, 0.92),
		"ambient_color": Color(0.82, 0.8, 0.8), "ambient_energy": 0.52, "exposure": 0.82,
		"fog_color": Color(0.78, 0.86, 0.97), "fog_density": 0.00075, "mist": Color(0.88, 0.92, 1.0), "mist_density": 0.012,
		"sky_top": Color(0.13, 0.36, 0.86), "sky_horizon": Color(0.62, 0.8, 0.98), "sky_ground": Color(0.24, 0.36, 0.25),
		"cloud_lit": Color(1.0, 1.0, 1.0), "cloud_shade": Color(0.68, 0.75, 0.93), "cloud_coverage": 0.42, "sky_energy": 1.05,
		"fill": 0.22, "rim": 0.65, "glow": 0.55,
	},
	TimeOfDay.SUNSET: {
		"sun_elevation": 6.0, "sun_azimuth": 245.0, "sun_energy": 1.05, "sun_color": Color(1.0, 0.62, 0.36),
		"ambient_color": Color(0.92, 0.72, 0.68), "ambient_energy": 0.42, "exposure": 0.92,
		"fog_color": Color(0.98, 0.7, 0.55), "fog_density": 0.0009, "mist": Color(1.0, 0.78, 0.65), "mist_density": 0.014,
		"sky_top": Color(0.22, 0.26, 0.58), "sky_horizon": Color(1.0, 0.6, 0.38), "sky_ground": Color(0.3, 0.22, 0.22),
		"cloud_lit": Color(1.0, 0.72, 0.5), "cloud_shade": Color(0.52, 0.42, 0.62), "cloud_coverage": 0.45, "sky_energy": 1.0,
		"fill": 0.2, "rim": 0.8, "glow": 0.7,
	},
	# Noite um pouco mais visível (2026-12-04): mais luar e luz ambiente e o céu um tom acima, com a
	# exposição quase igual para os neons e refletores não estourarem. Antes: lua 0.16, ambiente
	# 0.3, exposição 1.15, preenchimento 0.08, contorno 0.25.
	TimeOfDay.NIGHT: {
		"sun_elevation": 38.0, "sun_azimuth": 200.0, "sun_energy": 0.27, "sun_color": Color(0.62, 0.72, 1.0),
		"ambient_color": Color(0.43, 0.5, 0.74), "ambient_energy": 0.43, "exposure": 1.18,
		"fog_color": Color(0.095, 0.12, 0.21), "fog_density": 0.0009, "mist": Color(0.27, 0.32, 0.47), "mist_density": 0.01,
		"sky_top": Color(0.018, 0.032, 0.095), "sky_horizon": Color(0.08, 0.115, 0.245), "sky_ground": Color(0.035, 0.045, 0.07),
		"cloud_lit": Color(0.34, 0.37, 0.5), "cloud_shade": Color(0.1, 0.115, 0.19), "cloud_coverage": 0.3, "sky_energy": 1.0,
		"fill": 0.13, "rim": 0.3, "glow": 0.45,
	},
}

## Por ambiente: grama (lush, warm, cool, deep), folhas (a, b, c), quanto recolorir as árvores,
## pinheiros também, pétalas e, opcionalmente, céu próprio por período (fantasia) ou um toque no
## horizonte de dia.
const BIOMES := {
	Biome.SUMMER: {
		"grass": [Color(0.29, 0.53, 0.21), Color(0.4, 0.57, 0.22), Color(0.2, 0.44, 0.26), Color(0.12, 0.31, 0.15)],
		"leaves": [Color(0.3, 0.6, 0.25), Color(0.45, 0.7, 0.28), Color(0.25, 0.5, 0.22)],
		"leaf_mix": 0.0, "conifer_mix": 0.0, "petals": 0.0,
	},
	Biome.AUTUMN: {
		"grass": [Color(0.6, 0.42, 0.17), Color(0.74, 0.47, 0.15), Color(0.47, 0.38, 0.17), Color(0.46, 0.2, 0.1)],
		"leaves": [Color(0.95, 0.48, 0.1), Color(0.9, 0.33, 0.12), Color(0.98, 0.76, 0.2)],
		"leaf_mix": 1.0, "conifer_mix": 0.0, "petals": 0.0,
		"horizon_tint": Color(0.92, 0.84, 0.72),
	},
	Biome.SAKURA: {
		"grass": [Color(0.36, 0.6, 0.25), Color(0.5, 0.66, 0.3), Color(0.28, 0.52, 0.3), Color(0.18, 0.4, 0.2)],
		"leaves": [Color(1.0, 0.7, 0.82), Color(0.99, 0.95, 0.97), Color(0.42, 0.7, 0.3)],
		"leaf_mix": 1.0, "conifer_mix": 0.0, "petals": 1.0,
		"horizon_tint": Color(0.95, 0.86, 0.96),
	},
	Biome.FANTASY: {
		"grass": [Color(0.86, 0.48, 0.72), Color(0.95, 0.6, 0.8), Color(0.76, 0.42, 0.72), Color(0.56, 0.26, 0.52)],
		"leaves": [Color(0.62, 0.3, 0.88), Color(0.84, 0.46, 0.96), Color(0.42, 0.24, 0.78)],
		"leaf_mix": 1.0, "conifer_mix": 1.0, "petals": 0.0,
		"sky": {
			TimeOfDay.DAY: [Color(0.1, 0.62, 0.6), Color(0.62, 0.98, 0.9), Color(0.7, 0.98, 0.92)],
			TimeOfDay.SUNSET: [Color(0.16, 0.32, 0.5), Color(0.98, 0.62, 0.75), Color(0.9, 0.7, 0.8)],
			TimeOfDay.NIGHT: [Color(0.0, 0.07, 0.08), Color(0.03, 0.2, 0.2), Color(0.1, 0.25, 0.25)],
		},
	},
}


## Chuva (clima, scripts/race/weather.gd): céu encoberto em qualquer horário. Quanto de luz o
## horário deixa passar pelas nuvens (dia, entardecer, noite) e os tons de cinza do céu fechado,
## multiplicados por essa luz.
const RAIN_LIGHT := [1.0, 0.72, 0.17]
const RAIN_SKY_TOP := Color(0.52, 0.56, 0.63)
const RAIN_SKY_HORIZON := Color(0.6, 0.64, 0.7)
const RAIN_FOG := Color(0.58, 0.63, 0.7)
const RAIN_CLOUD_LIT := Color(0.66, 0.69, 0.75)
const RAIN_CLOUD_SHADE := Color(0.52, 0.555, 0.63)
const RAIN_AMBIENT := Color(0.66, 0.71, 0.8)
const RAIN_SUN := Color(0.82, 0.86, 0.94)


## O preset do horário com chuva: sol fraco e difuso atrás das nuvens, céu e neblina cinza, mais
## neblina e nuvens fechadas. `amount` (0 a 1) é quanto chove: 1 = o céu de chuva fechado; no meio
## do caminho, o céu fechando ou abrindo (a chuva começa e para durante a corrida). Devolve uma
## cópia (o preset do horário não muda).
static func rainy(time_of_day: int, amount := 1.0) -> Dictionary:
	var t: Dictionary = (TIMES[time_of_day] as Dictionary).duplicate()
	var a := clampf(amount, 0.0, 1.0)
	var light: float = RAIN_LIGHT[clampi(time_of_day, 0, RAIN_LIGHT.size() - 1)]
	var night := time_of_day == TimeOfDay.NIGHT
	# (à noite o luar já é fraco: as nuvens tiram menos dele, para a pista não sumir)
	t["sun_energy"] = float(t["sun_energy"]) * lerpf(1.0, 0.7 if night else 0.42, a)
	t["sun_color"] = (t["sun_color"] as Color).lerp(RAIN_SUN, 0.7 * a)
	t["ambient_color"] = (t["ambient_color"] as Color).lerp(RAIN_AMBIENT, 0.6 * a)
	t["ambient_energy"] = float(t["ambient_energy"]) * lerpf(1.0, 1.0 if night else 1.18, a)
	t["exposure"] = float(t["exposure"]) * lerpf(1.0, 0.96, a)
	t["fog_color"] = (t["fog_color"] as Color).lerp(RAIN_FOG * light, 0.8 * a)
	t["fog_density"] = float(t["fog_density"]) * lerpf(1.0, 2.3, a)
	t["mist"] = (t["mist"] as Color).lerp(RAIN_FOG * light, 0.7 * a)
	t["mist_density"] = float(t["mist_density"]) * lerpf(1.0, 1.5, a)
	t["sky_top"] = (t["sky_top"] as Color).lerp(RAIN_SKY_TOP * light, 0.9 * a)
	t["sky_horizon"] = (t["sky_horizon"] as Color).lerp(RAIN_SKY_HORIZON * light, 0.9 * a)
	t["cloud_lit"] = (t["cloud_lit"] as Color).lerp(RAIN_CLOUD_LIT * light, 0.9 * a)
	t["cloud_shade"] = (t["cloud_shade"] as Color).lerp(RAIN_CLOUD_SHADE * light, 0.9 * a)
	t["cloud_coverage"] = lerpf(float(t["cloud_coverage"]), 0.97, a)
	t["fill"] = float(t["fill"]) * lerpf(1.0, 1.3, a)
	t["rim"] = float(t["rim"]) * lerpf(1.0, 0.55, a)
	return t


static func night_amount(time_of_day: int) -> float:
	match time_of_day:
		TimeOfDay.NIGHT:
			return 1.0
		TimeOfDay.SUNSET:
			return 0.35
	return 0.0
