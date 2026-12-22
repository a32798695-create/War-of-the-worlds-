shader_type particles;
render_mode keep_data, disable_force, disable_velocity;
// A wall of dust that stands in a ring and turns. Positions are a function of
// the clock, so it is complete from the first frame.
uniform vec3 center;
uniform float radius = 230.0;
uniform float depth = 90.0;
uniform float height = 95.0;
uniform float share : hint_range(0.0, 1.0) = 1.0;
uniform float clock = 0.0;
uniform vec3 wind = vec3(0.0);

float rand(inout uint state) {
	state = state * 747796405u + 2891336453u;
	uint word = ((state >> ((state >> 28u) + 4u)) ^ state) * 277803737u;
	return float((word >> 22u) ^ word) / 4294967295.0;
}

void start() {
	uint state = NUMBER * 5147u + 77u;
	CUSTOM = vec4(rand(state), rand(state), rand(state), rand(state));
	TRANSFORM = mat4(1.0);
	COLOR = vec4(1.0);
}

void process() {
	float rise = fract(CUSTOM.y + clock * (0.020 + 0.02 * CUSTOM.z));
	float angle = 6.28318 * CUSTOM.x + clock * (0.045 + 0.03 * (1.0 - rise));
	float r = radius + (CUSTOM.z - 0.5) * depth * (0.6 + rise) + rise * rise * 70.0;
	vec3 p = center + vec3(cos(angle) * r, rise * height * (0.35 + 0.65 * CUSTOM.w) - 6.0, sin(angle) * r);
	p.xz += wind.xz * rise * 1.6;
	float size = mix(52.0, 105.0, CUSTOM.w) * (0.7 + 0.6 * rise);
	TRANSFORM[0] = vec4(size, 0.0, 0.0, 0.0);
	TRANSFORM[1] = vec4(0.0, size, 0.0, 0.0);
	TRANSFORM[2] = vec4(0.0, 0.0, size, 0.0);
	TRANSFORM[3] = vec4(p, 1.0);
	COLOR.a = smoothstep(0.0, 0.18, rise) * (1.0 - smoothstep(0.45, 1.0, rise)) * share;
}
