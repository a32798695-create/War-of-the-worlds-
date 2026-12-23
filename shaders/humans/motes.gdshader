// Specks of light that rise from where somebody stood. One instance is one person; every speck finds its own
// way from its number, nothing is simulated.
shader_type spatial;
render_mode blend_add, depth_draw_never, cull_disabled, unshaded, skip_vertex_transform, fog_disabled, shadows_disabled;

uniform highp float crowd_time = 0.0;
uniform float brightness = 1.6;

const float LASTS = 2.4;

varying lowp float light;

float random(float n) {
	return fract(sin(n * 91.345) * 4753.545);
}

void vertex() {
	float speck = UV2.x + INSTANCE_CUSTOM.y * 57.0;
	float a = random(speck);
	float b = random(speck + 3.1);
	float c = random(speck + 7.7);
	float height = b * INSTANCE_CUSTOM.z;
	// Those near the ground leave first, with the figure that breaks up above them.
	float t = (crowd_time - INSTANCE_CUSTOM.x - height * 0.45 - c * 0.25) / (LASTS * (0.55 + 0.45 * a));
	float alive = step(0.0, t) * step(t, 1.0);
	t = clamp(t, 0.0, 1.0);
	float turn = a * TAU + t * (2.0 + 3.0 * c);
	float wide = (0.10 + 0.20 * c) * (1.0 + 1.6 * t);
	vec3 place = MODEL_MATRIX[3].xyz + vec3(cos(turn) * wide, height + t * (0.6 + 2.6 * a) + t * t * 1.4, sin(turn) * wide);
	float size = (0.010 + 0.020 * b) * (1.0 - t * t) * alive;
	VERTEX = (VIEW_MATRIX * vec4(place, 1.0)).xyz;
	// Far away a speck never gets thinner than a pixel or so.
	size = max(size, -VERTEX.z * 0.0011 * alive * (1.0 - t));
	VERTEX.xy += (UV - 0.5) * 2.0 * size;
	NORMAL = vec3(0.0, 0.0, 1.0);
	light = alive * (1.0 - t) * (0.6 + 0.4 * sin(crowd_time * 21.0 + speck));
}

void fragment() {
	lowp float round_one = clamp(1.0 - length(UV - 0.5) * 2.0, 0.0, 1.0);
	ALBEDO = mix(vec3(0.36, 0.62, 1.0), vec3(0.9, 0.97, 1.0), round_one) * brightness * light * round_one;
}
