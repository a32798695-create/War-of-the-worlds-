// Trees in the distance as upright pictures. The including shader may define
//   WOODS   a stretch of wood 24 m tall and up to 48 m wide.
//           INSTANCE_CUSTOM: picture 0-7, width, burnt, mean height of the trees
//   SHADOW  drawn into shadow maps only: turns toward the light instead of the camera
// Otherwise INSTANCE_CUSTOM: row of the kind, turn of the tree 0..1, burnt, size.
#include "picture.gdshaderinc"

const vec2 FAR_SIZE[21] = {
	vec2(16.97, 14.66), vec2(14.24, 18.15), vec2(12.29, 12.95), vec2(9.22, 15.10), vec2(12.95, 17.69), vec2(12.86, 16.36), vec2(6.27, 21.89),
	vec2(14.19, 10.83), vec2(11.59, 19.71), vec2(7.43, 20.31), vec2(7.25, 18.75), vec2(7.82, 5.75), vec2(6.46, 4.70), vec2(6.13, 6.67),
	vec2(3.71, 4.44), vec2(3.32, 5.54), vec2(9.66, 8.43), vec2(10.44, 11.36), vec2(10.89, 17.77), vec2(11.99, 21.06), vec2(6.27, 21.84)
};
// Mean height of the trees in each picture of a wood.
const float WOOD_TALL[8] = { 15.1, 15.3, 11.5, 19.3, 18.1, 17.0, 16.7, 15.6 };

// 1: the pictures end one after the other instead of all along one line.
uniform float ragged = 0.0;

varying flat vec4 corner;
// x, y: fading in and out, z: share of the second picture, w: burnt.
varying flat vec4 fade;
varying flat vec3 tint;
varying vec2 place;
varying flat mat3 frame;

vec2 cell_of(float kind, float view) {
	return vec2(mod(kind, 2.0) * 4.0 + mod(view, 4.0), floor(kind * 0.5)) / ATLAS;
}

void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz;
	vec3 eye = MAIN_CAM_INV_VIEW_MATRIX[3].xyz;
	float d = distance(root, eye);
	float seed = hash12(root.xz);
	fade = vec4(past(d, band.x, band.y), past(d + ragged * (seed - 0.5) * 0.7 * (band.w - band.z), band.z, band.w), 0.0, INSTANCE_CUSTOM.z);
#ifdef SHADOW
	vec3 to = INV_VIEW_MATRIX[2].xyz;
#else
	vec3 to = eye - root;
#endif
	vec2 f = normalize(to.xz + vec2(1e-4));
	vec3 right = vec3(f.y, 0.0, -f.x);
	vec3 toward = vec3(f.x, 0.0, f.y);
	// Seen from above the picture leans back a little.
	float rise = clamp(to.y / max(length(to), 0.001), 0.0, 0.85);
	vec3 up = normalize(vec3(0.0, 1.0, 0.0) - toward * rise * 0.65);
	place = vec2(VERTEX.x + 0.5, 1.0 - VERTEX.y);
#ifdef WOODS
	int kind = int(INSTANCE_CUSTOM.x + 0.5);
	float wide = INSTANCE_CUSTOM.y;
	vec2 size = vec2(wide, 24.0 * INSTANCE_CUSTOM.w / WOOD_TALL[kind]);
	// The far end of the woods sinks into the painted valley.
	size.y *= 1.0 - fade.y;
	fade.y = 0.0;
	float part = wide / 48.0;
	place.x = fract(seed * 7.7) * (1.0 - part) + place.x * part;
	place.x = fract(seed * 31.0) < 0.5 ? place.x : 1.0 - place.x;
	corner = vec4(vec2(float(kind & 3) * 2.0, 11.0 + float(kind >> 2)) / ATLAS, vec2(0.0));
	tint = mix(vec3(0.90, 1.0, 0.86), vec3(1.12, 0.99, 0.88), fract(seed * 13.7)) * (0.86 + 0.28 * fract(seed * 91.3)) * 1.08;
#else
	float kind = floor(INSTANCE_CUSTOM.x + 0.5);
	float turn = INSTANCE_CUSTOM.y * 6.2831853;
	vec2 m = vec2(f.x * cos(turn) - f.y * sin(turn), f.x * sin(turn) + f.y * cos(turn));
	float view = atan(m.x, m.y) / 1.5707963 + 4.0;
	corner = vec4(cell_of(kind, floor(view)), cell_of(kind, floor(view) + 1.0));
	fade.z = smoothstep(0.38, 0.62, fract(view));
	tint = picture_tint(seed, kind == 8.0 || kind == 9.0 || kind == 15.0 || kind == 20.0 || kind == 16.0) * 1.12;
	vec2 size = FAR_SIZE[int(kind)] * INSTANCE_CUSTOM.w;
#endif
	// Coarse levels of the ground lie a little higher or lower than the exact field.
	if (d > 0.68 * ground_base) {
		root.y += terrain_shown(root.xz) - terrain_exact(root.xz) - min(d * 0.0012, 0.6);
	}
	vec3 w = root + right * VERTEX.x * size.x + up * (VERTEX.y * size.y - 0.15);
	float h = VERTEX.y;
	w.xz += wind_direction * h * h * size.y * 0.030 * wind_strength * (0.3 + wind_gust(root.xz, 1.0));
	w.xz += ground_tremble(root.xz, fract(seed)) * h * h * size.y * 0.036;
#ifdef SHADOW
	// The picture stands behind the crown as the light sees it: the tree shades the ground
	// and its neighbours, while the light still reaches its own leaves from every side.
	w -= to * min(size.x * 0.45, 0.7 * max(w.y - root.y, 0.0) / max(to.y, 0.12));
	if (d > band.w) {
		w = vec3(0.0, -1e5, 0.0);
	}
#else
	if (fade.x <= 0.0 || fade.y >= 1.0) {
		w = vec3(0.0, -1e5, 0.0);
	}
#endif
	frame = mat3(right, up, normalize(cross(right, up)));
	VERTEX = (VIEW_MATRIX * vec4(w, 1.0)).xyz;
	NORMAL = (VIEW_MATRIX * vec4(toward, 0.0)).xyz;
}

void fragment() {
	vec2 span = vec2(1.0) / ATLAS;
#ifdef WOODS
	span.x *= 2.0;
	vec2 at = corner.xy;
#else
	float noise = fade_noise(FRAGCOORD.xy);
	vec2 at = fract(noise * 13.7) < fade.z ? corner.zw : corner.xy;
#endif
	vec2 uv = at + clamp(place, vec2(0.004), vec2(0.996)) * span;
	vec2 dx = dFdx(place) * span;
	vec2 dy = dFdy(place) * span;
	vec4 c = picture_at(uv, dx, dy);
#ifdef SHADOW
	if (c.a < 0.45) {
		discard;
	}
	ALBEDO = vec3(0.0);
#else
#ifdef WOODS
	float noise = fade_noise(FRAGCOORD.xy);
#endif
	if (fade.x < 1.0 || fade.y > 0.0) {
		if (noise >= fade.x || noise < fade.y) {
			discard;
		}
	}
	CUT(c.a)
	vec4 n = textureGrad(tree_far_normal, uv, dx, dy);
	vec3 nv = normalize((VIEW_MATRIX * vec4(frame * normalize(n.rgb * 2.0 - 1.0), 0.0)).xyz);
	NORMAL = normalize(nv + VIEW * max(0.35 - dot(nv, VIEW), 0.0));
	ALBEDO = mix(c.rgb * tint, vec3(0.022, 0.018, 0.015), fade.w) * mix(1.0, 0.87, clamp(wetness, 0.0, 1.0));
	BACKLIGHT = vec3(n.a * 0.50 * (1.0 - fade.w));
	ROUGHNESS = 0.8;
	SPECULAR = 0.10;
#endif
}
