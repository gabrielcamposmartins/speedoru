// Arcos de arco-íris da Rainbow Raceway (os que cruzam a pista, o da ponte, o do letreiro, o do
// castelo e os portais do túnel): faixas translúcidas, como vidro colorido / gelatina, animadas.
//   * UV.x = 0..1 ao longo do arco (de um pé ao outro); UV.y = 0 (borda de dentro) .. 1 (de fora);
//   * as cores vêm de `bands` (de fora para dentro), com a divisa entre as faixas ondulando devagar;
//   * um clarão corre ao longo do arco, as faixas "respiram" e pontinhos cintilam na superfície;
//   * mais opaco de lado (borda de vidro) e nas duas bordas; some um pouco nos pés (nas nuvens);
//   * sem luz (cor própria): de noite acende e entra no brilho (glow).
// A malha tem frente, verso e as duas bordas (CandyDecor.rainbow_glass): vistas uma através da outra,
// dão a espessura.
shader_type spatial;
render_mode blend_mix, unshaded, cull_disabled, depth_draw_never, shadows_disabled;

uniform vec3 bands[6] : source_color;
// Opacidade no meio das faixas (0..1) e o quanto as bordas e o ângulo rasante somam.
uniform float opacity = 0.5;
uniform float edge_opacity = 0.35;
// Brilho de dia e de noite (acima de 1 entra no glow).
uniform float day_energy = 1.05;
uniform float night_energy = 1.7;
// Clarões ao longo do arco: quantos cabem no arco e voltas por segundo.
uniform float waves = 2.0;
uniform float wave_speed = 0.12;
// Pontinhos cintilando (0 = nenhum); o comprimento do arco em metros e a fase vêm por instância.
uniform float sparkle = 1.0;
instance uniform float arc_length = 60.0;
instance uniform float phase = 0.0;
global uniform float night;

varying vec3 world_pos;
varying vec3 world_normal;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

float glass_hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void fragment() {
	float t = UV.x;
	float v = clamp(UV.y, 0.0, 1.0);
	// Divisas das faixas ondulando (um pouco, para não invadir a faixa vizinha)
	float wob = 0.022 * sin(t * 37.0 + TIME * 0.9 + phase * 6.28) + 0.014 * sin(t * 83.0 - TIME * 1.4 + phase * 11.0);
	float f = clamp((1.0 - v) + wob * smoothstep(0.0, 0.08, v) * smoothstep(0.0, 0.08, 1.0 - v), 0.0, 0.9999) * 6.0;
	int k = int(floor(f));
	float q = fract(f);
	vec3 col = bands[k];
	// Passagem suave entre as faixas
	if (k < 5) {
		col = mix(col, bands[k + 1], smoothstep(0.86, 1.0, q) * 0.5);
	}
	if (k > 0) {
		col = mix(col, bands[k - 1], (1.0 - smoothstep(0.0, 0.14, q)) * 0.5);
	}
	// Cada faixa é um tubinho de vidro: mais clara no meio, mais densa na divisa
	float tube = sin(q * 3.14159);
	col *= 0.86 + 0.22 * tube;
	// Clarão correndo ao longo do arco (inclinado: chega antes nas faixas de fora)
	float w = fract(t * waves - TIME * wave_speed + phase - v * 0.12);
	float flash = pow(max(1.0 - abs(w - 0.5) * 2.0, 0.0), 10.0);
	// Respiração das faixas, uma depois da outra
	float breath = 0.5 + 0.5 * sin(TIME * 1.1 - float(k) * 0.9 + phase * 6.28);
	// Pontinhos cintilando
	vec2 cell = vec2(floor(t * arc_length * 1.6), floor(v * 9.0));
	float h = glass_hash(cell + phase * 31.0);
	vec2 in_cell = vec2(fract(t * arc_length * 1.6), fract(v * 9.0)) - 0.5;
	float star = max(1.0 - length(in_cell) * 3.2, 0.0);
	float twinkle = step(0.9, h) * star * star * pow(max(sin(TIME * (1.6 + h * 2.4) + h * 60.0), 0.0), 6.0) * sparkle;
	// Vidro: mais opaco de lado e nas duas bordas do arco
	vec3 view = normalize(CAMERA_POSITION_WORLD - world_pos);
	float fres = pow(1.0 - abs(dot(view, world_normal)), 2.5);
	float rim = max(smoothstep(0.9, 1.0, v), 1.0 - smoothstep(0.0, 0.1, v));
	float feet = smoothstep(0.0, 0.05, t) * (1.0 - smoothstep(0.95, 1.0, t));
	float e = mix(day_energy, night_energy, night);
	vec3 lit = col * e * (0.92 + 0.16 * breath);
	lit = mix(lit, vec3(1.0) * e * 1.15, flash * 0.55 + twinkle);
	ALBEDO = lit;
	float a = opacity * (0.88 + 0.12 * breath) + edge_opacity * max(fres, rim * 0.6) + flash * 0.25 + twinkle * 0.6;
	ALPHA = clamp(a, 0.0, 0.96) * mix(0.35, 1.0, feet);
}
