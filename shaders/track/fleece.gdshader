// Pelúcia / lã felpuda da Rainbow Raceway (o Arco do Coração, a almofada do coração, as almofadas dos
// bichos): a cor do vértice (lida como sRGB), caroços de lã em duas escalas na cor e no relevo (somem
// de longe), luz envolvente e borda clara de pelo. Sem o contorno anime (rugosidade < 0,02, que o
// outline_post não desenha; sem especular para não espelhar o céu).
shader_type spatial;
render_mode diffuse_lambert_wrap;

// Caroços por metro e a força do relevo.
uniform float lump_scale = 1.5;
uniform float bump = 0.05;
uniform float rim_amount = 0.5;
global uniform float night;

varying vec3 local_pos;

void vertex() {
	local_pos = VERTEX;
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

void fragment() {
	vec3 col = pow(COLOR.rgb, vec3(2.2));
	vec3 p = local_pos * lump_scale;
	float fade = 1.0 - smoothstep(0.35, 1.1, length(fwidth(p)));
	float h = (vnoise(p) * 0.6 + vnoise(p * 2.4 + 7.0) * 0.4) * fade;
	col *= 0.9 + 0.17 * h;
	vec3 dpdx = dFdx(VERTEX);
	vec3 dpdy = dFdy(VERTEX);
	vec3 n = normalize(NORMAL);
	vec3 r1 = cross(dpdy, n);
	vec3 r2 = cross(n, dpdx);
	float det = dot(dpdx, r1);
	vec3 grad = sign(det) * (dFdx(h) * r1 + dFdy(h) * r2);
	NORMAL = normalize(abs(det) * n - bump * grad);
	float rim = pow(1.0 - clamp(dot(n, VIEW), 0.0, 1.0), 2.5);
	col = mix(col, mix(col, vec3(1.0), 0.6), rim * rim_amount);
	ALBEDO = col;
	SPECULAR = 0.0;
	ROUGHNESS = 0.015;
	EMISSION = col * (0.1 + 0.1 * night);
}
