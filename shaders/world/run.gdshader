// Fences, walls, guardrails and railway track. Pieces are MultiMesh instances that are
// bent over the ground here. INSTANCE_CUSTOM: random number, crushed 0..1, unused, unused.
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx, skip_vertex_transform;

#include "structure.gdshaderinc"

varying flat int code;
varying flat float par;
varying flat float seed;
varying vec3 world_pos;
varying vec3 world_n;
varying float cover;

void vertex() {
	code = int(UV2.x + 0.5);
	par = UV2.y;
	seed = INSTANCE_CUSTOM.x;
	float crushed = INSTANCE_CUSTOM.y;
	vec3 flat_ = (MODEL_MATRIX * vec4(VERTEX.x, 0.0, VERTEX.z, 1.0)).xyz;
	vec3 n = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	float up = VERTEX.y;
	if (crushed > 0.0) {
		// Splayed over the ground and twisted.
		vec3 side = normalize((MODEL_MATRIX * vec4(0.0, 0.0, 1.0, 0.0)).xyz);
		float lean = (seed - 0.5) * 2.0;
		flat_ += side * up * crushed * lean;
		up *= mix(1.0, 0.10 + 0.12 * fract(seed * 7.0 + VERTEX.x), crushed);
	}
	world_pos = vec3(flat_.x, terrain_exact(flat_.xz) + (scar_count > 0 ? scar_height(flat_.xz) : 0.0) + up, flat_.z);
	cover = 1.0;
	vec3 v = (VIEW_MATRIX * vec4(world_pos, 1.0)).xyz;
	if (code == 50) {
		// Wire: at least one pixel thick, and thinned out by the same factor below.
		float real = par * 0.001;
		float wide = max(real, -v.z * 0.62 / (VIEWPORT_SIZE.y * 0.5 * PROJECTION_MATRIX[1][1]) * 1.0);
		cover = real / wide;
		world_pos.y += UV.y * wide;
		v = (VIEW_MATRIX * vec4(world_pos, 1.0)).xyz;
	}
	world_n = n;
	VERTEX = v;
	NORMAL = (VIEW_MATRIX * vec4(n, 0.0)).xyz;
}

float noise_at(vec2 frag) {
	return fract(52.9829189 * fract(dot(frag + fract(TIME * 7.13) * vec2(47.0, 17.0), vec2(0.06711056, 0.00583715))));
}

void fragment() {
	if (scar_count > 0 && scar_mask(world_pos.xz) > 0.75) {
		discard;
	}
	vec3 n = normalize(NORMAL);
	vec2 dux = dFdx(UV);
	vec2 duy = dFdy(UV);
	vec3 dpx = dFdx(VERTEX);
	vec3 dpy = dFdy(VERTEX);
	Face f;
	if (code == 50) {
		if (cover < noise_at(FRAGCOORD.xy)) {
			discard;
		}
		f.albedo = vec3(0.16, 0.15, 0.14);
		f.emission = vec3(0.0);
		f.roughness = 0.55;
		f.metallic = 0.6;
		f.specular = 0.5;
		f.ao = 1.0;
		f.slope = vec2(0.0);
	} else if (code == 51) {
		// Chain link, pickets, railings or welded mesh, drawn as a pattern.
		float aa = max(length(dux), length(duy));
		int kind = int(par + 0.5);
		float open = 0.0;
		vec3 colour = vec3(0.30, 0.31, 0.31);
		if (kind == 0) {
			vec2 q = vec2(UV.x + UV.y, UV.x - UV.y) / 0.075;
			vec2 e = (0.5 - abs(fract(q) - 0.5)) * 0.053;
			open = max(1.0 - smoothstep(0.0016 - aa * 0.4, 0.0016 + aa * 0.4, min(e.x, e.y)), 0.0);
			open = mix(open, 0.10, smoothstep(0.010, 0.035, aa));
		} else if (kind == 1) {
			open = mix(1.0 - smoothstep(0.24, 0.27, abs(fract(UV.x / 0.16) - 0.5)), 0.5, smoothstep(0.05, 0.16, aa));
			colour = vec3(0.60, 0.59, 0.54);
		} else if (kind == 2) {
			open = mix(1.0 - smoothstep(0.055, 0.085, abs(fract(UV.x / 0.154) - 0.5)), 0.14, smoothstep(0.03, 0.10, aa));
			colour = vec3(0.03);
		} else {
			vec2 g = vec2(abs(fract(UV.x / 0.05) - 0.5) * 0.05, abs(fract(UV.y / 0.20) - 0.5) * 0.20);
			open = max(1.0 - smoothstep(0.0022, 0.0022 + aa, 0.025 - g.x), 1.0 - smoothstep(0.003, 0.003 + aa, 0.10 - g.y));
			open = mix(open, 0.14, smoothstep(0.012, 0.03, aa));
			colour = vec3(0.045, 0.11, 0.07);
		}
		if (open < noise_at(FRAGCOORD.xy)) {
			discard;
		}
		f.albedo = colour;
		f.emission = vec3(0.0);
		f.roughness = 0.5;
		f.metallic = kind == 1 ? 0.0 : 0.5;
		f.specular = 0.5;
		f.ao = 1.0;
		f.slope = vec2(0.0);
	} else {
		f = shade_face(code, UV + vec2(seed * 7.0, 0.0), COLOR, par, vec4(0.0), seed, world_pos, normalize(world_n), vec3(0.0, 0.0, 1.0), dux, duy, length(VERTEX));
	}
	finish_face(f, 0.0, world_pos, normalize(world_n));
	NORMAL = tilt_normal(n, dpx, dpy, dux, duy, f.slope);
	ALBEDO = f.albedo;
	EMISSION = f.emission;
	ROUGHNESS = f.roughness;
	METALLIC = f.metallic;
	SPECULAR = f.specular;
	AO = f.ao;
	AO_LIGHT_AFFECT = 0.35;
}
