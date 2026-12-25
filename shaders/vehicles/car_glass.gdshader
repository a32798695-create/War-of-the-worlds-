// The windows of a car one can look into and out of. From outside they are dark and mirror the
// sky; from inside there is hardly anything but dust, rain and what the wipers leave.
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, diffuse_lambert, specular_schlick_ggx, skip_vertex_transform;

#include "car_state.gdshaderinc"

global uniform float wetness;
global uniform float rain_amount;

varying vec2 v_pane;
varying flat vec3 v_seat;
varying flat int part;
varying vec3 on_car;

void vertex() {
	int packed = int(UV2.x + 0.5);
	part = packed >> 6;
	v_pane = UV;
	// Seats show through the dark glass of parked cars as a lighter tint.
	v_seat = COLOR.rgb * 2.0;
	on_car = VERTEX;
	vec3 v = VERTEX;
	vec3 n = NORMAL;
	car_move(part, v, n);
	mat4 to_view = VIEW_MATRIX * MODEL_MATRIX;
	VERTEX = (to_view * vec4(v, 1.0)).xyz;
	NORMAL = normalize((to_view * vec4(n, 0.0)).xyz);
}

float hash_(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

// Drops that sit, grow and are blown away. Returns how much one covers here and which way it bulges.
vec3 drops(vec2 at, float amount) {
	vec2 cell = floor(at);
	float seed = hash_(cell);
	float life = fract(TIME * (0.10 + 0.16 * seed) + seed * 7.0);
	vec2 middle = 0.5 + 0.28 * vec2(hash_(cell + 7.3) - 0.5, hash_(cell + 3.1) - 0.5);
	vec2 d = fract(at) - middle;
	float size = (0.12 + 0.22 * hash_(cell + 1.7)) * smoothstep(0.0, 0.15, life) * step(seed, amount);
	float k = smoothstep(size, size * 0.72, length(d)) * smoothstep(1.0, 0.85, life);
	return vec3(k, d / max(size, 0.01));
}

void fragment() {
	bool outside = FRONT_FACING;
	vec3 n = normalize(NORMAL) * (outside ? 1.0 : -1.0);
	float facing = clamp(dot(n, VIEW), 0.0, 1.0);
	float mirror = 0.04 + 0.96 * pow(1.0 - facing, 5.0);
	float clear = self_.w;
	vec3 parked = 0.02 * v_seat * v_seat;
	float cover = outside ? 0.30 + 0.70 * mirror : 0.05 + 0.30 * mirror;
	vec3 colour = outside ? vec3(0.012, 0.015, 0.014) : vec3(0.05);
	ROUGHNESS = 0.06;
	SPECULAR = outside ? 0.7 : 0.25;
	float rain = state_.w;
	if (rain > 0.01 && length(VERTEX) < 9.0) {
		vec3 a = drops(v_pane * 34.0, rain);
		vec3 b = drops(v_pane * 71.0 + 13.0, rain);
		vec3 d = a.x > b.x ? a : b;
		// The upper half of a drop shows the ground, the lower half the sky.
		cover = mix(cover, 0.42, d.x);
		colour = mix(colour, mix(vec3(0.30), vec3(0.02), smoothstep(-0.6, 0.6, d.z)), d.x);
		n = normalize(n + vec3(d.y, -d.z, 0.0) * d.x * 0.5);
	}
	ALBEDO = mix(parked, colour, clear);
	ALPHA = mix(1.0, cover, clear);
	NORMAL = n;
}
