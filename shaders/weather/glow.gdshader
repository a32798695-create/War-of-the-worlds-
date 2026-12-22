shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// Round light that always faces the eye. It stands a little in front of its place
// and dims towards its lower rim, so the ground cuts no line into it.
uniform vec3 color = vec3(0.72, 0.84, 1.0);
uniform float strength = 1.0;
// 1 for a light that lies on the ground, 0 for one in the air.
uniform float grounded = 1.0;

void vertex() {
	float size = length(MODEL_MATRIX[0].xyz);
	vec3 view = (VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz, 1.0)).xyz;
	// Never past the eye itself.
	view += vec3(VERTEX.xy * size, min(size * 0.35, -view.z * 0.5));
	POSITION = PROJECTION_MATRIX * vec4(view, 1.0);
}

void fragment() {
	vec2 at = UV * 2.0 - 1.0;
	float r = length(at);
	float body = pow(max(1.0 - r, 0.0), 2.6) * 1.4 + exp(-r * r * 70.0) * 16.0;
	ALBEDO = color * body * strength * mix(1.0, 1.0 - smoothstep(-0.15, 0.45, at.y), grounded) / EXPOSURE;
}
