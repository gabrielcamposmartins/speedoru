// Halo das fontes de luz noturnas da Atlantis Abyss (SeaGlow): os corais acesos atrás do vidro e as
// águas-vivas-lanterna. Billboard aditivo (o quad 2x2 na escala da instância = raio do halo) com a
// cor da instância (INSTANCE_CUSTOM.rgb), queda radial suave e um pulso lento; só aparece com a
// noite (`night` global: nada de dia, fraco no entardecer), some com a distância (a névoa não apaga
// direito o que é aditivo) e de leve onde encosta no cenário.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform float energy = 0.55;
uniform float fade_distance = 240.0;
uniform float soft_distance = 1.8;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
global uniform float night;

varying float k;
varying vec2 q;
varying vec3 tint;

void vertex() {
	vec3 center = MODEL_MATRIX[3].xyz;
	float size = length(MODEL_MATRIX[0].xyz);
	vec3 world = center + (INV_VIEW_MATRIX[0].xyz * VERTEX.x + INV_VIEW_MATRIX[1].xyz * VERTEX.y) * size;
	POSITION = PROJECTION_MATRIX * (VIEW_MATRIX * vec4(world, 1.0));
	float pulse = 0.86 + 0.14 * sin(TIME * 0.9 + dot(center.xz, vec2(0.37, 0.21)));
	k = exp(-length(center - CAMERA_POSITION_WORLD) / fade_distance) * pulse;
	q = UV * 2.0 - 1.0;
	tint = INSTANCE_CUSTOM.rgb;
}

void fragment() {
	float depth = texture(depth_tex, SCREEN_UV).r;
	vec4 view = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, depth, 1.0);
	float scene = -view.z / view.w;
	float soft = clamp((scene + VERTEX.z) / soft_distance, 0.0, 1.0);
	float a = pow(max(1.0 - length(q), 0.0), 2.2);
	ALBEDO = tint * a * energy * night * k * soft;
}
