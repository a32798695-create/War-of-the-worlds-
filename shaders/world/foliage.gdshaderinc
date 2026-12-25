// Leaves, bark and stalks: what all plant shaders share.
//
//   UV2.x   0-3 bark layer, 8-23 plain colour, 100 + cell: leaf card (cells 0-15 single
//           sprays, 16-31 clumps of the same kinds); 132 + kind: a hedge's wall of leaves
//   UV2.y   phase of the branch
//   COLOR   r light in the crown, g random per card, b how freely it swings, a leaf card
#ifndef FOLIAGE
#define FOLIAGE

uniform sampler2D foliage_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
// r normal x, g normal y, b light let through, a roughness.
uniform sampler2D foliage_normal : filter_linear_mipmap, repeat_disable;
uniform sampler2DArray bark_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray bark_normal : filter_linear_mipmap, repeat_enable;

const vec3 PLAIN[16] = {
	vec3(0.36, 0.27, 0.13), vec3(0.16, 0.18, 0.05), vec3(0.10, 0.045, 0.02), vec3(0.62, 0.60, 0.52),
	vec3(0.62, 0.42, 0.04), vec3(0.26, 0.10, 0.30), vec3(0.15, 0.065, 0.085), vec3(0.115, 0.045, 0.020),
	vec3(0.30, 0.235, 0.10), vec3(0.50, 0.33, 0.08), vec3(0.40, 0.29, 0.17), vec3(0.085, 0.115, 0.04),
	vec3(0.42, 0.32, 0.14), vec3(0.42, 0.06, 0.03), vec3(0.30, 0.02, 0.012), vec3(0.034, 0.044, 0.018)
};

struct Leaf {
	vec3 albedo;
	// Light from behind that comes through, as a share of what the leaf reflects from the front
	// (the engine multiplies BACKLIGHT by the albedo).
	float through;
	vec2 slope;
	float roughness;
	float ao;
};

// Colour of one plant among its neighbours. seed is random per plant; evergreens vary less.
vec3 plant_tint(float seed, float cell) {
	bool evergreen = cell == 7.0 || cell == 8.0 || cell == 11.0;
#ifdef HEDGE
	float a = seed;
	float b = 1.0 - seed;
#else
	float a = fract(seed * 13.7);
	float b = fract(seed * 91.3);
#endif
	vec3 hue = mix(vec3(0.74, 0.94, 0.70), vec3(1.22, 0.98, 0.78), a);
	return mix(vec3(1.0), hue, evergreen ? 0.25 : 1.0) * (evergreen ? 0.86 + 0.28 * b : 0.80 + 0.36 * b);
}

// Movement of a point on a tree or bush in the wind. `tall` is the height at which the stem
// begins to give noticeably.
vec3 plant_sway(vec3 w, vec3 root, float tall, float swing, float phase, float flutter, float seed) {
	float s = wind_strength;
	float gust = wind_gust(root.xz, 1.0);
	float h = clamp((w.y - root.y) / tall, 0.0, 1.5);
	vec2 across = vec2(-wind_direction.y, wind_direction.x);
	float lean = s * (0.30 + 0.85 * gust) + s * 0.22 * sin(wind_phase * 1.15 + seed * 6.28);
	vec2 push = (wind_direction * lean + across * 0.20 * s * sin(wind_phase * 0.83 + seed * 17.0)) * h * h * tall * 0.075;
	// Something enormous has set a foot down near by.
	vec2 shake = ground_tremble(root.xz, seed);
	float shiver = abs(shake.x) + abs(shake.y);
	push += shake * h * h * tall * 0.036;
	float t = wind_phase * 2.1 + phase * 6.28 + seed * 9.0;
	float limb = swing * (s * (0.35 + 0.75 * gust) + 0.7 * shiver) * min(tall, 14.0) * 0.062;
	w.xz += push + (wind_direction * (0.60 + 0.50 * sin(t)) + across * 0.45 * sin(t * 1.31 + 1.7)) * limb;
	w.y += limb * 0.42 * sin(t * 1.13 + phase * 4.0) - dot(push, push) / max(tall, 1.0) * 0.5;
	float f = wind_phase * 7.5 + phase * 31.0 + dot(w, vec3(1.9, 2.3, 1.7));
	w += vec3(sin(f), 0.7 * sin(f * 1.27 + 2.0), cos(f * 0.93)) * flutter * (0.006 + 0.050 * s * (0.4 + 0.6 * gust) + 0.045 * shiver);
	return w;
}

// A stalk, petal or cob in one plain colour.
Leaf plain_part(float code, vec4 info, float seed) {
	Leaf l;
	l.slope = vec2(0.0);
	l.ao = info.r;
	l.albedo = PLAIN[clamp(int(code + 0.5) - 8, 0, 15)] * (0.75 + 0.5 * info.g) * (0.85 + 0.30 * fract(seed * 31.0));
	l.through = code < 22.5 ? 0.45 : 0.0;
	l.roughness = 0.75;
	return l;
}

// Trunk or branch.
Leaf bark_part(float code, vec2 uv, vec4 info, float seed) {
	Leaf l;
	vec4 c = texture(bark_albedo, vec3(uv, code));
	vec4 n = texture(bark_normal, vec3(uv, code));
	l.albedo = c.rgb * (0.80 + 0.35 * fract(seed * 57.0));
	l.through = 0.0;
	l.slope = n.rg * 2.0 - 1.0;
	l.roughness = n.a;
	l.ao = info.r * n.b;
	return l;
}

// A leaf card. `cover` crosses one half at the edge of a leaf. The small mips keep the share of
// the picture that is covered (import setting), and the picture is read a little sharper than
// the screen would need: a crown is made of leaves, not of blots.
Leaf leaf_part(float code, vec2 uv, vec4 info, float seed, out float cover) {
	Leaf l;
	vec4 c = texture(foliage_albedo, uv, -0.25);
	bool clump = code > 115.5;
	// Deep in the crown the gaps close: there are more leaves behind, not the sky.
	cover = c.a + (clump ? 0.30 * (1.0 - info.r) : 0.0);
	vec4 n = texture(foliage_normal, uv);
	float cell = mod(code - 100.0, 16.0);
	l.albedo = c.rgb * plant_tint(seed, cell) * mix(1.0, 0.72 + 0.56 * fract(info.g * 7.3), clump ? 0.35 : 0.65);
	l.slope = n.rg * 2.0 - 1.0;
	l.through = n.b;
	l.roughness = n.a;
	l.ao = info.r;
	return l;
}

// Tangent-space detail on a normal of our own (leaf cards take their light from the crown,
// so the back of a card is not flipped).
vec3 bend_normal(vec3 n, vec3 dpx, vec3 dpy, vec2 dux, vec2 duy, vec2 slope) {
	vec3 a = cross(dpy, n);
	vec3 b = cross(n, dpx);
	vec3 t = a * dux.x + b * duy.x;
	vec3 u = a * dux.y + b * duy.y;
	float k = inversesqrt(max(max(dot(t, t), dot(u, u)), 1e-12));
	return normalize(n + (t * slope.x - u * slope.y) * k);
}
#endif
