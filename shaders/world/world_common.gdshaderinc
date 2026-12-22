// Shared by every world shader: the height field, open holes, craters, wind, wet ground.
#ifndef WORLD_COMMON
#define WORLD_COMMON

global uniform sampler2D terrain_heightmap : filter_linear, repeat_disable;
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

vec2 terrain_uv(vec2 xz) {
	return (xz + terrain_params.x) / (terrain_params.x * 2.0) + 0.5 / float(textureSize(terrain_heightmap, 0).x);
}

// Height of the undisturbed ground, smooth between samples.
float terrain_smooth(vec2 xz) {
	return textureLod(terrain_heightmap, terrain_uv(xz), 0.0).r * terrain_params.z + terrain_params.y;
}

// Height on the exact triangle the terrain mesh and the collision use.
float terrain_exact(vec2 xz) {
	vec2 g = (xz + terrain_params.x) / terrain_params.w;
	vec2 b = floor(g);
	vec2 f = g - b;
	ivec2 i = ivec2(b);
	ivec2 top = textureSize(terrain_heightmap, 0) - 1;
	float a = texelFetch(terrain_heightmap, clamp(i, ivec2(0), top), 0).r;
	float d = texelFetch(terrain_heightmap, clamp(i + ivec2(1), ivec2(0), top), 0).r;
	float h;
	if (f.x > f.y) {
		float e = texelFetch(terrain_heightmap, clamp(i + ivec2(1, 0), ivec2(0), top), 0).r;
		h = a + (e - a) * f.x + (d - e) * f.y;
	} else {
		float e = texelFetch(terrain_heightmap, clamp(i + ivec2(0, 1), ivec2(0), top), 0).r;
		h = a + (e - a) * f.y + (d - e) * f.x;
	}
	return h * terrain_params.z + terrain_params.y;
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
	return terrain_smooth(xz) + (scar_count > 0 ? scar_height(xz) : 0.0);
}

// Wind at a point: a steady lean plus gusts that travel with the wind. About 0..1.6.
float wind_gust(vec2 xz, float speed) {
	vec2 p = xz * 0.021 - wind_direction * wind_phase * 0.16 * speed;
	float a = sin(p.x * 1.7 + sin(p.y * 2.3)) * 0.5 + 0.5;
	float b = sin(dot(p, vec2(3.1, -2.2)) + a * 2.0) * 0.5 + 0.5;
	return 0.35 + 0.65 * a + 0.35 * b * a;
}
#endif
