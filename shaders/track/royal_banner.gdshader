// Estandartes do Circuito Vale Real: pano na cor do vértice com o leão dourado do brasão.
// UV = posição no pano (x: 0..1 na largura; y: 0 no alto, preso, .. 1 embaixo, solto). O emblema
// ocupa emblem_rect (x, y, largura, altura, em UV); o pano balança mais quanto mais longe do alto.
// Com sway = 0 (escudos, placas) nada se mexe.
// Com desgaste (weathering.gdshaderinc): pano desbotado, barra de baixo encardida e respingada.
shader_type spatial;
render_mode cull_disabled, diffuse_toon, specular_disabled;

#include "res://shaders/track/weathering.gdshaderinc"

uniform sampler2D emblem : source_color, filter_linear_mipmap, repeat_disable;
uniform vec3 emblem_color : source_color = vec3(0.98, 0.78, 0.2);
uniform vec4 emblem_rect = vec4(0.08, 0.2, 0.84, 0.34);
uniform float sway = 0.16;

varying float fold;

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float t = clamp(UV.y, 0.0, 1.0);
	fold = sin(TIME * 2.4 + (w.x + w.z) * 0.33 - t * 3.2);
	float flutter = sin(TIME * 5.1 + t * 9.0 + w.x * 0.7) * 0.3;
	VERTEX += NORMAL * (fold * 0.7 + flutter) * sway * t;
}

void fragment() {
	// A cor de vértice chega linear: lida como sRGB (senão o vermelho vira cor-de-rosa)
	vec3 c = pow(COLOR.rgb, vec3(2.2));
	vec2 e = (UV - emblem_rect.xy) / emblem_rect.zw;
	float inside = step(0.0, e.x) * step(e.x, 1.0) * step(0.0, e.y) * step(e.y, 1.0);
	c = mix(c, emblem_color, texture(emblem, e).a * inside);
	c *= 0.92 + 0.1 * fold * clamp(UV.y, 0.0, 1.0) * step(0.001, sway);
	if (weathering > 0.0) {
		vec3 old = wx_desat(c, 0.2) * (0.88 + 0.2 * wx_noise2(UV * vec2(5.0, 9.0) + c.rg * 11.0));
		// Barra de baixo encardida (terra e chuva), mais nos panos compridos
		float hem = smoothstep(0.55, 1.0, UV.y) * (0.5 + 0.5 * wx_noise2(vec2(UV.x * 7.0, UV.y * 2.0)));
		old = mix(old, old * vec3(0.55, 0.48, 0.4), hem * 0.6);
		c = mix(c, old, weathering);
	}
	ALBEDO = c;
	// Rugosidade 0 = sem contorno anime (outline_post.gdshader)
	ROUGHNESS = 0.0;
	BACKLIGHT = c * 0.22;
}
