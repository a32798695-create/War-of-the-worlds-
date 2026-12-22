// The see-through parts of fences: wire, chain link, pickets, railings. Coverage goes into the
// samples of a pixel (alpha to coverage), so nothing depends on moving noise.
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx, skip_vertex_transform, alpha_to_coverage;

#include "world_common.gdshaderinc"

varying flat int code;
varying flat int kind;
varying float cover;

void vertex() {
	code = int(UV2.x + 0.5);
	kind = int(UV2.y + 0.5);
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	w.y += terrain_exact(w.xz) + (scar_count > 0 ? scar_height(w.xz) - 40.0 * step(0.6, scar_mask(w.xz)) : 0.0);
	vec3 v = (VIEW_MATRIX * vec4(w, 1.0)).xyz;
	cover = 1.0;
	if (code == 50) {
		// At least one pixel thick, and thinned out by the same factor below.
		float real = UV2.y * 0.001;
		float wide = max(real, -v.z * 1.1 / (VIEWPORT_SIZE.y * PROJECTION_MATRIX[1][1]));
		cover = clamp(real / wide * 1.6, 0.0, 1.0) * smoothstep(75.0, 45.0, -v.z);
		w.y += UV.y * wide;
		v = (VIEW_MATRIX * vec4(w, 1.0)).xyz;
	}
	VERTEX = v;
	NORMAL = (VIEW_MATRIX * vec4(normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz), 0.0)).xyz;
}

void fragment() {
	float aa = max(length(dFdx(UV)), length(dFdy(UV)));
	float open = cover;
	vec3 colour = vec3(0.16, 0.15, 0.14);
	if (code != 50) {
		colour = vec3(0.30, 0.31, 0.31);
		if (kind == 0) {
			vec2 q = vec2(UV.x + UV.y, UV.x - UV.y) / 0.075;
			vec2 e = (0.5 - abs(fract(q) - 0.5)) * 0.053;
			open = max(1.0 - smoothstep(0.0016 - aa * 0.4, 0.0016 + aa * 0.4, min(e.x, e.y)), 0.0);
			open = mix(open, 0.12, smoothstep(0.010, 0.035, aa));
		} else if (kind == 1) {
			open = mix(1.0 - smoothstep(0.25 - aa * 3.0, 0.25 + aa * 3.0, abs(fract(UV.x / 0.16) - 0.5)), 0.5, smoothstep(0.03, 0.09, aa));
			colour = vec3(0.60, 0.59, 0.54);
		} else if (kind == 2) {
			open = mix(1.0 - smoothstep(0.07 - aa * 3.2, 0.07 + aa * 3.2, abs(fract(UV.x / 0.154) - 0.5)), 0.16, smoothstep(0.02, 0.07, aa));
			colour = vec3(0.03);
		} else {
			vec2 g = vec2(abs(fract(UV.x / 0.05) - 0.5) * 0.05, abs(fract(UV.y / 0.20) - 0.5) * 0.20);
			open = max(1.0 - smoothstep(0.0022, 0.0022 + aa, 0.025 - g.x), 1.0 - smoothstep(0.003, 0.003 + aa, 0.10 - g.y));
			open = mix(open, 0.16, smoothstep(0.012, 0.03, aa));
			colour = vec3(0.045, 0.11, 0.07);
		}
	}
	ALPHA = open;
	ALPHA_SCISSOR_THRESHOLD = 0.08;
	ALPHA_ANTIALIASING_EDGE = 0.0;
	ALBEDO = colour * mix(1.0, 0.65, wetness);
	ROUGHNESS = 0.5;
	METALLIC = kind == 1 && code != 50 ? 0.0 : 0.5;
	SPECULAR = 0.5;
}
