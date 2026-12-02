// Asfalto com reflexo sem o degrau do toon (ver track_surface_neon.gdshader): a pista no céu.
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

#define SURFACE_NEON
#include "res://shaders/track/track_surface_common.gdshaderinc"
