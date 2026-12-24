// Vertex and fragment stage of trees, plants and hedges, all drawn in sets (WorldDrawList).
// INSTANCE_CUSTOM: x random number, y burnt, z crushed. `band` cross-fades a set with the
// next finer and coarser one. The including shader defines one of
//   TREE    whole trees and garden shrubs
//   PLANT   undergrowth; shrinks away at the end of its reach
//   HEDGE   pieces along +X that are bent over the ground
#include "world_common.gdshaderinc"
#include "coverage.gdshaderinc"
#include "foliage.gdshaderinc"

// Fade in from x to y, out from z to w (metres from the camera).
uniform vec4 band = vec4(-2.0, -1.0, 60.0, 64.0);
// Undergrowth has shrunk to nothing here.
uniform float plant_end = 44.0;

varying flat float code;
#ifdef HEDGE
varying vec2 seed;
#else
varying flat vec2 seed;
#endif
varying flat vec2 fade;
varying vec3 crown_n;

void vertex() {
	code = UV2.x;
	seed = INSTANCE_CUSTOM.xy;
	vec3 n = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec3 eye = MAIN_CAM_INV_VIEW_MATRIX[3].xyz;
	vec3 w;
	float flutter = COLOR.a > 0.5 ? (code < 115.5 ? 1.0 - fract(UV.y * 8.0 - 0.001) : 0.6) : 0.0;
#ifdef HEDGE
	float crushed = INSTANCE_CUSTOM.z;
	vec3 at = (MODEL_MATRIX * vec4(VERTEX.x, 0.0, VERTEX.z, 1.0)).xyz;
	// No two metres of hedge are equally tall or thick.
	float grow = 0.90 + 0.22 * sin(at.x * 0.31 + sin(at.z * 0.23) * 2.0) * sin(at.z * 0.37 + 1.3);
	float up = VERTEX.y * grow;
	if (crushed > 0.0) {
		vec3 side = normalize((MODEL_MATRIX * vec4(0.0, 0.0, 1.0, 0.0)).xyz);
		at += side * VERTEX.y * crushed * (seed.x - 0.5) * 1.4;
		up *= mix(1.0, 0.18, crushed);
	}
	vec3 root = vec3(at.x, terrain_shown(at.xz) + (scar_count > 0 ? scar_height(at.xz) : 0.0), at.z);
	w = root + vec3(0.0, up, 0.0);
	seed.x = hedge_tone(at.xz);
	w = plant_sway(w, root, 2.4, COLOR.b, UV2.y, flutter, seed.x);
	if (scar_count > 0 && scar_mask(root.xz) > 0.7) {
		w = root;
	}
	float d = distance(MODEL_MATRIX[3].xz, eye.xz);
#else
	vec3 root = MODEL_MATRIX[3].xyz;
	w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float d = distance(root, eye);
#ifdef TREE
	// Autumn: some trees have shed more than others.
	float cell = mod(code - 100.0, 16.0);
	float keep = cell == 7.0 || cell == 8.0 || cell == 11.0 ? 1.0 : 0.82 + 0.30 * fract(seed.x * 5.3);
	keep *= 1.0 - 0.75 * seed.y;
	if (COLOR.a > 0.5 && COLOR.g > keep) {
		w = root;
	} else {
		w = plant_sway(w, root, 18.0, COLOR.b, UV2.y, flutter, seed.x);
	}
#else
	float crushed = INSTANCE_CUSTOM.z;
	float shrink = 1.0 - smoothstep(plant_end * (0.70 + 0.2 * seed.x), plant_end * (0.80 + 0.2 * seed.x), d);
	w = root + (w - root) * shrink * vec3(1.0 + 0.4 * crushed, 1.0 - 0.85 * crushed, 1.0 + 0.4 * crushed);
	w = plant_sway(w, root, 2.0, COLOR.b, UV2.y, flutter, seed.x);
	// Stalks part around whoever walks through them.
	vec2 away = w.xz - focus_position.xz;
	float near = 1.0 - smoothstep(0.25, 0.95, length(away));
	w.xz += normalize(away + vec2(0.001)) * near * 0.45 * clamp((w.y - root.y) * 1.2, 0.0, 1.0);
	if (scar_count > 0 && scar_mask(root.xz) > 0.5) {
		w = root;
	}
#endif
#endif
	fade = vec2(past(d, band.x, band.y), past(d, band.z, band.w));
	if (fade.x <= 0.0 || fade.y >= 1.0) {
		// This level has no part in the picture.
		w = vec3(0.0, -1e5, 0.0);
	}
	crown_n = (VIEW_MATRIX * vec4(n, 0.0)).xyz;
	VERTEX = (VIEW_MATRIX * vec4(w, 1.0)).xyz;
	NORMAL = crown_n;
}

void fragment() {
	if (fade.x < 1.0 || fade.y > 0.0) {
		float noise = fade_noise(FRAGCOORD.xy);
		if (noise >= fade.x || noise < fade.y) {
			discard;
		}
	}
	float cover = 1.0;
	bool leaf = COLOR.a > 0.5;
	vec3 n = normalize(crown_n);
	Leaf l;
	if (leaf) {
		l = leaf_part(code, UV, COLOR, seed.x, cover);
		if (code < 131.5) {
			// Cards seen from the edge would show as slivers.
			float facing = abs(dot(normalize(cross(dFdx(VERTEX), dFdy(VERTEX))), VIEW));
			cover *= code > 115.5 ? smoothstep(0.10, 0.32, facing) : smoothstep(0.02, 0.12, facing);
		}
	} else if (code < 4.0) {
		l = bark_part(code, UV, COLOR, seed.x);
	} else {
		l = plain_part(code, COLOR, seed.x);
	}
	CUT(cover)
	l.albedo = mix(l.albedo, vec3(0.018, 0.015, 0.012), seed.y);
	l.through *= 1.0 - seed.y;
	n = bend_normal(n, dFdx(VERTEX), dFdy(VERTEX), dFdx(UV), dFdy(UV), l.slope * (leaf ? 0.55 : 1.0));
	if (!leaf && !FRONT_FACING && code > 7.5) {
		n = normalize(n + VIEW * 0.6);
	}
	if (leaf) {
		// Leaves pass on the light that falls on them from above.
		n = normalize(n + (VIEW_MATRIX * vec4(0.0, 0.55, 0.0, 0.0)).xyz);
		l.ao = mix(l.ao, 1.0, 0.30);
	}
	// Light glancing off the far side of a crown would flare white.
	NORMAL = normalize(n + VIEW * max(0.35 - dot(n, VIEW), 0.0));
	float wet = clamp(wetness, 0.0, 1.0);
	ALBEDO = l.albedo * mix(1.0, l.ao, 0.45) * mix(1.0, leaf ? 0.87 : 0.66, wet);
	BACKLIGHT = vec3(l.through * l.ao * 0.55);
	// Only a little more shine: in a wood most leaves see other leaves, not the pale sky.
	ROUGHNESS = l.roughness * mix(1.0, leaf ? 0.75 : 0.6, wet);
	SPECULAR = leaf ? 0.10 + 0.06 * wet : 0.30;
	AO = l.ao;
	AO_LIGHT_AFFECT = 0.45;
}
