shader_type spatial;
// (os dois lados: o punho da luva, o HANS e os enfeites do capacete são cascas abertas; com um
// lado só, de alguns ângulos se via através deles)
render_mode cull_disabled;
// Skin do piloto e uniforme da equipe de box (racer-guy e racer-girl usam o mesmo atlas; veja
// assets/driver/skin_template.png e tools/generate_driver_skin.py).
//
// Piloto (kit = false): skin_tex RGB = cor pintada; A = quanto a cor do jogador entra: onde A = 1
// o RGB (um cinza claro) é multiplicado pela cor do capacete (faixa de cima do atlas) ou do
// macacão (o resto); onde A = 0 o RGB aparece como foi pintado.
// Equipe (kit = true): kit_tex é uma máscara: R = cor 1 do carro da equipe, G = cor 2, B = cor 3;
// o que sobra é escuro.
//
// Sem contorno: ROUGHNESS = 1 marca "sem contorno" para o outline_post. O sombreado é próprio
// (tecido: duas faixas de luz com passagem macia, luz de borda e a sombra das dobras que vem na
// cor de vértice; capacete: brilho recortado).

uniform sampler2D skin_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform vec4 helmet_color : source_color = vec4(1.0, 0.82, 0.12, 1.0);
uniform vec4 suit_color : source_color = vec4(0.85, 0.12, 0.17, 1.0);
// Parte de cima do atlas (em V do Godot) que é do capacete: casco, viseira, enfeites e cabeça.
uniform float helmet_rows = 0.375;
uniform bool kit = false;
uniform sampler2D kit_tex : filter_linear_mipmap, repeat_disable;
uniform vec4 kit_primary : source_color = vec4(0.85, 0.12, 0.17, 1.0);
uniform vec4 kit_secondary : source_color = vec4(0.95, 0.95, 0.95, 1.0);
uniform vec4 kit_accent : source_color = vec4(0.1, 0.1, 0.12, 1.0);
uniform vec4 kit_dark : source_color = vec4(0.07, 0.075, 0.09, 1.0);
// Desenhos escolhidos na tela do piloto (máscaras como a da equipe): R = a cor do capacete (ou do
// macacão), G = cor 2 do carro, B = cor 3 do carro; o que sobra é escuro. Sem desenho, vale a
// skin_tex com a cor do jogador.
uniform bool helmet_design = false;
uniform sampler2D helmet_design_tex : filter_linear_mipmap, repeat_disable;
uniform bool suit_design = false;
uniform sampler2D suit_design_tex : filter_linear_mipmap, repeat_disable;
uniform vec4 design_secondary : source_color = vec4(0.95, 0.95, 0.95, 1.0);
uniform vec4 design_accent : source_color = vec4(0.07, 0.64, 0.91, 1.0);
// Estilo realista (scripts/world/render_style.gd): luz difusa contínua no tecido e o capacete
// envernizado, refletindo o céu.
uniform bool realistic = false;
// Quanto a sombra das dobras (cor de vértice) escurece.
uniform float fold_shadow : hint_range(0.0, 1.0) = 0.8;

varying float gloss;

void fragment() {
	bool helmet = UV.y < helmet_rows;
	vec3 color;
	if (kit) {
		vec3 m = texture(kit_tex, UV).rgb;
		float rest = clamp(1.0 - m.r - m.g - m.b, 0.0, 1.0);
		color = kit_primary.rgb * m.r + kit_secondary.rgb * m.g + kit_accent.rgb * m.b + kit_dark.rgb * rest;
	} else if (helmet ? helmet_design : suit_design) {
		vec3 m = helmet ? texture(helmet_design_tex, UV).rgb : texture(suit_design_tex, UV).rgb;
		float rest = clamp(1.0 - m.r - m.g - m.b, 0.0, 1.0);
		vec3 base = helmet ? helmet_color.rgb : suit_color.rgb;
		color = base * m.r + design_secondary.rgb * m.g + design_accent.rgb * m.b + kit_dark.rgb * rest;
	} else {
		vec4 t = texture(skin_tex, UV);
		vec3 tint = helmet ? helmet_color.rgb : suit_color.rgb;
		// (A mínimo de 2/255 na textura: com A = 0 a importação trocaria o RGB pelo do vizinho)
		float amount = clamp((t.a - 0.02) / 0.98, 0.0, 1.0);
		color = mix(t.rgb, t.rgb * tint, amount);
	}
	ALBEDO = color * mix(1.0, COLOR.r, helmet ? fold_shadow * 0.4 : fold_shadow);
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
	gloss = helmet ? 1.0 : 0.0;
	if (realistic) {
		ROUGHNESS = helmet ? 0.2 : 0.88;
		SPECULAR = helmet ? 0.6 : 0.3;
		CLEARCOAT = helmet ? 0.8 : 0.0;
		CLEARCOAT_ROUGHNESS = 0.08;
	}
}

void light() {
	float ndl = dot(NORMAL, LIGHT);
	if (realistic) {
		DIFFUSE_LIGHT += max(ndl, 0.0) * ATTENUATION * LIGHT_COLOR / PI;
		vec3 hv = normalize(VIEW + LIGHT);
		float shine = pow(max(dot(NORMAL, hv), 0.0), gloss > 0.5 ? 90.0 : 12.0) * (gloss > 0.5 ? 0.9 : 0.05);
		SPECULAR_LIGHT += shine * step(0.0, ndl) * ATTENUATION * LIGHT_COLOR / PI;
	} else {
	// Tecido: sombra, meia-luz e luz cheia, com as passagens macias
	float band = smoothstep(-0.06, 0.14, ndl) * 0.72 + smoothstep(0.42, 0.74, ndl) * 0.28;
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0) * smoothstep(-0.1, 0.4, ndl);
	DIFFUSE_LIGHT += (band + rim * 0.35) * ATTENUATION * LIGHT_COLOR / PI;
	// Capacete: brilho recortado
	vec3 h = normalize(VIEW + LIGHT);
	float spec = smoothstep(0.93, 0.96, dot(NORMAL, h));
	SPECULAR_LIGHT += gloss * spec * 0.5 * ATTENUATION * LIGHT_COLOR / PI;
	}
}
