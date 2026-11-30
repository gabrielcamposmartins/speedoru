// Asfalto de Las Vegas (ver track_surface_common.gdshaderinc): asfalto novo e escuro que, à noite,
// brilha como molhado e reflete as luzes da cidade em riscos coloridos (SURFACE_NEON).
shader_type spatial;
render_mode diffuse_toon, specular_schlick_ggx;

#define SURFACE_NEON
#include "res://shaders/track/track_surface_common.gdshaderinc"
