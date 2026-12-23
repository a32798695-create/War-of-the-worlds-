// Maize beyond the reach of single plants: rows that wear the picture of a row. Corners that
// leave the field fold away.
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_lambert, specular_schlick_ggx, skip_vertex_transform, alpha_to_coverage_and_one;

#include "picture.gdshaderinc"

uniform sampler2D aux_map : filter_linear, repeat_disable;

varying flat vec2 fade;
varying float shown;

void vertex() {
	vec3 at = (MODEL_MATRIX * vec4(VERTEX.x, 0.0, VERTEX.z, 1.0)).xyz;
	float d = distance(MODEL_MATRIX[3].xz, focus_position.xz);
	fade = vec2(past(d, band.x, band.y), past(d, band.z, band.w));
	shown = step(0.93, textureLod(aux_map, (at.xz + terrain_params.x) / (terrain_params.x * 2.0) + 0.5 / 2048.0, 0.0).r);
	if (scar_count > 0 && scar_mask(at.xz) > 0.6) {
		shown = 0.0;
	}
	vec3 w = vec3(at.x, terrain_shown(at.xz) - 0.05 + VERTEX.y * (1.0 - fade.y) * shown * (1.0 - 0.8 * impact_at(at.xz).g), at.z);
	w.xz += wind_direction * VERTEX.y * wind_strength * 0.05 * (0.3 + wind_gust(at.xz, 1.0));
	if (fade.x <= 0.0 || fade.y >= 1.0) {
		w = vec3(0.0, -1e5, 0.0);
	}
	VERTEX = (VIEW_MATRIX * vec4(w, 1.0)).xyz;
	NORMAL = (VIEW_MATRIX * vec4(normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz + vec3(0.0, 0.6, 0.0)), 0.0)).xyz;
}

void fragment() {
	if (shown < 0.5 || (fade.x < 1.0 && fade_noise(FRAGCOORD.xy) >= fade.x)) {
		discard;
	}
	vec2 dx = dFdx(UV);
	vec2 dy = dFdy(UV);
	vec4 c = textureGrad(tree_far_albedo, UV, dx, dy);
	COVER(picture_cover(c.a, dx, dy, 0.35))
	NORMAL = normalize(NORMAL);
	ALBEDO = c.rgb * mix(1.0, 0.72, clamp(wetness, 0.0, 1.0));
	BACKLIGHT = c.rgb * 0.4;
	ROUGHNESS = 0.8;
	SPECULAR = 0.10;
}
