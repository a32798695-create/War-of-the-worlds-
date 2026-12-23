shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, specular_disabled, shadows_disabled, skip_vertex_transform, diffuse_lambert_wrap;
// The long trail of red smoke behind one crown: a ribbon that always shows its broad
// side, drawn through a row of knots. A knot only knows where and when it left the
// crown; where the wind has carried it since is worked out here. The pattern is tied
// to the moment of birth, so it travels with the smoke and never slides over it.

uniform sampler2D noise_map : filter_linear_mipmap, repeat_enable;
/// Birthplace and birth of each knot, youngest first, and the smoke it carries.
uniform vec4 knots[18];
uniform float carry[18];
uniform float clock = 0.0;
/// Seconds until the last wisp is gone.
uniform float life = 16.0;
uniform vec3 wind = vec3(4.0, 1.2, 0.0);
/// Upward speed out of the stacks, m/s, and how quickly it is lost.
uniform float push = 4.0;
uniform float drag = 0.8;
uniform vec2 half_width = vec2(3.2, 17.0);
uniform vec3 fresh : source_color = vec3(0.42, 0.180, 0.150);
uniform vec3 stale : source_color = vec3(0.25, 0.185, 0.175);
uniform vec3 ember : source_color = vec3(1.0, 0.24, 0.05);
uniform float opacity = 0.95;

varying float age;
varying float dense;
varying vec3 side;

vec3 place(vec4 knot, float now) {
	float a = max(now - knot.w, 0.0);
	vec3 up = vec3(0.0, push, 0.0);
	// No two breaths take quite the same way.
	vec3 stray = vec3(sin(knot.w * 1.9), 0.6 * sin(knot.w * 1.3 + 1.0), cos(knot.w * 1.6)) * a * 0.38;
	return knot.xyz + (up - wind) * (1.0 - exp(-drag * a)) / drag + wind * a + stray;
}

void vertex() {
	float k = UV.y * 17.0;
	int i = clamp(int(k), 0, 16);
	float f = k - float(i);
	vec3 b = place(knots[i], clock);
	vec3 c = place(knots[i + 1], clock);
	vec3 a = i > 0 ? place(knots[i - 1], clock) : b * 2.0 - c;
	vec3 d = i < 16 ? place(knots[i + 2], clock) : c * 2.0 - b;
	vec3 at = b + 0.5 * f * (c - a + f * (2.0 * a - 5.0 * b + 4.0 * c - d + f * (3.0 * (b - c) + d - a)));
	vec3 way = 0.5 * (c - a + f * (2.0 * (2.0 * a - 5.0 * b + 4.0 * c - d) + f * 3.0 * (3.0 * (b - c) + d - a)));
	age = clock - mix(knots[i].w, knots[i + 1].w, f);
	float t = clamp(age / life, 0.0, 1.0);

	vec3 eye = CAMERA_POSITION_WORLD - at;
	float far = length(eye);
	vec3 across = cross(normalize(way + vec3(0.0, 0.0001, 0.0)), eye / far);
	float broad = length(across);
	across /= max(broad, 0.001);
	// Never thinner than a pixel or two, however far away.
	float wide = max(mix(half_width.x, half_width.y, pow(t, 0.72)), far * 0.0016);
	at += across * (UV.x * 2.0 - 1.0) * wide;
	VERTEX = (VIEW_MATRIX * vec4(at, 1.0)).xyz;
	side = (VIEW_MATRIX * vec4(across, 0.0)).xyz;
	NORMAL = vec3(0.0, 0.0, 1.0);
	// Seen end on it is nothing but an edge; the puffs at the crown show there.
	dense = mix(carry[i], carry[i + 1], f) * smoothstep(0.10, 0.42, broad) * smoothstep(wide * 0.3, wide * 1.2, far);
}

void fragment() {
	float x = UV.x * 2.0 - 1.0;
	float t = clamp(age / life, 0.0, 1.0);
	float along = (clock - age) * 0.085;
	float over = x * mix(0.07, 0.26, sqrt(t));
	vec4 broad = texture(noise_map, vec2(along, over));
	vec4 fine = texture(noise_map, vec2(along * 2.6 + broad.r * 0.11, over * 2.6 - age * 0.011));
	float lump = broad.r * 0.45 + fine.r * 0.40 + fine.g * 0.15;
	// The trail meanders inside its ribbon, thins out and tears with age.
	float edge = x * 1.22 + (broad.r - 0.5) * 1.1 * smoothstep(0.0, 0.3, t);
	float body = max(1.0 - edge * edge, 0.0) * smoothstep(1.0, 0.78, abs(x));
	float thick = max(body * (0.25 + 1.45 * lump) - mix(0.12, 0.62, t) * (1.4 - 1.25 * lump), 0.0);
	// Thin edges let the sky through, the heart is dense and lies in its own shade.
	float alpha = 1.0 - exp(-2.3 * thick * mix(1.0, 0.62, t));
	ALPHA = alpha * dense * opacity * (1.0 - t * t * t) * smoothstep(0.0, 0.02, t);
	ALBEDO = mix(fresh, stale, smoothstep(0.06, 0.8, t)) * (0.35 + 1.15 * lump) * (1.25 - 0.55 * alpha);
	EMISSION = ember * 0.03 * exp(-age * 1.6) * body * body / EXPOSURE;
	vec3 round_ = side * clamp(edge + (fine.r - 0.5) * 1.3, -1.0, 1.0);
	NORMAL = normalize(round_ + vec3(0.0, (lump - 0.5) * 1.2, sqrt(max(1.0 - edge * edge, 0.05))));
	ROUGHNESS = 1.0;
}
