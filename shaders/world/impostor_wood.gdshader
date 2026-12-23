// Woods in the distance, one picture per 32 m square. See impostor.gdshaderinc.
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_lambert, specular_schlick_ggx, skip_vertex_transform;
#define WOODS
#include "impostor.gdshaderinc"
