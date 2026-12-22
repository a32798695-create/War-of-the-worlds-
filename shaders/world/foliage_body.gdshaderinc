// Vertex and fragment stage of trees, plants and hedges. The including shader defines one of
//   TREE    single instances; fade into the far pictures at `swap_distance`
//   PLANT   MultiMesh; INSTANCE_CUSTOM: random number, crushed, unused, unused
//   HEDGE   MultiMesh pieces along +X that are bent over the ground
#include "world_common.gdshaderinc"
#include "foliage.gdshaderinc"

uniform float swap_distance = 130.0;
uniform float plant_reach = 80.0;
uniform float burnt = 0.0;

varying flat float code;
varying flat float seed;
varying flat float fade;
varying vec3 crown_n;

void vertex() {
	code = UV2.x;
	fade = 0.0;
	vec3 n = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec3 w;
	float flutter = COLOR.a > 0.5 ? (code < 115.5 ? 1.0 - fract(UV.y * 8.0 - 0.001) : 0.6) : 0.0;
#ifdef HEDGE
	seed = INSTANCE_CUSTOM.x;
	float crushed = INSTANCE_CUSTOM.y;
	vec3 at = (MODEL_MATRIX * vec4(VERTEX.x, 0.0, VERTEX.z, 1.0)).xyz;
	// No two metres of hedge are equally tall or thick.
	float grow = 0.90 + 0.22 * sin(at.x * 0.31 + sin(at.z * 0.23) * 2.0) * sin(at.z * 0.37 + 1.3);
	float up = VERTEX.y * grow;
	if (crushed > 0.0) {
		vec3 side = normalize((MODEL_MATRIX * vec4(0.0, 0.0, 1.0, 0.0)).xyz);
		at += side * VERTEX.y * crushed * (seed - 0.5) * 1.4;
		up *= mix(1.0, 0.18, crushed);
	}
	vec3 root = vec3(at.x, terrain_exact(at.xz) + (scar_count > 0 ? scar_height(at.xz) : 0.0), at.z);
	w = root + vec3(0.0, up, 0.0);
	seed = fract(seed * 0.35 + 0.30);
	w = plant_sway(w, root, 2.4, COLOR.b, UV2.y, flutter, seed);
	if (scar_count > 0 && scar_mask(root.xz) > 0.7) {
		w = root;
	}
#else
	vec3 root = MODEL_MATRIX[3].xyz;
	seed = hash12(root.xz);
	w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
#ifdef TREE
	// Same rule as in impostor.gdshader: both the viewer and the focus must be near.
	float d = max(distance(root.xz, focus_position.xz), distance(root.xz, MAIN_CAM_INV_VIEW_MATRIX[3].xz));
	fade = smoothstep(swap_distance - 16.0, swap_distance, d);
	// Autumn: some trees have shed more than others.
	float cell = mod(code - 100.0, 16.0);
	float keep = cell == 7.0 || cell == 8.0 || cell == 11.0 ? 1.0 : 0.72 + 0.40 * fract(seed * 5.3);
	keep *= 1.0 - 0.75 * burnt;
	if (COLOR.a > 0.5 && COLOR.g > keep) {
		w = root;
	} else {
		w = plant_sway(w, root, 18.0, COLOR.b, UV2.y, flutter, seed);
	}
#else
	float d = distance(root.xz, focus_position.xz);
	float shrink = 1.0 - smoothstep(plant_reach * (0.70 + 0.2 * seed), plant_reach * (0.80 + 0.2 * seed), d);
	float crushed = INSTANCE_CUSTOM.y;
	w = root + (w - root) * shrink * vec3(1.0 + 0.4 * crushed, 1.0 - 0.85 * crushed, 1.0 + 0.4 * crushed);
	w = plant_sway(w, root, 2.0, COLOR.b, UV2.y, flutter, seed);
	// Stalks part around whoever walks through them.
	vec2 away = w.xz - focus_position.xz;
	float near = 1.0 - smoothstep(0.25, 0.95, length(away));
	w.xz += normalize(away + vec2(0.001)) * near * 0.45 * clamp((w.y - root.y) * 1.2, 0.0, 1.0);
#endif
#endif
	crown_n = (VIEW_MATRIX * vec4(n, 0.0)).xyz;
	VERTEX = (VIEW_MATRIX * vec4(w, 1.0)).xyz;
	NORMAL = crown_n;
}

void fragment() {
	float noise = screen_noise(FRAGCOORD.xy);
	if (noise < fade) {
		discard;
	}
	bool leaf = COLOR.a > 0.5;
	if (leaf) {
		// Cards seen from the edge would show as slivers.
		float facing = abs(dot(normalize(cross(dFdx(VERTEX), dFdy(VERTEX))), VIEW));
		if (facing < (code > 115.5 ? 0.10 + 0.22 * noise : 0.02 + 0.10 * noise)) {
			discard;
		}
	}
	Leaf l = read_leaf(code, UV, COLOR, seed, noise, burnt);
	vec3 n = normalize(crown_n);
	NORMAL = bend_normal(n, dFdx(VERTEX), dFdy(VERTEX), dFdx(UV), dFdy(UV), l.slope * (leaf ? 0.55 : 1.0));
	if (!leaf && !FRONT_FACING && code > 7.5) {
		NORMAL = normalize(NORMAL + VIEW * 0.6);
	}
	if (leaf) {
		// Leaves pass on the light that falls on them from above.
		NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4(0.0, 0.55, 0.0, 0.0)).xyz);
		l.ao = mix(l.ao, 1.0, 0.30);
	}
	// Light glancing off the far side of a crown would flare white.
	NORMAL = normalize(NORMAL + VIEW * max(0.35 - dot(NORMAL, VIEW), 0.0));
	float wet = clamp(wetness, 0.0, 1.0);
	ALBEDO = l.albedo * mix(1.0, l.ao, 0.45) * mix(1.0, 0.72, wet);
	BACKLIGHT = l.through * l.ao;
	ROUGHNESS = mix(l.roughness, l.roughness * 0.55, wet);
	SPECULAR = leaf ? 0.12 + 0.25 * wet : 0.30;
	AO = l.ao;
	AO_LIGHT_AFFECT = 0.45;
}
