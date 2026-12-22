shader_type particles;
render_mode keep_data, disable_force;
// Drops close to the eye. They fall in a box that follows it, start again at the
// top when they hit something, and leave a splash behind.

uniform vec3 center;
uniform vec3 box = vec3(13.0, 9.0, 13.0);
uniform vec3 fall = vec3(1.0, -13.0, 0.5);
uniform float share : hint_range(0.0, 1.0) = 1.0;
uniform float splashes = 1.0;

float rand(inout uint state) {
	state = state * 747796405u + 2891336453u;
	uint word = ((state >> ((state >> 28u) + 4u)) ^ state) * 277803737u;
	return float((word >> 22u) ^ word) / 4294967295.0;
}

mat4 along_fall(vec3 p, float size) {
	vec3 y = normalize(fall);
	vec3 x = normalize(cross(y, vec3(0.31, 0.12, 0.94)));
	return mat4(vec4(x * size, 0.0), vec4(-y * size, 0.0), vec4(cross(x, -y) * size, 0.0), vec4(p, 1.0));
}

void start() {
	uint state = NUMBER * 7349u + RANDOM_SEED * 911u;
	CUSTOM = vec4(rand(state), rand(state), rand(state), rand(state));
	vec3 r = vec3(rand(state), rand(state), rand(state)) * 2.0 - 1.0;
	TRANSFORM = along_fall(center + r * box, 1.0);
	VELOCITY = fall;
	COLOR = vec4(1.0);
}

void process() {
	uint state = NUMBER * 1973u + RANDOM_SEED + uint(TIME * 977.0);
	vec3 p = TRANSFORM[3].xyz;
	vec3 rel = p - center;
	bool active = CUSTOM.x < share;
	if (COLLIDED && active) {
		if (length(rel) < 11.0 && rand(state) < splashes) {
			mat4 at = mat4(1.0);
			at[3].xyz = p + COLLISION_NORMAL * COLLISION_DEPTH;
			emit_subparticle(at, vec3(0.0), vec4(1.0), vec4(rand(state)), FLAG_EMIT_POSITION | FLAG_EMIT_COLOR | FLAG_EMIT_CUSTOM);
		}
		rel.y = box.y * (0.6 + 0.4 * rand(state));
		rel.x = (rand(state) * 2.0 - 1.0) * box.x;
		rel.z = (rand(state) * 2.0 - 1.0) * box.z;
	}
	rel = mod(rel + box, box * 2.0) - box;
	VELOCITY = fall * (0.9 + 0.2 * CUSTOM.y);
	TRANSFORM = along_fall(center + rel, active ? 0.75 + 0.5 * CUSTOM.z : 0.0);
	float edge = max(abs(rel.x) / box.x, abs(rel.z) / box.z);
	COLOR.a = 1.0 - smoothstep(0.8, 1.0, edge);
}
