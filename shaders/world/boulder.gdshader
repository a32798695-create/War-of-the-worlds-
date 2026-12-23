// Loose rocks. They wear the same stone as the ground, with moss on top. Three reads: the
// side that faces the axis most, its relief, and the moss.
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_lambert, specular_schlick_ggx, skip_vertex_transform;

#include "world_common.gdshaderinc"
#include "coverage.gdshaderinc"
#include "ground_layers.gdshaderinc"

uniform vec4 band = vec4(-2.0, -1.0, 150.0, 160.0);

varying vec3 world_pos;
varying vec3 world_n;
varying flat float seed;
varying flat vec2 fade;

void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz;
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_n = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	seed = hash12(root.xz);
	float d = distance(root, MAIN_CAM_INV_VIEW_MATRIX[3].xyz);
	fade = vec2(past(d, band.x, band.y), past(d, band.z, band.w));
	if (scar_count > 0 && scar_mask(root.xz) > 0.6) {
		world_pos = root;
	}
	VERTEX = (VIEW_MATRIX * vec4(world_pos, 1.0)).xyz;
	NORMAL = (VIEW_MATRIX * vec4(world_n, 0.0)).xyz;
}

void fragment() {
	if (fade.x < 1.0 || fade.y > 0.0) {
		float noise = fade_noise(FRAGCOORD.xy);
		if (noise >= fade.x || noise < fade.y) {
			discard;
		}
	}
	vec3 p = world_pos + seed * 7.0;
	vec3 dx = dFdx(world_pos);
	vec3 dy = dFdy(world_pos);
	vec3 n = normalize(world_n);
	vec3 a = abs(n);
	bool side = a.x > a.y && a.x > a.z;
	bool top = !side && a.y > a.z;
	vec2 uv = side ? p.zy : top ? p.xz : p.xy;
	vec2 ux = side ? dx.zy : top ? dx.xz : dx.xy;
	vec2 uy = side ? dy.zy : top ? dy.xz : dy.xy;
	const float k = 1.5;
	Ground g = ground_layer(9, uv * k, ux * k, uy * k);
	vec3 bump = side ? vec3(0.0, g.slope.y, g.slope.x) : top ? vec3(g.slope.x, 0.0, g.slope.y) : vec3(g.slope, 0.0);
	vec3 albedo = g.albedo * (0.75 + 0.45 * seed);
	float moss = smoothstep(0.55, 0.95, n.y + (g.height - 0.5) * 0.7 + (seed - 0.6) * 0.6);
	if (moss > 0.02) {
		albedo = mix(albedo, ground_colour(12, p.xz, dx.xz, dy.xz).rgb, moss * 0.85);
	}
	float wet = clamp(wetness, 0.0, 1.0);
	ALBEDO = albedo * mix(1.0, 0.6, wet) * (0.45 + 0.55 * COLOR.r);
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(n - bump * 0.8), 0.0)).xyz);
	ROUGHNESS = mix(g.roughness, 0.35, wet * (1.0 - moss));
	SPECULAR = 0.35;
	AO = COLOR.r;
}
