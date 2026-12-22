// Loose rocks. They wear the same stone as the ground, with moss on top.
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

#include "world_common.gdshaderinc"
#include "ground_layers.gdshaderinc"

varying vec3 world_pos;
varying vec3 world_n;
varying flat float seed;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_n = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	seed = hash12(MODEL_MATRIX[3].xz);
	if (scar_count > 0 && scar_mask(MODEL_MATRIX[3].xz) > 0.6) {
		VERTEX = vec3(0.0);
	}
}

void fragment() {
	const int id = 9;
	vec3 p = world_pos + seed * 7.0;
	vec3 dx = dFdx(world_pos);
	vec3 dy = dFdy(world_pos);
	vec3 n = normalize(world_n);
	vec3 w = pow(abs(n), vec3(4.0));
	w /= w.x + w.y + w.z;
	float k = 1.0 / 3.2;
	Ground a = ground_fetch(id, p.zy * k, dx.zy * k, dy.zy * k);
	Ground b = ground_fetch(id, p.xz * k, dx.xz * k, dy.xz * k);
	Ground c = ground_fetch(id, p.xy * k, dx.xy * k, dy.xy * k);
	vec3 albedo = a.albedo * w.x + b.albedo * w.y + c.albedo * w.z;
	float height = a.height * w.x + b.height * w.y + c.height * w.z;
	float rough = a.roughness * w.x + b.roughness * w.y + c.roughness * w.z;
	vec3 bump = vec3(0.0, a.slope.y, a.slope.x) * w.x + vec3(b.slope.x, 0.0, b.slope.y) * w.y + vec3(c.slope.x, c.slope.y, 0.0) * w.z;
	albedo *= 0.75 + 0.45 * seed;
	float moss = smoothstep(0.55, 0.95, n.y + (height - 0.5) * 0.7 + (seed - 0.6) * 0.6);
	Ground m = ground_fetch(12, p.xz * 0.5, dx.xz * 0.5, dy.xz * 0.5);
	albedo = mix(albedo, m.albedo, moss * 0.85);
	float wet = clamp(wetness, 0.0, 1.0);
	ALBEDO = albedo * mix(1.0, 0.6, wet) * (0.45 + 0.55 * COLOR.r);
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(n - bump * 0.8), 0.0)).xyz);
	ROUGHNESS = mix(rough, 0.35, wet * (1.0 - moss));
	SPECULAR = 0.35;
	AO = COLOR.r;
}
