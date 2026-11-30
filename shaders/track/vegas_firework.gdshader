// Fogos de artifício sobre Las Vegas (VegasSky): um quadrado sempre de frente para a câmera, aditivo,
// só à noite. A cada `period` s sobe um rojão (risco fino de baixo até o meio) e estoura em dois
// anéis de fagulhas que abrem, caem um pouco com a gravidade, cintilam e somem; cada estouro com a
// sua cor (pelo número do estouro e `seed`). `offset` desloca o relógio de cada quadrado.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform float period = 4.5;
uniform float strength = 3.0;
instance uniform float offset = 0.0;
instance uniform float seed = 0.0;
global uniform float night;

float fw_hash(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

vec3 fw_hue(float h) {
	return clamp(abs(fract(h + vec3(0.0, 2.0 / 3.0, 1.0 / 3.0)) * 6.0 - 3.0) - 1.0, 0.0, 1.0);
}

void vertex() {
	// Sempre de frente para a câmera (o tamanho é o da malha)
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
}

// Um anel de `count` fagulhas: raio atual `radius`, rabo de `tail` (fração do raio).
float shell(vec2 q, float count, float radius, float tail, float id_seed, float flick) {
	float r = length(q);
	float ang = atan(q.y, q.x) / 6.2831853 + 0.5;
	float id = floor(ang * count);
	float f = fract(ang * count) - 0.5;
	float len = radius * (0.72 + 0.28 * fw_hash(vec2(id, id_seed)));
	// distância lateral até o raio da fagulha (em unidades do quadrado)
	float lateral = abs(f) / count * 6.2831853 * r;
	float along = (r - len * (1.0 - tail)) / max(len * tail, 0.0001);
	float streak = smoothstep(0.0, 1.0, along) * step(along, 1.0) * along;
	float head = smoothstep(0.02, 0.0, abs(r - len));
	float width = 0.006 + 0.004 * streak;
	float twinkle = 0.55 + 0.45 * step(0.5, fw_hash(vec2(id + floor(TIME * 18.0), id_seed + flick)));
	return (streak * 0.8 + head * 1.6) * smoothstep(width, width * 0.3, lateral) * twinkle;
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	p.y = -p.y;
	float clock = TIME / period + offset;
	float burst = floor(clock);
	float t = fract(clock);
	float h0 = fw_hash(vec2(burst, seed));
	vec2 center = vec2((h0 - 0.5) * 0.5, 0.25 + 0.2 * fw_hash(vec2(burst, seed + 3.0)));
	vec3 tone = fw_hue(fw_hash(vec2(burst, seed + 7.0)));
	vec3 tone2 = fw_hue(fw_hash(vec2(burst, seed + 11.0)));
	vec3 col = vec3(0.0);
	float rise = 0.16;
	if (t < rise) {
		// Rojão subindo: risco fino com a ponta acesa
		float k = t / rise;
		float y = mix(-1.0, center.y, k * (2.0 - k));
		float trail = smoothstep(0.012, 0.0, abs(p.x - center.x)) * step(p.y, y) * smoothstep(y - 0.35, y, p.y);
		col = vec3(1.0, 0.85, 0.6) * trail * 0.9;
	} else {
		float tb = (t - rise) / (1.0 - rise);
		float grow = 1.0 - exp(-5.0 * tb);
		vec2 q = p - center + vec2(0.0, 0.16 * tb * tb);
		float fade = pow(1.0 - tb, 1.6);
		float a = shell(q, 38.0, 0.46 * grow, 0.45, burst + seed, 1.0);
		float b = shell(q * mat2(vec2(0.96, 0.28), vec2(-0.28, 0.96)), 22.0, 0.27 * grow, 0.5, burst + seed + 5.0, 2.0);
		float flash = smoothstep(0.18, 0.0, length(q)) * smoothstep(0.12, 0.0, tb);
		col = (mix(tone, vec3(1.0), 0.25) * a + mix(tone2, vec3(1.0), 0.35) * b) * fade + vec3(1.0, 0.95, 0.85) * flash;
	}
	// Some nas bordas do quadrado
	float edge = smoothstep(1.0, 0.85, max(abs(p.x), abs(p.y)));
	ALBEDO = col * edge * strength * night;
}
