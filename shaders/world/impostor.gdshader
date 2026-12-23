// Single trees in the distance, one picture each. See impostor.gdshaderinc.
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_lambert, specular_schlick_ggx, skip_vertex_transform, alpha_to_coverage_and_one;
#include "impostor.gdshaderinc"
