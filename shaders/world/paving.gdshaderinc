// Roads, pavements, kerbs and paved plots. Flat parts lie on terrain_shown(); bridge decks
// carry their own heights (follow = 0). UV: metres across and along; UV2: kind, half width or
// distance to the edge; COLOR: r share of the markings, g random number.
//
// At most seven reads: two noises, one material, and one more colour for what lies on it.
#include "world_common.gdshaderinc"
#include "ground_layers.gdshaderinc"
#include "structure_layers.gdshaderinc"

uniform float follow = 1.0;
uniform float road_end = 92.0;

varying vec3 world_pos;
varying flat int kind;
varying vec2 extra;
varying flat vec3 face;
varying vec4 big;
varying float hurt;

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	kind = int(UV2.x + 0.5);
	extra = vec2(UV2.y, COLOR.r);
	face = NORMAL;
	big = textureLod(macro_noise, w.xz / 37.0, 0.0);
	vec3 n = NORMAL;
	hurt = 0.0;
	if (follow > 0.5) {
		float d = distance(w.xz, focus_position.xz);
		w.y = terrain_shown(w.xz) + VERTEX.y + (kind >= 20 ? 0.018 : 0.0);
		if (NORMAL.y > 0.5) {
			ivec2 i = ivec2((w.xz + terrain_params.x) / terrain_params.w + 0.5);
			n = normalize(vec3(height_texel(i - ivec2(1, 0)) - height_texel(i + ivec2(1, 0)), 4.0 * terrain_params.w * 0.5, height_texel(i - ivec2(0, 1)) - height_texel(i + ivec2(0, 1))));
		}
		// Without a kerb the edge sinks a little into the verge. No more than that: the triangles
		// are as large as those of the ground, and the edge would turn into a row of teeth.
		float rim = 1.0;
		if (kind == 2 || kind == 5) {
			rim = COLOR.g;
		} else if (kind == 22 || kind >= 25) {
			rim = extra.x;
		}
		w.y -= smoothstep(0.30, 0.0, rim) * 0.012;
		// The painted roads of the far map take over.
		w.y -= smoothstep(road_end - 12.0, road_end, d) * 0.35;
		if (scar_count > 0) {
			float m = scar_mask(w.xz);
			w.y += scar_height(w.xz) - 1.5 * smoothstep(0.25, 0.55, m);
		}
		if (impact_used && d < IMPACT_SPAN * 0.5) {
			vec2 hit = impact_at(w.xz);
			w.y -= hit.g * PRESS_DEPTH;
			hurt = hit.r + hit.g;
		}
	}
	world_pos = w;
	VERTEX = (VIEW_MATRIX * vec4(w, 1.0)).xyz;
	NORMAL = (VIEW_MATRIX * vec4(n, 0.0)).xyz;
}

float line(float at, float centre, float half_width, float aa) {
	return 1.0 - smoothstep(half_width - aa * 0.5, half_width + aa * 0.5 + 1e-4, abs(at - centre));
}

float dash(float s, float period, float mark, float aa) {
	float f = abs(mod(s, period) - period * 0.5);
	return 1.0 - smoothstep(mark * 0.5 - aa * 0.5, mark * 0.5 + aa * 0.5 + 1e-4, f);
}

// Share of a pixel, `w` metres wide, that a line of this half width covers.
float share(float d, float half_width, float w) {
	return (clamp(d + w * 0.5, -half_width, half_width) - clamp(d - w * 0.5, -half_width, half_width)) / max(w, 1e-4);
}

// The chalk lines of a football pitch of 96 by 60 metres, p metres from its middle.
float chalk(vec2 p, vec2 w) {
	const float H = 0.06;
	vec2 q = abs(p);
	vec2 goal = vec2(48.0 - q.x, q.y);
	float inside = step(q.x, 48.0 + H) * step(q.y, 30.0 + H);
	float wr = max(w.x, w.y);
	float l = max(share(goal.x, H, w.x), share(q.y - 30.0, H, w.y));
	l = max(l, max(share(p.x, H, w.x), share(length(p) - 9.15, H, wr)));
	l = max(l, max(share(goal.x - 16.5, H, w.x) * step(goal.y, 20.15), share(goal.y - 20.15, H, w.y) * step(goal.x, 16.5)));
	l = max(l, max(share(goal.x - 5.5, H, w.x) * step(goal.y, 9.16), share(goal.y - 9.16, H, w.y) * step(goal.x, 5.5)));
	float spot = length(goal - vec2(11.0, 0.0));
	l = max(l, max(share(spot - 9.15, H, wr) * step(16.5, goal.x), 1.0 - smoothstep(0.10, 0.12 + wr, spot)));
	l = max(l, share(length(vec2(48.0, 30.0) - q) - 1.0, H, wr));
	return l * inside;
}

void fragment() {
	vec2 xz = world_pos.xz;
#ifdef HOLES
	if (follow > 0.5 && in_hole(xz)) {
		discard;
	}
#endif
	vec4 mid = texture(macro_noise, xz / 9.0);
	vec4 small = texture(macro_noise, xz / 2.3);
	vec2 uv = UV;
	vec2 dux = dFdx(UV);
	vec2 duy = dFdy(UV);
	vec2 dwx = dFdx(xz);
	vec2 dwy = dFdy(xz);
	float aa = max(length(dux), length(duy));
	float dist = length(VERTEX);
	int k = kind;
	float u = uv.x;
	float s = uv.y;
	float worn = extra.y;
	float fade = min(worn * 8.0, 1.0);
	vec3 paint = vec3(0.60, 0.60, 0.57);
	float painted = 0.0;
	float low = 0.0;

	// Which material, and how it lies.
	bool road = k <= 6;
	bool earth = k == 22 || k >= 25;
	int layer = S_ASPHALT;
	vec2 at = xz;
	vec2 dx = dwx;
	vec2 dy = dwy;
	if (k == 6 || k == 24) {
		layer = S_CONCRETE;
	} else if (k == 17 || (k == 16 && u < 0.15)) {
		layer = S_ASHLAR;
		at = uv + (k == 16 ? vec2(1.1, 0.0) : vec2(0.0));
		dx = dux;
		dy = duy;
	} else if (k == 16 || k == 20 || k == 21) {
		layer = k == 21 || (k == 16 && COLOR.g > 0.5) ? S_FLAGS : S_SLABS;
		at = uv + (k == 16 ? 0.0 : COLOR.g * 2.7);
		dx = dux;
		dy = duy;
	}
	Skin q;
	if (earth) {
		int id = k == 30 ? 0 : (k == 22 ? 6 : (k == 25 ? 4 : 5));
		Ground g = ground_layer(id, xz, dwx, dwy);
		q.albedo = g.albedo * (k == 22 ? 1.05 : 0.85) * (0.85 + 0.3 * big.g);
		if (k == 30) {
			// The colour of the lawns around it, mown up and down in lanes of six metres.
			vec2 w = abs(dux) + abs(duy);
			float lane = smoothstep(-0.02 - w.x / 6.0, 0.02 + w.x / 6.0, abs(fract(u / 12.0) - 0.5) - 0.25);
			q.albedo = g.albedo * vec3(0.93, 1.0, 0.78) * (0.84 + 0.32 * big.r) * (0.92 + 0.16 * mid.r) * mix(0.88, 1.10, lane);
			paint = vec3(0.78, 0.79, 0.74);
			painted = chalk(uv, w) * (0.70 + 0.30 * smoothstep(0.25, 0.55, small.g));
		}
		q.height = g.height;
		q.slope = g.slope;
		q.roughness = g.roughness;
		q.ao = g.ao;
	} else {
		q = skin_grad(layer, at, dx, dy);
	}

	if (road && k != 6) {
		float half_width = extra.x;
		// The real edge of the tarmac on the ground; in a junction no road ends at its own.
		float rim = follow > 0.5 ? COLOR.g : half_width - abs(u);
		q.albedo *= 0.86 + 0.34 * big.r;
		// Old repairs: rectangles cut out of one lane and relaid in a darker mix, their joints
		// sealed with bitumen. Where roads meet every pattern along the road fades out, or the
		// line where one gives way to the other would show.
		vec2 bed = vec2(u / max(half_width, 1.0), s / 7.3);
		vec2 inner = min(fract(bed), 1.0 - fract(bed)) * vec2(half_width, 7.3) - vec2(0.32, 0.45);
		float seam = min(inner.x, inner.y);
		// The width comes interpolated: a hair's breadth between two pixels would draw another lot.
		float relaid = step(0.80, hash12(floor(bed) + vec2(round(half_width * 20.0) * 0.65, float(k) * 7.0))) * smoothstep(0.1, 0.9, worn);
		q.albedo *= 1.0 - relaid * (0.24 * smoothstep(-aa, aa, seam) + 0.30 * smoothstep(0.035 + aa, 0.012, abs(seam)) * smoothstep(0.10, 0.03, aa));
		float across = k == 0 ? abs(mod(u + 5.05, 3.65) - 1.825) : abs(abs(u) - half_width * 0.5);
		// Polished wheel lines and a darker strip between them.
		float wheel = exp(-pow((across - 0.78) / 0.30, 2.0)) * worn;
		q.albedo *= 1.0 + 0.16 * wheel - 0.20 * exp(-pow(across / 0.34, 2.0)) * mid.r * worn;
		q.roughness -= 0.10 * wheel;
		float wear = smoothstep(0.24, 0.62, small.g * 0.55 + mid.a * 0.35 + 0.18);
		// Lines along the edge break off where another road opens.
		float beside = fade * (follow > 0.5 ? smoothstep(0.85, 0.55, rim) : 1.0);
		if (k == 0) {
			painted = max(line(u, -5.05, 0.10, aa), line(u, 2.25, 0.10, aa));
			painted = max(painted, line(u, -1.40, 0.075, aa) * dash(s, 9.0, 2.0, aa));
		} else if (k == 1) {
			painted = line(u, 0.0, 0.055, aa) * dash(s, 6.0, 4.0, aa) * fade;
			painted = max(painted, line(abs(u), half_width - 0.22, 0.05, aa) * beside * 0.9);
		} else if (k == 2) {
			painted = line(u, 0.0, 0.05, aa) * dash(s, 9.0, 2.0, aa) * fade * 0.8;
			wear *= 0.85;
		} else if (k == 3) {
			painted = line(u, 0.0, 0.05, aa) * dash(s, 6.0, 2.0, aa) * fade;
			float kerbside = max(line(abs(u), half_width - 0.20, 0.04, aa), line(abs(u), half_width - 0.36, 0.04, aa)) * beside;
			paint = mix(vec3(0.62), vec3(0.62, 0.42, 0.06), step(painted, kerbside));
			painted = max(painted, kerbside);
		}
		painted *= wear * smoothstep(0.35, 0.05, aa);
		// Leaves and grit gather at the edges, grass in the middle of a lane.
		float gutter = smoothstep(0.85, 0.05, rim + (small.b - 0.5) * 0.5);
		float strip = k == 5 ? smoothstep(0.42, 0.10, abs(u)) * smoothstep(0.30, 0.62, mid.r) * fade : 0.0;
		q.albedo *= 1.0 - 0.25 * gutter;
		if (strip > 0.05) {
			q.albedo = mix(q.albedo, ground_colour(0, xz, dwx, dwy).rgb, strip * 0.85);
		} else if (gutter > 0.05 && dist < 70.0) {
			float m = 1.0 / S_TILE[S_LEAVES];
			vec4 l = textureGrad(structure_albedo, vec3(xz * m, float(S_LEAVES)), dwx * m, dwy * m);
			float litter = gutter * smoothstep(0.46, 0.60, mid.r * 0.6 + small.r * 0.4) * step(0.35, l.a + 0.25 * gutter) * smoothstep(70.0, 30.0, dist);
			q.albedo = mix(q.albedo, l.rgb, litter);
			q.height = mix(q.height, 1.0, litter);
			painted *= 1.0 - litter;
		}
		if ((k == 2 || k == 5) && follow > 0.5) {
			// Earth of the verge lies over the broken edge, here more and there less.
			float soil = smoothstep(0.0, 0.10, 0.42 * mid.g + 0.30 * small.b - 0.20 - rim);
			q.albedo = mix(q.albedo, vec3(0.088, 0.066, 0.040) * (0.65 + 0.7 * small.r), soil);
			painted *= 1.0 - soil;
		}
		low = 0.36 + 0.30 * wheel + 0.38 * smoothstep(1.0, 0.1, rim) + 0.35 * (big.a - 0.5);
	} else if (layer == S_CONCRETE) {
		vec2 bay = abs(fract(uv / 4.5 + COLOR.g) - 0.5) * 4.5;
		float joint = smoothstep(2.225 - aa * 0.5, 2.235, max(bay.x, bay.y)) * smoothstep(0.08, 0.02, aa);
		q.albedo *= (0.77 + 0.31 * big.g) * (1.0 - 0.5 * joint);
		low = 0.35 + 0.45 * (big.a - 0.4);
	} else if (layer == S_ASHLAR) {
		// Kerb stones.
		float joint = smoothstep(0.445 - aa * 0.5, 0.452, abs(mod(k == 16 ? s : u, 0.92) - 0.46)) * smoothstep(0.05, 0.01, aa);
		q.albedo *= (1.0 - 0.5 * joint) * (k == 16 ? 0.92 : 0.74 * smoothstep(-0.14, 0.07, s));
		q.slope *= 0.4;
		low = 0.25;
	} else if (!earth) {
		q.albedo *= 0.78 + 0.34 * big.g;
		// Moss in the joints, spots of old gum.
		float moss = (1.0 - q.height) * smoothstep(0.45, 0.7, mid.b);
		q.albedo = mix(q.albedo, vec3(0.055, 0.07, 0.025), moss * 0.6);
		float gum = step(0.985, hash12(floor(xz * 9.0))) * smoothstep(0.045, 0.030, length(fract(xz * 9.0) - 0.5) / 9.0);
		q.albedo *= 1.0 - 0.25 * gum;
		low = 0.32 + 0.45 * (big.a - 0.4) + (1.0 - q.height) * 0.12;
	} else {
		// Rain sinks into a lawn.
		low = (0.35 + 0.45 * (big.a - 0.4) + (1.0 - q.height) * 0.15) * (k == 30 ? 0.68 : 1.0);
	}

	vec3 albedo = mix(q.albedo, paint * (0.8 + 0.3 * small.a), painted * (0.65 + 0.35 * smoothstep(0.2, 0.6, q.height)));
	float rough = mix(q.roughness, 0.62, painted);
	if (hurt > 0.0) {
		albedo = mix(albedo, vec3(0.018) + albedo * 0.12, smoothstep(0.05, 0.75, impact_at(xz).r));
	}
	float w = clamp(wetness, 0.0, 1.0);
	float film = smoothstep(1.00 - 0.50 * w, 1.08 - 0.50 * w, low) * step(0.01, w) * step(0.5, face.y);
	albedo *= mix(1.0, 0.55, w * 0.85) * mix(1.0, 0.8, film);
	rough = mix(mix(rough, rough * 0.42, w), 0.04, film);
	vec2 slope = q.slope * (1.0 - film) * smoothstep(0.02, 0.006, aa);
	NORMAL = tilt_normal(normalize(NORMAL), dFdx(VERTEX), dFdy(VERTEX), dx, dy, slope);
	ALBEDO = albedo;
	ROUGHNESS = rough;
	SPECULAR = 0.4;
	AO = mix(1.0, q.ao, 0.8);
	AO_LIGHT_AFFECT = 0.2;
}
