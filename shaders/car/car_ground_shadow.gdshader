// Sombra de contato do carro (CarEffects): uma caixa em volta do assoalho que escurece o chão
// debaixo e em volta do carro. Lê a profundidade da tela, acha o ponto do chão dentro da caixa e
// mistura preto por cima da imagem pronta — então vale em qualquer piso e também escurece o que um
// Decal não alcança: o reflexo do céu, o brilho de molhado e os riscos de neon do asfalto. A forma
// vem de uma textura (a planta do carro com a borda esfumada). Só pinta o que está na altura do
// chão: a carroceria fica de fora. Mais forte à noite, quando não há sombra do sol.
shader_type spatial;
render_mode unshaded, blend_mix, cull_front, depth_draw_never, depth_test_disabled, shadows_disabled, fog_disabled;

uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;
uniform sampler2D shape : filter_linear, repeat_disable;
// Tamanho da caixa (m): largura, altura, comprimento.
uniform vec3 box_size = vec3(3.4, 1.0, 7.2);
// Altura do chão em relação ao centro da caixa (m) e a faixa em volta dele que recebe a sombra:
// some acima de `ground + band_up` (a carroceria) e aos poucos abaixo (carro no ar).
uniform float ground = 0.0;
uniform float band_up = 0.12;
uniform float band_down = 0.5;
uniform float opacity_day = 0.46;
uniform float opacity_night = 0.66;
uniform vec3 tint : source_color = vec3(0.01, 0.01, 0.03);
global uniform float night;

void fragment() {
	float depth = textureLod(depth_tex, SCREEN_UV, 0.0).r;
	vec4 view = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, depth, 1.0);
	vec3 world = (INV_VIEW_MATRIX * vec4(view.xyz / view.w, 1.0)).xyz;
	// Ponto do chão nas coordenadas da caixa (o carro não tem escala)
	vec3 d = world - MODEL_MATRIX[3].xyz;
	vec3 p = vec3(dot(d, MODEL_MATRIX[0].xyz), dot(d, MODEL_MATRIX[1].xyz), dot(d, MODEL_MATRIX[2].xyz));
	vec2 uv = p.xz / box_size.xz + 0.5;
	float h = p.y - ground;
	float a = texture(shape, uv).r;
	a *= step(abs(uv.x - 0.5), 0.5) * step(abs(uv.y - 0.5), 0.5);
	a *= smoothstep(band_up, band_up * 0.5, h) * smoothstep(-band_down, -band_down * 0.3, h);
	ALBEDO = tint;
	ALPHA = a * mix(opacity_day, opacity_night, night);
}
