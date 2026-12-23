// Whole trees and garden shrubs. See foliage_body.gdshaderinc.
shader_type spatial;
render_mode blend_mix, depth_draw_always, cull_disabled, diffuse_lambert, specular_schlick_ggx, skip_vertex_transform, alpha_to_coverage;
#define TREE
#include "foliage_body.gdshaderinc"
