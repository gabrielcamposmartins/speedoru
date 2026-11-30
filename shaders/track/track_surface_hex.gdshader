// Piso da pista do fundo do mar (ver track_surface_common.gdshaderinc): placas hexagonais de vidro
// escuro com as juntas acesas em ciano e brilho de piso molhado (SURFACE_HEX).
shader_type spatial;
render_mode diffuse_toon, specular_schlick_ggx;

#define SURFACE_HEX
#include "res://shaders/track/track_surface_common.gdshaderinc"
