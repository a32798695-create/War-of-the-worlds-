// One building or object, drawn on its own because it is close by or being knocked over.
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_lambert, specular_schlick_ggx, skip_vertex_transform;

#define SINGLE
#include "structure_body.gdshaderinc"
