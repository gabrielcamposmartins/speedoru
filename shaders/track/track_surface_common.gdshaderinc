// Piso da pista (asfalto, zebras, cascalho, faixas pintadas): cor de vértice + granulação
// procedural em coordenadas de mundo (some com a distância para não serrilhar). Usado por
// track_surface.gdshader (sombreamento toon), track_surface_smooth.gdshader (sem toon: pista no céu)
// track_surface_gloss.gdshader (toon com brilho de verniz: pista fofa nas nuvens, SURFACE_GLOSS) e
// track_surface_hex.gdshader (placas hexagonais de vidro com as juntas acesas: fundo do mar, SURFACE_HEX)
// e track_surface_neon.gdshader / track_surface_neon_smooth.gdshader (asfalto que reflete quando
// molha; SURFACE_NEON — o asfalto de Las Vegas e, com as luzes de cada lugar, o de Monza, Suzuka,
// Mônaco, Vale Real e da Sky Aerobase).
//
// Chão molhado (uniform global `rain_wet`, posto pelo Daylight quando chove): o visual molhado
// completo — asfalto mais escuro, poças lisas que refletem o céu e as luzes, gotas caindo nas poças
// — só aparece na chuva, em qualquer horário. Seco: de dia o asfalto é fosco (não reflete); à noite
// fica metade do reflexo que havia até a 0.18.0 (riscos de luz, brilho e escurecimento pela metade).
//
// Desgaste (weathering.gdshaderinc, pistas reais e Vale Real), pelo tipo de piso (wear_kind):
//   0 asfalto: tons de asfalto velho e remendado, brita aparecendo, manchas de óleo e trincas
//              seladas com piche;
//   1 zebra: tinta gasta e lascada, borracha preta dos pneus e terra;
//   2 cascalho: poeira e pedras de tons diferentes;
//   3 faixa pintada: tinta gasta, falhando;
//   4 cimento dos boxes: manchas de óleo maiores e marcas de pneu.

#include "res://shaders/track/weathering.gdshaderinc"
uniform float wear_kind = 0.0;

uniform float grain_scale = 6.0;
uniform float grain_strength : hint_range(0.0, 0.5) = 0.06;
uniform float patch_scale = 0.035;
uniform float patch_strength : hint_range(0.0, 0.5) = 0.05;
// Pedrinhas (cascalho): pontos claros e escuros maiores.
uniform float pebble_strength : hint_range(0.0, 1.0) = 0.0;
// Normal map projetado de cima (coordenadas de mundo); normal_scale = repetições por metro.
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic;
uniform float normal_strength = 0.0;
uniform float normal_scale = 0.5;
uniform float normal_fade_distance = 60.0;
#ifdef SURFACE_GLOSS
// Verniz (pista fofa nas nuvens): reflexo do céu e brilho do sol no piso.
uniform float gloss_roughness = 0.3;
uniform float gloss_specular = 0.42;
#endif

#ifdef SURFACE_HEX
// Placas hexagonais (pista do fundo do mar): lado a lado (m), cor das juntas acesas, a força delas e
// das placas que piscam, e o brilho de piso molhado.
uniform float hex_size = 0.72;
uniform vec3 hex_line : source_color = vec3(0.25, 0.95, 1.0);
uniform float hex_glow = 0.34;
uniform float hex_roughness = 0.2;
uniform float hex_specular = 0.5;
global uniform float night;
#endif

#ifdef SURFACE_NEON
// Asfalto que reflete quando molha. Seco e de dia: day_roughness / day_specular (fosco no asfalto;
// o cimento polido dos boxes tem os dele). Molhado (chuva) ou, pela metade, à noite: quanto
// escurece, o brilho de molhado e a força dos riscos de luz refletida (as luzes em volta da pista,
// em colunas de cor que vêm do horizonte até a câmera; neon_tones = as 8 cores sorteadas, lineares:
// repetir uma cor a deixa mais comum).
uniform float day_roughness = 0.9;
uniform float day_specular = 0.2;
uniform float neon_dark = 0.32;
uniform float neon_roughness = 0.22;
uniform float neon_specular = 0.55;
uniform float neon_reflect = 0.5;
uniform vec3 neon_tones[8];
global uniform float night;
// Quanto do visual molhado aparece numa noite seca (o reflexo noturno de antes era 1.0).
const float NIGHT_DRY_SHINE = 0.5;
#endif
// Chuva: 0 = pista seca, 1 = molhada.
global uniform float rain_wet;

varying vec3 world_pos;

float hash(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

// Desgaste do piso (veja o começo do arquivo). oil = 0..1 onde há mancha de óleo (fica mais lisa).
// Células de Voronoi: x = distância até a borda da célula (F2 - F1), y = id da célula. As bordas
// são trechos retos que mudam de direção nas quinas: o desenho das rachaduras (o contorno de um
// ruído suave faz laços e minhocas, que pareciam riscos desenhados no chão).
vec2 crack_cells(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	float d1 = 8.0;
	float d2 = 8.0;
	float id = 0.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 g = vec2(float(x), float(y));
			vec2 r = g + vec2(wx_hash2(i + g), wx_hash2(i + g + 17.0)) * 0.85 + 0.075 - f;
			float d = dot(r, r);
			if (d < d1) {
				d2 = d1;
				d1 = d;
				id = wx_hash2(i + g + 5.0);
			} else if (d < d2) {
				d2 = d;
			}
		}
	}
	return vec2(sqrt(d2) - sqrt(d1), id);
}

vec3 surface_wear(vec3 c, vec2 xz, float fine, out float oil) {
	oil = 0.0;
	if (weathering <= 0.0) {
		return c;
	}
	int kind = int(wear_kind + 0.5);
	vec3 o = c;
	if (kind == 0 || kind == 4) {
		// Asfalto (e cimento) envelhecido: tons largos de remendo e de piso mais gasto (cinza claro)
		float age = wx_fbm2(xz * 0.025 + 3.0);
		o = mix(o * 0.78, o * 1.28 + 0.014, smoothstep(0.3, 0.75, age));
		o *= 0.88 + 0.24 * wx_fbm2(xz * 0.18);
		// Brita aparecendo: pedrinhas claras e escuras de tamanhos variados, só perto (miúdas e
		// discretas: grandes e iguais pareciam bolinhas pintadas)
		vec2 agp = xz * 11.0;
		vec2 agc = floor(agp);
		float ag = wx_hash2(agc);
		float ag_r = mix(0.07, 0.19, wx_hash2(agc + 4.0));
		float dot_ag = 1.0 - smoothstep(ag_r * 0.55, ag_r, length(fract(agp) - 0.5 - (vec2(wx_hash2(agc + 1.0), wx_hash2(agc + 2.0)) - 0.5) * 0.6));
		o *= 1.0 + (step(0.84, ag) * 0.2 - step(ag, 0.12) * 0.15) * dot_ag * fine;
		// Manchas de óleo: escuras, arredondadas, espalhadas (maiores no cimento)
		float cellm = kind == 4 ? 4.0 : 6.0;
		vec2 oc = floor(xz / cellm);
		float oh = wx_hash2(oc + 11.0);
		vec2 ocenter = (oc + 0.2 + 0.6 * vec2(wx_hash2(oc + 3.0), wx_hash2(oc + 7.0))) * cellm;
		float orad = mix(0.25, kind == 4 ? 1.3 : 0.7, wx_hash2(oc + 5.0));
		float od = length((xz - ocenter) * vec2(1.0, 1.35)) / orad + (wx_noise2(xz * 3.0) - 0.5) * 0.5;
		oil = step(kind == 4 ? 0.55 : 0.72, oh) * (1.0 - smoothstep(0.6, 1.0, od));
		o = mix(o, o * 0.45, oil * 0.75);
		if (kind == 0) {
			// Rachaduras: uma rede de trincas (bordas de células de ~3 m, tortas por um ruído fino
			// para ficarem serrilhadas) da qual só uma parte aparece, em trechos com falhas; a
			// largura varia; a borda lascada fica um pouco mais clara; parte delas tem a faixa fosca
			// do piche velho da selagem; trincas finas de ~1 m saem das grandes; e, em manchas
			// pequenas, o "couro de jacaré" (placas de ~40 cm). Larguras em metros; longe esmaece.
			float zone = smoothstep(0.42, 0.62, wx_noise2(xz * 0.045 + 2.0));
			float tired = smoothstep(0.78, 0.88, wx_noise2(xz * 0.06 + 50.0));
			if (zone + tired > 0.001) {
				float near = mix(0.3, 1.0, fine);
				vec2 jit = (vec2(wx_noise2(xz * 1.2 + 4.0), wx_noise2(xz * 1.2 + 6.0)) - 0.5) * 0.45
					+ (vec2(wx_noise2(xz * 7.0), wx_noise2(xz * 7.0 + 3.0)) - 0.5) * 0.07;
				vec2 cell = crack_cells((xz + jit) / 3.2);
				float px = max(length(fwidth(xz)), 1e-4);
				float dm = cell.x * 1.6;
				float width = mix(0.004, 0.018, smoothstep(0.25, 0.85, wx_noise2(xz * 0.8 + 12.0)));
				float keep = smoothstep(0.48, 0.58, wx_noise2(xz * 0.55 + 30.0)) * zone;
				float crack = (1.0 - smoothstep(width, width + px, dm)) * keep * min(width / px + 0.25, 1.0);
				float rim = max((1.0 - smoothstep(width, width + 0.025 + px, dm)) * keep - crack, 0.0);
				float sealed = smoothstep(0.6, 0.68, wx_noise2(xz * 0.03 + 77.0)) * zone;
				float bw = mix(0.04, 0.08, wx_noise2(xz * 1.6 + 3.0));
				float band = (1.0 - smoothstep(bw, bw + 0.015 + px, dm)) * sealed * smoothstep(0.4, 0.5, wx_noise2(xz * 0.4 + 15.0));
				float branch = 0.0;
				float bkeep = smoothstep(0.58, 0.68, wx_noise2(xz * 0.9 + 21.0)) * keep;
				if (bkeep > 0.001) {
					vec2 bc = crack_cells((xz + jit * 0.5) / 1.1 + 40.0);
					branch = (1.0 - smoothstep(0.0025, 0.0025 + px, bc.x * 0.55)) * min(0.0025 / px + 0.2, 1.0) * bkeep;
				}
				float web = 0.0;
				if (tired > 0.001) {
					vec2 tc = crack_cells((xz + jit * 0.3) / 0.42 + 80.0);
					web = (1.0 - smoothstep(0.003, 0.003 + px, tc.x * 0.21)) * min(0.003 / px + 0.2, 1.0) * tired
						* smoothstep(0.35, 0.5, wx_noise2(xz * 3.0 + 60.0));
					o *= 1.0 + (tc.y - 0.5) * 0.06 * tired;
				}
				o = mix(o, o * 0.62, band * 0.5 * near);
				o *= 1.0 + rim * 0.14 * near;
				o = mix(o, vec3(0.02, 0.019, 0.018), clamp(crack + branch * 0.7 + web * 0.6, 0.0, 1.0) * 0.85 * near);
			}
		} else {
			// Marcas de pneu no cimento dos boxes: manchas escuras deformadas (não faixas retas)
			vec2 tw = (vec2(wx_noise2(xz * 0.3 + 3.0), wx_noise2(xz * 0.3 + 8.0)) - 0.5) * 3.0;
			float tyre = smoothstep(0.6, 0.8, wx_noise2(xz * 0.22 + tw) * 0.7 + wx_noise2(xz * 1.1) * 0.3);
			o = mix(o, o * 0.6, tyre * 0.6);
		}
		// Marcas do tempo: manchas de umidade e de sujeira, de bordas moles
		o = mix(o, o * 0.82, wx_blotch(vec3(xz.x, 0.0, xz.y), 3.0) * 0.45);
		o = mix(o, vec3(wx_luma(o)), 0.3);
	} else if (kind == 1) {
		// Zebra: tinta lascada (aparece o cimento por baixo), borracha preta e terra
		o *= mix(1.0, 0.7, smoothstep(0.4, 0.9, wx_luma(o)));
		float chip = smoothstep(0.56, 0.68, wx_fbm2(xz * 1.6 + 5.0));
		o = mix(o, vec3(0.16, 0.155, 0.14), chip * 0.7);
		float rubber = smoothstep(0.4, 0.75, wx_fbm2(xz * vec2(0.6, 0.6) + 2.0));
		o = mix(o, o * 0.3 + vec3(0.008), rubber * 0.6);
		o = mix(o, o * vec3(0.7, 0.62, 0.5), wx_blotch(vec3(xz.x, 0.0, xz.y), 4.0) * 0.4);
		o = mix(o, vec3(wx_luma(o)), 0.15);
	} else if (kind == 2) {
		// Cascalho: poeira clara em manchas e pedras de tons diferentes
		o = mix(o, vec3(wx_luma(o)), 0.25);
		o *= 0.82 + 0.36 * wx_fbm2(xz * 0.3);
		o = mix(o, o * vec3(1.15, 1.08, 0.95) + 0.02, smoothstep(0.55, 0.8, wx_noise2(xz * 0.12)) * 0.4);
	} else {
		// Faixa pintada: tinta gasta, falhando (aparece o escuro do asfalto)
		float worn = smoothstep(0.55, 0.75, wx_fbm2(xz * 2.2 + 1.0));
		o = mix(o * (0.85 + 0.15 * wx_noise2(xz * 0.4)), vec3(0.07, 0.07, 0.075), worn * 0.7);
	}
	return mix(c, o, weathering);
}

#ifdef SURFACE_NEON
// Cor de uma luz distante pela coluna `id` (uma das 8 de neon_tones: letreiros, refletores, janelas).
vec3 neon_tone(float id) {
	return neon_tones[int(hash(vec2(id, 7.3)) * 7.999)];
}

// Luz refletida numa direção horizontal (ângulo `az`, rad): colunas de cor de larguras e forças variadas.
vec3 neon_columns(float az, float count, float seed) {
	float x = az * count / 6.2831853;
	float id = floor(x) + seed;
	float f = fract(x);
	float on = step(0.45, hash(vec2(id, 1.7)));
	float width = 0.25 + 0.6 * hash(vec2(id, 3.1));
	float shape = smoothstep(0.5 * width + 0.12, 0.5 * width - 0.12, abs(f - 0.5));
	return neon_tone(id) * on * shape * (0.4 + 0.6 * hash(vec2(id, 5.9)));
}
#endif

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	// Base tangente alinhada ao mundo (u = X, v = Z) para o normal map projetado de cima
	TANGENT = normalize(vec3(1.0, 0.0, 0.0) - NORMAL * NORMAL.x);
	BINORMAL = normalize(cross(TANGENT, NORMAL));
}

void fragment() {
	vec3 c = COLOR.rgb;
	vec2 gp = world_pos.xz * grain_scale;
	float fade = clamp(1.0 - length(fwidth(gp)) * 0.6, 0.0, 1.0);
	// Granulação suave (duas oitavas de ruído) em vez de blocos
	float grain = (value_noise(gp) * 0.6 + value_noise(gp * 2.7 + 13.0) * 0.4 - 0.5) * 2.0 * grain_strength * fade;
	float patches = (value_noise(world_pos.xz * patch_scale) - 0.5) * 2.0 * patch_strength;
	c *= 1.0 + grain + patches;
	if (pebble_strength > 0.0) {
		vec2 pp = world_pos.xz * 3.0;
		vec2 cell = floor(pp);
		vec2 f = fract(pp) - 0.5 - (vec2(hash(cell), hash(cell + 7.0)) - 0.5) * 0.5;
		float pebble = smoothstep(0.22, 0.12, length(f)) * clamp(1.0 - length(fwidth(pp)) * 0.8, 0.0, 1.0);
		c *= 1.0 + (hash(cell + 3.0) - 0.45) * pebble * pebble_strength;
	}
	float oil;
	c = surface_wear(c, world_pos.xz, fade, oil);
#ifdef SURFACE_GLOSS
	// (a cor do vértice lida como sRGB: a cor escrita no código é a que aparece na tela)
	c = pow(c, vec3(2.2));
#endif
#ifdef SURFACE_HEX
	// Grade de hexágonos em coordenadas de mundo: a célula mais perto e a distância até a borda dela
	vec2 hp = world_pos.xz / hex_size;
	const vec2 hs = vec2(1.0, 1.7320508);
	vec4 hc = floor(vec4(hp, hp - vec2(0.5, 1.0)) / hs.xyxy) + 0.5;
	vec4 hh = vec4(hp - hc.xy * hs, hp - (hc.zw + 0.5) * hs);
	vec4 hr = dot(hh.xy, hh.xy) < dot(hh.zw, hh.zw) ? vec4(hh.xy, hc.xy) : vec4(hh.zw, hc.zw + 0.5);
	vec2 ha = abs(hr.xy);
	float hedge = max(dot(ha, hs * 0.5), ha.x);
	float haa = length(fwidth(hp));
	float hfade = 1.0 - smoothstep(0.25, 0.9, haa);
	float hline = smoothstep(0.5 - 0.04 - haa, 0.5 - 0.012, hedge) * hfade;
	float hid = hash(hr.zw * 7.0 + 3.0);
	// Cada placa num tom; a junta um pouco mais clara
	c *= mix(1.0, 0.82 + 0.36 * hid, hfade);
	c = mix(c, c * 1.3 + hex_line * 0.03, hline);
	// Algumas placas acendem devagar (o brilho corre pela pista)
	float blink = step(0.955, hid) * (0.5 + 0.5 * sin(TIME * 1.3 + hid * 60.0)) * (1.0 - hedge * 1.6) * hfade;
	EMISSION = hex_line * (hline * hex_glow + blink * 0.3) * (0.75 + 0.1 * night);
#endif
#ifdef SURFACE_NEON
	// Manchas mais lisas e mais ásperas: as poças
	float puddle = smoothstep(0.25, 0.7, value_noise(world_pos.xz * 0.11) * 0.65 + value_noise(world_pos.xz * 0.43 + 9.0) * 0.35);
	float pool = mix(0.45, 1.0, puddle);
	// Quanto do visual molhado: inteiro na chuva; numa noite seca, metade do que era
	float shine = max(rain_wet, night * NIGHT_DRY_SHINE);
	// Riscos de luz refletida: só com luzes acesas (noite); na chuva, inteiros e um pouco mais fortes
	float streaks = pool * night * mix(NIGHT_DRY_SHINE, 1.15, rain_wet);
	// Asfalto molhado é mais escuro (de dia um pouco menos que à noite)
	c *= mix(1.0, neon_dark, max(night * NIGHT_DRY_SHINE, rain_wet * mix(0.5, 1.0, night)));
	// Gotas nas poças (só perto da câmera): anéis que abrem e somem
	float drops = 0.0;
	if (rain_wet > 0.001) {
		float near = 1.0 - smoothstep(18.0, 46.0, length(world_pos - CAMERA_POSITION_WORLD));
		if (near > 0.0) {
			vec2 rp = world_pos.xz * 3.1;
			vec2 rc = floor(rp);
			float rh = hash(rc + 17.0);
			float phase = fract(TIME * (0.9 + rh * 0.7) + rh * 9.0);
			vec2 rf = fract(rp) - 0.5 - (vec2(hash(rc + 3.0), hash(rc + 31.0)) - 0.5) * 0.4;
			float ring = smoothstep(0.05, 0.0, abs(length(rf) - phase * 0.38)) * (1.0 - phase);
			drops = ring * near * rain_wet * (0.35 + 0.65 * puddle);
		}
	}
	if (night > 0.001) {
		vec3 to_cam = CAMERA_POSITION_WORLD - world_pos;
		float cam_dist = length(to_cam);
		vec3 view_w = to_cam / max(cam_dist, 0.001);
		// Reflexo num chão plano: a direção horizontal do raio refletido aponta para a luz distante
		float az = atan(-view_w.z, -view_w.x);
		// (a granulação entorta um pouco o reflexo: riscos tremidos de perto)
		az += (value_noise(world_pos.xz * 1.7) - 0.5) * 0.016 * clamp(14.0 / max(cam_dist, 1.0), 0.0, 1.0);
		vec3 lights = neon_columns(az, 46.0, 0.0) + neon_columns(az + 0.37, 113.0, 40.0) * 0.6;
		// Mais forte em ângulo rasante (longe da câmera), some bem debaixo dela
		float graze = pow(1.0 - clamp(view_w.y, 0.0, 1.0), 4.0);
		EMISSION = lights * graze * streaks * neon_reflect * (0.8 + 0.4 * value_noise(gp * 0.5) * fade);
	}
	// (a gota clareia um instante a água da poça)
	c += drops * 0.05;
#endif
	ALBEDO = c;
#ifdef SURFACE_GLOSS
	ROUGHNESS = gloss_roughness;
	SPECULAR = gloss_specular;
#elif defined(SURFACE_NEON)
	// Seco: o acabamento de dia (fosco no asfalto). Molhado: liso nas poças, que na chuva viram espelho
	// (o piso da rugosidade segura o clarão dos refletores numa poça: brilho largo, sem estourar)
	float wet_rough = mix(1.0, neon_roughness, mix(pool, 1.0, rain_wet * 0.65)) * mix(1.0, mix(0.85, 0.5, puddle), rain_wet);
	ROUGHNESS = clamp(mix(min(day_roughness + 0.1 * (1.0 - puddle), 1.0), wet_rough, shine) + drops * 0.15 - oil * 0.35, 0.12, 1.0);
	SPECULAR = mix(day_specular, mix(0.1, neon_specular, mix(pool, 1.0, rain_wet * 0.65)) + 0.08 * rain_wet, shine) + oil * 0.15;
#elif defined(SURFACE_HEX)
	ROUGHNESS = hex_roughness;
	SPECULAR = hex_specular;
#else
	// Zebras e faixas pintadas ganham um brilho de molhado na chuva (o cascalho, não)
	ROUGHNESS = mix(1.0, 0.42, rain_wet * step(pebble_strength, 0.0));
#endif
	if (normal_strength > 0.0) {
		NORMAL_MAP = texture(normal_tex, world_pos.xz * normal_scale).rgb;
		float dist = length(world_pos - CAMERA_POSITION_WORLD);
		NORMAL_MAP_DEPTH = normal_strength * (1.0 - smoothstep(normal_fade_distance * 0.5, normal_fade_distance, dist));
	}
}
