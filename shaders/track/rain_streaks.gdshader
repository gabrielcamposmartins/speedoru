shader_type spatial;
// Chuva (scripts/world/rain_fx.gd): um cilindro em volta da câmera, desenhado uma vez por câmera,
// com três camadas de riscos calculadas no próprio shader (perto, meio, longe: tamanhos e
// velocidades diferentes). Sem partículas, sem colisão e sem passe extra: é o custo de um
// retângulo transparente do tamanho da tela.
//
// A malha fica na origem do mundo; o vertex() a leva para a posição da câmera de quem desenha
// (cada metade da tela dividida tem a sua chuva sem nenhum script por câmera). `speed` é a
// velocidade do carro seguido (m/s): os riscos deitam para trás nos lados, como a chuva vista de
// um carro andando. O teste de profundidade fica ligado: o que está mais perto que o cilindro
// (o cockpit, um muro encostado) cobre a chuva.
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, skip_vertex_transform, blend_mix, fog_disabled;

uniform vec4 tint : source_color = vec4(0.82, 0.87, 0.95, 1.0);
uniform float amount : hint_range(0.0, 1.0) = 1.0;
uniform float speed = 0.0;
uniform float alpha = 0.34;

varying vec3 dir_local;

float hash(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

void vertex() {
	dir_local = VERTEX;
	// Em volta da câmera: no espaço da vista a câmera está na origem, então basta girar o vértice
	VERTEX = mat3(VIEW_MATRIX) * VERTEX;
	NORMAL = vec3(0.0, 0.0, 1.0);
}

// Uma camada de riscos: colunas × linhas, cada célula com um risco em posição e fase sorteadas.
float layer(vec2 uv, float cols, float rows, float fall, float width, float len, float seed) {
	vec2 p = vec2(uv.x * cols, uv.y * rows + TIME * fall);
	vec2 cell = floor(p);
	vec2 f = fract(p);
	float h = hash(cell + seed);
	float x = f.x - 0.5 - (h - 0.5) * 0.7;
	float y = fract(f.y + h * 7.0);
	float streak = smoothstep(width, 0.0, abs(x)) * smoothstep(0.0, 0.12, y) * smoothstep(len, len - 0.25, y);
	return streak * step(0.35, hash(cell * 1.7 + seed + 3.0));
}

void fragment() {
	// Ângulo em volta da câmera (0..1) e altura no cilindro (0 embaixo, 1 em cima)
	float ang = atan(dir_local.z, dir_local.x);
	vec2 uv = vec2(ang / 6.2831853 + 0.5, UV.y);
	// Andando, a chuva vem de frente: nos lados os riscos deitam para trás (mais em cima, onde a
	// gota ainda está à frente)
	vec3 fwd = -INV_VIEW_MATRIX[2].xyz;
	float rel = ang - atan(fwd.z, fwd.x);
	float lean = clamp(speed / 70.0, 0.0, 1.0);
	uv.x += (uv.y - 0.5) * sin(rel) * lean * 0.035;
	// Mais rápida e mais comprida com a velocidade
	float fall = 1.0 + lean * 0.9;
	float a = layer(uv, 150.0, 7.0, 5.2 * fall, 0.07, 0.9, 0.0) * 0.55
		+ layer(uv + 0.37, 260.0, 12.0, 6.6 * fall, 0.09, 0.8, 21.0) * 0.4
		+ layer(uv + 0.71, 420.0, 20.0, 8.0 * fall, 0.12, 0.7, 47.0) * 0.28;
	// Some no alto e no pé do cilindro (sem borda visível olhando para cima ou para baixo)
	float edge = smoothstep(0.0, 0.2, UV.y) * smoothstep(1.0, 0.75, UV.y);
	ALBEDO = tint.rgb;
	ALPHA = clamp(a, 0.0, 1.0) * edge * alpha * amount;
}
