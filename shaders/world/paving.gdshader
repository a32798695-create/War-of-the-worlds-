// Roads, pavements, kerbs and paved plots. Flat parts follow the height field exactly;
// bridge decks carry their own heights (follow = 0).
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx, skip_vertex_transform;

#include "world_common.gdshaderinc"
#include "ground_layers.gdshaderinc"
#include "structure_layers.gdshaderinc"

uniform float follow = 1.0;

varying vec3 world_pos;
varying flat float kind;
varying vec2 extra;
varying vec3 face;

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	kind = floor(UV2.x + 0.5);
	extra = vec2(UV2.y, COLOR.r);
	face = NORMAL;
	float d = distance(w.xz, focus_position.xz);
	if (follow > 0.5) {
		w.y = terrain_exact(w.xz) + (scar_count > 0 ? scar_height(w.xz) : 0.0) + VERTEX.y;
		if (kind >= 20.0) {
			w.y += 0.018;
		}
		if (d < IMPACT_SPAN * 0.5) {
			w.y -= impact_at(w.xz).g * PRESS_DEPTH;
		}
		// Coarser ground far away needs a little more clearance.
		w.y += max(d - 70.0, 0.0) * 0.0007;
	}
	world_pos = w;
	VERTEX = (VIEW_MATRIX * vec4(w, 1.0)).xyz;
	NORMAL = (VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz;
}

float line(float at, float centre, float half_width, float aa) {
	return 1.0 - smoothstep(half_width - aa * 0.5, half_width + aa * 0.5 + 1e-4, abs(at - centre));
}

float dash(float s, float period, float mark, float aa) {
	float f = abs(mod(s, period) - period * 0.5);
	return 1.0 - smoothstep(mark * 0.5 - aa * 0.5, mark * 0.5 + aa * 0.5 + 1e-4, f);
}

void fragment() {
	vec2 xz = world_pos.xz;
	if (in_hole(xz)) {
		discard;
	}
	vec4 big = texture(macro_noise, xz / 37.0);
	vec4 mid = texture(macro_noise, xz / 9.0);
	vec4 small = texture(macro_noise, xz / 2.3);
	if (scar_count > 0 && scar_mask(xz) > 0.30 + 0.35 * mid.r) {
		discard;
	}
	vec2 uv = UV;
	vec2 dux = dFdx(UV);
	vec2 duy = dFdy(UV);
	vec2 dwx = dFdx(xz);
	vec2 dwy = dFdy(xz);
	float aa = max(length(dux), length(duy));
	float dist = length(VERTEX);
	int k = int(kind + 0.5);
	float u = uv.x;
	float s = uv.y;
	float fade = extra.y;
	float worn = 0.55 + 0.45 * mid.g;
	vec3 paint = vec3(0.0);
	float painted = 0.0;
	float low = 0.0;
	Skin q;
	if (k <= 6) {
		float half_width = extra.x;
		float rim = half_width - abs(u);
		if (k == 2 || k == 5) {
			// No kerb: the edge crumbles into the verge.
			if (fade > 0.5 && rim < (small.r * 0.6 + mid.b * 0.6 - 0.25) * (k == 5 ? 0.42 : 0.26)) {
				discard;
			}
		}
		if (k == 6) {
			q = skin_grad(S_CONCRETE, xz, dwx, dwy);
			vec2 bay = abs(fract(vec2(u, s) / 4.5) - 0.5) * 4.5;
			float joint = smoothstep(2.225 + aa * 0.5, 2.235, max(bay.x, bay.y)) * smoothstep(0.08, 0.02, aa);
			q.albedo *= (0.78 + 0.30 * big.g) * (1.0 - 0.55 * joint);
		} else {
			q = skin_grad(S_ASPHALT, xz, dwx, dwy);
			// Old repairs: whole rectangles relaid in a different mix.
			vec2 bed = floor(vec2(u / max(half_width, 1.0) * 1.0, s / 7.3));
			float relaid = step(0.80, hash12(bed + floor(xz.yx / 90.0)));
			q.albedo *= mix(1.0, 0.72, relaid) * (0.86 + 0.34 * big.r);
			float lane = k == 0 ? 3.65 : half_width;
			float across = k == 0 ? abs(mod(u + 5.05, 3.65) - 1.825) : abs(abs(u) - half_width * 0.5);
			// Polished wheel lines and a darker strip between them.
			float wheel = exp(-pow((across - 0.78) / 0.30, 2.0));
			float oil = exp(-pow(across / 0.34, 2.0));
			q.albedo *= 1.0 + 0.16 * wheel - 0.20 * oil * mid.r;
			q.roughness -= 0.10 * wheel;
			if (k == 5) {
				float strip = smoothstep(0.42, 0.10, abs(u)) * smoothstep(0.30, 0.62, mid.r) * fade;
				Ground g = ground_layer(0, xz, dwx, dwy, 0.0, 0.3, false);
				q.albedo = mix(q.albedo * 1.12, g.albedo, strip * 0.85);
				q.slope = mix(q.slope, g.slope, strip);
			}
			float wear = smoothstep(0.24, 0.62, small.g * 0.55 + mid.a * 0.35 + 0.18);
			if (k == 0) {
				painted = max(line(u, -5.05, 0.10, aa), line(u, 2.25, 0.10, aa));
				painted = max(painted, line(u, -1.40, 0.075, aa) * dash(s, 9.0, 2.0, aa));
			} else if (k == 1) {
				painted = line(u, 0.0, 0.055, aa) * dash(s, 6.0, 4.0, aa) * fade;
				painted = max(painted, line(abs(u), half_width - 0.22, 0.05, aa) * fade * 0.9);
			} else if (k == 2) {
				painted = line(u, 0.0, 0.05, aa) * dash(s, 9.0, 2.0, aa) * fade * 0.8;
				wear *= 0.85;
			} else if (k == 3) {
				painted = line(u, 0.0, 0.05, aa) * dash(s, 6.0, 2.0, aa) * fade;
				float kerbside = max(line(abs(u), half_width - 0.20, 0.04, aa), line(abs(u), half_width - 0.36, 0.04, aa)) * fade;
				paint = mix(vec3(0.62), vec3(0.62, 0.42, 0.06), step(painted, kerbside));
				painted = max(painted, kerbside);
			}
			if (k != 3) {
				paint = vec3(0.60, 0.60, 0.57);
			}
			painted *= wear * smoothstep(0.35, 0.05, aa);
			// Leaves and grit gather at the edges.
			float gutter = smoothstep(0.85, 0.05, rim + (small.b - 0.5) * 0.5) * fade;
			Skin l = skin_grad(S_LEAVES, xz, dwx, dwy);
			float litter = gutter * smoothstep(0.46, 0.60, mid.r * 0.6 + small.r * 0.4) * step(0.35, l.height + 0.25 * gutter) * smoothstep(90.0, 30.0, dist);
			q.albedo = mix(q.albedo * (1.0 - 0.25 * gutter), l.albedo, litter);
			q.slope = mix(q.slope, l.slope, litter);
			q.height = mix(q.height, 1.0, litter);
			painted *= 1.0 - litter;
			low = 0.36 + 0.30 * wheel + 0.38 * smoothstep(1.0, 0.1, rim) + 0.35 * (big.a - 0.5);
		}
	} else if (k == 16) {
		bool stone = extra.y > 0.5 && fade > 0.5;
		if (u < 0.15) {
			q = skin_grad(S_ASHLAR, vec2(u, s) + vec2(1.1, 0.0), dux, duy);
			float joint = smoothstep(0.445 + aa * 0.5, 0.452, abs(mod(s, 0.92) - 0.46)) * smoothstep(0.05, 0.01, aa);
			q.albedo *= 0.92 * (1.0 - 0.5 * joint);
			q.slope *= 0.4;
		} else {
			q = skin_grad(COLOR.g > 0.5 ? S_FLAGS : S_SLABS, vec2(u, s), dux, duy);
			q.albedo *= 0.80 + 0.34 * big.g;
			// Moss in the joints, spots of old gum.
			float moss = (1.0 - q.height) * smoothstep(0.45, 0.7, mid.b);
			q.albedo = mix(q.albedo, vec3(0.055, 0.07, 0.025), moss * 0.6);
			float gum = step(0.985, hash12(floor(xz * 9.0))) * smoothstep(0.045, 0.030, length(fract(xz * 9.0) - 0.5) / 9.0);
			q.albedo *= 1.0 - 0.25 * gum;
		}
		low = 0.30 + 0.45 * (big.a - 0.4) + (1.0 - q.height) * 0.12;
	} else if (k == 17) {
		q = skin_grad(S_ASHLAR, uv, dux, duy);
		float joint = smoothstep(0.445, 0.452, abs(mod(u, 0.92) - 0.46)) * smoothstep(0.05, 0.01, aa);
		q.albedo *= 0.74 * (1.0 - 0.5 * joint) * smoothstep(-0.14, 0.07, s);
		q.slope *= 0.4;
	} else {
		int p = k - 20;
		float edge = extra.x;
		float ragged = (small.r + small.b - 1.0) * 0.16;
		if ((p == 2 || p == 5 || p == 6) && edge < 0.10 + ragged) {
			discard;
		}
		if (p == 0) {
			q = skin_grad(S_SLABS, uv + COLOR.g * 3.0, dux, duy);
			q.albedo *= 0.75 + 0.35 * big.g;
		} else if (p == 1) {
			q = skin_grad(S_FLAGS, uv + COLOR.g * 2.4, dux, duy);
			q.albedo *= 0.78 + 0.32 * big.g;
		} else if (p == 3) {
			q = skin_grad(S_ASPHALT, xz, dwx, dwy);
			q.albedo *= 0.95 + 0.30 * big.g;
		} else if (p == 4) {
			q = skin_grad(S_CONCRETE, xz, dwx, dwy);
			vec2 bay = abs(fract(uv / 4.0 + COLOR.g) - 0.5) * 4.0;
			float joint = smoothstep(1.975, 1.985, max(bay.x, bay.y)) * smoothstep(0.08, 0.02, aa);
			q.albedo *= (0.76 + 0.32 * big.g) * (1.0 - 0.5 * joint);
		} else {
			int id = p == 2 ? 6 : (p == 5 ? 4 : 5);
			Ground g = ground_layer(id, xz, dwx, dwy, 0.0, big.b, dist < 40.0);
			q.albedo = g.albedo * (p == 2 ? 1.05 : 0.85) * (0.85 + 0.3 * big.g);
			q.height = g.height;
			q.slope = g.slope;
			q.roughness = g.roughness;
			q.ao = g.ao;
			dux = dwx;
			duy = dwy;
		}
		low = 0.35 + 0.45 * (big.a - 0.4) + (1.0 - q.height) * 0.15;
	}
	vec3 albedo = mix(q.albedo, paint * (0.8 + 0.3 * small.a), painted * (0.65 + 0.35 * smoothstep(0.2, 0.6, q.height)));
	float rough = mix(q.roughness, 0.62, painted);
	vec2 hit = impact_at(xz);
	albedo = mix(albedo, vec3(0.018) + albedo * 0.12, smoothstep(0.05, 0.75, hit.r));
	float w = clamp(wetness, 0.0, 1.0);
	float film = smoothstep(1.00 - 0.50 * w, 1.08 - 0.50 * w, low) * step(0.01, w) * step(0.5, face.y);
	albedo *= mix(1.0, 0.55, w * 0.85) * mix(1.0, 0.8, film);
	rough = mix(mix(rough, rough * 0.42, w), 0.04, film);
	vec2 slope = q.slope * (1.0 - film) * smoothstep(0.02, 0.006, aa);
	vec3 n;
	if (face.y > 0.5) {
		vec2 g = vec2(0.0);
		if (follow > 0.5) {
			float e = 2.0;
			g = vec2(terrain_smooth(xz + vec2(e, 0.0)) - terrain_smooth(xz - vec2(e, 0.0)), terrain_smooth(xz + vec2(0.0, e)) - terrain_smooth(xz - vec2(0.0, e))) / (2.0 * e);
		}
		n = normalize((VIEW_MATRIX * vec4(normalize(vec3(-g.x, 1.0, -g.y)), 0.0)).xyz);
	} else {
		n = normalize(NORMAL);
	}
	bool planar = k <= 6 || k == 23 || k == 24;
	NORMAL = tilt_normal(n, dFdx(VERTEX), dFdy(VERTEX), planar ? dwx : dux, planar ? dwy : duy, slope);
	ALBEDO = albedo;
	ROUGHNESS = rough;
	SPECULAR = 0.4;
	AO = mix(1.0, q.ao, 0.8);
	AO_LIGHT_AFFECT = 0.2;
}
