// Desgaste do tempo nos cenários das pistas reais (Monza, Suzuka, Mônaco, Las Vegas) e do Circuito
// Vale Real: ruídos misturados que tiram a cara de "pintado à mão" das superfícies — manchas de
// sujeira e umidade, escorridos de chuva descendo das paredes, poeira no que olha para cima,
// limo e musgo na pedra, ferrugem no metal, terra e lama no chão, folhas secas nas copas.
//
// `weathering` (global, 0 a 1) liga tudo: o RaceTrack põe 1 nas pistas reais e na Vale Real e 0
// nas de fantasia (Rainbow Raceway, Atlantis Abyss, Sky Aerobase), que continuam com o desenho
// limpo. Com 0 as funções devolvem a cor sem mexer.
//
// Os ruídos são em espaço de mundo (nada repete de peça para peça) e baratos: ruído de valor 3D
// com hash sem seno (estável com coordenadas grandes), no máximo 3 oitavas, e os detalhes finos
// somem com a distância (`near`, 1 perto .. 0 longe) para não cintilar.

global uniform float weathering;

float wx_hash3(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yzx + 33.33);
	return fract((p.x + p.y) * p.z);
}

float wx_hash2(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float wx_noise2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(wx_hash2(i), wx_hash2(i + vec2(1.0, 0.0)), f.x),
		mix(wx_hash2(i + vec2(0.0, 1.0)), wx_hash2(i + vec2(1.0, 1.0)), f.x), f.y);
}

float wx_noise3(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = mix(mix(wx_hash3(i), wx_hash3(i + vec3(1.0, 0.0, 0.0)), f.x),
		mix(wx_hash3(i + vec3(0.0, 1.0, 0.0)), wx_hash3(i + vec3(1.0, 1.0, 0.0)), f.x), f.y);
	float b = mix(mix(wx_hash3(i + vec3(0.0, 0.0, 1.0)), wx_hash3(i + vec3(1.0, 0.0, 1.0)), f.x),
		mix(wx_hash3(i + vec3(0.0, 1.0, 1.0)), wx_hash3(i + vec3(1.0, 1.0, 1.0)), f.x), f.y);
	return mix(a, b, f.z);
}

// 0..1, três oitavas
float wx_fbm3(vec3 p) {
	return wx_noise3(p) * 0.55 + wx_noise3(p * 2.07 + 5.3) * 0.3 + wx_noise3(p * 4.31 + 1.7) * 0.15;
}

float wx_fbm2(vec2 p) {
	return wx_noise2(p) * 0.55 + wx_noise2(p * 2.07 + 5.3) * 0.3 + wx_noise2(p * 4.31 + 1.7) * 0.15;
}

float wx_luma(vec3 c) {
	return dot(c, vec3(0.2126, 0.7152, 0.0722));
}

// Tira um pouco da saturação das cores "de lápis de cor" (o mundo real é mais acinzentado).
vec3 wx_desat(vec3 c, float k) {
	return mix(c, vec3(wx_luma(c)), k * weathering);
}

// Coordenada horizontal ao longo de uma parede de normal n (mundo): para os escorridos.
float wx_along(vec3 p, vec3 n) {
	vec2 t = normalize(vec2(-n.z, n.x) + vec2(1e-4, 0.0));
	return dot(p.xz, t);
}

// Escorridos de chuva/fuligem nas paredes: listras verticais finas e compridas, irregulares, que
// aparecem em faixas (onde a água escorre). 0..1. Só nas faces de pé.
float wx_streaks(vec3 p, vec3 n, float near) {
	float wall = smoothstep(0.35, 0.8, 1.0 - abs(n.y));
	float h = wx_along(p, n);
	float runs = wx_noise2(vec2(h * 1.7, p.y * 0.07));
	float fine = wx_noise2(vec2(h * 6.5, p.y * 0.16 + 3.1));
	float band = smoothstep(0.25, 0.6, wx_noise2(vec2(h * 0.18, p.y * 0.02 + 7.0)));
	float s = smoothstep(0.52, 0.85, runs * 0.65 + fine * 0.35 * mix(0.4, 1.0, near));
	return s * band * wall;
}

// Manchas grandes de sujeira/umidade (0..1), em `scale` metros.
float wx_blotch(vec3 p, float scale) {
	return smoothstep(0.42, 0.78, wx_fbm3(p / scale + 17.0));
}

// Concreto, reboco, pintura, chapa: manchas, escorridos, poeira em cima, sujeira de respingo
// embaixo (dirt_low = 0..1 já calculado por quem chama), menos saturação e variação de tom.
vec3 wx_aged(vec3 c, vec3 p, vec3 n, float near, float dirt_low) {
	if (weathering <= 0.0) {
		return c;
	}
	vec3 o = wx_desat(c, 0.24);
	// Tinta e concreto de verdade não são brancos de papel: os tons muito claros escurecem
	o *= mix(1.0, 0.55, smoothstep(0.28, 0.85, wx_luma(o)));
	// Variação de tom larga (cada pedaço da parede envelheceu de um jeito)
	o *= 0.8 + 0.36 * wx_fbm3(p * 0.09 + 3.0);
	// Grão fino (poros, respingos), só perto
	o *= 1.0 + (wx_noise3(p * 3.1) - 0.5) * 0.2 * near;
	// Manchas escuras e amareladas de umidade
	float b = smoothstep(0.38, 0.72, wx_fbm3(p / 6.5 + 17.0));
	o = mix(o, o * vec3(0.66, 0.62, 0.54), b * 0.7);
	// Escorridos de chuva (escuros, um pouco esverdeados nas partes baixas)
	float s = wx_streaks(p, n, near);
	o = mix(o, o * vec3(0.5, 0.5, 0.46), s * 0.75);
	// No que olha para cima a chuva não lava: terra e poeira acumuladas em manchas
	float up = smoothstep(0.55, 0.95, n.y);
	float settle = smoothstep(0.35, 0.7, wx_fbm3(p * 0.45 + 2.0));
	o = mix(o, mix(o * vec3(0.72, 0.66, 0.56), vec3(0.3, 0.27, 0.22), 0.3), up * settle * 0.75);
	// Respingo de terra perto do chão
	o = mix(o, o * vec3(0.55, 0.47, 0.38), clamp(dirt_low, 0.0, 1.0) * (0.6 + 0.4 * wx_noise3(p * 2.3)));
	return mix(c, o, weathering);
}

// Limo, líquen e musgo (pedra, telhas, muros velhos): verde-escuro nas faces de cima, nas juntas
// (crevice 0..1) e em manchas; líquen claro em pintas. 0..1 de cobertura em `amount`.
vec3 wx_moss(vec3 c, vec3 p, vec3 n, float near, float crevice, float amount) {
	if (weathering <= 0.0 || amount <= 0.0) {
		return c;
	}
	float patchy = wx_fbm3(p * 0.35 + 9.0);
	float up = smoothstep(0.2, 0.9, n.y);
	float cover = smoothstep(0.5, 0.75, patchy + up * 0.3 + crevice * 0.35 - (1.0 - up) * 0.1);
	vec3 moss = mix(vec3(0.05, 0.075, 0.02), vec3(0.11, 0.13, 0.04), wx_noise3(p * 1.9));
	vec3 o = mix(c, moss * (0.7 + 0.6 * wx_luma(c) / 0.35), cover * 0.75 * amount);
	// Líquen: pintas claras acinzentadas/amareladas (só perto)
	float lichen = smoothstep(0.78, 0.86, wx_noise3(p * 4.5 + 2.0)) * near * (1.0 - cover);
	o = mix(o, vec3(0.42, 0.42, 0.3), lichen * 0.4 * amount);
	return mix(c, o, weathering);
}

// Ferrugem e oxidação em metal: pintas e escorridos laranja-marrom, mais no que fica embaixo e nas
// bordas; metal pintado descasca um pouco (sobe o tom de baixo).
vec3 wx_rust(vec3 c, vec3 p, vec3 n, float near, float amount) {
	if (weathering <= 0.0 || amount <= 0.0) {
		return c;
	}
	float spots = smoothstep(0.6, 0.8, wx_fbm3(p * 1.3 + 4.0));
	float runs = wx_streaks(p * 1.6, n, near) * 0.7;
	float r = clamp(spots + runs, 0.0, 1.0) * amount;
	vec3 rust = mix(vec3(0.16, 0.05, 0.02), vec3(0.3, 0.11, 0.035), wx_noise3(p * 6.0));
	vec3 o = mix(wx_desat(c, 0.2), rust, r * 0.8);
	o *= 1.0 + (wx_noise3(p * 9.0) - 0.5) * 0.18 * near;
	return mix(c, o, weathering);
}

// Madeira exposta: acinzenta com o sol e a chuva, manchas escuras de umidade nas pontas de baixo.
vec3 wx_wood(vec3 c, vec3 p, vec3 n, float near) {
	if (weathering <= 0.0) {
		return c;
	}
	vec3 grey = vec3(wx_luma(c)) * vec3(1.0, 0.97, 0.92);
	vec3 o = mix(c, grey, 0.3 * smoothstep(0.3, 0.7, wx_fbm3(p * 0.4)));
	o = mix(o, o * vec3(0.55, 0.5, 0.45), wx_streaks(p * 1.3, n, near) * 0.5);
	o *= 0.88 + 0.24 * wx_noise3(p * vec3(0.6, 3.0, 0.6));
	return mix(c, o, weathering);
}

// ---------------------------------------------------------------------------
// Chão (terreno, grama 3D, jardins)
// ---------------------------------------------------------------------------
// Grama de verdade: menos saturada, variação de tom em manchas de poucos metros e manchas de grama
// seca/amarelada. A grama 3D usa a mesma conta (fine = 0) para casar com o chão embaixo dela.
vec3 wx_grass(vec3 c, vec2 xz, float fine) {
	if (weathering <= 0.0) {
		return c;
	}
	vec3 o = mix(c, vec3(wx_luma(c)), 0.22) * vec3(0.95, 0.92, 0.85);
	o *= 0.68 + 0.6 * wx_fbm2(xz * 0.33);
	o *= 1.0 + (wx_noise2(xz * 2.4) - 0.5) * 0.3 * fine;
	float dry = smoothstep(0.48, 0.75, wx_fbm2(xz / 28.0 + 3.0));
	o = mix(o, o * vec3(1.4, 1.15, 0.55), dry * 0.6);
	return mix(c, o, weathering);
}

// Terra exposta (grama gasta) em manchas: 0..1. slope = 0 plano .. 1 de pé (encostas mais gastas).
float wx_soil(vec2 xz, float slope) {
	return smoothstep(0.7, 0.82, wx_fbm2(xz / 14.0 + 11.0) + slope * 0.5) * weathering;
}

// Cor da terra (seca e úmida), linear.
vec3 wx_soil_color(vec2 xz, float fine) {
	vec3 dirt = mix(vec3(0.15, 0.105, 0.062), vec3(0.25, 0.19, 0.12), wx_noise2(xz * 0.7));
	dirt *= 1.0 + (wx_noise2(xz * 5.0) - 0.5) * 0.35 * fine;
	// Lama mais escura nas partes úmidas
	return mix(dirt, dirt * 0.55, smoothstep(0.6, 0.8, wx_noise2(xz * 0.12 + 4.0)) * 0.7);
}
