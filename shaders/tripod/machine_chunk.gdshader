shader_type spatial;
render_mode diffuse_lambert, specular_disabled, skip_vertex_transform;
// Clods, stones and slates thrown about by the machines, all in one draw call.
//
// Like the puffs they have no state. A chunk flies, bounces once and stays where it
// comes to rest until it crumbles. The instance matrix holds:
//   column 0  velocity at birth      column 1  birth, life, size
//   column 2  spin in radians/s      column 3  birthplace
//   custom    ground height, bounce 0..1, stretch, seed

uniform float clock = 0.0;
uniform float gravity = 9.81;
global uniform float wetness;

varying flat vec3 tone;

void vertex() {
	vec3 velocity = MODEL_MATRIX[0].xyz;
	vec4 when = MODEL_MATRIX[1];
	vec3 at = MODEL_MATRIX[3].xyz;
	float age = clock - when.x;
	float size = when.z * (1.0 - smoothstep(0.88, 1.0, age / when.y));
	float floor_y = INSTANCE_CUSTOM.x + size * 0.3;
	float drop = max(at.y - floor_y, 0.0);
	float land = (velocity.y + sqrt(velocity.y * velocity.y + 2.0 * gravity * drop)) / gravity;
	float hop = (gravity * land - velocity.y) * INSTANCE_CUSTOM.y;
	float rest = 2.0 * hop / gravity;
	if (age < land) {
		at += velocity * age - vec3(0.0, 0.5 * gravity * age * age, 0.0);
	} else {
		float after = min(age - land, rest);
		at.xz += velocity.xz * (land + after * 0.4);
		at.y = floor_y + hop * after - 0.5 * gravity * after * after;
	}
	// Spin until it lies still.
	vec3 spin = MODEL_MATRIX[2].xyz;
	float rate = length(spin);
	vec3 axis = spin / max(rate, 0.001);
	float angle = rate * min(age, land + rest) + INSTANCE_CUSTOM.w * 6.28;
	float c = cos(angle);
	float s = sin(angle);
	vec3 p = VERTEX * vec3(1.0, INSTANCE_CUSTOM.z, 1.0);
	p = p * c + cross(axis, p) * s + axis * dot(axis, p) * (1.0 - c);
	vec3 n = NORMAL * c + cross(axis, NORMAL) * s + axis * dot(axis, NORMAL) * (1.0 - c);
	bool alive = age >= 0.0 && age < when.y;
	VERTEX = alive ? (VIEW_MATRIX * vec4(at + p * size, 1.0)).xyz : vec3(0.0, 0.0, 10.0);
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	tone = COLOR.rgb * mix(1.0, 0.55, wetness);
}

void fragment() {
	ALBEDO = tone;
	ROUGHNESS = 0.95;
}
