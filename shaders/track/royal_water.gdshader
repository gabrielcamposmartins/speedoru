// Rio e lago do Circuito Vale Real (estilo anime, opaco): azul-turquesa mais claro no raso, reflexo
// do céu em ângulo rasante, riscos de luz correndo com a corrente e espuma na margem.
// UV.x = metros ao longo da corrente; UV.y = metros através; COLOR.r = 0 na margem .. 1 no fundo;
// COLOR.g = força da corrente (0 no lago parado .. 1 no rio).
// ROUGHNESS quase 0: o contorno anime (outline_post) não desenha a água.
shader_type spatial;
render_mode cull_back, diffuse_toon, specular_schlick_ggx;

uniform vec3 deep_color : source_color = vec3(0.1, 0.42, 0.6);
uniform vec3 shallow_color : source_color = vec3(0.3, 0.72, 0.78);
uniform vec3 foam_color : source_color = vec3(0.94, 0.98, 1.0);
uniform float flow_speed = 1.6;
global uniform float night;

varying vec3 wpos;

float whash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float wnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(whash(i), whash(i + vec2(1.0, 0.0)), u.x), mix(whash(i + vec2(0.0, 1.0)), whash(i + vec2(1.0)), u.x), u.y);
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float depth = COLOR.r;
	float flow = COLOR.g;
	float t = TIME * flow_speed;
	// Corrente: no rio os riscos correm ao longo de UV.x; no lago, ondulação lenta no plano
	vec2 fuv = mix(wpos.xz * 0.35 + vec2(TIME * 0.04, TIME * 0.025), vec2(UV.x * 0.1 - t * 0.12, UV.y * 0.75), flow);
	float n1 = wnoise(fuv * 2.0);
	float n2 = wnoise(fuv * 4.7 + 7.0);
	float n3 = wnoise(fuv * 9.1 + 3.0);
	float streak = smoothstep(0.6, 0.9, n1 * 0.5 + n2 * 0.3 + n3 * 0.2);
	vec3 c = mix(shallow_color, deep_color, smoothstep(0.0, 0.85, depth));
	c = mix(c, foam_color, streak * mix(0.1, 0.3, flow));
	// Espuma na margem, mexendo
	float shore = 1.0 - smoothstep(0.0, 0.22, depth - (n2 - 0.5) * 0.12);
	c = mix(c, foam_color, shore * 0.75);
	ALBEDO = c * mix(1.0, 0.55, night);
	// Ondulação do reflexo
	float ax = wnoise(wpos.xz * 0.9 + vec2(t * 0.3, 0.0)) - 0.5;
	float az = wnoise(wpos.xz * 0.9 + vec2(11.0, t * 0.27)) - 0.5;
	NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4(ax, 0.0, az, 0.0)).xyz * 0.12);
	ROUGHNESS = 0.012;
	SPECULAR = 0.6;
	METALLIC = 0.0;
}
