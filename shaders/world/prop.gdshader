// Vehicles, street furniture, bridges, masts: like buildings, but colours follow from the
// place, so no per-instance data is needed.
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

#define LOOK_FROM_PLACE
#include "structure_body.gdshaderinc"
