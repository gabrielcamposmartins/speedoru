// Ferro, aço e ouro do Circuito Vale Real (braseiros, grades, armaduras das estátuas, aros dos
// escudos, ponteiros): cor de vértice (escrita em sRGB), sombreamento toon com borda de luz. Com
// desgaste (weathering.gdshaderinc) o ferro escuro ganha ferrugem em pintas e escorridos e o
// metal claro e o ouro ficam embaçados (oxidação leve), sem ferrugem.
// Sem contorno anime (rugosidade 1), como todo o cenário.
shader_type spatial;
render_mode diffuse_toon, specular_disabled;

#include "res://shaders/track/weathering.gdshaderinc"
// Estilo realista (posto pelo render_style.gd)
uniform bool realistic = false;

varying vec3 world_pos;
varying vec3 world_n;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_n = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 c = pow(COLOR.rgb, vec3(2.2));
	float dist = length(world_pos - CAMERA_POSITION_WORLD);
	float near = 1.0 - smoothstep(30.0, 110.0, dist);
	vec3 vc = COLOR.rgb;
	float mx = max(vc.r, max(vc.g, vc.b));
	float sat = (mx - min(vc.r, min(vc.g, vc.b))) / max(mx, 0.001);
	// Ferro escuro e pouco colorido enferruja; o resto (aço claro, ouro, cores) só embaça
	float iron = (1.0 - smoothstep(0.2, 0.35, sat)) * (1.0 - smoothstep(0.35, 0.55, mx));
	vec3 rusty = wx_rust(c, world_pos, normalize(world_n), near, 0.9);
	vec3 dull = wx_desat(c, 0.25) * (0.85 + 0.2 * wx_fbm3(world_pos * 1.2));
	dull = mix(dull, dull * 0.7, wx_streaks(world_pos * 1.5, normalize(world_n), near) * 0.4 * weathering);
	c = mix(mix(c, dull, weathering), rusty, iron);
	ALBEDO = c;
	ROUGHNESS = 1.0;
	RIM = 0.35 * (realistic ? 1.0 - weathering : 1.0);
	RIM_TINT = 0.5;
}
