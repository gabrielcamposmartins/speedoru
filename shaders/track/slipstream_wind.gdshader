// Esteira do vácuo, só em volta e logo atrás do carro da frente (scripts/race/slipstream_fx.gd).
// A malha são fitas no espaço do carro (frente = +Z): fitas que contornam a carroceria e se soltam
// para trás abrindo de leve, e dois vórtices em espiral das pontas da asa.
//   NORMAL = direção da fita; UV.x = posição ao longo (0 no carro, 1 no fim da cauda); UV.y = lado;
//   COLOR = (ordem de entrada do filete, tipo: 0 filete / 1 vórtice, largura, fase dos traços).
// O vértice vira a fita para a câmera e encolhe a cauda (`tail`, 0..1) para ela nunca chegar ao
// carro de trás (com a cauda quase sem espaço, a parte atrás do carro some). O fragmento desenha um
// véu fino contínuo com "cometas" de luz correndo para trás, mais brancos no miolo, na cor do vento
// perto do carro e mais azul no fim.
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled, skip_vertex_transform;

uniform float strength = 0.0;
uniform float tail = 1.0;
uniform float rear = -2.5;
uniform float width = 0.05;
uniform vec4 wind_color : source_color = vec4(0.6, 0.9, 1.0, 1.0);
uniform vec4 tail_color : source_color = vec4(0.26, 0.56, 1.0, 1.0);
uniform float brightness = 1.45;

// 0 na carroceria, 1 na parte da fita que fica atrás do carro.
varying float wake;

void vertex() {
	vec3 v = VERTEX;
	wake = smoothstep(rear, rear - 0.6, v.z);
	if (v.z < rear) {
		v.z = rear + (v.z - rear) * tail;
	}
	vec3 p = (MODELVIEW_MATRIX * vec4(v, 1.0)).xyz;
	vec3 along = normalize((MODELVIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec3 side = cross(along, normalize(p));
	float len = length(side);
	side = len > 0.001 ? side / len : vec3(1.0, 0.0, 0.0);
	// Fina nas pontas, cheia no meio
	float taper = 0.2 + 0.8 * sin(clamp(UV.x, 0.0, 1.0) * PI);
	p += side * (UV.y * 2.0 - 1.0) * width * COLOR.b * taper;
	VERTEX = p;
	NORMAL = vec3(0.0, 0.0, 1.0);
}

void fragment() {
	float order = COLOR.r;
	float vortex = step(0.5, COLOR.g);
	float t = UV.x;
	float across = 1.0 - abs(UV.y * 2.0 - 1.0);
	// Cometas: cabeça nítida na frente do movimento (para trás do carro), cauda que some
	float phase = fract(t * mix(1.7, 3.0, vortex) - TIME * mix(1.5, 2.1, vortex) + COLOR.a * 9.7);
	float comet = phase * phase * (1.0 - smoothstep(0.86, 1.0, phase));
	float line = mix(0.1, 0.22, vortex);
	float ends = smoothstep(0.0, 0.16, t) * (1.0 - smoothstep(0.55, 1.0, t));
	// Carro de trás colado: a cauda encolheu, a parte atrás do carro some
	ends *= mix(1.0, smoothstep(0.05, 0.45, tail), wake);
	// Mais filetes com o vácuo crescendo; os vórtices entram por último
	float gate = mix(smoothstep(order - 0.22, order, strength * 1.3), smoothstep(0.35, 0.7, strength), vortex);
	float soft = pow(across, 1.4);
	float core = pow(across, 4.0);
	vec3 col = mix(wind_color.rgb, tail_color.rgb, smoothstep(0.15, 0.85, t));
	col = mix(col, vec3(1.0), core * comet * 0.8);
	ALBEDO = col * brightness;
	ALPHA = clamp(strength * gate * ends * (line + comet * 1.3) * soft, 0.0, 1.0);
}
