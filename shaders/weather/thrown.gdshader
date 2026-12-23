shader_type particles;
// Things thrown from a spot: sparks, dust, the flame and smoke of a flare, splashes
// of rain. One program for all of them, so a phone compiles it once. Godot's own
// particle material writes and compiles a new program for every set of choices.

uniform vec3 direction = vec3(0.0, 1.0, 0.0);
// Half angle of the cone around the direction, in degrees.
uniform float spread = 45.0;
// How much they fly away from the middle of the ring instead.
uniform float outward : hint_range(0.0, 1.0) = 0.0;
uniform vec2 speed = vec2(0.0);
uniform float drag = 0.0;
uniform vec3 gravity = vec3(0.0);
// Where they begin: inner and outer radius, height.
uniform vec2 ring = vec2(0.0);
uniform float height = 0.0;
uniform vec2 size = vec2(1.0);
// Size at the beginning and at the end, as a share.
uniform vec2 growth = vec2(1.0);
// Share of the life in which they appear; from there on they fade.
uniform float appear = 0.0;
uniform float strength = 1.0;
uniform bool fades = true;
// Long side along the flight.
uniform bool along = false;
// Colour over the life.
uniform sampler2D ramp : repeat_disable, hint_default_white;

float rand(inout uint state) {
	state = state * 747796405u + 2891336453u;
	uint word = ((state >> ((state >> 28u) + 4u)) ^ state) * 277803737u;
	return float((word >> 22u) ^ word) / 4294967295.0;
}

// CUSTOM: x and w are drawn by lot, y is the age from 0 to 1, z the size.
void start() {
	uint state = NUMBER * 9781u + RANDOM_SEED * 6271u;
	CUSTOM = vec4(rand(state), 0.0, mix(size.x, size.y, rand(state)), rand(state));
	float turn = rand(state) * TAU;
	vec3 out_ = vec3(cos(turn), 0.0, sin(turn));
	if (RESTART_ROT_SCALE) {
		TRANSFORM = mat4(vec4(1.0, 0.0, 0.0, 0.0), vec4(0.0, 1.0, 0.0, 0.0), vec4(0.0, 0.0, 1.0, 0.0), TRANSFORM[3]);
	}
	if (RESTART_POSITION) {
		vec3 from = out_ * mix(ring.x, ring.y, sqrt(rand(state))) + vec3(0.0, (rand(state) - 0.5) * height, 0.0);
		TRANSFORM[3] = EMISSION_TRANSFORM * vec4(from, 1.0);
	}
	if (RESTART_VELOCITY) {
		vec3 axis = normalize(direction);
		vec3 side = normalize(cross(axis, abs(axis.y) < 0.9 ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0)));
		float tilt = radians(spread) * rand(state);
		float roll = rand(state) * TAU;
		vec3 way = axis * cos(tilt) + (side * cos(roll) + cross(axis, side) * sin(roll)) * sin(tilt);
		way = normalize(mix(way, out_ + vec3(0.0, way.y * 0.35, 0.0), outward) + vec3(0.0, 0.0001, 0.0));
		VELOCITY = mat3(EMISSION_TRANSFORM) * way * mix(speed.x, speed.y, rand(state));
	}
}

void process() {
	CUSTOM.y += DELTA / LIFETIME;
	float age = CUSTOM.y;
	if (age >= 1.0) {
		ACTIVE = false;
	}
	VELOCITY = (VELOCITY + gravity * DELTA) * exp(-drag * DELTA);
	float grown = CUSTOM.z * mix(growth.x, growth.y, 1.0 - (1.0 - age) * (1.0 - age));
	mat3 frame = mat3(1.0);
	if (along) {
		vec3 y = normalize(VELOCITY + vec3(0.0, 0.0001, 0.0));
		vec3 x = normalize(cross(y, vec3(0.31, 0.12, 0.94)));
		frame = mat3(x, y, cross(x, y));
	}
	TRANSFORM[0].xyz = frame[0] * grown;
	TRANSFORM[1].xyz = frame[1] * grown;
	TRANSFORM[2].xyz = frame[2] * grown;
	COLOR = texture(ramp, vec2(age, 0.5));
	COLOR.a *= strength * smoothstep(0.0, max(appear, 0.0001), age);
	if (fades) {
		COLOR.a *= 1.0 - age;
	}
}
