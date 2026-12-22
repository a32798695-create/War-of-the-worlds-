// Terrain: a quadtree of 32 x 32 patches that read the height field and morph between
// levels, so there are no cracks and nothing pops. Far away, woods become a raised canopy.
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx, skip_vertex_transform;

#include "world_common.gdshaderinc"
#include "ground_layers.gdshaderinc"

// r: two layer ids, g: share of the second, b: distance to tracks, a: distance to paving.
uniform sampler2D control_map : filter_nearest, repeat_disable;
// r: grass height, g: dryness, b: crop row direction, a: tree canopy height.
uniform sampler2D aux_map : filter_linear, repeat_disable;
uniform sampler2D far_map : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
// Distance at which the finest patches have fully morphed to the next level.
uniform float lod_base = 380.0;
uniform float detail_start = 130.0;
uniform float detail_end = 420.0;
uniform float canopy_start = 950.0;
uniform float canopy_end = 1350.0;

const float SEGMENTS = 32.0;

varying vec3 world_pos;
varying float canopy_raise;

float canopy_height(vec2 xz) {
	return textureLod(aux_map, (xz + terrain_params.x) / (terrain_params.x * 2.0) + 0.5 / 2048.0, 0.0).a * 28.0;
}

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float cell = MODEL_MATRIX[0].x / SEGMENTS;
	float reach = lod_base * cell / terrain_params.w;
	float d = distance(w.xz, focus_position.xz);
	float m = clamp((d - reach * 0.76) / (reach * 0.22), 0.0, 1.0);
	vec2 odd = fract(VERTEX.xz * SEGMENTS * 0.5) * 2.0;
	w.xz -= odd * m * cell;
	w.xz = clamp(w.xz, vec2(-terrain_params.x), vec2(terrain_params.x - terrain_params.w));
	w.y = ground_height(w.xz);
	// Coarse patches sink a little under paving so it never pokes through a road.
	vec4 c = texelFetch(control_map, ivec2((w.xz + terrain_params.x) / terrain_params.w + 0.5), 0);
	float paved = c.a * 16.0 - 4.0;
	w.y -= clamp(-paved, 0.0, 1.0) * (0.03 + 0.0016 * max(d - 60.0, 0.0));
	if (d < IMPACT_SPAN * 0.5) {
		w.y -= impact_at(w.xz).g * PRESS_DEPTH;
	}
	canopy_raise = smoothstep(canopy_start, canopy_end, d);
	if (canopy_raise > 0.0) {
		float h = canopy_height(w.xz);
		float lump = textureLod(macro_noise, w.xz / 61.0, 0.0).r - 0.5;
		w.y += canopy_raise * h * (0.86 + 0.75 * lump);
	}
	world_pos = w;
	VERTEX = (VIEW_MATRIX * vec4(w, 1.0)).xyz;
	NORMAL = (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz;
	UV = w.xz;
}

float height_lod(vec2 xz, float lod) {
	return textureLod(terrain_heightmap, terrain_uv(xz), lod).r * terrain_params.z;
}

void fragment() {
	vec2 xz = world_pos.xz;
	if (in_hole(xz)) {
		discard;
	}
	float dist = length(VERTEX);
	vec3 dpx = dFdx(world_pos);
	vec3 dpy = dFdy(world_pos);
	float foot = max(length(dpx.xz), length(dpy.xz));

	// Shape of the ground from the height field, filtered by the pixel's footprint.
	float lod = clamp(log2(max(foot, 0.001) / terrain_params.w) + 0.5, 0.0, 6.0);
	float e = terrain_params.w * exp2(lod);
	vec2 grad = vec2(height_lod(xz + vec2(e, 0.0), lod) - height_lod(xz - vec2(e, 0.0), lod),
		height_lod(xz + vec2(0.0, e), lod) - height_lod(xz - vec2(0.0, e), lod)) / (2.0 * e);
	float scar = 0.0;
	if (scar_count > 0) {
		scar = scar_mask(xz);
		if (scar > 0.0) {
			grad += vec2(scar_height(xz + vec2(0.8, 0.0)) - scar_height(xz - vec2(0.8, 0.0)), scar_height(xz + vec2(0.0, 0.8)) - scar_height(xz - vec2(0.0, 0.8))) / 1.6;
		}
	}
	float steep = length(grad);
	vec3 up = normalize(vec3(-grad.x, 1.0, -grad.y));

	vec2 mapuv = (xz + terrain_params.x) / (terrain_params.x * 2.0);
	vec4 aux = texture(aux_map, mapuv + 0.5 / 2048.0);
	vec4 coarse = texture(macro_noise, xz / 311.0);
	vec4 fine = texture(macro_noise, xz / 47.0);
	vec3 far = texture(far_map, mapuv + 0.5 / 4096.0).rgb;
	far *= 0.88 + 0.24 * fine.g;
	float blend_far = smoothstep(detail_start, detail_end, dist);

	vec3 albedo = far;
	float rough = 0.93;
	float occlusion = 1.0;
	vec2 bump = vec2(0.0);

	if (blend_far < 1.0) {
		// Weigh the layers of the four nearest map cells.
		vec2 g = (xz + terrain_params.x) / terrain_params.w;
		// Wobble the lookup so cell edges do not show.
		g += (fine.rb - 0.5) * 1.1 + (texture(macro_noise, xz / 9.0).rg - 0.5) * 0.7;
		vec2 b = floor(g);
		vec2 f = g - b;
		f = f * f * (3.0 - 2.0 * f);
		int ids[8];
		float ws[8];
		int n = 0;
		vec2 sdf = vec2(0.0);
		for (int i = 0; i < 4; i++) {
			ivec2 o = ivec2(i & 1, i >> 1);
			vec4 c = texelFetch(control_map, clamp(ivec2(b) + o, ivec2(0), ivec2(4095)), 0);
			float w = (o.x == 1 ? f.x : 1.0 - f.x) * (o.y == 1 ? f.y : 1.0 - f.y);
			sdf += c.ba * w;
			int pair = int(c.r * 255.0 + 0.5);
			for (int j = 0; j < 2; j++) {
				int id = j == 0 ? (pair & 15) : (pair >> 4);
				float v = w * (j == 0 ? 1.0 - c.g : c.g);
				int at = -1;
				for (int k = 0; k < n; k++) {
					if (ids[k] == id) {
						at = k;
					}
				}
				if (at < 0) {
					ids[n] = id;
					ws[n] = v;
					n++;
				} else {
					ws[at] += v;
				}
			}
		}
		float soft = sdf.x * 8.0 - 2.0;
		float paved = sdf.y * 16.0 - 4.0;
		// Tracks and gravel lanes are worn into the ground itself.
		float track = smoothstep(0.35, -0.25, soft + (fine.r - 0.5) * 0.9);
		// Keep the three strongest layers.
		int top[3] = { 0, 0, 0 };
		float tw[3] = { 0.0, 0.0, 0.0 };
		for (int k = 0; k < n; k++) {
			if (ws[k] > tw[0]) {
				tw[2] = tw[1]; top[2] = top[1];
				tw[1] = tw[0]; top[1] = top[0];
				tw[0] = ws[k]; top[0] = ids[k];
			} else if (ws[k] > tw[1]) {
				tw[2] = tw[1]; top[2] = top[1];
				tw[1] = ws[k]; top[1] = ids[k];
			} else if (ws[k] > tw[2]) {
				tw[2] = ws[k]; top[2] = ids[k];
			}
		}
		if (scar > 0.0) {
			// Torn earth, with rock where the bowl is deep.
			tw[2] = 0.0;
			top[1] = top[0];
			tw[1] = 1.0 - scar;
			top[0] = steep > 0.55 ? 13 : 4;
			tw[0] = scar;
		} else if (track > 0.02) {
			top[2] = top[1];
			tw[2] = tw[1] * (1.0 - track);
			top[1] = top[0];
			tw[1] = tw[0] * (1.0 - track);
			// Grass keeps growing between the wheel lines.
			float mid = smoothstep(-1.15, -1.5, soft) * (0.4 + 0.6 * fine.g);
			top[0] = fine.b > 0.42 ? 6 : 4;
			tw[0] = track * (1.0 - 0.75 * mid);
			tw[1] += track * 0.75 * mid;
		}
		float spin = aux.b * 3.14159265;
		bool rich = dist < 90.0;
		float vary = coarse.b * 0.5 + fine.a * 0.5;
		float cliff = smoothstep(0.62, 0.92, steep);
		vec3 sa = vec3(0.0);
		vec2 sn = vec2(0.0);
		float sr = 0.0;
		float so = 0.0;
		float total = 0.0;
		float level = 0.0;
		Ground gs[3];
		float peak = 0.0;
		for (int k = 0; k < 3; k++) {
			if (tw[k] > 0.015) {
				Ground q = ground_layer(top[k], xz, dpx.xz, dpy.xz, spin, vary, rich);
				if (cliff > 0.0 && (top[k] == 9 || top[k] == 10 || top[k] == 4 || top[k] == 13)) {
					Ground r = ground_cliff(top[k], world_pos, dpx, dpy, up);
					q.albedo = mix(q.albedo, r.albedo, cliff);
					q.height = mix(q.height, r.height, cliff);
					q.slope = mix(q.slope, r.slope, cliff);
					q.roughness = mix(q.roughness, r.roughness, cliff);
					q.ao = mix(q.ao, r.ao, cliff);
				}
				gs[k] = q;
				tw[k] = tw[k] + tw[k] * (0.35 + q.height * LAYER_RISE[top[k]]);
				peak = max(peak, tw[k]);
			}
		}
		for (int k = 0; k < 3; k++) {
			if (tw[k] > 0.015) {
				float w = max(tw[k] - peak + 0.22, 0.0);
				sa += gs[k].albedo * w;
				sn += gs[k].slope * w;
				sr += gs[k].roughness * w;
				so += gs[k].ao * w;
				level += gs[k].height * w;
				total += w;
			}
		}
		total = max(total, 1e-4);
		vec3 near = sa / total;
		bump = sn / total;
		rough = mix(sr / total, rough, blend_far);
		occlusion = mix(so / total, 1.0, blend_far);
		// Large slow shifts of hue: drier knolls, greener dips.
		float dry = aux.g;
		float grassy = (top[0] <= 1 || top[0] == 15) ? 1.0 : 0.25;
		vec3 tint = mix(vec3(0.86, 0.98, 0.80), vec3(1.22, 1.08, 0.80), dry);
		near *= mix(vec3(1.0), tint, grassy) * (0.84 + 0.32 * coarse.r) * (0.92 + 0.16 * fine.r);
		// Dust and grit beside paving.
		near = mix(near, near * vec3(0.80, 0.76, 0.72), smoothstep(0.9, 0.0, paved) * step(0.0, paved) * 0.6);
		vec2 hit = impact_at(xz);
		near = mix(near, vec3(0.018, 0.016, 0.015) + near * 0.10, smoothstep(0.05, 0.75, hit.r + (level / total - 0.5) * 0.35 * hit.r));
		near = mix(near, near * vec3(0.55, 0.50, 0.46), clamp(hit.g * 1.4, 0.0, 1.0));
		albedo = mix(near, far, blend_far);
		float low = (1.0 - level / total) * 0.30 + (1.0 - fine.g) * 0.42 + (1.0 - coarse.a) * 0.30;
		low *= smoothstep(0.16, 0.03, steep) * smoothstep(0.65, 0.25, aux.r * 0.8 + 0.2 * float(top[0] == 2));
		bump *= 1.0 - blend_far;
		wet_ground(albedo, rough, bump, 0.75, low + 0.32 * track + 0.10 * hit.g);
	} else {
		albedo *= mix(1.0, 0.62, clamp(wetness, 0.0, 1.0) * 0.8);
		rough = mix(rough, 0.62, clamp(wetness, 0.0, 1.0) * 0.6);
	}
	// Bare rock catches the light on its own scale when seen from afar.
	float crag = smoothstep(0.55, 0.95, steep) * smoothstep(60.0, 200.0, dist);
	if (crag > 0.0) {
		vec4 r1 = texture(macro_noise, vec2(xz.x + xz.y * 0.3, world_pos.y * 2.1) / 83.0);
		vec4 r2 = texture(macro_noise, vec2(xz.y - xz.x * 0.3, world_pos.y * 2.4) / 29.0);
		albedo *= mix(1.0, 0.62 + 0.85 * r1.g * (0.55 + r2.b), crag);
		bump += (vec2(r1.r, r2.r) - 0.5) * 0.9 * crag;
	}
	if (canopy_raise > 0.0) {
		// Crowns of the raised canopy.
		vec4 c1 = texture(macro_noise, xz / 37.0);
		vec4 c2 = texture(macro_noise, xz / 13.0 + 0.37);
		float wood = smoothstep(0.10, 0.32, aux.a) * canopy_raise;
		bump += ((c1.rg - 0.5) * 1.5 + (c2.ba - 0.5) * 1.1) * wood;
		albedo *= mix(1.0, 0.70 + 0.60 * c1.g, wood);
		occlusion = mix(occlusion, 0.55 + 0.65 * c1.b, wood);
	}
	vec3 nw = normalize(up + vec3(bump.x, 0.0, bump.y) - up * dot(vec3(bump.x, 0.0, bump.y), up));
	NORMAL = normalize((VIEW_MATRIX * vec4(nw, 0.0)).xyz);
	ALBEDO = albedo;
	ROUGHNESS = rough;
	// Grass and litter scatter light; only bare or wet ground has a sheen.
	SPECULAR = mix(0.12, 0.45, max(smoothstep(0.75, 0.35, rough), crag));
	AO = occlusion;
	AO_LIGHT_AFFECT = 0.25;
}
