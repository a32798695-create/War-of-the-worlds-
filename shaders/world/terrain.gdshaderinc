// Terrain: patches of 16 x 16 cells in one draw call (TerrainRenderer). Every vertex takes its
// height from terrain_shown(), so patches of different size meet without cracks.
//
// The pixel stage reads at most eight textures: near by two ground layers and one relief out
// of the four nearest map cells, far away the painted valley and its relief. Everything that
// changes slowly comes from the vertex stage.
#include "world_common.gdshaderinc"
#include "ground_layers.gdshaderinc"

// Low four bits: ground layer of a 2 m cell; high four bits: distance to tracks.
uniform sampler2D ground_ids : filter_nearest, repeat_disable;
// r grass height, g dryness, b direction of crop rows, a distance to paving.
uniform sampler2D aux_map : filter_linear, repeat_disable;
uniform sampler2DArray far_map : source_color, filter_linear_mipmap, repeat_disable;
// r open water, g normal toward +z, b light in hollows, a normal toward +x. Woods count with their crowns.
uniform sampler2D relief_map : filter_linear_mipmap, repeat_disable;
uniform float detail_start = 42.0;
uniform float detail_end = 110.0;
// Where the road meshes end and the painted roads take over.
uniform float road_end = 92.0;
// What earth and stone of a crater look like from afar: the mean of their layers.
const vec3 TORN_EARTH = vec3(0.142, 0.092, 0.041);
const vec3 TORN_STONE = vec3(0.135, 0.112, 0.082);

varying vec3 world_pos;
varying vec3 up;
varying vec4 slow;
// Crater, burnt, trodden.
varying vec3 hurt;

void vertex() {
	vec2 xz = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
	xz = clamp(xz, vec2(-terrain_params.x), vec2(terrain_params.x - terrain_params.w));
	float d = distance(xz, focus_position.xz);
	float y = terrain_shown(xz);
	ivec2 i = ivec2((xz + terrain_params.x) / terrain_params.w + 0.5);
	int e = clamp(int(d / 64.0), 1, 16);
	vec2 grad = vec2(height_texel(i + ivec2(e, 0)) - height_texel(i - ivec2(e, 0)), height_texel(i + ivec2(0, e)) - height_texel(i - ivec2(0, e))) / (2.0 * terrain_params.w * float(e));
	// Under paving the ground gives way, so that it never pokes through a road.
	float paved = textureLod(aux_map, (xz + terrain_params.x) / (terrain_params.x * 2.0) + 0.5 / 2048.0, 0.0).a * 16.0 - 4.0;
	y -= clamp(0.5 - paved, 0.0, 1.0) * (0.05 + 0.0008 * d) * smoothstep(road_end, road_end - 12.0, d);
	hurt = vec3(0.0);
	if (scar_count > 0) {
		hurt.x = scar_mask(xz);
		if (hurt.x > 0.0) {
			y += scar_height(xz);
			grad += vec2(scar_height(xz + vec2(0.8, 0.0)) - scar_height(xz - vec2(0.8, 0.0)), scar_height(xz + vec2(0.0, 0.8)) - scar_height(xz - vec2(0.0, 0.8))) / 1.6;
		}
	}
	if (impact_used && d < IMPACT_SPAN * 0.5) {
		hurt.yz = impact_at(xz);
		y -= hurt.z * PRESS_DEPTH;
	}
	up = normalize(vec3(-grad.x, 1.0, -grad.y));
	slow = textureLod(macro_noise, xz / 311.0, 0.0);
	world_pos = vec3(xz.x, y, xz.y);
	VERTEX = (VIEW_MATRIX * vec4(world_pos, 1.0)).xyz;
	NORMAL = (VIEW_MATRIX * vec4(up, 0.0)).xyz;
}

// Steep ground is seen from the side. One projection, chosen by the slope: where the axes of its
// pictures point to.
void lay(bool wall, vec3 facet, vec3 n, out vec3 along, out vec3 down) {
	along = vec3(1.0, 0.0, 0.0);
	down = vec3(0.0, 0.0, 1.0);
	if (wall) {
		vec2 aside = abs(facet.xz);
		if (aside.x > aside.y * 1.8 || (aside.y <= aside.x * 1.8 && abs(n.x) > abs(n.z))) {
			along = vec3(0.0, 0.0, 1.0);
		}
		down = vec3(0.0, -1.0, 0.0);
	}
}

vec2 on(vec3 v, vec3 along, vec3 down) {
	return vec2(dot(v, along), dot(v, down));
}

void fragment() {
	vec2 xz = world_pos.xz;
#ifdef HOLES
	if (in_hole(xz)) {
		discard;
	}
#endif
	float dist = length(VERTEX);
	vec3 dpx = dFdx(world_pos);
	vec3 dpy = dFdy(world_pos);
	vec3 n = normalize(up);
	float steep = length(n.xz) / max(n.y, 0.05);
	// Where a bank or a ledge breaks off within one cell the triangle knows better than the
	// smooth normal how it lies.
	vec3 facet = cross(dpx, dpy);
	facet *= facet.y < 0.0 ? -1.0 : 1.0;
	float fall = length(facet.xz) / max(facet.y, 1e-12);
	float cliff = clamp(steep, fall * 0.6, fall * 1.7);
	vec2 mapuv = (xz + terrain_params.x) / (terrain_params.x * 2.0);
	vec4 fine = texture(macro_noise, xz / 47.0);
	float blend_far = smoothstep(detail_start, detail_end, dist);
	float wet = clamp(wetness, 0.0, 1.0);
	// Burnt, trodden.
	vec2 hit = hurt.y + hurt.z > 0.0 ? impact_at(xz) : vec2(0.0);
	// A crater: clods and stones as large as a car, some of them black, each lit on its own side.
	float torn = 0.0;
	vec4 clod = vec4(0.5);
	if (hurt.x > 0.0) {
		torn = smoothstep(0.20, 0.60, hurt.x + (fine.r - 0.5) * 0.4);
		clod = textureGrad(macro_noise, xz / 13.0, dpx.xz / 13.0, dpy.xz / 13.0);
	}
	float sooty = mix(1.0, 0.42 + 0.54 * smoothstep(0.30, 0.62, clod.g), torn);

	vec3 far = vec3(0.0);
	float open_water = 0.0;
	float shade = 1.0;
	if (blend_far > 0.0) {
		vec2 q = min(mapuv, vec2(0.99999)) * 2.0;
		vec2 part = floor(q);
		far = textureGrad(far_map, vec3(q - part, part.y * 2.0 + part.x), dpx.xz / terrain_params.x, dpy.xz / terrain_params.x).rgb * (0.88 + 0.24 * fine.g);
		vec4 r = texture(relief_map, mapuv + 0.5 / 2048.0);
		vec3 m = vec3(r.a * 2.0 - 1.0, 0.0, r.g * 2.0 - 1.0);
		m.y = sqrt(max(1.0 - dot(m.xz, m.xz), 0.05));
		// The pictures from above know nothing of what has happened to the ground since.
		n = normalize(mix(n, m, blend_far * (1.0 - torn)));
		far = mix(far, steep > 0.55 ? TORN_STONE : TORN_EARTH, torn);
		far = mix(far, vec3(0.018, 0.016, 0.015) + far * 0.10, smoothstep(0.05, 0.75, hit.r) * sooty);
		far *= mix(vec3(1.0), vec3(0.55, 0.50, 0.46), clamp(hit.g * 1.4, 0.0, 1.0));
		shade = mix(1.0, r.b, blend_far);
		// The map is coarse: a wall that rises from a pond is not water.
		open_water = smoothstep(0.35, 0.65, r.r) * smoothstep(0.45, 0.20, cliff) * blend_far;
	}
	// What is green in the picture from above is grass or leaves (see wet_ground).
	vec3 albedo = far * mix(1.0, mix(0.66, 0.88, smoothstep(-0.02, 0.01, far.g - far.r)), wet);
	float rough = mix(0.93, 0.78, wet);

	if (blend_far < 1.0) {
		vec4 aux = texture(aux_map, mapuv + 0.5 / 2048.0);
		// The four nearest map cells, looked up with a wobble so that no cell edge shows:
		// wide and lazy, with a little fray. Much fray looks like a saw.
		vec4 calm = textureLod(macro_noise, xz / 47.0, 3.0);
		vec2 cell = (xz + terrain_params.x) / terrain_params.w;
		vec2 g = cell + (calm.rb - 0.5) * 1.7 + (fine.rb - calm.rb) * 0.45;
		vec2 b = floor(g);
		vec2 f = g - b;
		ivec4 cells = ivec4(textureGather(ground_ids, (b + 1.0) / 4096.0) * 255.0 + 0.5);
		vec4 lw = vec4((1.0 - f.x) * f.y, f.x * f.y, f.x * (1.0 - f.y), (1.0 - f.x) * (1.0 - f.y));
		// The distance to tracks changes evenly, so the wobble can be taken back.
		vec4 far_off = vec4(cells >> ivec4(4));
		vec2 grow = vec2(mix(far_off.z - far_off.w, far_off.y - far_off.x, f.y), mix(far_off.x - far_off.w, far_off.y - far_off.z, f.x));
		// A footpath is a single cell wide: beyond its middle there is nothing deeper.
		float least = min(min(far_off.x, far_off.y), min(far_off.z, far_off.w));
		float soft = max(dot(far_off, lw) + dot(grow, cell - g), least) * 0.16 - 1.6;
		f = f * f * (3.0 - 2.0 * f);
		vec4 w = vec4((1.0 - f.x) * f.y, f.x * f.y, f.x * (1.0 - f.y), (1.0 - f.x) * (1.0 - f.y));
		vec4 id = vec4(cells & ivec4(15));
		// Share of each cell's layer, equal ones added up; then the two strongest.
		vec4 share = vec4(dot(w, step(abs(id - id.x), vec4(0.5))), dot(w, step(abs(id - id.y), vec4(0.5))), dot(w, step(abs(id - id.z), vec4(0.5))), dot(w, step(abs(id - id.w), vec4(0.5))));
		float top = max(max(share.x, share.y), max(share.z, share.w));
		float first = share.x == top ? id.x : share.y == top ? id.y : share.z == top ? id.z : id.w;
		vec4 rest = share * step(vec4(0.5), abs(id - first));
		float next = max(max(rest.x, rest.y), max(rest.z, rest.w));
		float second = rest.x == next ? id.x : rest.y == next ? id.y : rest.z == next ? id.z : id.w;
		int ia = int(first + 0.5);
		int ib = int(second + 0.5);
		float wb = next / max(next + top, 1e-3);
		vec2 offset = vec2(0.0);
		if (next < 0.02) {
			// One layer all around: a second look at it from elsewhere hides the tiling.
			ib = ia;
			offset = vec2(0.37, 0.61) * LAYER_TILE[ia];
			wb = is_row_crop(ia) ? 0.0 : smoothstep(0.40, 0.60, fine.a * 0.6 + slow.b * 0.4);
		}
		float paved = aux.a * 16.0 - 4.0;
		// Tracks and gravel lanes are worn into the ground: bare earth at the rim, stones in
		// the middle, and grass that keeps growing between the wheels.
		bool ground_is_stone = ia == 6;
		float track = smoothstep(0.50, -0.45, soft + (fine.r - 0.5) * 0.35 + (calm.g - 0.5) * 0.6);
		if (track > 0.02) {
			float stone = smoothstep(-1.30, -1.58, soft + (calm.b - 0.5) * 0.25) * smoothstep(0.92, 1.0, track);
			offset = vec2(0.0);
			ib = 4;
			wb = track;
			if (stone > 0.98) {
				ib = 6;
				wb = 1.0 - 0.75 * smoothstep(-1.15, -1.5, soft) * (0.4 + 0.6 * fine.g);
			} else if (stone > 0.02) {
				ia = 4;
				ib = 6;
				wb = stone;
			}
		}
		if (hurt.x > 0.02) {
			// Torn earth, with stone where the bowl is steep.
			ib = steep > 0.55 && clod.a > 0.58 ? 13 : 4;
			wb = hurt.x;
			offset = vec2(0.0);
		}
		// The beds of rock follow the hillside long before other ground turns into a wall.
		bool wall = cliff > (ia == 9 || ia == 10 ? 0.50 : 0.80) + 0.35 * (fine.g - 0.5);
		vec3 along;
		vec3 down;
		lay(wall, facet, n, along, down);
		vec2 uv = on(world_pos, along, down);
		vec2 dx = on(dpx, along, down);
		vec2 dy = on(dpy, along, down);
		float cs = 1.0;
		float sn = 0.0;
		if (!wall && is_row_crop(ia)) {
			cs = cos(aux.b * 3.14159265);
			sn = sin(aux.b * 3.14159265);
		}
		vec4 a = ground_colour(ia, turn(uv, cs, sn), turn(dx, cs, sn), turn(dy, cs, sn));
		vec4 c = ground_colour(ib, uv + offset, dx, dy);
		// The higher one wins where both are about equal: tufts reach over the earth, stones
		// stick out of it.
		float even = 4.0 * wb * (1.0 - wb);
		float ha = 1.0 - wb + even * a.a * LAYER_RISE[ia] * 0.9;
		float hc = wb + even * c.a * LAYER_RISE[ib] * 0.9;
		float peak = max(ha, hc) - 0.16;
		float ka = max(ha - peak, 0.0);
		float kc = max(hc - peak, 0.0);
		kc /= ka + kc;
		// Lorries grind the stones of a yard to dust: no brown earth there.
		if (ground_is_stone) {
			a.rgb = mix(a.rgb, vec3(1.16, 1.02, 0.86) * dot(a.rgb, vec3(0.42, 0.42, 0.16)), 0.72 * float(ia == 4));
			c.rgb = mix(c.rgb, vec3(1.16, 1.02, 0.86) * dot(c.rgb, vec3(0.42, 0.42, 0.16)), 0.72 * float(ib == 4));
		}
		vec4 mixed = mix(a, c, kc);
		bool lead = kc < 0.5;
		vec4 r = lead ? ground_relief(ia, turn(uv, cs, sn), turn(dx, cs, sn), turn(dy, cs, sn)) : ground_relief(ib, uv + offset, dx, dy);
		vec2 bump = (lead ? turn(r.yz, cs, -sn) : r.yz) * (0.55 + 0.45 * abs(kc * 2.0 - 1.0));
		int main_id = lead ? ia : ib;
		float grassy = (main_id <= 1 || main_id == 15) ? 1.0 : 0.25;
		vec3 near = mixed.rgb * mix(vec3(1.0), mix(vec3(0.86, 0.98, 0.80), vec3(1.22, 1.08, 0.80), aux.g), grassy);
		near *= (0.84 + 0.32 * slow.r) * (0.92 + 0.16 * fine.r);
		// Dust and grit beside paving.
		near = mix(near, near * vec3(0.80, 0.76, 0.72), smoothstep(0.9, 0.0, paved) * step(-0.5, paved) * 0.6);
		float trodden = 0.0;
		if (hurt.y + hurt.z > 0.0) {
			near = mix(near, vec3(0.018, 0.016, 0.015) + near * 0.10, smoothstep(0.05, 0.75, hit.r + (mixed.a - 0.5) * 0.35 * hit.r) * sooty);
			near = mix(near, near * vec3(0.55, 0.50, 0.46), clamp(hit.g * 1.4, 0.0, 1.0));
			trodden = hit.g;
		}
		float low = (1.0 - mixed.a) * 0.30 + (1.0 - fine.g) * 0.42 + (1.0 - slow.a) * 0.30;
		low *= smoothstep(0.16, 0.03, cliff) * smoothstep(0.65, 0.25, aux.r * 0.8 + 0.2 * float(main_id == 2));
		// Rain sinks into a lawn or a bed of leaves: water stands only in the deepest hollows, or it
		// would mirror the pale horizon like ice.
		bool litter = main_id == 2 || main_id == 3;
		low *= litter ? 0.62 : mix(1.0, 0.68, step(0.5, grassy));
		float near_rough = r.x;
		// In yards and wheel ruts the last rain still stands in pools with a damp rim.
		if (main_id == 6 || track > 0.5) {
			float pool = low + 0.04 * track;
			near *= 1.0 - 0.42 * smoothstep(0.62, 0.72, pool);
			pool = smoothstep(0.728, 0.75, pool);
			near_rough = mix(near_rough, 0.07, pool);
			bump *= 1.0 - 0.94 * pool;
		}
		low *= 1.0 - torn;
		wet_ground(near, near_rough, bump, 0.75, low + 0.25 * track + 0.10 * trodden, litter ? 0.5 : max(grassy, 0.85 * torn));
		albedo = mix(near, albedo, blend_far);
		rough = mix(near_rough, rough, blend_far);
		// The hollows between blades are dark in the colours already.
		shade *= mix(min(0.42 + 0.70 * r.w, 1.0), 1.0, blend_far);
		bump *= 1.0 - blend_far;
		vec3 tilt = along * bump.x + down * bump.y;
		n = normalize(n + tilt - n * dot(tilt, n));
	}
	if (torn > 0.0) {
		albedo *= mix(1.0, 0.30 + 0.95 * clod.a + 0.45 * fine.g, torn);
		n = normalize(n + vec3(clod.r - 0.5, 0.0, clod.b - 0.5) * 1.3 * torn);
		rough = mix(rough, 0.94, torn * 0.7);
	}
	// Bare rock from afar: the slabs underfoot, four times as large.
	float crag = smoothstep(0.55, 0.95, cliff) * blend_far * (1.0 - smoothstep(0.02, 0.4, hurt.x));
	if (crag > 0.01) {
		// What looks level to the smooth normal but hangs steep is lit as it hangs.
		n = normalize(mix(n, normalize(facet), crag * smoothstep(0.15, 0.60, cliff - steep)));
		vec3 along;
		vec3 down;
		lay(cliff > 0.50 + 0.35 * (fine.g - 0.5), facet, n, along, down);
		vec2 uv = on(world_pos, along, down);
		vec2 dx = on(dpx, along, down);
		vec2 dy = on(dpy, along, down);
		vec4 slab = ground_colour(9, uv * 0.25, dx * 0.25, dy * 0.25);
		vec4 face = ground_relief(9, uv * 0.25, dx * 0.25, dy * 0.25);
		vec4 grain = texture(macro_noise, uv / 61.0);
		// The map is painted from above and would smear down a wall, so walls have their own colour.
		albedo = mix(albedo, mix(vec3(0.150, 0.142, 0.130), vec3(0.235, 0.212, 0.180), grain.r), smoothstep(0.62, 1.0, cliff) * blend_far);
		// Against the mean of the layer, with dark joints.
		vec3 vein = slab.rgb / vec3(0.232, 0.212, 0.179) * (0.55 + 0.9 * slab.a) * (0.70 + 0.60 * grain.g);
		albedo *= mix(vec3(1.0), vein, crag);
		shade *= mix(1.0, face.w, crag * 0.7);
		vec3 tilt = (along * face.y + down * face.z) * (1.6 * crag);
		n = normalize(n + tilt - n * dot(tilt, n));
	}
	if (open_water > 0.0) {
		albedo = mix(albedo, vec3(0.030, 0.036, 0.026), open_water);
		rough = mix(rough, 0.16, open_water);
		n = normalize(mix(n, vec3(0.0, 1.0, 0.0), open_water));
	}
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	ALBEDO = albedo;
	ROUGHNESS = rough;
	// Grass and litter scatter light; only bare or wet ground has a sheen.
	SPECULAR = mix(0.12, 0.45, max(smoothstep(0.75, 0.35, rough), crag));
	AO = shade;
	AO_LIGHT_AFFECT = 0.30;
}
