shader_type spatial;
// Raios (efeito extra do carro: scripts/car/car_extra_fx.gd): um arco elétrico fino que salta por cima
// da carroceria, de um lado do carro ao outro (`lengthwise` 0) ou de trás para a frente (`lengthwise` 1). A malha é
// uma fita de SEGMENTS segmentos (UV.x = 0 num pé do arco e 1 no outro; UV.y = 0 e 1 nas duas bordas da
// fita); o caminho é calculado aqui: meia elipse num plano vertical (de -span a +span na direção do
// arco, pés na altura `foot`, topo `rise` acima deles),
// quebrada em zigue-zague por nós sorteados de novo `rate` vezes por segundo, e a fita é virada para a
// câmera. A cada sorteio o arco muda de forma e de altura, anda um pouco para a frente ou para trás
// (`wander`), inclina (um pé à frente do outro) e pode ficar apagado (quanto menor `power`, mais vezes).
// Alfa pré-multiplicado, como as partículas do carro: o risco claro cobre o fundo (aparece de dia) e o
// brilho em volta, na cor escolhida, soma luz.
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled, skip_vertex_transform;

// Nós do zigue-zague ao longo do arco e segmentos da malha (múltiplo dos nós: as quinas caem em vértices).
const float NODES = 12.0;
const float SEGMENTS = 36.0;

uniform vec4 tint : source_color = vec4(0.56, 0.85, 1.0, 1.0);
uniform float span = 0.95;
uniform float foot = 0.3;
uniform float rise = 1.0;
uniform float wander = 0.3;
// 0 = o arco atravessa o carro (eixo x); 1 = corre ao longo dele (eixo z). E quanto um pé pode ficar
// fora da linha do outro (fração de span).
uniform float lengthwise = 0.0;
uniform float skew = 1.0;
// Largura da fita (m): o risco claro ocupa só o meio dela.
uniform float width = 0.11;
// Quanto cada nó sai do caminho (m).
uniform float jag = 0.16;
uniform float rate = 18.0;
uniform float seed = 0.0;
uniform float power = 1.0;

varying float across;
varying float along;
varying float shine;

float hash1(float n) {
	return fract(sin(n * 12.9898) * 43758.5453);
}

// Deslocamento sorteado do nó k no sorteio b (-0,5 a 0,5 em cada eixo).
vec3 node(float k, float b) {
	return vec3(hash1(k * 7.13 + b * 3.31 + seed * 17.0), hash1(k * 11.7 + b * 5.17 + seed * 23.0),
		hash1(k * 13.3 + b * 7.73 + seed * 31.0)) - 0.5;
}

// Ponto do arco em t (0 e 1 = os pés), no sorteio b, nas coordenadas do carro.
vec3 arc_point(float t, float b) {
	float a = 3.14159265 * (1.0 - t);
	float high = rise * (0.8 + 0.4 * hash1(b * 3.71 + seed * 67.0));
	vec3 radial = vec3(cos(a), sin(a), 0.0);
	vec3 p = vec3(radial.x * span, foot + radial.y * high, 0.0);
	// O arco inteiro anda para a frente ou para trás e inclina (um pé à frente do outro)
	p.z += (hash1(b * 1.37 + seed * 41.0) - 0.5) * 2.0 * wander;
	p.z += radial.x * (hash1(b * 2.11 + seed * 53.0) - 0.5) * skew * span;
	// (e o topo sai um pouco do meio: os arcos não ficam todos iguais)
	p.x += radial.y * (hash1(b * 4.43 + seed * 59.0) - 0.5) * 0.5 * span;
	// Zigue-zague: reta de um nó ao seguinte; os pés ficam presos
	float k = t * NODES;
	vec3 d = mix(node(floor(k), b), node(floor(k) + 1.0, b), fract(k));
	float pinned = smoothstep(0.0, 0.12, t) * smoothstep(1.0, 0.88, t);
	p += (radial * d.x * 2.0 + vec3(0.0, 0.0, 1.0) * d.z * 2.4) * jag * pinned;
	// (calculado no plano do arco: ao longo do carro, a direção do arco é z e a de lado é x)
	return lengthwise > 0.5 ? vec3(p.z, p.y, p.x) : p;
}

void vertex() {
	float t = UV.x;
	float clock = TIME * rate + seed * 13.0;
	float b = floor(clock);
	float step_t = 0.5 / SEGMENTS;
	vec3 here = arc_point(t, b);
	vec3 dir = arc_point(min(t + step_t, 1.0), b) - arc_point(max(t - step_t, 0.0), b);
	// Fita virada para a câmera: alarga na direção perpendicular ao caminho e ao raio de visão
	vec3 pv = (MODELVIEW_MATRIX * vec4(here, 1.0)).xyz;
	vec3 tv = (MODELVIEW_MATRIX * vec4(dir, 0.0)).xyz;
	vec3 side = cross(normalize(tv), normalize(pv));
	side = length(side) > 1e-4 ? normalize(side) : vec3(1.0, 0.0, 0.0);
	across = UV.y * 2.0 - 1.0;
	along = t;
	// (de longe a fita não fica mais fina que uns dois pixels)
	float w = max(width, -pv.z * 0.0026);
	VERTEX = pv + side * across * w * 0.5;
	NORMAL = vec3(0.0, 0.0, 1.0);
	// Aceso ou não neste sorteio, e o clarão que cai até o próximo
	float lit = step(1.0 - 0.9 * clamp(power, 0.0, 1.0), hash1(b * 5.3 + seed * 29.0));
	shine = lit * mix(1.0, 0.45, fract(clock));
}

void fragment() {
	float d = abs(across);
	float ends = smoothstep(0.0, 0.05, along) * smoothstep(1.0, 0.95, along);
	float core = smoothstep(0.24, 0.05, d);
	float glow = exp(-d * 4.5) * (1.0 - smoothstep(0.7, 1.0, d));
	float on = shine * ends;
	ALBEDO = (mix(tint.rgb, vec3(1.0), 0.8) * core * 1.5 + tint.rgb * glow * 1.8) * on;
	ALPHA = clamp((core * 0.8 + glow * 0.4) * on, 0.0, 1.0);
}
