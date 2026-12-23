shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled, skip_vertex_transform;
// Sparks and drops: short streaks along their own flight, one draw call for all.
// The instance matrix holds: column 0 velocity, column 1 birth, life, gravity,
// column 2 width, seconds of trail, drag, column 3 birthplace. Colour is light.

uniform float clock = 0.0;

varying vec3 shine;

void vertex() {
	vec4 when = MODEL_MATRIX[1];
	vec4 shape = MODEL_MATRIX[2];
	float age = clock - when.x;
	float t = age / when.y;
	float eased = (1.0 - exp(-shape.z * age)) / shape.z;
	vec3 velocity = MODEL_MATRIX[0].xyz * exp(-shape.z * age) - vec3(0.0, when.z * age, 0.0);
	vec3 at = MODEL_MATRIX[3].xyz + MODEL_MATRIX[0].xyz * eased - vec3(0.0, 0.5 * when.z * age * age, 0.0);
	vec3 eye = (VIEW_MATRIX * vec4(at, 1.0)).xyz;
	vec3 along = (VIEW_MATRIX * vec4(velocity, 0.0)).xyz * shape.y;
	vec2 aside = normalize(vec2(-along.y, along.x) + vec2(0.0001, 0.0));
	// Never thinner than about a pixel: farther sparks get dimmer instead.
	float pixel = -eye.z * 1.6 / VIEWPORT_SIZE.y;
	float width = max(shape.x, pixel);
	bool alive = age >= 0.0 && t < 1.0 && eye.z < -0.5;
	VERTEX = alive ? eye - along * (0.5 - VERTEX.y) + vec3(aside * VERTEX.x * width, 0.0) : vec3(0.0, 0.0, 10.0);
	shine = COLOR.rgb * COLOR.a * (1.0 - t * t) * clamp(shape.x / pixel, 0.1, 1.0);
}

void fragment() {
	vec2 q = UV * 2.0 - 1.0;
	ALBEDO = shine * (1.0 - q.x * q.x) * (1.0 - q.y * q.y) / EXPOSURE;
}
