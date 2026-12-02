// Pedra de castelo e madeira (castle_stone.gdshader), visível dos dois lados (toldos, telhados finos).
shader_type spatial;
render_mode diffuse_toon, specular_disabled, cull_disabled;

#define ROYAL_STONE
#include "res://shaders/track/building_common.gdshaderinc"
