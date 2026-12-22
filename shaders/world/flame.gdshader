// Tongues of fire and sparks: upright cards, eaten away by rising noise.
shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, depth_draw_never, shadows_disabled;

uniform sampler2D macro_noise : filter_linear_mipmap, repeat_enable;

varying float age;
varying float pick;

void vertex() {
	vec3 right = normalize(cross(vec3(0.0, 1.0, 0.0), INV_VIEW_MATRIX[2].xyz) + vec3(1e-5));
	float size = length(MODEL_MATRIX[0].xyz);
	mat4 m = mat4(vec4(right * size, 0.0), vec4(0.0, size, 0.0, 0.0), vec4(normalize(cross(right, vec3(0.0, 1.0, 0.0))) * size, 0.0), MODEL_MATRIX[3]);
	MODELVIEW_MATRIX = VIEW_MATRIX * m;
	age = INSTANCE_CUSTOM.y;
	pick = fract(float(INSTANCE_ID) * 0.6180339);
}

void fragment() {
	vec2 q = UV - 0.5;
	float up = 1.0 - UV.y;
	float n = texture(macro_noise, vec2(UV.x * 0.55 + pick, UV.y * 0.5 + TIME * 0.62 + pick * 3.0)).b;
	float n2 = texture(macro_noise, vec2(UV.x * 1.3 - pick, UV.y * 1.1 + TIME * 1.15)).g;
	float body = 1.0 - length(vec2(q.x * (1.6 + 2.4 * up), q.y * 1.15 + 0.06)) * 2.0;
	float k = smoothstep(0.0, 0.45, body + (n * 0.7 + n2 * 0.5 - 0.62) * (0.6 + 0.9 * up));
	k *= smoothstep(0.0, 0.12, age) * (1.0 - smoothstep(0.55, 1.0, age));
	vec3 hot = mix(vec3(1.0, 0.16, 0.02), vec3(1.0, 0.62, 0.18), smoothstep(0.25, 0.95, k));
	ALBEDO = hot * k * 2.6 / EXPOSURE;
	ALPHA = k;
}
