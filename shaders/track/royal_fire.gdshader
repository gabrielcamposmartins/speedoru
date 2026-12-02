// Chama dos braseiros e tochas do Circuito Vale Real: quads cruzados (UV.x na largura, UV.y = 0 na
// base .. 1 na ponta) com a forma da chama recortada por ruído subindo; amarelo no miolo, laranja e
// vermelho nas bordas. COLOR.r = defasagem (cada chama dança no seu tempo).
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;

uniform float energy = 2.2;
global uniform float night;

float fhash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float fnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(fhash(i), fhash(i + vec2(1.0, 0.0)), u.x), mix(fhash(i + vec2(0.0, 1.0)), fhash(i + vec2(1.0)), u.x), u.y);
}

void vertex() {
	// A ponta balança
	float t = UV.y;
	VERTEX.x += sin(TIME * 5.0 + COLOR.r * 40.0 + VERTEX.y * 3.0) * 0.06 * t;
	VERTEX.z += cos(TIME * 4.2 + COLOR.r * 31.0) * 0.05 * t;
}

void fragment() {
	float t = TIME * 1.9 + COLOR.r * 17.0;
	float x = UV.x * 2.0 - 1.0;
	float y = UV.y;
	float n = fnoise(vec2(UV.x * 3.2 + COLOR.r * 9.0, y * 2.6 - t)) * 0.65 + fnoise(vec2(UV.x * 7.0, y * 5.5 - t * 1.7)) * 0.35;
	// Gota: larga embaixo, pontuda em cima, roída pelo ruído
	float width = (1.0 - y) * (0.55 + 0.45 * smoothstep(0.0, 0.25, y)) ;
	float body = width - abs(x) - (n - 0.45) * 0.55 * (0.3 + y);
	float a = smoothstep(0.0, 0.16, body);
	float core = smoothstep(0.25, 0.6, body);
	vec3 col = mix(vec3(1.0, 0.24, 0.04), vec3(1.0, 0.62, 0.1), smoothstep(0.0, 0.3, body));
	col = mix(col, vec3(1.0, 0.93, 0.55), core);
	ALBEDO = col * energy * mix(1.0, 1.5, night);
	ALPHA = a * (1.0 - smoothstep(0.82, 1.0, y));
}
