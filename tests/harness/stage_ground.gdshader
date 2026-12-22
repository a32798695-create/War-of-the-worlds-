shader_type spatial;
render_mode cull_back;
// Plain ground for the stand-in world. Honours the shared ground holes so
// emergence events can be developed against it.

global uniform vec4 ground_hole_a;
global uniform vec4 ground_hole_b;
global uniform vec4 ground_hole_c;
global uniform vec4 ground_hole_d;
global uniform float wetness;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

bool in_hole(vec4 h) {
	return h.z > 0.0 && distance(world_pos.xz, h.xy) < h.z;
}

void fragment() {
	if (in_hole(ground_hole_a) || in_hole(ground_hole_b) || in_hole(ground_hole_c) || in_hole(ground_hole_d)) {
		discard;
	}
	float n = noise(world_pos.xz * 0.05) * 0.6 + noise(world_pos.xz * 0.7) * 0.3 + noise(world_pos.xz * 6.0) * 0.2;
	vec3 grass = mix(vec3(0.09, 0.13, 0.04), vec3(0.17, 0.19, 0.08), n);
	float road = COLOR.r;
	vec3 asphalt = vec3(0.075) + 0.03 * noise(world_pos.xz * 20.0);
	ALBEDO = mix(grass, asphalt, road) * mix(1.0, 0.6, wetness);
	ROUGHNESS = mix(0.95, 0.35, wetness * mix(0.5, 1.0, road));
}
