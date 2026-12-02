// Asfalto com reflexo (ver track_surface_common.gdshaderinc, SURFACE_NEON): de dia um brilho
// acetinado; à noite brilha como molhado e reflete as luzes em volta em riscos coloridos. Las Vegas
// (asfalto novo e escuro, neon da cidade), Monza, Suzuka e Mônaco, cada uma com as suas luzes
// (TrackMaterials.SHINE).
shader_type spatial;
render_mode diffuse_toon, specular_schlick_ggx;

#define SURFACE_NEON
#include "res://shaders/track/track_surface_common.gdshaderinc"
