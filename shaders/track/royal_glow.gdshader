// Luzes do Circuito Vale Real (janelas, lanternas, brasas, cristais da mina): emissivo na cor do
// vértice, com uma força de dia e outra à noite, e uma tremida opcional (fogo) que varia de lugar
// para lugar. COLOR.a < 1 apaga parte das luzes de dia (janelas: só algumas acesas).
shader_type spatial;
render_mode unshaded, shadows_disabled;

uniform float day_energy = 1.0;
uniform float night_energy = 2.5;
uniform float flicker : hint_range(0.0, 1.0) = 0.0;
// Pulso lento (cristais): 0 = nenhum
uniform float pulse : hint_range(0.0, 1.0) = 0.0;
global uniform float night;

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float seed = floor(wpos.x * 0.5) * 3.1 + floor(wpos.z * 0.5) * 7.7;
	float f = 1.0 - flicker * (0.5 + 0.5 * sin(TIME * 11.0 + seed) * sin(TIME * 6.3 + seed * 1.7));
	f *= 1.0 - pulse * (0.5 + 0.5 * sin(TIME * 1.4 + seed * 0.37));
	float lit = mix(COLOR.a, 1.0, night);
	vec3 base = pow(COLOR.rgb, vec3(2.2));
	vec3 c = base * mix(day_energy, night_energy, night) * f * lit;
	ALBEDO = mix(base * 0.18, c, clamp(lit, 0.0, 1.0));
	EMISSION = c * lit;
}
