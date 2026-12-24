// Finishes of everything built: walls, windows with rooms behind them, signs, lamps,
// weathering. Material codes match tools/world/kit/kernel.py. No more than seven texture
// reads on any path, eight where it has burnt.
#ifndef STRUCTURE_BODY
#define STRUCTURE_BODY

#include "world_common.gdshaderinc"
#include "structure_layers.gdshaderinc"

uniform sampler2D macro_noise : filter_linear_mipmap, repeat_enable;
uniform sampler2D sign_map : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
// 1 while the valley has power; windows and lamps go dark at 0.
uniform float mains = 1.0;

const int WALL_LAYER[16] = { 0, 1, 2, 3, 3, 5, 5, 5, 5, 5, 6, 6, 6, 6, 7, 5 };
const vec3 WALL_TINT[16] = {
	vec3(0.86, 0.84, 0.84), vec3(0.92, 0.90, 0.88), vec3(0.95), vec3(1.0, 0.98, 0.94), vec3(0.60, 0.61, 0.64), vec3(0.94, 0.94, 0.92), vec3(0.96, 0.85, 0.64), vec3(0.80, 0.56, 0.30),
	vec3(0.50, 0.53, 0.53), vec3(0.80, 0.52, 0.42), vec3(0.95, 0.95, 0.93), vec3(0.42, 0.50, 0.37), vec3(0.30, 0.40, 0.48), vec3(0.42, 0.43, 0.42), vec3(0.55, 0.52, 0.50), vec3(0.62, 0.57, 0.47) };
const int WALL2_LAYER[16] = { 2, 0, 2, 4, 4, 0, 0, 4, 4, 0, 0, 0, 0, 3, 3, 0 };
const vec3 WALL2_TINT[16] = {
	vec3(0.90), vec3(0.85), vec3(0.80), vec3(0.95), vec3(0.62), vec3(0.80), vec3(0.80), vec3(0.85), vec3(0.85), vec3(0.75), vec3(0.75), vec3(0.75), vec3(0.75), vec3(0.8), vec3(0.8), vec3(0.8) };
const int ROOF_LAYER[5] = { 9, 8, 8, 8, 10 };
const vec3 ROOF_TINT[5] = { vec3(0.92, 0.92, 0.94), vec3(0.88, 0.80, 0.78), vec3(0.50, 0.46, 0.46), vec3(0.52, 0.46, 0.42), vec3(0.80) };
const vec3 TRIM_TINT[8] = { vec3(0.95), vec3(0.88, 0.80, 0.62), vec3(0.09, 0.16, 0.10), vec3(0.055), vec3(0.30, 0.38, 0.42), vec3(0.20, 0.11, 0.06), vec3(0.26, 0.05, 0.05), vec3(0.62, 0.64, 0.62) };
const vec3 DOOR_TINT[12] = { vec3(0.07, 0.13, 0.09), vec3(0.30, 0.05, 0.05), vec3(0.05, 0.10, 0.20), vec3(0.05), vec3(0.22, 0.12, 0.06), vec3(0.70, 0.68, 0.62), vec3(0.32, 0.40, 0.36), vec3(0.42, 0.26, 0.06),
	vec3(0.16, 0.22, 0.28), vec3(0.24, 0.14, 0.20), vec3(0.12, 0.24, 0.24), vec3(0.34, 0.20, 0.10) };
const vec3 PAINT_TINT[12] = { vec3(0.27, 0.28, 0.30), vec3(0.035, 0.038, 0.042), vec3(0.52, 0.52, 0.49), vec3(0.24, 0.025, 0.02), vec3(0.03, 0.065, 0.16), vec3(0.03, 0.085, 0.055), vec3(0.12, 0.025, 0.03), vec3(0.11, 0.12, 0.135),
	vec3(0.09, 0.17, 0.24), vec3(0.45, 0.36, 0.20), vec3(0.20, 0.10, 0.06), vec3(0.30, 0.33, 0.30) };
// Containers and trailers: paint that has seen many summers.
const vec3 FREIGHT_TINT[8] = { vec3(0.21, 0.065, 0.04), vec3(0.075, 0.13, 0.20), vec3(0.34, 0.215, 0.075), vec3(0.075, 0.13, 0.085), vec3(0.25, 0.26, 0.26), vec3(0.125, 0.075, 0.05), vec3(0.40, 0.39, 0.35), vec3(0.06, 0.165, 0.165) };
const vec3 ACCENT_TINT[8] = { vec3(0.030, 0.085, 0.052), vec3(0.17, 0.026, 0.024), vec3(0.028, 0.055, 0.12), vec3(0.035), vec3(0.36, 0.28, 0.15), vec3(0.055, 0.105, 0.12), vec3(0.24, 0.225, 0.20), vec3(0.085, 0.030, 0.055) };

// Which of the four dresses a side wall without openings wears (tools/world/kit/sidewalls.py).
// WorldKit.dress_of() is the same.
int dress_of(int wall, float seed) {
	return ((int(seed * 255.0 + 0.5) * 37 + wall * 59 + 11) >> 3) & 3;
}

float bar(float x, float at, float half_width, float aa) {
	return 1.0 - smoothstep(half_width - aa * 0.5, half_width + aa * 0.5 + 1e-4, abs(x - at));
}

// What is behind a pane: a room seen in true perspective, curtains, a lamp at night.
vec3 room_behind(vec2 p, vec2 size, vec3 ray, float seed, int kind, float lit) {
	float r1 = fract(seed * 7.13);
	float r2 = fract(seed * 13.7);
	float r3 = fract(seed * 29.3);
	vec3 room = kind == 1 ? vec3(size.x + 1.0, 3.0, 5.5) : (kind == 2 ? vec3(size.x + 9.0, 8.0, 12.0) : vec3(max(size.x + 1.2, 3.0), 2.6, 3.4));
	// Pane space: x right, y up, z into the house; sill at 0.85 m.
	float sill = kind == 1 ? 0.55 : 0.85;
	vec3 o = vec3(p.x - size.x * 0.5 + (r1 - 0.5) * 0.6, size.y - p.y + sill, 0.0);
	vec3 d = vec3(ray.x, ray.y, max(ray.z, 0.02));
	vec3 t = vec3((sign(d.x) * room.x * 0.5 - o.x) / (abs(d.x) < 1e-4 ? 1e-4 : d.x), ((d.y > 0.0 ? room.y : 0.0) - o.y) / (abs(d.y) < 1e-4 ? 1e-4 : d.y), room.z / d.z);
	float m = min(t.x, min(t.y, t.z));
	vec3 at = o + d * m;
	vec3 wall = mix(vec3(0.62, 0.56, 0.44), mix(vec3(0.42, 0.50, 0.48), vec3(0.58, 0.40, 0.34), r2), r3);
	if (kind == 2) {
		wall = vec3(0.20, 0.19, 0.17);
	}
	vec3 c = wall * 0.75;
	if (m == t.y) {
		c = d.y > 0.0 ? vec3(0.70) : vec3(0.24, 0.17, 0.11);
	} else if (m == t.z) {
		c = wall;
		// Furniture against the back wall, a door, a picture.
		float shelf = step(at.y, 0.9 + 1.0 * r1) * step(abs(at.x - (r2 - 0.5) * 1.6), 0.55 + 0.5 * r3);
		c = mix(c, vec3(0.13, 0.09, 0.06) * (0.7 + 0.6 * step(0.5, fract(at.y * 2.6))), shelf);
		vec2 q = abs(vec2(at.x + (r3 - 0.5) * 1.8, at.y - 1.6)) - vec2(0.28, 0.20);
		c = mix(c, vec3(0.30, 0.32, 0.30), step(max(q.x, q.y), 0.0));
	}
	if (kind == 1) {
		// Goods on display close to the glass.
		vec3 near = o + d * (0.7 / d.z);
		float cellx = floor(near.x * 3.0);
		float tall = 0.75 + 0.75 * fract(sin(cellx * 12.7 + seed * 91.0) * 437.5);
		float goods = step(near.y, tall) * step(abs(fract(near.x * 3.0) - 0.5), 0.40);
		c = mix(c, 0.10 + 0.42 * fract(vec3(3.1, 7.7, 5.3) * (cellx * 0.37 + seed)), goods);
	}
	float falloff = 1.0 / (1.0 + 0.22 * m * m);
	vec3 lamp = kind == 2 ? vec3(0.9, 0.85, 0.6) : mix(vec3(1.0, 0.72, 0.38), vec3(1.0, 0.86, 0.62), r2);
	float glow = 0.35 + 0.65 * smoothstep(2.4, 0.2, distance(at, vec3((r1 - 0.5) * 1.2, 2.1, room.z * 0.55)));
	return c * mix(vec3(falloff * 0.55), lamp * glow * 2.2, lit);
}

// Creeper that climbs from the foot of a side wall, or render that has come off the bricks.
// Returns the layer that is seen; `rim` is the shade along the edge between the two.
int side_wall(int layer, inout vec3 colour, vec2 uv, float par, float seed, float above, vec4 mid, out float rim) {
	rim = 0.0;
	int wall = int(par) - 1;
	float len = fract(par) * 100.0;
	float u = seed * 7.31 + float(wall) * 0.47;
	// Smooth shapes; the fine noise only roughens their edges.
	vec4 soft = textureLod(macro_noise, vec2(uv.x / 6.0, uv.y / 9.0) + vec2(u, u * 1.7), 3.0);
	if (dress_of(wall, seed) == 3) {
		float reach = 3.4 + 5.6 * fract(u * 3.7);
		float wide = 1.4 + 0.42 * len * fract(u * 5.9);
		float from = len * fract(u * 2.3);
		float k = 1.6 * (1.0 - above / reach) - 1.3 * abs(uv.x - from) / wide + (soft.g - 0.5) * 0.9 + (mid.g - 0.5) * 0.42;
		if (k > 0.0) {
			// Some of it turns red in autumn, from the top.
			float red = step(0.45, fract(u * 9.1)) * smoothstep(0.05, 0.75, above / reach + (soft.b - 0.5) * 0.9);
			colour = mix(vec3(1.05, 1.15, 0.9), vec3(4.2, 0.80, 0.55), red);
			rim = 0.45 * smoothstep(0.16, 0.0, k);
			return S_IVY;
		}
		rim = 0.55 * smoothstep(-0.07, 0.0, k);
	}
	if (layer == S_RENDER) {
		float k = (soft.r - 0.5) * 1.2 + (mid.r - 0.5) * 0.14 + 0.16 * smoothstep(1.7, 0.2, above) - mix(0.72, 0.30, fract(u * 17.7));
		if (k > 0.0) {
			colour = vec3(0.80, 0.74, 0.72);
			rim = 0.55 * smoothstep(0.035, 0.0, k);
			return S_BRICK_RED;
		}
	}
	return layer;
}

struct Face {
	vec3 albedo;
	vec3 emission;
	float roughness;
	float metallic;
	float specular;
	float ao;
	vec2 slope;
	vec2 dux;
	vec2 duy;
};

// A random number for a window pane, from the lower half of the number it carries.
float pane_seed(float number, float seed) {
	return hash12(vec2(float(int(number * 255.0 + 0.5) & 15) * 1.7 + 0.3, round(seed * 255.0)));
}

// Looks up a code. `look`: wall, roof, trim, door; `seed`: 0..1 per building.
// `above`: height over the ground.
Face shade_face(int code, vec2 uv, vec4 tint, float par, ivec4 look, float seed, vec3 wpos, vec3 wn, vec3 ray, vec2 dux, vec2 duy, float dist, float above) {
	Face f;
	f.emission = vec3(0.0);
	f.metallic = 0.0;
	f.specular = 0.4;
	f.ao = tint.a;
	f.slope = vec2(0.0);
	f.dux = dux;
	f.duy = duy;
	float aa = max(length(dux), length(duy));
	int trim = look.z & 7;
	// A painted advertisement is wall with a picture on it: `par` metres wide, 4:3.
	bool mural = code == 52;
	vec2 picture = uv;
	vec4 picture_step = vec4(dux, duy) * vec4(0.25, 3.0 / 32.0, 0.25, 3.0 / 32.0);
	if (mural) {
		vec2 size = vec2(par, par * 0.75);
		code = 32;
		par = 0.0;
		uv *= size;
		dux *= size;
		duy *= size;
	}
	if (code == 40) {
		vec2 size = max(tint.rg * 6.0, vec2(0.05));
		int pattern = int(tint.b * 255.0 + 0.5);
		float ws = pane_seed(tint.a, seed);
		f.ao = 0.92;
		int kind = int(par + 0.5);
		// LIT in tools/world/kit/panes.py.
		float lit = night_factor * mains * at_home(int(tint.a * 255.0 + 0.5) >> 4, round(seed * 255.0), kind == 1 ? 0.75 : (kind == 2 ? 0.60 : (kind == 4 ? 0.0 : 0.52)));
		// Beyond a few houses a room is only a dark hole or a warm light.
		vec3 c = dist < 60.0 ? room_behind(uv, size, ray, ws + seed, kind, lit) : mix(vec3(0.075, 0.07, 0.06), mix(vec3(1.0, 0.72, 0.38), vec3(1.0, 0.86, 0.62), fract(ws * 13.7)) * 0.75, lit);
		float veil = 0.0;
		if (kind == 0) {
			// Curtains at the sides, nets or blinds in some rooms.
			float open = 0.10 + 0.30 * fract(ws * 5.7);
			float x = abs(uv.x / size.x - 0.5) * 2.0;
			float fold = 0.72 + 0.28 * sin(uv.x * 62.0 + sin(uv.y * 3.0) * 1.2);
			float side = smoothstep(1.0 - open, 1.0 - open + 0.015, x);
			vec3 cloth = mix(vec3(0.42, 0.36, 0.27), mix(vec3(0.30, 0.10, 0.08), vec3(0.17, 0.22, 0.26), fract(ws * 11.0)), fract(ws * 17.0)) * fold;
			c = mix(c, cloth * (0.30 + 1.1 * lit), side);
			veil = max(side, step(0.72, fract(ws * 23.0)) * step(size.y * 0.45, uv.y) * 0.85);
			c = mix(c, vec3(0.52, 0.52, 0.49) * (0.5 + 0.9 * lit) * fold, (veil - side) * step(side, 0.5));
		} else if (kind == 3) {
			// Leaded church glass in small coloured quarries.
			vec2 q = mat2(vec2(0.7071, 0.7071), vec2(-0.7071, 0.7071)) * uv * 6.5;
			vec2 cell = floor(q);
			float h = hash12(cell + floor(ws * 40.0));
			vec2 e = abs(fract(q) - 0.5);
			float lead = smoothstep(0.42 - aa * 4.0, 0.47, max(e.x, e.y));
			vec3 pane = h < 0.22 ? vec3(0.16, 0.022, 0.020) : (h < 0.42 ? vec3(0.018, 0.045, 0.16) : (h < 0.54 ? vec3(0.15, 0.10, 0.018) : (h < 0.64 ? vec3(0.02, 0.09, 0.045) : vec3(0.10, 0.115, 0.10))));
			c = mix(pane, vec3(0.012), lead);
		} else if (kind == 4) {
			// Greenhouse: leaves pressed against misted glass.
			vec4 n = texture(macro_noise, uv / 1.7 + ws + ray.xy * 0.12);
			vec4 n2 = texture(macro_noise, uv / 0.45 - ws + ray.xy * 0.3);
			c = mix(vec3(0.16, 0.19, 0.15), vec3(0.028, 0.060, 0.018) * (0.5 + 1.6 * n2.g), smoothstep(0.35, 0.65, n.r * 0.7 + n2.r * 0.3 + uv.y / size.y * 0.25 - 0.1));
		} else if (kind == 2) {
			float grime = texture(macro_noise, uv / 2.3 + ws).g;
			c = mix(c, vec3(0.20, 0.19, 0.16), 0.35 + 0.55 * grime);
			vec2 pane = floor(uv / size * vec2(float(max(pattern & 7, 1)), float(max((pattern >> 3) & 7, 1))));
			c = mix(c, vec3(0.012), step(0.90, hash12(pane + ws * 71.0)));
		}
		if (kind == 9) {
			// Lamp glass of a vehicle.
			f.albedo = vec3(0.55, 0.56, 0.54);
			f.emission = vec3(0.0);
			f.roughness = 0.08;
			f.metallic = 0.5;
			return f;
		}
		// Bars drawn in where they are not modelled.
		int cols = pattern & 7;
		int rows = (pattern >> 3) & 7;
		float frame = 0.0;
		if (cols > 0) {
			vec2 e = min(uv, size - uv);
			frame = 1.0 - smoothstep(0.055 - aa * 0.5, 0.055 + aa * 0.5, min(e.x, e.y));
			vec2 cell = size / vec2(float(cols), float(max(rows, 1)));
			vec2 g = abs(uv - round(uv / cell) * cell);
			frame = max(frame, 1.0 - smoothstep(0.018 - aa * 0.5, 0.018 + aa * 0.5, min(g.x, g.y)));
		}
		f.albedo = c * 0.42;
		f.emission = c * lit * 1.6;
		f.roughness = 0.06;
		f.specular = 1.0;
		f.albedo = mix(f.albedo, TRIM_TINT[trim] * 0.75, frame);
		f.emission *= 1.0 - frame;
		f.roughness = mix(f.roughness, 0.6, frame);
		f.specular = mix(f.specular, 0.4, frame);
		// Old panes are never quite flat.
		if (dist < 60.0) {
			f.slope = (texture(macro_noise, uv * 0.35 + ws).rg - 0.5) * 0.05 * (1.0 - frame);
		}
		return f;
	}
	if (code == 41 || code == 46) {
		vec3 c = code == 41 ? mix(vec3(1.0, 0.72, 0.40), tint.rgb * 2.0, 0.35) : vec3(1.0, 0.06, 0.03);
		f.albedo = code == 41 ? vec3(0.70, 0.68, 0.60) : vec3(0.35, 0.03, 0.02);
		f.emission = c * night_factor * mains * (code == 41 ? 7.0 : 4.0) * max(par, 0.15);
		f.roughness = 0.35;
		return f;
	}
	if (code == 42 || code == 53) {
		int slot = int(par + 0.5);
		// 128 strips, four columns. 100 and up: one of the shop names by seed; 128 and up:
		// the second half of the sheet, street names and finger posts.
		if (code == 53) {
			// Twelve number plates, four to a strip. The paint is n % 12, the model n % 3.
			int n = int(seed * 251.0) / 12 % 12;
			slot = n < 4 ? 60 : 113 + n / 4;
			uv = (clamp(uv, 0.01, 0.99) + vec2(float(n & 1), float((n >> 1) & 1))) * 0.5;
			dux *= 0.5;
			duy *= 0.5;
		} else if (slot >= 128) {
			slot -= 64;
		} else if (slot >= 100) {
			slot = int(fract(seed * 3.71 + float(slot - 100) * 0.381) * 31.99);
		}
		vec2 q = (vec2(float(slot & 3), float(slot >> 2)) + clamp(uv, 0.004, 0.996)) / vec2(4.0, 32.0);
		f.albedo = textureGrad(sign_map, q, dux / vec2(4.0, 32.0), duy / vec2(4.0, 32.0)).rgb;
		f.emission = code == 53 ? vec3(0.0) : f.albedo * night_factor * mains * 0.35;
		f.roughness = 0.55;
		return f;
	}
	if (code == 49) {
		// White water racing down a face; uv.y runs along the flow.
		vec4 a = texture(macro_noise, vec2(uv.x / 2.6, uv.y / 11.0 - TIME * 0.95));
		vec4 b = texture(macro_noise, vec2(uv.x / 1.1 + 0.37, uv.y / 5.0 - TIME * 1.7));
		float foam = smoothstep(0.28, 0.62, a.r * 0.6 + b.g * 0.55 + smoothstep(2.0, 12.0, uv.y) * 0.22);
		f.albedo = mix(vec3(0.045, 0.06, 0.055), vec3(0.62, 0.66, 0.66), foam);
		f.roughness = mix(0.08, 0.7, foam);
		f.slope = (vec2(a.b, b.b) - 0.5) * 0.5;
		return f;
	}
	if (code >= 43 && code <= 48) {
		// Seats show through car windows as a lighter tint.
		vec3 behind = tint.rgb * 2.0;
		f.albedo = 0.02 * behind * behind;
		f.roughness = 0.08;
		f.specular = 0.7;
		if (code == 44) {
			f.albedo = vec3(0.62, 0.61, 0.58);
			f.metallic = 0.95;
			f.roughness = 0.24;
		} else if (code == 45) {
			f.albedo = vec3(0.022);
			f.roughness = 0.85;
			f.specular = 0.3;
		} else if (code == 47) {
			f.albedo = vec3(0.012);
			f.roughness = 0.97;
		} else if (code == 48) {
			f.albedo = vec3(0.03, 0.04, 0.03);
			f.roughness = 0.03;
		}
		return f;
	}
	vec4 big = texture(macro_noise, vec2(wpos.x + wpos.z, wpos.y * 1.3 + wpos.x * 0.2) / 13.0);
	vec4 mid = texture(macro_noise, vec2(wpos.x - wpos.z, wpos.y * 1.1) / 3.7);
	int layer = code;
	vec3 colour = tint.rgb * 2.0;
	float gloss = 0.0;
	float rim = 0.0;
	// Below sills and under the edge of the roof walls hold less red than green: water runs there.
	float soaked = 0.0;
	if (code == 32 || code == 36) {
		int w = look.x & 15;
		soaked = clamp((tint.g - tint.r) * 4.0, 0.0, 1.0);
		colour.r = colour.g;
		if (code == 32) {
			layer = WALL_LAYER[w];
			colour *= WALL_TINT[w];
			if (par >= 1.0) {
				layer = side_wall(layer, colour, uv, par, seed, above, mid, rim);
			}
		} else {
			layer = WALL2_LAYER[w];
			colour *= WALL2_TINT[w];
		}
	} else if (code == 33) {
		int r = min(look.y, 4);
		layer = r == 4 && seed > 0.55 ? 11 : ROOF_LAYER[r];
		colour *= ROOF_TINT[r];
	} else if (code == 34) {
		layer = S_PAINT_WOOD;
		colour *= TRIM_TINT[trim];
	} else if (code == 35) {
		layer = S_PAINT_WOOD;
		colour *= DOOR_TINT[look.w % 12];
	} else if (code == 37) {
		layer = S_PAINT_METAL;
		colour *= PAINT_TINT[int(seed * 251.0) % 12] * 1.15;
		gloss = 0.75;
	} else if (code == 38) {
		layer = S_PAINT_WOOD;
		colour *= ACCENT_TINT[int(seed * 251.0) & 7];
		gloss = 0.35;
	}
	if (code == 54) {
		// The folds of a container are four times as wide as those of a roof.
		layer = (int(par + 0.5) & 1) == 1 ? S_PAINT_METAL : 10;
		uv *= 0.27;
		dux *= 0.27;
		duy *= 0.27;
	}
	Skin s = skin_grad(layer & 31, uv, dux, duy);
	if (layer == 11) {
		// Rust comes in drifts, not in every sheet alike.
		vec4 drift = texture(macro_noise, vec2(wpos.x + wpos.z * 0.8, wpos.y * 1.1) / 7.3 + seed);
		float k = smoothstep(0.34, 0.60, drift.r * 0.65 + s.height * 0.10 + drift.b * 0.25);
		s.albedo = mix(vec3(0.30, 0.30, 0.295) * (0.75 + 0.5 * s.height), s.albedo, k);
		s.roughness = mix(0.55, s.roughness, k);
	}
	if (code == 54) {
		float rust = smoothstep(0.59, 0.73, mid.r * 0.50 + big.b * 0.38 + 0.20 * smoothstep(0.7, 0.0, above) + 0.10 * s.height);
		vec3 paint = FREIGHT_TINT[((int(seed * 255.0 + 0.5) * 5 >> 2) + (int(par + 0.5) >> 1)) & 7] * (0.72 + 0.55 * s.height);
		s.albedo = mix(paint, vec3(0.155, 0.068, 0.032) * (0.6 + 0.8 * mid.g), rust);
		s.roughness = mix(0.52, 0.85, rust);
		layer = S_PAINT_METAL;
	}
	f.albedo = s.albedo * colour * (0.84 + 0.32 * big.r) * (1.0 - rim);
	f.roughness = mix(s.roughness, 0.24, gloss);
	f.specular = mix(0.4, 0.6, gloss);
	f.slope = s.slope * smoothstep(0.03, 0.008, aa) * mix(1.0, 0.25, gloss);
	f.ao *= mix(1.0, s.ao, 0.7);
	if (layer == 10 || layer == 11 || layer == 19) {
		f.metallic = 0.35 * (1.0 - smoothstep(0.5, 0.9, s.roughness));
	}
	// Weather: grime and moss near the ground, streaks from above, lichen on roofs.
	// `above` is only known for what stands upright: the flanks of heaps get none of the grime of walls.
	float wall = smoothstep(0.40, 0.20, abs(wn.y));
	if (code < 34 || code == 36) {
		if (wall > 0.0 && layer != S_IVY) {
			if (mural) {
				// Sun and rain have thinned the paint, joints and bare spots show through.
				int ad = (int(seed * 255.0 + 0.5) / 7) & 3;
				vec2 at = vec2((float(ad) + clamp(picture.x, 0.004, 0.996)) * 0.25, (29.0 + 3.0 * clamp(picture.y, 0.003, 0.997)) / 32.0);
				vec3 paint = textureGrad(sign_map, at, picture_step.xy, picture_step.zw).rgb;
				float worn = smoothstep(0.42, 0.85, mid.g * 0.55 + big.b * 0.45) * 0.75 + 0.12;
				f.albedo = mix(f.albedo, paint * (0.50 + 0.5 * s.height + 0.2 * big.r), 1.0 - worn);
			}
			// Splashes and moss at the foot.
			float foot = smoothstep(1.15, 0.0, above + (mid.g - 0.5) * 0.9);
			f.albedo *= mix(vec3(1.0), vec3(0.46, 0.49, 0.38), foot * 0.85 * wall) * (1.0 - 0.30 * wall * smoothstep(0.30, 0.0, above));
			float streak = smoothstep(0.55, 0.85, big.b * 0.55 + mid.a * 0.45);
			f.albedo *= 1.0 - (layer == S_RENDER ? 0.10 : 0.18) * streak;
			if (soaked > 0.01) {
				float runs = textureGrad(macro_noise, vec2(uv.x / 1.7 + seed * 3.0, uv.y / 26.0), vec2(dux.x / 1.7, dux.y / 26.0), vec2(duy.x / 1.7, duy.y / 26.0)).g;
				f.albedo *= 1.0 - (layer == S_RENDER ? 0.42 : 0.34) * soaked * smoothstep(1.0 - 0.75 * soaked, 1.05, runs + 0.15);
			}
		} else if (wn.y > 0.5 && layer != 22 && layer != 27 && layer != 31) {
			float moss = smoothstep(0.52, 0.80, mid.b * 0.6 + big.g * 0.4) * (code == 33 ? 0.55 : 0.35);
			f.albedo = mix(f.albedo, vec3(0.105, 0.115, 0.045), moss * (1.0 - 0.5 * s.height));
		}
	}
	return f;
}

// Soot, embers and rain, the same for every structure. steady holds a light at one brightness
// however far the eye has opened. ws: pane_seed() of a window.
void finish_face(inout Face f, int code, float burnt, vec2 uv, vec2 dux, vec2 duy, float seed, float ws, float steady, vec3 wpos, vec3 wn, float above) {
	vec2 hit = impact_at(wpos.xz);
	float char_ = clamp(max(burnt, hit.r * smoothstep(9.0, 1.0, above)), 0.0, 1.0);
	if (char_ > 0.01) {
		vec4 n = textureGrad(macro_noise, uv / 5.3 + seed * 7.0, dux / 5.3, duy / 5.3);
		float k = smoothstep(0.0, 0.7, char_ * 1.5 - n.r * 0.5);
		// Black with a little ash; bare sheet metal comes out of a fire brown.
		vec3 soot = mix(vec3(0.013, 0.012, 0.011), code == 37 ? vec3(0.070, 0.034, 0.020) : vec3(0.027, 0.025, 0.023), smoothstep(0.35, 0.80, n.a));
		f.albedo = mix(f.albedo, soot, k * 0.94);
		f.emission *= 1.0 - k;
		f.roughness = mix(f.roughness, 0.95, k);
		f.metallic *= 1.0 - k;
		if (burnt > 0.55) {
			float hot = smoothstep(0.55, 1.0, burnt) * steady;
			if (code == 40) {
				// Behind some panes it still burns.
				float flicker = 0.72 + 0.28 * sin(TIME * (3.1 + 3.0 * ws) + ws * 40.0) * sin(TIME * 5.3 + ws * 17.0);
				float lick = textureGrad(macro_noise, vec2(uv.x / 3.1 + ws, uv.y / 5.7 + TIME * 0.13), dux / 3.1, duy / 5.7).r;
				f.emission += vec3(0.85, 0.17, 0.02) * (hot * step(0.42, ws) * flicker * (0.22 + 1.2 * smoothstep(0.38, 0.72, lick)));
			} else {
				// Hair cracks in the char still glow, here and there, breathing slowly. Stone and
				// sheet metal hardly do.
				float fine = textureGrad(macro_noise, uv / 1.7 + n.rg * 0.12, dux / 1.7, duy / 1.7).g;
				float crack = 1.0 - smoothstep(0.0, 0.035 + 0.05 * n.b, abs(fine - 0.5));
				float place = smoothstep(0.52, 0.74, n.b) * (code == 32 || code == 33 || code == 37 ? 0.22 : 1.0);
				f.emission += vec3(1.3, 0.24, 0.03) * (crack * place * hot * (0.62 + 0.38 * sin(TIME * 1.9 + uv.x * 2.3 + uv.y * 3.1)));
			}
		}
	}
	float w = clamp(wetness, 0.0, 1.0);
	float open = clamp(0.35 + wn.y * 0.65 + 0.15, 0.0, 1.0) * f.ao;
	f.albedo *= mix(1.0, 0.62, w * open);
	f.roughness = mix(f.roughness, f.roughness * 0.45, w * open);
}
#endif
