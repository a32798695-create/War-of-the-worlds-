shader_type particles;
render_mode keep_data;
// Things the wind carries: leaves, straw, dust. A fixed set of particles lives
// in a box that follows the eye and wraps round, so there is no warm-up and no
// gap when the player runs or a chapter is skipped.

uniform vec3 center;
uniform vec3 box = vec3(24.0, 9.0, 24.0);
uniform vec3 wind = vec3(1.0, 0.0, 0.0);
uniform float share : hint_range(0.0, 1.0) = 1.0;
uniform float size_low = 0.04;
uniform float size_high = 0.09;
uniform float gravity = 2.2;
uniform float drag = 1.6;
uniform float swirl = 1.0;
uniform float lift = 0.5;
uniform float spin = 1.0;
// Dust keeps upright cards; leaves tumble.
uniform bool tumble = true;
uniform float clock = 0.0;

float rand(inout uint state) {
	state = state * 747796405u + 2891336453u;
	uint word = ((state >> ((state >> 28u) + 4u)) ^ state) * 277803737u;
	return float((word >> 22u) ^ word) / 4294967295.0;
}

vec3 eddies(vec3 p, float t) {
	return vec3(
		sin(p.z * 0.31 + t * 1.7) + 0.6 * sin(p.y * 0.83 - t * 2.3 + p.x * 0.21),
		0.8 * sin(p.x * 0.27 - t * 1.3 + p.z * 0.34) + 0.5 * sin(p.z * 0.9 + t * 2.9),
		sin(p.x * 0.35 - t * 1.9) + 0.6 * sin(p.y * 0.71 + t * 2.1 + p.z * 0.18));
}

mat3 turn(vec3 axis, float angle) {
	float s = sin(angle);
	float c = cos(angle);
	float k = 1.0 - c;
	return mat3(
		vec3(k * axis.x * axis.x + c, k * axis.x * axis.y + axis.z * s, k * axis.x * axis.z - axis.y * s),
		vec3(k * axis.x * axis.y - axis.z * s, k * axis.y * axis.y + c, k * axis.y * axis.z + axis.x * s),
		vec3(k * axis.x * axis.z + axis.y * s, k * axis.y * axis.z - axis.x * s, k * axis.z * axis.z + c));
}

void start() {
	uint state = NUMBER * 9781u + RANDOM_SEED * 6271u;
	CUSTOM = vec4(rand(state), rand(state), rand(state), rand(state));
	vec3 r = vec3(rand(state), rand(state), rand(state)) * 2.0 - 1.0;
	TRANSFORM = mat4(1.0);
	TRANSFORM[3].xyz = center + r * box;
	VELOCITY = wind;
	COLOR = vec4(1.0);
}

void process() {
	vec3 p = TRANSFORM[3].xyz;
	vec3 rel = mod(p - center + box, box * 2.0) - box;
	p = center + rel;
	float speed = length(wind);
	vec3 target = wind * (0.75 + 0.5 * CUSTOM.y) + eddies(p, clock) * swirl * (0.35 + 0.12 * speed);
	target.y += lift * speed * 0.16 * (0.4 + CUSTOM.z) - gravity;
	if (COLLIDED) {
		// On the ground: lie still in calm air, skitter and jump in gusts.
		p += COLLISION_NORMAL * COLLISION_DEPTH;
		float loose = smoothstep(2.5, 9.0, speed * (0.6 + 0.8 * CUSTOM.z));
		target = vec3(target.x * loose, loose * (0.6 + 2.6 * step(0.985, fract(CUSTOM.w * 31.0 + clock * 0.7))), target.z * loose);
		VELOCITY = mix(VELOCITY, target, 0.4);
	}
	VELOCITY += (target - VELOCITY) * (1.0 - exp(-drag * DELTA));
	// Shrink away near the box walls and for the part not wanted now.
	vec3 edge = abs(rel) / box;
	float fade = 1.0 - smoothstep(0.82, 1.0, max(edge.x, max(edge.y, edge.z)));
	float size = mix(size_low, size_high, CUSTOM.y * CUSTOM.y) * smoothstep(CUSTOM.x - 0.02, CUSTOM.x + 0.02, share * 1.04 - 0.02);
	mat3 frame = mat3(1.0);
	if (tumble) {
		vec3 axis = normalize(vec3(CUSTOM.y - 0.5, CUSTOM.z - 0.3, CUSTOM.w - 0.5) + 0.001);
		frame = turn(axis, (clock * (1.5 + 0.55 * length(VELOCITY)) * (0.5 + CUSTOM.z) + CUSTOM.w * 40.0) * spin);
	}
	TRANSFORM[0].xyz = frame[0] * size;
	TRANSFORM[1].xyz = frame[1] * size;
	TRANSFORM[2].xyz = frame[2] * size;
	TRANSFORM[3].xyz = p;
	COLOR.a = fade;
}
