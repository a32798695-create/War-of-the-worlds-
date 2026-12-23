// Hedges. See foliage_body.gdshaderinc.
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_lambert, specular_schlick_ggx, skip_vertex_transform;
#define HEDGE
#include "foliage_body.gdshaderinc"
