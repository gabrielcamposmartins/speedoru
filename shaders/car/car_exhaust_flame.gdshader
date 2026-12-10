shader_type spatial;
// Fogo de escapamento (efeito extra do carro: scripts/car/car_extra_fx.gd). A malha é uma gota comprida
// ao longo de -Z, de comprimento 1 e raio máximo 1 (UV.y = 0 na saída do escapamento, 1 na ponta;
// UV.x = volta em torno do eixo). O tamanho vem dos uniformes `size_radius` e `size_length` (m), que o
// script muda a cada quadro junto com `power` — e não da escala do nó: com a interpolação de física
// ligada, a escala posta num quadro chega atrasada e a chama aparecia um instante no tamanho antigo.
// A chama é desenhada como um desenho animado: o "calor" cai da saída para a ponta e do meio para a
// borda, um ruído que corre para trás rói a forma em línguas, e o calor vira quatro bandas de cor
// chapadas (borda escura, corpo na cor escolhida, dentro mais claro, miolo quase branco). Os vértices
// também incham e encolhem com o ruído (a silhueta não é uma gota lisa).
// Alfa pré-multiplicado: a chama cobre o fundo (a cor fica cheia mesmo de dia) e ainda soma brilho.
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_back, shadows_disabled, fog_disabled;

uniform vec4 tint : source_color = vec4(1.0, 0.48, 0.1, 1.0);
uniform float power = 1.0;
uniform float seed = 0.0;
uniform float brightness = 1.3;
uniform float size_radius = 0.1;
uniform float size_length = 1.0;
// Fim de um estouro: quanto da chama já se soltou da saída (0 = presa nela, 1 = toda solta).
uniform float gap = 0.0;

varying float endon;

float hash2(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash2(i), hash2(i + vec2(1.0, 0.0)), f.x), mix(hash2(i + vec2(0.0, 1.0)), hash2(i + vec2(1.0)), f.x), f.y);
}

float fbm(vec2 p) {
	return noise(p) * 0.6 + noise(p * 2.3 + 3.7) * 0.4;
}

void vertex() {
	float t = UV.y;
	float a = UV.x * 6.28318;
	// Línguas: o raio incha e encolhe com um ruído que corre da saída para a ponta (sem costura em
	// torno do eixo)
	float lobe = noise(vec2(cos(a) * 1.5 + seed * 5.0, sin(a) * 1.5 + t * 4.5 - TIME * 9.0));
	float swell = 1.0 + (lobe - 0.5) * 1.1 * smoothstep(0.04, 0.5, t);
	// A ponta treme de lado (a base fica presa na saída)
	float w = TIME * 23.0 + seed * 17.0;
	float sway = t * t * 0.55;
	vec3 v = VERTEX;
	v.xy *= swell;
	v.x += (sin(w + t * 9.0) * 0.6 + sin(w * 1.7 + t * 15.0) * 0.4) * sway;
	v.y += (cos(w * 1.3 + t * 11.0) * 0.6 + sin(w * 2.1 + t * 13.0) * 0.4) * sway;
	VERTEX = vec3(v.xy * size_radius, v.z * size_length);
	NORMAL = normalize(vec3(NORMAL.xy / max(size_radius, 1e-4), NORMAL.z / max(size_length, 1e-4)));
	// Vista de trás (a câmera olhando ao longo do eixo) a chama não tem borda de lado
	vec3 axis = normalize((MODELVIEW_MATRIX * vec4(0.0, 0.0, -1.0, 0.0)).xyz);
	vec3 to_cam = normalize(-(MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz);
	endon = abs(dot(axis, to_cam));
}

void fragment() {
	float t = UV.y;
	float a = UV.x * 6.28318;
	vec2 around = vec2(cos(a), sin(a)) * 1.3;
	float n = fbm(vec2(around.x + seed * 3.1, around.y + t * 2.6 - TIME * 8.0));
	// Do meio para a borda (de lado: 1 no meio, 0 na borda; vista de trás não há borda)
	float facing = abs(dot(normalize(NORMAL), normalize(VIEW)));
	float radial = mix(smoothstep(0.0, 0.8, facing), 0.8, endon * endon);
	// Calor: cai da saída para a ponta e do meio para a borda; o ruído rói a forma em línguas
	float along = pow(max(1.0 - t, 0.0), 0.75);
	float heat = radial * along * 1.15 + (n - 0.5) * 0.5 * (0.35 + t);
	heat *= smoothstep(0.0, 0.04, t) * (1.0 - smoothstep(0.86, 1.0, t));
	// Fim do estouro: a chama se solta da saída e segue para trás
	heat *= mix(1.0, smoothstep(gap - 0.12, gap + 0.04, t), step(0.001, gap));
	// Chama fraca: mais fria (menos bandas claras)
	float pw = clamp(power, 0.0, 1.0);
	heat *= mix(0.55, 1.0, pw);
	// Bandas chapadas, com a divisa suavizada só o bastante para não serrilhar
	float w = fwidth(heat) * 1.2 + 0.008;
	float b_edge = smoothstep(0.14 - w, 0.14 + w, heat);
	float b_body = smoothstep(0.34 - w, 0.34 + w, heat);
	float b_inner = smoothstep(0.56 - w, 0.56 + w, heat);
	float b_core = smoothstep(0.8 - w, 0.8 + w, heat);
	vec3 c_edge = tint.rgb * tint.rgb * 0.9 + tint.rgb * 0.1;
	vec3 c_inner = clamp(tint.rgb * 1.25 + vec3(0.25, 0.22, 0.0), 0.0, 1.0);
	vec3 c_core = mix(c_inner, vec3(1.0, 0.98, 0.92), 0.75);
	vec3 col = mix(c_edge, tint.rgb, b_body);
	col = mix(col, c_inner, b_inner);
	col = mix(col, c_core, b_core);
	float cover = b_edge * mix(0.7, 1.0, b_body) * smoothstep(0.0, 0.25, pw);
	ALBEDO = col * brightness * cover;
	ALPHA = cover * 0.88;
}
