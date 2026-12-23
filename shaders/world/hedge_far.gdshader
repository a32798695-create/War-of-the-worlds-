// Hedges beyond the reach of leaf cards: a simple body of unit size that wears the picture of
// its kind. INSTANCE_CUSTOM: random number, burnt, crushed, kind (field, trimmed, low).
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_lambert, specular_schlick_ggx, skip_vertex_transform, alpha_to_coverage_and_one;

#include "picture.gdshaderinc"

const vec3 SIZE[3] = { vec3(3.0, 2.12, 0.62), vec3(3.0, 1.86, 0.44), vec3(2.0, 1.02, 0.30) };

varying flat vec2 fade;
varying flat vec3 tint;

void vertex() {
	int kind = int(INSTANCE_CUSTOM.w + 0.5);
	vec3 p = VERTEX * SIZE[kind];
	vec3 at = (MODEL_MATRIX * vec4(p.x, 0.0, p.z, 1.0)).xyz;
	float d = distance(MODEL_MATRIX[3].xz, MAIN_CAM_INV_VIEW_MATRIX[3].xz);
	fade = vec2(past(d, band.x, band.y), past(d, band.z, band.w));
	float grow = 0.90 + 0.22 * sin(at.x * 0.31 + sin(at.z * 0.23) * 2.0) * sin(at.z * 0.37 + 1.3);
	float up = p.y * grow * mix(1.0, 0.18, INSTANCE_CUSTOM.z) * (1.0 - fade.y);
	vec3 w = vec3(at.x, terrain_shown(at.xz) + up - 0.05, at.z);
	if (fade.x <= 0.0 || fade.y >= 1.0 || (scar_count > 0 && scar_mask(at.xz) > 0.7)) {
		w = vec3(0.0, -1e5, 0.0);
	}
	tint = picture_tint(fract(INSTANCE_CUSTOM.x * 0.35 + 0.30), kind != 0) * mix(1.0, 0.1, INSTANCE_CUSTOM.y);
	UV = vec2((float(kind) + UV.x) * 2.0, 13.0 + UV.y) / ATLAS;
	VERTEX = (VIEW_MATRIX * vec4(w, 1.0)).xyz;
	NORMAL = (VIEW_MATRIX * vec4(normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz + vec3(0.0, 0.35, 0.0)), 0.0)).xyz;
}

void fragment() {
	if (fade.x < 1.0 && fade_noise(FRAGCOORD.xy) >= fade.x) {
		discard;
	}
	vec2 dx = dFdx(UV);
	vec2 dy = dFdy(UV);
	vec4 c = textureGrad(tree_far_albedo, UV, dx, dy);
	COVER(picture_cover(c.a, dx, dy, 0.30))
	vec3 n = normalize(NORMAL);
	NORMAL = normalize(n + VIEW * max(0.35 - dot(n, VIEW), 0.0));
	ALBEDO = c.rgb * tint * mix(1.0, 0.72, clamp(wetness, 0.0, 1.0));
	BACKLIGHT = c.rgb * tint * 0.15;
	ROUGHNESS = 0.8;
	SPECULAR = 0.10;
}
