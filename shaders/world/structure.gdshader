// Buildings. One material for all of them; the look of each comes from its instance.
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

#include "structure_body.gdshaderinc"
