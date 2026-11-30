// Bichos de pelúcia da Rainbow Raceway (ursinhos e coelhinhos de blender/cloud_plush.py): pelúcia
// macia (luz envolvente, borda clara de pelo, relevo felpudo), a cor do pelo, a parte clara (o pelo
// clareado), o rosado das bochechas, do nariz e das solas, o escuro brilhante dos olhos e a cor de
// destaque (laço, coração) pelas máscaras da cor de vértice:
//   R = peso do aceno (gira em volta do ombro `pivot`, no plano da frente), G = parte clara,
//   B = 0,5 rosado / 1 escuro, A = destaque.
// O UV é a posição no emblema da barriga (raio 1; fora dela vale 9): arco-íris, coração, estrela,
// flor, sol ou lua, desenhado aqui (`emblem`).
// mode 0: acena com um braço; 1: balança o corpo de leve (o que abraça o coração); 2: comemora com
// os dois braços (o outro ombro é o espelho) e dá pulinhos; 3: dorme (só respira, fundo).
// MultiMesh (use_custom = true): INSTANCE_CUSTOM = (cor do pelo rgb, a = destaque + 5 × emblema na
// parte inteira e a fase na fração). Nó solto: as cores, o emblema e a fase vêm dos instance uniforms.
shader_type spatial;
render_mode diffuse_lambert_wrap;

uniform bool use_custom = false;
instance uniform vec3 pivot = vec3(-0.23, 0.511, 0.02);
instance uniform int mode = 0;
instance uniform float amp = 0.45;
instance uniform float freq = 3.0;
instance uniform vec3 fur_color : source_color = vec3(1.0, 0.62, 0.76);
instance uniform vec3 accent_color : source_color = vec3(1.0, 0.3, 0.6);
instance uniform float phase = 0.0;
instance uniform int emblem = 0;
global uniform float night;

const vec3 ACCENTS[5] = vec3[5](vec3(1.0, 0.25, 0.55), vec3(0.6, 0.38, 1.0), vec3(0.25, 0.6, 1.0), vec3(1.0, 0.55, 0.2),
	vec3(0.25, 0.8, 0.55));
const vec3 RAINBOW[6] = vec3[6](vec3(1.0, 0.3, 0.4), vec3(1.0, 0.6, 0.25), vec3(1.0, 0.88, 0.3), vec3(0.4, 0.85, 0.5),
	vec3(0.35, 0.65, 1.0), vec3(0.65, 0.45, 0.95));
const vec3 ROSE = vec3(1.0, 0.4, 0.58);
const vec3 DARK = vec3(0.16, 0.09, 0.14);
const vec3 YELLOW = vec3(1.0, 0.84, 0.25);

varying vec3 fur;
varying vec3 accent;
varying vec4 masks;
varying vec3 local_pos;
varying flat int badge;

vec3 rot_z(vec3 d, float a) {
	float c = cos(a);
	float s = sin(a);
	return vec3(c * d.x - s * d.y, s * d.x + c * d.y, d.z);
}

void vertex() {
	float ph = phase;
	fur = fur_color;
	accent = accent_color;
	badge = emblem;
	if (use_custom) {
		fur = INSTANCE_CUSTOM.rgb;
		float a = INSTANCE_CUSTOM.a;
		int code = int(floor(a));
		accent = ACCENTS[code % 5];
		badge = code / 5;
		ph = fract(a) * 6.2831;
	}
	float t = TIME * freq + ph;
	vec3 v = VERTEX;
	local_pos = v;
	float breath = 0.015;
	if (mode == 0) {
		// Aceno: o braço vai e volta (só para fora: não entra na cabeça)
		float ang = (0.5 + 0.5 * sin(t)) * amp * COLOR.r;
		v = pivot + rot_z(v - pivot, ang);
	} else if (mode == 2) {
		float side = v.x > 0.0 ? -1.0 : 1.0;
		vec3 pv = vec3(pivot.x * side, pivot.y, pivot.z);
		float ang = (0.5 + 0.5 * sin(t)) * amp * COLOR.r * side;
		v = pv + rot_z(v - pv, ang);
		v.y += abs(sin(t * 0.5)) * 0.035;
	} else if (mode == 1) {
		v = rot_z(v, sin(t * 0.45) * 0.07);
	} else {
		breath = 0.04;
	}
	// Respiração
	v.y *= 1.0 + breath * sin(t * 0.33);
	VERTEX = v;
	masks = COLOR;
}

float hash3(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yzx + 33.33);
	return fract((p.x + p.y) * p.z);
}

float vnoise(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash3(i), hash3(i + vec3(1, 0, 0)), f.x), mix(hash3(i + vec3(0, 1, 0)), hash3(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(hash3(i + vec3(0, 0, 1)), hash3(i + vec3(1, 0, 1)), f.x), mix(hash3(i + vec3(0, 1, 1)), hash3(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

float dot2(vec2 v) {
	return dot(v, v);
}

float sd_heart(vec2 p) {
	p.x = abs(p.x);
	if (p.y + p.x > 1.0) {
		return sqrt(dot2(p - vec2(0.25, 0.75))) - sqrt(2.0) / 4.0;
	}
	return sqrt(min(dot2(p - vec2(0.0, 1.0)), dot2(p - 0.5 * max(p.x + p.y, 0.0)))) * sign(p.x - p.y);
}

float sd_star5(vec2 p, float r, float rf) {
	const vec2 k1 = vec2(0.809016994375, -0.587785252292);
	const vec2 k2 = vec2(-0.809016994375, -0.587785252292);
	p.x = abs(p.x);
	p -= 2.0 * max(dot(k1, p), 0.0) * k1;
	p -= 2.0 * max(dot(k2, p), 0.0) * k2;
	p.x = abs(p.x);
	p.y -= r;
	vec2 ba = rf * vec2(-k1.y, k1.x) - vec2(0.0, 1.0);
	float h = clamp(dot(p, ba) / dot(ba, ba), 0.0, r);
	return length(p - ba * h) * sign(p.y * ba.x - p.x * ba.y);
}

// Emblema da barriga em p (raio 1): cor e cobertura.
vec4 belly_badge(vec2 p, int kind, vec3 tint, float aa) {
	vec3 c = vec3(1.0);
	float d = 1.0;
	if (kind == 0) {
		// Arco-íris com uma nuvenzinha em cada pé
		vec2 q = p - vec2(0.0, -0.42);
		float r = length(q);
		float band = (0.98 - r) / 0.105;
		d = max(max(r - 0.98, 0.35 - r), -q.y);
		c = RAINBOW[clamp(int(floor(band)), 0, 5)];
		float cloud = min(min(length(q - vec2(0.66, 0.0)) - 0.2, length(q - vec2(0.84, 0.06)) - 0.15),
			min(length(q - vec2(-0.66, 0.0)) - 0.2, length(q - vec2(-0.84, 0.06)) - 0.15));
		cloud = min(cloud, min(length(q - vec2(0.5, 0.05)) - 0.15, length(q - vec2(-0.5, 0.05)) - 0.15));
		if (cloud < d) {
			d = cloud;
			c = vec3(1.0, 0.99, 1.0) - vec3(0.12, 0.1, 0.0) * smoothstep(-0.12, 0.0, cloud);
		}
	} else if (kind == 1) {
		// Coração com brilho
		d = sd_heart(p * 0.62 + vec2(0.0, 0.52)) / 0.62;
		c = mix(tint, vec3(1.0), 0.75 * smoothstep(0.16, 0.1, length(p - vec2(-0.32, 0.32))));
		c = mix(c, tint * 0.72, smoothstep(-0.14, 0.0, d));
	} else if (kind == 2) {
		// Estrela
		d = sd_star5(p, 0.82, 0.48) - 0.04;
		c = mix(YELLOW, vec3(1.0, 0.6, 0.15), smoothstep(-0.13, 0.0, d));
	} else if (kind == 3) {
		// Flor de cinco pétalas
		float a = atan(p.x, p.y);
		float seg = 6.2831 / 5.0;
		float pa = mod(a + seg * 0.5, seg) - seg * 0.5;
		vec2 q = length(p) * vec2(sin(pa), cos(pa));
		float petal = length((q - vec2(0.0, 0.5)) * vec2(1.25, 1.0)) - 0.36;
		float core = length(p) - 0.27;
		d = min(petal, core);
		c = core < 0.0 ? YELLOW : mix(tint, vec3(1.0), 0.35 * smoothstep(-0.3, -0.05, petal));
	} else if (kind == 4) {
		// Sol
		float a = atan(p.x, p.y);
		float r = length(p);
		float rays = r - (0.66 + 0.2 * cos(a * 10.0));
		float disc = r - 0.5;
		d = min(rays, disc);
		c = disc < 0.0 ? YELLOW : vec3(1.0, 0.62, 0.2);
	} else {
		// Lua com estrelinha
		float moon = max(length(p + vec2(0.1, 0.0)) - 0.68, -(length(p - vec2(0.22, 0.14)) - 0.56));
		float star = sd_star5(p - vec2(0.42, 0.22), 0.26, 0.48);
		d = min(moon, star);
		c = star < moon ? vec3(1.0) : YELLOW;
	}
	return vec4(c, 1.0 - smoothstep(-aa, aa, d));
}

void fragment() {
	vec3 cream = mix(fur, vec3(1.0, 0.97, 0.94), 0.8);
	vec3 col = mix(fur, cream, masks.g);
	// Emblema na barriga clara
	float r2 = dot(UV, UV);
	if (masks.g > 0.5 && r2 < 1.2) {
		vec4 e = belly_badge(UV, badge % 6, accent, max(fwidth(UV.x) + fwidth(UV.y), 0.02));
		col = mix(col, e.rgb, e.a * smoothstep(0.5, 0.8, masks.g));
	}
	col = mix(col, accent, masks.a);
	float rose = clamp(masks.b * 2.0, 0.0, 1.0);
	float dark = clamp(masks.b * 2.0 - 1.0, 0.0, 1.0);
	col = mix(col, ROSE, rose);
	col = mix(col, DARK, dark);
	// Pelo felpudo: caroços de lã em duas escalas (somem de longe), na cor e no relevo
	float soft = (1.0 - dark) * (1.0 - masks.a * 0.6);
	vec3 p = local_pos * 46.0;
	float fade = 1.0 - smoothstep(0.35, 1.1, length(fwidth(p)));
	float h = (vnoise(p) * 0.65 + vnoise(p * 2.3 + 7.0) * 0.35) * fade * soft;
	col *= 0.93 + 0.13 * h;
	vec3 dpdx = dFdx(VERTEX);
	vec3 dpdy = dFdy(VERTEX);
	vec3 n = normalize(NORMAL);
	vec3 r1 = cross(dpdy, n);
	vec3 r2v = cross(n, dpdx);
	float det = dot(dpdx, r1);
	vec3 grad = sign(det) * (dFdx(h) * r1 + dFdy(h) * r2v);
	NORMAL = normalize(abs(det) * n - 0.035 * grad);
	// Borda de pelo clara (contra a luz)
	float rim = pow(1.0 - clamp(dot(n, VIEW), 0.0, 1.0), 2.5) * soft;
	col = mix(col, mix(col, vec3(1.0), 0.55), rim * 0.6);
	ALBEDO = col;
	// Sem o contorno anime no pelo (rugosidade < 0,02, sem especular); os olhos brilham
	SPECULAR = dark > 0.5 ? 0.75 : 0.0;
	// (os olhos e o focinho ficam com a rugosidade do brilho largo de antes: são pequenos, e com
	// 0,015 virariam espelhos do céu)
	ROUGHNESS = dark > 0.5 ? 0.18 : 0.015;
	EMISSION = col * (0.1 + 0.1 * night);
}
