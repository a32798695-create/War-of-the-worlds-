shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
uniform sampler2D splash : filter_linear_mipmap;
uniform vec3 light = vec3(0.4, 0.45, 0.5);
uniform float opacity = 0.55;
varying float frame;
varying float fade;

void vertex() {
	frame = clamp(floor(INSTANCE_CUSTOM.y * 4.0), 0.0, 3.0);
	vec3 at = MODEL_MATRIX[3].xyz;
	vec3 to_eye = CAMERA_POSITION_WORLD - at;
	vec3 side = normalize(vec3(to_eye.z, 0.0, -to_eye.x));
	float size = 0.8 + 0.6 * fract(INSTANCE_CUSTOM.x * 13.7);
	vec3 world = at + (side * VERTEX.x + vec3(0.0, 1.0, 0.0) * (VERTEX.y + 0.045)) * size;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(world, 1.0);
	fade = 1.0 - smoothstep(5.0, 11.0, length(to_eye));
}

void fragment() {
	float a = texture(splash, vec2((UV.x + frame) * 0.25, UV.y)).a;
	ALBEDO = light / EXPOSURE;
	ALPHA = a * opacity * fade;
}
