// Fences, walls and hedges as plain upright strips. Only ever drawn into shadow maps.
shader_type spatial;
render_mode cull_disabled, unshaded, skip_vertex_transform;

#include "world_common.gdshaderinc"

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	w.y += terrain_shown(w.xz) - (scar_count > 0 ? 40.0 * scar_mask(w.xz) : 0.0);
	VERTEX = (VIEW_MATRIX * vec4(w, 1.0)).xyz;
}
