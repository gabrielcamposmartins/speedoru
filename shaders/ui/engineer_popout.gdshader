shader_type canvas_item;
// Retrato do engenheiro saindo do monitor (painel do rádio, EngineerRadio): a figura é desenhada
// maior que a tela, por cima da moldura, e some na borda de baixo do monitor (`clip_v`), como se
// saísse de dentro dele. A parte de baixo, ainda "na tela", tem as linhas de varredura e o tom do
// monitor, que vão sumindo para cima (`screen_v` é a altura do topo da tela): a cabeça e os ombros
// ficam limpos, do lado de fora.
// Com `shadow` ligado desenha a sombra projetada atrás dele: a silhueta desfocada, escura, só
// sobre o painel (`shadow_top_v` é a borda de cima do painel e `shadow_right_u` a da direita: fora
// dele não há onde projetar).
// `level` é o volume da voz agora (a imagem pulsa de leve com a fala).

uniform float clip_v = 0.75;
uniform float screen_v = 0.25;
uniform float strength : hint_range(0.0, 1.0) = 0.45;
uniform float level : hint_range(0.0, 1.0) = 0.0;
uniform bool shadow = false;
uniform float shadow_alpha : hint_range(0.0, 1.0) = 0.55;
uniform float shadow_soft = 0.02;
uniform float shadow_top_v = 0.0;
uniform float shadow_right_u = 1.0;
uniform vec4 tint : source_color = vec4(0.72, 1.0, 0.92, 1.0);

// Transparência do painel (entrando e saindo).
varying float fade;

void vertex() {
	fade = COLOR.a;
}

void fragment() {
	// Some na borda de baixo do monitor (com um degrau suave de um pixel)
	float cut = 1.0 - smoothstep(clip_v - 0.004, clip_v, UV.y);
	if (shadow) {
		// Silhueta desfocada: nove amostras em volta
		float a = 0.0;
		for (int x = -1; x <= 1; x++) {
			for (int y = -1; y <= 1; y++) {
				a += texture(TEXTURE, UV + vec2(float(x), float(y)) * shadow_soft).a;
			}
		}
		a /= 9.0;
		float on_panel = smoothstep(shadow_top_v, shadow_top_v + 0.02, UV.y) * (1.0 - smoothstep(shadow_right_u - 0.01, shadow_right_u, UV.x));
		COLOR = vec4(0.0, 0.0, 0.02, a * shadow_alpha * cut * on_panel * fade);
	} else {
		vec4 t = texture(TEXTURE, UV);
		vec3 col = t.rgb;
		// Quanto ainda está "na tela": nada acima do topo do monitor, cheio perto da borda de baixo
		float in_screen = smoothstep(screen_v + 0.04, clip_v, UV.y) * strength;
		float l = dot(col, vec3(0.3, 0.59, 0.11));
		col = mix(col, vec3(l) * tint.rgb * 1.15, 0.55 * in_screen);
		col *= mix(1.0, 0.8 + 0.2 * sin(UV.y * 6.28318 * 180.0), in_screen);
		col += smoothstep(0.06, 0.0, abs(UV.y - (screen_v + fract(TIME * 0.17) * (clip_v - screen_v)))) * 0.1 * in_screen;
		col *= 1.0 + 0.05 * level;
		COLOR = vec4(col, t.a * cut * fade);
	}
}
