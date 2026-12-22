shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
// A falling drop smeared by the eye. Water shows the sky behind it upside down,
// so its brightness comes from the light of the whole sky.
uniform vec3 light = vec3(0.4, 0.45, 0.5);
uniform float opacity = 0.28;
varying float shown;

void vertex() {
	shown = COLOR.a;
	vec3 axis = normalize(MODEL_MATRIX[1].xyz);
	vec3 to_eye = CAMERA_POSITION_WORLD - MODEL_MATRIX[3].xyz;
	vec3 side = normalize(cross(axis, to_eye));
	float size = length(MODEL_MATRIX[1].xyz);
	float away = length(to_eye);
	vec3 world = MODEL_MATRIX[3].xyz + axis * VERTEX.y * size + side * VERTEX.x * size * max(1.0, away * 0.22);
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(world, 1.0);
	shown *= smoothstep(1.1, 2.8, away) / max(1.0, away * 0.10);
}

void fragment() {
	float across = 1.0 - abs(UV.x * 2.0 - 1.0);
	float along = smoothstep(0.0, 0.25, UV.y) * (1.0 - smoothstep(0.55, 1.0, UV.y));
	ALBEDO = light / EXPOSURE;
	ALPHA = across * along * opacity * shown;
}
