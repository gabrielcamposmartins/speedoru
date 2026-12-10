shader_type spatial;
// Raios no chão atrás das rodas traseiras (rastro "Raios no chão" do CarParticles): uma faixa deitada no
// asfalto (TrailRibbon GROUND) em que fios de raio serpenteiam por onde a roda passou e ficam ali um
// tempo, até se desfazerem em pedaços com a idade (alfa da cor de vértice).
// UV.x vai de uma borda à outra da faixa. Os fios são desenhados com ruído no mundo (ficam parados no
// asfalto) sorteado de novo `rate` vezes por segundo (dançam no lugar). UV.y só existe na amostra
// parada da vitrine (uma placa atrás da roda): ali a faixa some ao longo do comprimento.
// Alfa pré-multiplicado: o fio claro cobre o fundo (aparece de dia) e o brilho azulado soma luz.
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled;

uniform vec4 tint : source_color = vec4(0.45, 0.75, 1.0, 1.0);
uniform vec4 tint_2 : source_color = vec4(0.7, 0.55, 1.0, 1.0);
uniform float rate = 12.0;

varying vec3 wpos;

float hash2(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

// Ruído de valor com interpolação reta: quinas vivas (o zigue-zague dos fios).
float jag(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	return mix(mix(hash2(i), hash2(i + vec2(1.0, 0.0)), f.x), mix(hash2(i + vec2(0.0, 1.0)), hash2(i + vec2(1.0)), f.x), f.y);
}

// O mesmo ruído com interpolação macia (galhos e manchas, sem quinas).
float soft(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash2(i), hash2(i + vec2(1.0, 0.0)), f.x), mix(hash2(i + vec2(0.0, 1.0)), hash2(i + vec2(1.0)), f.x), f.y);
}

mat2 turn(float a) {
	return mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a)));
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float u = UV.x * 2.0 - 1.0;
	float life = COLOR.a * (1.0 - smoothstep(0.0, 1.0, UV.y));
	float beat = floor(TIME * rate);
	// O ruído é girado em relação ao mundo, cada camada num ângulo: as quinas dos fios e as manchas não
	// ficam alinhadas com os eixos do mundo (apareciam traços retos e blocos)
	vec2 ga = turn(0.62) * wpos.xz;
	vec2 gb = turn(-1.13) * wpos.xz;
	// Quanto u muda por pixel: a distância até cada fio é corrigida pela inclinação dele (um fio
	// atravessando a faixa de lado não fica mais fino que um fio ao longo dela)
	float gu = max(length(vec2(dFdx(u), dFdy(u))), 1e-6);
	// Fio principal: serpenteia de um lado ao outro da faixa
	float f1 = u - (jag(ga * 1.5 + beat * 17.3) * 0.6 + jag(gb * 4.3 + beat * 7.1) * 0.4 - 0.5) * 1.2;
	float d1 = abs(f1) / max(length(vec2(dFdx(f1), dFdy(f1))) / gu, 1.0);
	// Segundo fio, mais fino e mais solto
	float f2 = u - (jag(gb * 2.3 + 31.7 + beat * 11.9) * 0.6 + jag(ga * 6.1 + beat * 3.7) * 0.4 - 0.5) * 1.6;
	float d2 = abs(f2) / max(length(vec2(dFdx(f2), dFdy(f2))) / gu, 1.0);
	// Galhos: um terceiro fio, bem fino e de vaivém mais largo, que só aparece em trechos
	float f3 = u - (jag(ga * 2.9 + 77.1 + beat * 13.1) * 0.55 + jag(gb * 5.5 + beat * 9.7) * 0.45 - 0.5) * 2.3;
	float d3 = abs(f3) / max(length(vec2(dFdx(f3), dFdy(f3))) / gu, 1.0);
	float branch = smoothstep(0.5, 0.62, soft(gb * 1.3 + beat * 4.1));
	// Com a idade a faixa se desfaz em pedaços (cada pedaço do asfalto apaga numa hora)
	float patchy = soft(ga * 0.8 + 5.0) * 0.7 + soft(gb * 2.1 + 9.0) * 0.3;
	float alive = smoothstep(1.0 - life, 1.0 - life + 0.2, patchy * 0.85 + 0.15);
	float fresh = smoothstep(0.55, 1.0, life);
	float edge = 1.0 - smoothstep(0.72, 1.0, abs(u));
	float core = smoothstep(0.055, 0.018, d1) + smoothstep(0.03, 0.01, d2) * 0.6 + smoothstep(0.024, 0.008, d3) * 0.5 * branch;
	core = clamp(core, 0.0, 1.1);
	float glow = exp(-d1 * 8.0) * 0.6 + exp(-d2 * 12.0) * 0.25 + exp(-d3 * 14.0) * 0.15 * branch;
	// (o conjunto pisca um pouco a cada sorteio)
	float on = alive * edge * (0.55 + 0.45 * fresh) * (0.75 + 0.25 * step(0.3, hash2(vec2(beat, 3.0))));
	vec3 shade = mix(tint.rgb, tint_2.rgb, soft(ga * 0.6));
	ALBEDO = (vec3(1.0) * core * 1.5 + shade * (glow * 1.4 + 0.05 * life)) * on;
	ALPHA = clamp((core * 0.75 + glow * 0.3) * on, 0.0, 1.0);
}
