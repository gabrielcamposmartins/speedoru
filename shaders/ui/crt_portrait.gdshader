shader_type canvas_item;
// Retrato do engenheiro visto num monitor antigo (painel do rádio, EngineerRadio): tela curva,
// linhas de varredura, tremor horizontal por linha, uma faixa clara que rola de cima a baixo,
// aberração cromática, chuvisco e vinheta. `region` é o pedaço da textura que aparece (o alto do
// retrato); `level` é o volume da voz agora (a imagem pulsa de leve com a fala). `strength` dosa
// tudo de uma vez (0 = retrato limpo); o painel usa menos da metade para o rosto ficar nítido.

uniform vec4 region = vec4(0.0, 0.0, 1.0, 1.0);
uniform float strength : hint_range(0.0, 1.0) = 1.0;
uniform float level : hint_range(0.0, 1.0) = 0.0;
uniform vec4 tint : source_color = vec4(0.72, 1.0, 0.92, 1.0);
uniform vec4 screen_bg : source_color = vec4(0.05, 0.12, 0.14, 1.0);

// Transparência do painel (o retrato tem fundo transparente; a tela não).
varying float fade;

void vertex() {
	fade = COLOR.a;
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void fragment() {
	// Tela curva
	vec2 c = UV * 2.0 - 1.0;
	c *= 1.0 + 0.07 * strength * dot(c, c);
	vec2 cu = c * 0.5 + 0.5;
	// Tremor por linha e o rasgo que acompanha a faixa que rola
	float row = floor(cu.y * 96.0);
	float jitter = (hash(vec2(row, floor(TIME * 24.0))) - 0.5) * 0.007 * strength * (0.6 + level);
	float roll = fract(TIME * 0.17);
	float tear = smoothstep(0.03, 0.0, abs(cu.y - roll)) * 0.035 * strength;
	vec2 suv = vec2(cu.x + jitter + tear, cu.y);
	vec2 tuv = region.xy + clamp(suv, vec2(0.0), vec2(1.0)) * region.zw;
	// Aberração cromática
	float ab = 0.006 * strength * region.z;
	float a = texture(TEXTURE, tuv).a;
	vec3 col = vec3(texture(TEXTURE, tuv + vec2(ab, 0.0)).r, texture(TEXTURE, tuv).g, texture(TEXTURE, tuv - vec2(ab, 0.0)).b);
	col = mix(screen_bg.rgb, col, a);
	// Fósforo: um pouco menos de cor, puxado para o tom da tela
	float l = dot(col, vec3(0.3, 0.59, 0.11));
	col = mix(col, vec3(l) * tint.rgb * 1.15, 0.38 * strength);
	// Linhas de varredura e grade fina
	float scan = 0.78 + 0.22 * sin(cu.y * 6.28318 * 84.0);
	col *= mix(1.0, scan, strength);
	col *= mix(1.0, 0.94 + 0.06 * sin(cu.x * 6.28318 * 150.0), strength);
	// Chuvisco, faixa clara e brilho com a voz
	col += (hash(suv * 317.0 + fract(TIME) * 53.0) - 0.5) * 0.11 * strength;
	col += smoothstep(0.09, 0.0, abs(cu.y - roll)) * 0.08 * strength;
	col *= 1.0 + 0.1 * level * strength;
	// Vinheta, cantos da tela curva e cintilação
	col *= 1.0 - 0.28 * dot(c, c) * strength;
	float inside = step(0.0, cu.x) * step(cu.x, 1.0) * step(0.0, cu.y) * step(cu.y, 1.0);
	col = mix(vec3(0.0), col, inside);
	col *= 1.0 - 0.035 * strength * (1.0 - sin(TIME * 58.0));
	COLOR = vec4(col, fade);
}
