// Material das construções (barreiras, prédios, arquibancadas, postes, casas, rochas...).
// A cor vem do vértice; três texturas projetadas no espaço do objeto (eixo dominante da normal)
// dão naturalidade:
//   detail_tex: grão do material (concreto/pintura), em duas escalas;
//   grime_tex:  manchas e escorridos de sujeira (1 = limpo);
//   normal_tex: pequenas deformidades (amassados, ondulações, poros).
// Também: juntas de painéis opcionais, sujeira perto do chão e borda iluminada (toon).
// Sem contorno anime, como todo o cenário: grava rugosidade 0, que o outline_post não desenha (o
// shader não tem reflexo, a rugosidade não muda a luz).
// Desgaste (weathering.gdshaderinc, só nas pistas reais e na Vale Real): manchas, escorridos de
// chuva, poeira em cima e respingo de terra embaixo no concreto e na pintura; na pedra da Vale Real
// também limo e musgo nas juntas e em cima, madeira acinzentada e telhados com musgo. No estilo
// realista essas pistas perdem a borda de luz (desenho) e o relevo fica também à noite.

#include "res://shaders/track/weathering.gdshaderinc"

uniform sampler2D detail_tex : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grime_tex : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float detail_scale = 0.6;
uniform float detail_strength : hint_range(0.0, 1.0) = 0.22;
uniform float grime_scale = 0.07;
uniform float grime_strength : hint_range(0.0, 1.0) = 0.45;
uniform float normal_scale = 0.35;
uniform float normal_strength = 0.55;
// Tamanho (m) das placas/painéis; 0 = sem juntas.
uniform float panel_size = 0.0;
uniform float ground_dirt : hint_range(0.0, 1.0) = 0.3;
uniform float rim_amount = 0.2;
// Estilo realista (posto pelo render_style.gd em todo ShaderMaterial que tem este uniform)
uniform bool realistic = false;
#ifdef ROYAL_STONE
// Pista medieval: força da cantaria (0 = pedra lisa: postes, pilares) e altura (m) de um bloco.
uniform float masonry : hint_range(0.0, 1.0) = 1.0;
uniform float stone_block = 0.62;
#endif
// Direção para o sol (mundo). Atualizada pelo Daylight; usada para estabilizar o normal map.
global uniform vec3 sun_dir_world;
global uniform float night;

varying vec3 local_pos;
varying vec3 local_normal;
varying vec3 world_pos;
varying vec3 world_n;

void vertex() {
	local_pos = VERTEX;
	local_normal = NORMAL;
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_n = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	// Base tangente do plano de projeção escolhido (mesmo eixo usado no fragment)
	vec3 an = abs(NORMAL);
	if (an.y >= an.x && an.y >= an.z) {
		TANGENT = vec3(1.0, 0.0, 0.0);
	} else if (an.x >= an.z) {
		TANGENT = vec3(0.0, 0.0, 1.0);
	} else {
		TANGENT = vec3(1.0, 0.0, 0.0);
	}
	TANGENT = normalize(TANGENT - NORMAL * dot(NORMAL, TANGENT));
	BINORMAL = normalize(cross(NORMAL, TANGENT));
}

vec2 projected_uv(vec3 p, vec3 n) {
	vec3 an = abs(n);
	if (an.y >= an.x && an.y >= an.z) {
		return p.xz;
	} else if (an.x >= an.z) {
		return vec2(p.z, -p.y);
	}
	return vec2(p.x, -p.y);
}

void fragment() {
	vec2 uv = projected_uv(local_pos, local_normal);
	float dist = length(world_pos - CAMERA_POSITION_WORLD);
	float near = 1.0 - smoothstep(40.0, 140.0, dist);

	float d1 = texture(detail_tex, uv * detail_scale).r;
	float d2 = texture(detail_tex, uv * detail_scale * 0.27 + vec2(0.31, 0.17)).r;
	float detail = mix(d2, d1 * 0.6 + d2 * 0.4, near);
#ifdef ROYAL_STONE
	// A cor de vértice chega linear: lida como sRGB a pedra, a madeira e os telhados saem do tom em
	// que foram escritos (sem isso tudo clareia: pedra quase branca, vermelho cor-de-rosa)
	vec3 vcol = pow(COLOR.rgb, vec3(2.2));
#else
	vec3 vcol = COLOR.rgb;
#endif
	vec3 c = vcol * (1.0 + (detail - 0.5) * 2.0 * detail_strength);

	float grime = texture(grime_tex, uv * grime_scale + vec2(0.13, 0.41)).r;
	c *= mix(1.0, grime, grime_strength);
	// Sujeira/umidade subindo do chão nas paredes
	float wall = 1.0 - abs(normalize(local_normal).y);
	c *= 1.0 - ground_dirt * (1.0 - smoothstep(0.0, 1.4, world_pos.y)) * wall;
	vec3 wn = normalize(world_n);
	// Desgaste: respingo de terra no pé das paredes (o chão do parque fica perto de y = 0)
	float dirt_low = (1.0 - smoothstep(0.0, 1.2, world_pos.y)) * wall;
	vec3 wx_c = wx_aged(c, world_pos, wn, near, dirt_low);

#ifdef ROYAL_STONE
	{
		// O que a cor de vértice é: cinza = pedra, marrom apagado = madeira, o resto fica (panos,
		// telhas, ouro)
		vec3 vc = COLOR.rgb;
		float mx = max(vc.r, max(vc.g, vc.b));
		float mn = min(vc.r, min(vc.g, vc.b));
		float sat = (mx - mn) / max(mx, 0.001);
		float is_stone = 1.0 - smoothstep(0.16, 0.26, sat);
		float is_wood = step(vc.b + 0.03, vc.g) * step(vc.g + 0.04, vc.r) * smoothstep(0.26, 0.36, sat)
			* (1.0 - smoothstep(0.64, 0.74, mx));
		// Cantaria: blocos mais largos que altos, fiadas desencontradas, cada bloco num tom
		vec2 bu = uv / vec2(stone_block * 1.9, stone_block);
		bu.x += 0.5 * mod(floor(bu.y), 2.0);
		vec2 bg = abs(fract(bu) - 0.5);
		float baa = fwidth(bu.x) * 1.5;
		float bseam = smoothstep(0.5 - 0.03 - baa, 0.5 - 0.008, max(bg.x, bg.y));
		float btone = fract(sin(dot(floor(bu), vec2(12.9898, 78.233))) * 43758.5453);
		vec3 stone_c = wx_c * vec3(1.0, 0.985, 0.94) * (0.9 + 0.2 * btone) * (1.0 - 0.34 * bseam * near);
		// Pedra velha: limo e musgo nas juntas, no alto dos blocos e em manchas
		stone_c = wx_moss(stone_c, world_pos, wn, near, bseam * masonry, 0.85);
		c = mix(c, stone_c, is_stone * masonry);
		// Pedra lisa (postes, pilares) e o que não é pedra: só o desgaste comum
		c = mix(c, wx_c, (1.0 - is_stone * masonry) * (1.0 - is_wood));
		// Madeira: tábuas de 26 cm (deitadas nas paredes), cada uma num tom, com um veio fino
		float pv = uv.y / 0.26;
		float pg = abs(fract(pv) - 0.5);
		float pseam = smoothstep(0.5 - 0.05 - fwidth(pv) * 1.5, 0.5 - 0.01, pg);
		float ptone = fract(sin(floor(pv) * 91.7) * 4375.85);
		float grain = sin(uv.x * 9.0 + ptone * 40.0 + sin(uv.x * 2.3) * 2.0) * 0.5 + 0.5;
		vec3 wood_c = c * (0.86 + 0.24 * ptone) * (1.0 - 0.3 * pseam * near) * (0.95 + 0.07 * grain * near);
		wood_c = wx_wood(wood_c, world_pos, wn, near);
		c = mix(c, wood_c, is_wood);
		// Telhas: fiadas a cada 42 cm de altura nas faces inclinadas de cor forte
		float ny = abs(normalize(local_normal).y);
		float sloped = smoothstep(0.2, 0.3, ny) * (1.0 - smoothstep(0.93, 0.98, ny));
		float tile = fract(world_pos.y / 0.42);
		c *= 1.0 - (1.0 - is_stone) * (1.0 - is_wood) * sloped * 0.22 * (1.0 - smoothstep(0.0, 0.45, tile)) * mix(0.4, 1.0, near);
		// Telhados velhos: musgo e manchas escuras entre as telhas
		c = mix(c, wx_moss(c, world_pos, wn, near, 1.0 - smoothstep(0.0, 0.45, tile), 0.6), (1.0 - is_stone) * (1.0 - is_wood) * sloped);
	}
#else
	c = wx_c;
	if (panel_size > 0.0) {
#ifdef SEA_STONE
		// Cantaria (pedra de Atlântida): blocos mais largos que altos em fiadas desencontradas, cada
		// um num tom, juntas mais fundas
		vec2 bu = uv / vec2(panel_size * 1.7, panel_size * 0.85);
		bu.x += 0.5 * mod(floor(bu.y), 2.0);
		vec2 g = abs(fract(bu) - 0.5);
		float aa = fwidth(bu.x) * 1.5;
		float seam = smoothstep(0.5 - 0.025 - aa, 0.5 - 0.006, max(g.x, g.y));
		c *= (0.9 + 0.2 * fract(sin(dot(floor(bu), vec2(12.9898, 78.233))) * 43758.5453)) * (1.0 - 0.32 * seam * near);
#else
		vec2 g = abs(fract(uv / panel_size) - 0.5);
		float aa = fwidth(uv.x / panel_size) * 1.5;
		float seam = smoothstep(0.5 - 0.012 - aa, 0.5 - 0.004, max(g.x, g.y));
		c *= 1.0 - 0.22 * seam * near;
#endif
	}
#endif
	ALBEDO = c;
	NORMAL_MAP = texture(normal_tex, uv * normal_scale + vec2(0.57, 0.23)).rgb;
	// Com sombreamento toon (dois degraus) o relevo faz o pixel alternar entre luz e sombra onde a
	// superfície está quase de lado/de costas para o sol: lá o normal map é atenuado (sem "cintilar").
	float facing_light = dot(normalize(NORMAL), normalize((VIEW_MATRIX * vec4(sun_dir_world, 0.0)).xyz));
	float stable = smoothstep(0.15, 0.55, facing_light);
	float down = smoothstep(-0.2, -0.6, normalize(local_normal).y);
	// À noite quem ilumina são os refletores, de perto e de lado (a lua de sun_dir_world quase não
	// conta): com o degrau do toon o relevo virava manchas de luz e sombra na parede ("camuflagem").
	// À noite o relevo some.
	// (no estilo realista não há degrau de luz: nas pistas com desgaste o relevo fica também à noite)
	float keep_relief = realistic ? weathering : 0.0;
	NORMAL_MAP_DEPTH = normal_strength * (1.0 + 0.5 * weathering) * mix(0.3, 1.0, near) * stable * (1.0 - down) * (1.0 - night * (1.0 - keep_relief));
	ROUGHNESS = 0.0;
	// Borda de luz é desenho: some no estilo realista das pistas com desgaste
	RIM = rim_amount * (realistic ? 1.0 - weathering : 1.0);
	RIM_TINT = 0.6;
#ifdef SEA_STONE
	// Pedra de Atlântida (sea_stone_common.gdshaderinc): mármore, musgo, coral e cáustica
	vec3 sea_n = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	ALBEDO = sea_stone_albedo(ALBEDO, world_pos, sea_n);
	EMISSION = sea_caustic_light(world_pos, sea_n, dist, TIME) * ALBEDO;
	// (sem reflexo do céu: sem contorno a rugosidade é 0 e a pedra virava um espelho da água)
	SPECULAR = 0.0;
#endif
}
