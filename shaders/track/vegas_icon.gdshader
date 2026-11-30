// Marcos de Las Vegas montados em código (scripts/track/vegas_icons.gd: campanário, arco do triunfo,
// balão, templo romano, torre-guitarra, torre-agulha, pirâmide, passarelas...): cor de vértice lida
// como sRGB (a cor escrita no código é a que aparece), sombreamento toon.
//   * alfa da cor = 1: superfície comum; à noite recebe a luz dos refletores (`flood`), mais forte no
//     pé e caindo com a altura; `courses` > 0 risca fiadas (tijolo, pedra, andares de vidro);
//   * alfa < 1: parte acesa (lâmpadas, LED, ouro iluminado), sem sombra; alfa = 0 fica acesa direto e
//     alfa entre 0 e 1 é a fase: lâmpadas em sequência (a luz corre) ou cintilando (`sparkle`);
//     `hue_cycle` gira a cor das partes acesas (voltas por segundo).
shader_type spatial;
render_mode diffuse_toon, specular_toon;

uniform vec3 flood : source_color = vec3(1.0, 0.8, 0.5);
uniform float flood_energy = 0.55;
uniform float flood_height = 80.0;
uniform float base_y = 0.0;
uniform float courses = 0.0;
uniform float course_dark = 0.2;
uniform float glow_day = 0.9;
uniform float glow_night = 3.0;
uniform float sparkle = 0.0;
uniform float chase_speed = 1.2;
uniform float hue_cycle = 0.0;
uniform float gloss = 0.0;
global uniform float night;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

vec3 hue_turn(vec3 c, float a) {
	const vec3 k = vec3(0.57735);
	return c * cos(a) + cross(k, c) * sin(a) + k * dot(k, c) * (1.0 - cos(a));
}

void fragment() {
	vec3 c = pow(COLOR.rgb, vec3(2.2));
	if (COLOR.a < 0.99) {
		float on = 1.0;
		if (COLOR.a > 0.004) {
			if (sparkle > 0.5) {
				on = 0.3 + 0.7 * pow(max(sin(TIME * (2.2 + fract(COLOR.a * 7.0) * 2.0) + COLOR.a * 311.0), 0.0), 5.0);
			} else {
				on = fract(TIME * chase_speed - COLOR.a * 4.0) < 0.5 ? 1.0 : 0.25;
			}
		}
		if (hue_cycle > 0.0) {
			c = max(hue_turn(c, TIME * hue_cycle * 6.2831853), vec3(0.0));
		}
		ALBEDO = vec3(0.0);
		EMISSION = c * mix(glow_day, glow_night, night) * on;
		ROUGHNESS = 0.015;
		SPECULAR = 0.0;
	} else {
		if (courses > 0.0) {
			float row = world_pos.y / courses;
			float fade = 1.0 - smoothstep(0.15, 0.5, fwidth(row));
			c *= 1.0 - course_dark * smoothstep(0.86, 0.94, fract(row)) * fade;
		}
		ALBEDO = c;
		float up = mix(1.0, 0.4, clamp((world_pos.y - base_y) / flood_height, 0.0, 1.0));
		EMISSION = c * flood * flood_energy * up * night;
		// Sem contorno anime (cenário, como os prédios em volta): a rugosidade fica em 1 (fosco) ou
		// perto de 0 (o vidro e o metal polido, brilho pequeno e duro), nunca no meio
		bool glossy = gloss > 0.4;
		ROUGHNESS = glossy ? 0.015 : 1.0;
		SPECULAR = mix(0.2, 0.6, gloss);
		RIM = 0.2;
		RIM_TINT = 0.5;
	}
}
