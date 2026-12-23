// Single trees in the distance, one picture each. See impostor.gdshaderinc.
shader_type spatial;
render_mode blend_mix, depth_draw_always, cull_disabled, diffuse_lambert, specular_schlick_ggx, skip_vertex_transform, alpha_to_coverage;
#include "impostor.gdshaderinc"
