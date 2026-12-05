// Placas de anúncio (e os panos de brasão da Vale Real): a textura do atlas (UV) multiplicada pela
// cor de vértice, com um pouco de brilho próprio (as placas ficam legíveis na sombra). Toon, sem
// contorno anime (rugosidade 0), visível dos dois lados. É o que o StandardMaterial3D de antes
// fazia; o shader próprio é para o desgaste (weathering.gdshaderinc, pistas reais e Vale Real):
// impressão desbotada pelo sol, encardida em manchas e com escorridos de chuva.
shader_type spatial;
render_mode cull_disabled, diffuse_toon, specular_disabled;

#include "res://shaders/track/weathering.gdshaderinc"

uniform sampler2D atlas : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float emission_energy = 0.25;

varying vec3 world_pos;
varying vec3 world_n;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_n = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 tex = texture(atlas, UV).rgb;
	vec3 c = tex * COLOR.rgb;
	vec3 glow = tex;
	if (weathering > 0.0) {
		float near = 1.0 - smoothstep(30.0, 120.0, length(world_pos - CAMERA_POSITION_WORLD));
		vec3 o = wx_desat(c, 0.22) * mix(1.0, 0.8, smoothstep(0.4, 0.9, wx_luma(c)));
		o = mix(o, o * vec3(0.7, 0.67, 0.6), smoothstep(0.42, 0.78, wx_fbm3(world_pos * 0.25 + 4.0)) * 0.5);
		o = mix(o, o * 0.62, wx_streaks(world_pos * 1.4, normalize(world_n), near) * 0.55);
		c = mix(c, o, weathering);
		glow = mix(glow, glow * 0.7, weathering);
	}
	ALBEDO = c;
	EMISSION = glow * emission_energy;
	ROUGHNESS = 0.0;
}
