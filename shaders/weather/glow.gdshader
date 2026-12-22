shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// Round light that always faces the eye.
uniform vec3 color = vec3(0.72, 0.84, 1.0);
uniform float strength = 1.0;
uniform sampler2D depth_texture : hint_depth_texture, filter_nearest;

void vertex() {
	float size = length(MODEL_MATRIX[0].xyz);
	vec3 view = (VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz, 1.0)).xyz + vec3(VERTEX.xy * size, size * 0.12);
	POSITION = PROJECTION_MATRIX * vec4(view, 1.0);
	VERTEX = (inverse(MODELVIEW_MATRIX) * vec4(view, 1.0)).xyz;
}

void fragment() {
	float r = length(UV * 2.0 - 1.0);
	float raw = textureLod(depth_texture, SCREEN_UV, 0.0).r;
	vec4 behind = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, raw, 1.0);
	float gap = -behind.z / behind.w + VERTEX.z;
	float body = pow(max(1.0 - r, 0.0), 2.6) * 1.4 + exp(-r * r * 70.0) * 16.0;
	ALBEDO = color * body * strength * clamp(gap / 6.0 + 0.4, 0.0, 1.0);
}
