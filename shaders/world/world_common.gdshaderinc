// Shared by every world shader: the height field, open holes, craters, wind, wet ground.
#ifndef WORLD_COMMON
#define WORLD_COMMON

// 16-bit heights, low byte in red, high byte in green. Read with height_texel() only.
global uniform sampler2D terrain_heightmap : filter_nearest, repeat_disable;
// x: half extent, y: lowest height, z: height range, w: metres per sample.
global uniform vec4 terrain_params;
global uniform vec3 focus_position;
global uniform vec4 ground_hole_a;
global uniform vec4 ground_hole_b;
global uniform vec4 ground_hole_c;
global uniform vec4 ground_hole_d;
global uniform float wetness;
global uniform float rain_amount;
global uniform vec2 wind_direction;
global uniform float wind_strength;
global uniform float wind_phase;
global uniform float night_factor;
// The two heavy shocks that run through the ground now: x, z, seconds since, strength (WorldTremor).
global uniform vec4 ground_shock_a;
global uniform vec4 ground_shock_b;

const int MAX_SCARS = 12;
// x, z, radius, depth.
uniform vec4 scar_shape[MAX_SCARS];
// rim height, burn 0..1, unused, unused.
uniform vec4 scar_info[MAX_SCARS];
uniform int scar_count = 0;
// Footprints and burns around the focus: r burn, g press. One 64 m tile per layer; the
// 8 x 8 tiles wrap every 512 m (see WorldScars).
uniform sampler2DArray impact_map : filter_linear, repeat_disable;
uniform bool impact_used = false;

const float IMPACT_SPAN = 512.0;
const float PRESS_DEPTH = 0.45;

float hash12(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

vec2 hash22(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	q += dot(q, q.yzx + 33.33);
	return fract((q.xx + q.yz) * q.zy);
}

// The random number of a hedge's colour. It changes gently from place to place: with one for
// every piece the hedge would fall into its pieces.
float hedge_tone(vec2 at) {
	return 0.5 + 0.28 * sin(at.x * 0.043 + 2.0 * sin(at.y * 0.017)) + 0.22 * sin(at.y * 0.051 + 1.7 * sin(at.x * 0.021));
}

// Whether a light is on at night in room 0..15 of a house (tools/world/kit/panes.py), `seed` its
// random number 0..255, `share` how many rooms of this kind are lit. The same from near and afar.
float at_home(int room, float seed, float share) {
	return step(hash12(vec2(float(room) * 3.7 + 1.3, seed + 0.5)), share);
}

// Same bowl as WorldScars.profile(): depth inside, a raised rim that dies out at 1.6 radii.
float scar_profile(float t, float depth, float rim) {
	if (t < 1.0) {
		float k = t * t;
		return mix(-depth, rim, k * k * (3.0 - 2.0 * k) * 0.6 + k * 0.4);
	}
	float f = clamp((1.6 - t) / 0.6, 0.0, 1.0);
	return rim * f * f;
}

float scar_height(vec2 xz) {
	float y = 0.0;
	for (int i = 0; i < scar_count; i++) {
		float t = distance(xz, scar_shape[i].xy) / max(scar_shape[i].z, 0.01);
		if (t < 1.6) {
			y += scar_profile(t, scar_shape[i].w, scar_info[i].x);
		}
	}
	return y;
}

// 0 outside, 1 inside a crater; fades out over the rim.
float scar_mask(vec2 xz) {
	float m = 0.0;
	for (int i = 0; i < scar_count; i++) {
		float t = distance(xz, scar_shape[i].xy) / max(scar_shape[i].z, 0.01);
		m = max(m, smoothstep(1.45, 0.95, t));
	}
	return m;
}

bool in_hole(vec2 xz) {
	return (ground_hole_a.z > 0.0 && distance(xz, ground_hole_a.xy) < ground_hole_a.z)
		|| (ground_hole_b.z > 0.0 && distance(xz, ground_hole_b.xy) < ground_hole_b.z)
		|| (ground_hole_c.z > 0.0 && distance(xz, ground_hole_c.xy) < ground_hole_c.z)
		|| (ground_hole_d.z > 0.0 && distance(xz, ground_hole_d.xy) < ground_hole_d.z);
}

// Every 16 m, smoothed, with the water filled in: what the coarse levels are made of.
uniform sampler2D far_height : filter_nearest, repeat_disable;
// The finest ground (2 m cells) is drawn up to this distance from the focus; each further
// level reaches twice as far with cells twice as big.
uniform float ground_base = 64.0;

float height_of(vec2 bytes) {
	return (bytes.r + bytes.g * 256.0) * (255.0 / 65535.0) * terrain_params.z + terrain_params.y;
}

float height_texel(ivec2 i) {
	return height_of(texelFetch(terrain_heightmap, clamp(i, ivec2(0), ivec2(4095)), 0).rg);
}

// Height on the triangles of one level of the ground. Level 0 is what the collision uses.
float level_height(vec2 xz, int level) {
	vec2 g = (xz + terrain_params.x) / (terrain_params.w * float(1 << level));
	vec2 b = floor(g);
	vec2 f = g - b;
	ivec2 i = ivec2(b);
	bool right = f.x > f.y;
	ivec2 o = right ? ivec2(1, 0) : ivec2(0, 1);
	float a;
	float d;
	float e;
	if (level < 3) {
		a = height_texel(i << level);
		d = height_texel((i + 1) << level);
		e = height_texel((i + o) << level);
	} else {
		int s = level - 3;
		ivec2 top = ivec2(511);
		a = height_of(texelFetch(far_height, clamp(i << s, ivec2(0), top), 0).rg);
		d = height_of(texelFetch(far_height, clamp((i + 1) << s, ivec2(0), top), 0).rg);
		e = height_of(texelFetch(far_height, clamp((i + o) << s, ivec2(0), top), 0).rg);
	}
	return right ? a + (e - a) * f.x + (d - e) * f.y : a + (e - a) * f.y + (d - e) * f.x;
}

// Undisturbed ground, exact.
float terrain_exact(vec2 xz) {
	return level_height(xz, 0);
}

// Undisturbed ground as TerrainRenderer draws it at this distance from the focus. A pure
// function of the place, so patches meet without cracks and roads, fences and hedges lie
// on the same surface.
float terrain_shown(vec2 xz) {
	float r = distance(xz, focus_position.xz) / ground_base;
	int level = r < 1.0 ? 0 : min(int(floor(log2(r))) + 1, 7);
	float next = clamp((r / float(1 << level) - 0.70) / 0.24, 0.0, 1.0);
	float h = level_height(xz, level);
	return next > 0.0 ? mix(h, level_height(xz, level + 1), next) : h;
}

vec2 impact_at(vec2 xz) {
	if (!impact_used) {
		return vec2(0.0);
	}
	vec2 d = abs(xz - focus_position.xz);
	float fade = 1.0 - smoothstep(IMPACT_SPAN * 0.36, IMPACT_SPAN * 0.42, max(d.x, d.y));
	vec2 t = xz / 64.0;
	vec2 cell = mod(floor(t), 8.0);
	return textureLod(impact_map, vec3(fract(t), cell.y * 8.0 + cell.x), 0.0).rg * fade;
}

float ground_height(vec2 xz) {
	return terrain_shown(xz) + (scar_count > 0 ? scar_height(xz) : 0.0);
}

// Wind at a point: a steady lean plus gusts that travel with the wind. About 0..1.6.
float wind_gust(vec2 xz, float speed) {
	vec2 p = xz * 0.021 - wind_direction * wind_phase * 0.16 * speed;
	float a = sin(p.x * 1.7 + sin(p.y * 2.3)) * 0.5 + 0.5;
	float b = sin(dot(p, vec2(3.1, -2.2)) + a * 2.0) * 0.5 + 0.5;
	return 0.35 + 0.65 * a + 0.35 * b * a;
}

// Which way, and how much, one shock pushes what stands at a point: a wave that runs outwards at
// 120 m/s and leaves everything swinging for a few seconds. Each thing has its own beat.
vec2 shock_push(vec4 shock, vec2 xz, float seed) {
	vec2 away = xz - shock.xy;
	float d = length(away);
	float t = shock.z - d / 120.0;
	if (shock.w <= 0.0 || t < 0.0 || d > 150.0) {
		return vec2(0.0);
	}
	return away / max(d, 0.5) * sin(t * (7.5 + 3.5 * seed)) * exp(-1.4 * t) * shock.w * smoothstep(150.0, 12.0, d);
}

vec2 ground_tremble(vec2 xz, float seed) {
	return shock_push(ground_shock_a, xz, seed) + shock_push(ground_shock_b, xz, seed);
}
#endif
