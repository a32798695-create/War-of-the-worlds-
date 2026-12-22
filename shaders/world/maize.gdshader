// Standing maize. A patch holds whole plants (x, height, z); UV is the root of each plant
// inside its 16 m frame. Plants outside the field, or inside craters, fold away.
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_burley, specular_schlick_ggx, skip_vertex_transform;

#include "world_common.gdshaderinc"
#include "foliage.gdshaderinc"

uniform sampler2D aux_map : filter_linear, repeat_disable;
uniform float plant_reach = 220.0;

varying flat float code;
varying flat float seed;

void vertex() {
	code = UV2.x;
	seed = UV2.y;
	vec2 local = (UV - 0.5) * 16.0;
	vec3 root = (MODEL_MATRIX * vec4(local.x, 0.0, local.y, 1.0)).xyz;
	vec3 at = (MODEL_MATRIX * vec4(VERTEX.x, 0.0, VERTEX.z, 1.0)).xyz;
	float field = textureLod(aux_map, (root.xz + terrain_params.x) / (terrain_params.x * 2.0) + 0.5 / 2048.0, 0.0).r;
	float d = distance(root.xz, focus_position.xz);
	vec2 hit = impact_at(root.xz);
	float up = 1.0 - 0.88 * clamp(hit.g * 1.6, 0.0, 1.0);
	float show = step(0.93, field) * (1.0 - smoothstep(plant_reach * (0.8 + 0.1 * seed), plant_reach * (0.9 + 0.1 * seed), d));
	if (scar_count > 0 && scar_mask(root.xz) > 0.6) {
		show = 0.0;
	}
	float ground = terrain_smooth(root.xz) + (scar_count > 0 ? scar_height(root.xz) : 0.0);
	vec3 w = vec3(at.x, ground + VERTEX.y * up, at.z);
	w.xz += normalize(root.xz - focus_position.xz + vec2(0.01)) * (1.0 - up) * VERTEX.y * 0.8;
	vec2 away = root.xz - focus_position.xz;
	float near = 1.0 - smoothstep(0.30, 0.95, length(away));
	w.xz += normalize(away + vec2(0.001)) * near * 0.40 * clamp(VERTEX.y, 0.0, 1.0);
	w = show > 0.0 ? plant_sway(w, vec3(root.x, ground, root.z), 2.4, COLOR.b, seed, 0.0, seed) : vec3(root.x, ground - 1.0, root.z);
	vec3 n = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	VERTEX = (VIEW_MATRIX * vec4(w, 1.0)).xyz;
	NORMAL = (VIEW_MATRIX * vec4(n, 0.0)).xyz;
}

void fragment() {
	Leaf l = read_leaf(code, vec2(0.0), vec4(COLOR.rgb, 0.0), seed, 0.5, 0.0);
	float wet = clamp(wetness, 0.0, 1.0);
	ALBEDO = l.albedo * mix(0.55, 1.0, l.ao) * mix(1.0, 0.72, wet);
	BACKLIGHT = l.through * 0.8 * l.ao;
	NORMAL = normalize(FRONT_FACING ? NORMAL : -NORMAL);
	ROUGHNESS = mix(0.7, 0.4, wet);
	SPECULAR = 0.25;
	AO = l.ao;
	AO_LIGHT_AFFECT = 0.4;
}
