// Bandeiras e bandeirolas tremulando. UV.x = 0 no mastro/corda e 1 na ponta solta:
// a onda empurra os vértices ao longo da normal, mais forte na ponta.
// Com desgaste (weathering.gdshaderinc): tecido desbotado pelo sol e um pouco sujo.
shader_type spatial;
render_mode cull_disabled, diffuse_toon, specular_disabled;

#include "res://shaders/track/weathering.gdshaderinc"

uniform float amplitude = 0.22;
uniform float speed = 6.0;
uniform float wavelength = 7.0;

varying float wave;

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float t = UV.x;
	wave = sin(TIME * speed - t * wavelength + (w.x + w.z) * 0.21 + w.y * 0.5);
	float flutter = sin(TIME * speed * 2.3 + t * 13.0 + w.x * 0.7) * 0.25;
	VERTEX += NORMAL * (wave + flutter) * amplitude * t;
}

void fragment() {
	// Dobras: faixas mais claras/escuras acompanhando a onda
	vec3 c = COLOR.rgb * (0.9 + 0.12 * wave * UV.x);
	// Desgaste: desbotado (mais claro e menos saturado) e encardido em manchas
	vec3 faded = mix(wx_desat(c, 0.25) * 1.05, c * vec3(0.75, 0.72, 0.66), wx_noise2(UV * vec2(3.0, 2.0) + COLOR.rg * 9.0) * 0.4);
	ALBEDO = mix(c, faded, weathering);
	// Rugosidade 0 = sem contorno anime (outline_post.gdshader)
	ROUGHNESS = 0.0;
	BACKLIGHT = COLOR.rgb * 0.25;
}
