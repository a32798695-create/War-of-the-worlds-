shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// Molten grit thrown from the strike, stretched along its flight.
varying vec4 tone;

void vertex() {
	tone = COLOR;
	vec3 axis = normalize(MODEL_MATRIX[1].xyz);
	vec3 at = MODEL_MATRIX[3].xyz;
	vec3 to_eye = CAMERA_POSITION_WORLD - at;
	vec3 side = normalize(cross(axis, to_eye));
	float size = length(MODEL_MATRIX[1].xyz);
	float pixel = length(to_eye) * 2.0 / (VIEWPORT_SIZE.y * abs(PROJECTION_MATRIX[1][1]));
	vec3 world = at + axis * VERTEX.y * size + side * sign(VERTEX.x) * max(abs(VERTEX.x) * size, pixel);
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(world, 1.0);
}

void fragment() {
	float across = 1.0 - abs(UV.x * 2.0 - 1.0);
	float along = 1.0 - UV.y;
	ALBEDO = tone.rgb * across * along * along * 9.0 * tone.a / EXPOSURE;
}
