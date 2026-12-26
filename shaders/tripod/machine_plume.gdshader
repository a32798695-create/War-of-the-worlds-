shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, specular_disabled, shadows_disabled, skip_vertex_transform, diffuse_lambert_wrap;
// The long trail of red smoke behind one crown: a ribbon that always shows its broad
// side, drawn through a row of knots. A knot only knows where and when it left the
// crown; where the wind has carried it since is worked out here. The pattern is tied
// to the moment of birth, so it travels with the smoke and never slides over it.

global uniform float night_factor;
uniform sampler2D noise_map : filter_linear_mipmap, repeat_enable;
/// Birthplace and birth of each knot, youngest first, and the smoke it carries.
uniform vec4 knots[18];
uniform float carry[18];
/// Metres of smoke laid out up to each knot; the pattern is fixed to them.
uniform float laid[18];
uniform float clock = 0.0;
/// Seconds until the last wisp is gone.
uniform float life = 16.0;
uniform vec3 wind = vec3(4.0, 1.2, 0.0);
/// Upward speed out of the stacks, m/s, and how quickly it is lost.
uniform float push = 4.0;
uniform float drag = 0.8;
uniform vec2 half_width = vec2(3.2, 17.0);
/// How far no two breaths take quite the same way, m/s.
uniform float stray = 0.38;
uniform vec3 fresh : source_color = vec3(0.45, 0.190, 0.158);
uniform vec3 stale : source_color = vec3(0.27, 0.215, 0.205);
uniform vec3 ember : source_color = vec3(1.0, 0.24, 0.05);
uniform float opacity = 0.95;
/// How thick the middle is, and how much of it has thinned out at the end.
uniform float heart = 1.1;
uniform float thins = 0.55;

varying float age;
varying float along;
varying float dense;
varying vec3 side;

vec3 place(vec4 knot, float now) {
	float a = max(now - knot.w, 0.0);
	vec3 up = vec3(0.0, push, 0.0);
	vec3 off = vec3(sin(knot.w * 0.55), 0.6 * sin(knot.w * 0.43 + 1.0), cos(knot.w * 0.49)) * a * stray;
	return knot.xyz + (up - wind) * (1.0 - exp(-drag * a)) / drag + wind * a + off;
}

// The way the smoke takes in the large around a knot. Taken over six seconds: the
// ribbon is broader than a second is long, and would fold with every small bend.
vec3 course(int i) {
	return place(knots[min(i + 3, 17)], clock) - place(knots[max(i - 3, 0)], clock);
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
	vec3 way = mix(course(i), course(i + 1), f);
	age = clock - mix(knots[i].w, knots[i + 1].w, f);
	along = mix(laid[i], laid[i + 1], f);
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
	dense = mix(carry[i], carry[i + 1], f) * smoothstep(-0.1, 0.5, dot(normalize(c - b), normalize(way))) * smoothstep(0.10, 0.42, broad) * smoothstep(wide * 0.3, wide * 1.2, far);
}

void fragment() {
	float x = UV.x * 2.0 - 1.0;
	float t = clamp(age / life, 0.0, 1.0);
	float far = length(VERTEX);
	// Broad billows, then smaller ones that boil slowly. Both are read blurred: smoke
	// has no grit. A second look towards the sky tells which side of a billow is lit.
	vec2 p = vec2(along * 0.020, x * 0.34 * (0.6 + 0.4 * t) + along * 0.002);
	float blur = max(log2(far * 0.032), 3.0);
	float sway = textureLod(noise_map, p * 0.5 + vec2(0.4, 0.0), 4.0).g - 0.5;
	float big = textureLod(noise_map, p, blur).r;
	float big_up = textureLod(noise_map, p + vec2(0.0, 0.05 * side.y), blur).r;
	vec2 q = p * 2.7 + vec2(sway, big - 0.5) * 0.5 - vec2(0.0, age * 0.012);
	blur = max(blur + 0.4, 2.0) - 1.0;
	float small = textureLod(noise_map, q, blur).r;
	float small_up = textureLod(noise_map, q + vec2(0.0, 0.07 * side.y), blur).r;
	float lump = big * 0.62 + small * 0.38 - 0.5;
	// The trail meanders inside its ribbon, thins out and tears with age.
	float edge = x * 1.1 + sway * 1.2 * smoothstep(0.0, 0.25, t);
	float body = max(1.0 - edge * edge, 0.0) * smoothstep(1.0, 0.70, abs(x));
	float thick = body * heart - mix(0.05, thins, t) + lump * 2.4 * mix(0.45, 1.0, smoothstep(0.0, 0.35, t));
	thick = max(thick, 0.0) * smoothstep(0.0, 0.3, body);
	// Thin edges let the sky through, the heart is dense and lies in its own shade.
	float alpha = 1.0 - exp(-3.0 * thick * (1.0 - 0.5 * t));
	ALPHA = alpha * dense * opacity * (1.0 - t * t * t) * smoothstep(0.0, 0.05, t);
	float lit = 0.60 + (big - big_up) * 3.0 + (small - small_up) * 1.35 + lump * 0.8;
	ALBEDO = mix(fresh, stale, smoothstep(0.03, 0.6, t)) * clamp(lit, 0.15, 1.6) * (1.25 - 0.5 * alpha);
	// In the dark the eye opens, and a glowing trail would read as flames.
	EMISSION = ember * 0.010 * exp(-age) * body * body * (1.0 - 0.7 * night_factor) / EXPOSURE;
	NORMAL = normalize(side * clamp(edge, -1.0, 1.0) + vec3(0.0, 0.0, sqrt(max(1.0 - edge * edge, 0.05))));
	ROUGHNESS = 1.0;
}
