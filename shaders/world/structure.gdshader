// Buildings, vehicles, furniture and fences of one map cell in a single mesh.
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_lambert, specular_schlick_ggx, skip_vertex_transform;

#include "structure_body.gdshaderinc"
