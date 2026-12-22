// Trees near the viewer. See foliage_body.gdshaderinc.
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_burley, specular_schlick_ggx, skip_vertex_transform;
#define TREE
#include "foliage_body.gdshaderinc"
