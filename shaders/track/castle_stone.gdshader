// Pedra de castelo e madeira (Circuito Vale Real, pista medieval): o material das construções
// (building_common) em que a cor de vértice cinza vira cantaria (blocos de pedra em fiadas
// desencontradas, cada um num tom), os marrons viram tábuas de madeira e as cores fortes em faces
// inclinadas (telhados) ganham fiadas de telha.
shader_type spatial;
render_mode diffuse_toon, specular_disabled;

#define ROYAL_STONE
#include "res://shaders/track/building_common.gdshaderinc"
