// Rising smoke, lit as a ball by the sun and the fire below it.
shader_type spatial;
render_mode blend_mix, cull_disabled, depth_draw_never, shadows_disabled, diffuse_lambert_wrap, specular_disabled;

uniform sampler2D macro_noise : filter_linear_mipmap, repeat_enable;
uniform sampler2D depth_texture : hint_depth_texture, filter_nearest, repeat_disable;

varying float age;
varying float pick;
varying vec2 turned;

void vertex() {
	float size = length(MODEL_MATRIX[0].xyz);
	pick = fract(float(INSTANCE_ID) * 0.6180339);
	age = INSTANCE_CUSTOM.y;
	float a = INSTANCE_CUSTOM.x + age * (pick - 0.5) * 1.6;
	mat4 m = mat4(INV_VIEW_MATRIX[0] * size, INV_VIEW_MATRIX[1] * size, INV_VIEW_MATRIX[2] * size, MODEL_MATRIX[3]);
	MODELVIEW_MATRIX = VIEW_MATRIX * m;
	turned = mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a))) * (UV - 0.5);
}

void fragment() {
	vec2 q = (UV - 0.5) * 2.0;
	float r = length(q);
	float n = texture(macro_noise, turned * 0.55 + pick * 7.0 + vec2(0.0, age * 0.10)).r;
	float n2 = texture(macro_noise, turned * 1.5 - pick * 5.0).b;
	float dense = smoothstep(1.0, 0.15, r + (0.52 - n * 0.65 - n2 * 0.35) * 0.95);
	float depth = texture(depth_texture, SCREEN_UV).r;
	vec4 far = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, depth, 1.0);
	float room = VERTEX.z - far.z / far.w;
	ALPHA = dense * smoothstep(0.0, 0.06, age) * pow(1.0 - age, 1.4) * 0.62 * smoothstep(0.0, 1.6, room);
	ALBEDO = mix(vec3(0.035, 0.032, 0.030), vec3(0.20, 0.19, 0.185), smoothstep(0.0, 0.7, age)) * (0.75 + 0.5 * n2);
	NORMAL = normalize(vec3(q.x, -q.y, sqrt(max(1.0 - min(r * r, 1.0), 0.0)) + 0.25));
	ROUGHNESS = 1.0;
	// The fire shines through the lowest puffs.
	EMISSION = vec3(0.55, 0.16, 0.03) * (1.0 - smoothstep(0.0, 0.14, age)) * dense * 0.5;
}
