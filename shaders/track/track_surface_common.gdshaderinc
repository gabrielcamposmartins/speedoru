// Piso da pista (asfalto, zebras, cascalho, faixas pintadas): cor de vértice + granulação
// procedural em coordenadas de mundo (some com a distância para não serrilhar). Usado por
// track_surface.gdshader (sombreamento toon), track_surface_smooth.gdshader (sem toon: pista no céu)
// track_surface_gloss.gdshader (toon com brilho de verniz: pista fofa nas nuvens, SURFACE_GLOSS) e
// track_surface_hex.gdshader (placas hexagonais de vidro com as juntas acesas: fundo do mar, SURFACE_HEX)
// e track_surface_neon.gdshader / track_surface_neon_smooth.gdshader (asfalto com reflexo: brilho
// acetinado de dia e, à noite, molhado refletindo as luzes em riscos de cor; SURFACE_NEON — o asfalto
// de Las Vegas e, com as luzes de cada lugar, o de Monza, Suzuka, Mônaco e da Sky Aerobase).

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
// Asfalto com reflexo. De dia: brilho acetinado (reflete o céu em ângulo rasante e o clarão do sol);
// day_roughness = 1 deixa fosco. À noite: quanto escurece, o brilho de molhado e a força dos riscos
// de luz refletida (as luzes em volta da pista, em colunas de cor que vêm do horizonte até a
// câmera; neon_tones = as 8 cores sorteadas, lineares: repetir uma cor a deixa mais comum).
uniform float day_roughness = 0.5;
uniform float day_specular = 0.35;
uniform float neon_dark = 0.32;
uniform float neon_roughness = 0.22;
uniform float neon_specular = 0.55;
uniform float neon_reflect = 0.5;
uniform vec3 neon_tones[8];
global uniform float night;
#endif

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
	// Manchas mais lisas e mais ásperas (de dia variam o brilho; à noite são as poças)
	float puddle = smoothstep(0.25, 0.7, value_noise(world_pos.xz * 0.11) * 0.65 + value_noise(world_pos.xz * 0.43 + 9.0) * 0.35);
	// Noite: asfalto escuro com poças de brilho (mais liso onde o ruído é alto) refletindo as luzes
	float wet = mix(0.45, 1.0, puddle) * night;
	c *= mix(1.0, neon_dark, night);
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
		EMISSION = lights * graze * wet * neon_reflect * (0.8 + 0.4 * value_noise(gp * 0.5) * fade);
	}
#endif
	ALBEDO = c;
#ifdef SURFACE_GLOSS
	ROUGHNESS = gloss_roughness;
	SPECULAR = gloss_specular;
#elif defined(SURFACE_NEON)
	// De dia o acetinado (um pouco mais áspero fora das manchas lisas); à noite o molhado das poças
	ROUGHNESS = mix(min(day_roughness + 0.1 * (1.0 - puddle), 1.0), mix(1.0, neon_roughness, mix(0.45, 1.0, puddle)), night);
	SPECULAR = mix(day_specular, mix(0.1, neon_specular, mix(0.45, 1.0, puddle)), night);
#elif defined(SURFACE_HEX)
	ROUGHNESS = hex_roughness;
	SPECULAR = hex_specular;
#else
	ROUGHNESS = 1.0;
#endif
	if (normal_strength > 0.0) {
		NORMAL_MAP = texture(normal_tex, world_pos.xz * normal_scale).rgb;
		float dist = length(world_pos - CAMERA_POSITION_WORLD);
		NORMAL_MAP_DEPTH = normal_strength * (1.0 - smoothstep(normal_fade_distance * 0.5, normal_fade_distance, dist));
	}
}
