// The plain shape that throws the shadow of a car that is driven, with holes where its windows are.
shader_type spatial;
render_mode unshaded, cull_disabled, skip_vertex_transform;

#include "car_state.gdshaderinc"

void vertex() {
	vec3 v = VERTEX;
	vec3 n = NORMAL;
	bool shown = car_move(int(UV2.x + 0.5) >> 6, v, n);
	VERTEX = shown ? (VIEW_MATRIX * (MODEL_MATRIX * vec4(v, 1.0))).xyz : vec3(0.0, 0.0, 1e6);
}

void fragment() {
	ALBEDO = vec3(0.0);
}
