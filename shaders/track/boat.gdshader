// Barcos do porto (MultiMesh): balanço na água por instância e cor do casco por instância.
// INSTANCE_CUSTOM = (cor do casco rgb, amplitude do balanço). COLOR.a < 0.5 marca o casco;
// o resto usa a cor de vértice. O barco aponta para +X (proa) no espaço local.
// Com desgaste (weathering.gdshaderinc): limo e sujeira na linha d'água do casco e manchas de sal.
shader_type spatial;
render_mode diffuse_toon, specular_disabled;

#include "res://shaders/track/weathering.gdshaderinc"
// Estilo realista (posto pelo render_style.gd)
uniform bool realistic = false;

varying vec3 hull_color;
varying float hull;
varying vec3 local_pos;

void vertex() {
	vec3 origin = MODEL_MATRIX[3].xyz;
	float phase = dot(origin.xz, vec2(0.071, 0.113));
	float amp = INSTANCE_CUSTOM.a;
	float roll = sin(TIME * 0.83 + phase) * amp * 0.09;
	float pitch = sin(TIME * 0.61 + phase * 1.7) * amp * 0.035;
	// Rolagem em volta do eixo da proa (X) e arfagem em volta do eixo transversal (Z)
	vec3 v = VERTEX;
	v = vec3(v.x, v.y * cos(roll) - v.z * sin(roll), v.y * sin(roll) + v.z * cos(roll));
	v = vec3(v.x * cos(pitch) - v.y * sin(pitch), v.x * sin(pitch) + v.y * cos(pitch), v.z);
	v.y += sin(TIME * 1.1 + phase * 2.3) * amp * 0.12;
	local_pos = VERTEX;
	VERTEX = v;
	vec3 n = NORMAL;
	n = vec3(n.x, n.y * cos(roll) - n.z * sin(roll), n.y * sin(roll) + n.z * cos(roll));
	NORMAL = n;
	hull_color = INSTANCE_CUSTOM.rgb;
	hull = 1.0 - step(0.5, COLOR.a);
}

void fragment() {
	vec3 c = mix(COLOR.rgb, hull_color, hull);
	if (weathering > 0.0) {
		// Linha d'água: faixa verde-escura irregular perto de onde o casco encontra o mar
		float wl = 1.0 - smoothstep(0.0, 0.35 + 0.2 * wx_noise2(local_pos.xz * 2.0), local_pos.y);
		vec3 o = wx_desat(c, 0.12) * (0.88 + 0.2 * wx_noise2(local_pos.xy * 1.7 + local_pos.z));
		o = mix(o, vec3(0.06, 0.08, 0.04), wl * hull * 0.7);
		o = mix(o, o * vec3(0.7, 0.68, 0.62), wx_noise2(vec2(local_pos.x * 3.0, local_pos.y * 0.6)) * hull * 0.35);
		c = mix(c, o, weathering);
	}
	ALBEDO = c;
	// Sem contorno anime: os barcos atracados são cenário, como os prédios do cais
	ROUGHNESS = 1.0;
	RIM = 0.2 * (realistic ? 1.0 - weathering : 1.0);
	RIM_TINT = 0.5;
}
