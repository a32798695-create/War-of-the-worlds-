// Standing maize. A patch holds whole plants (x, height, z); UV is the root of each plant
// inside its 16 m frame. Plants outside the field, or inside craters, fold away.
// INSTANCE_CUSTOM.x: random number.
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_lambert, specular_schlick_ggx, skip_vertex_transform;

#include "world_common.gdshaderinc"
#include "coverage.gdshaderinc"
#include "foliage.gdshaderinc"

uniform sampler2D aux_map : filter_linear, repeat_disable;
// Fade in from x to y, out from z to w (metres from the camera).
uniform vec4 band = vec4(-2.0, -1.0, 12.0, 17.0);

varying flat float code;
varying flat float seed;
varying flat vec2 fade;

void vertex() {
	code = UV2.x;
	seed = UV2.y;
	vec2 local = (UV - 0.5) * 16.0;
	vec3 root = (MODEL_MATRIX * vec4(local.x, 0.0, local.y, 1.0)).xyz;
	vec3 at = (MODEL_MATRIX * vec4(VERTEX.x, 0.0, VERTEX.z, 1.0)).xyz;
	float field = textureLod(aux_map, (root.xz + terrain_params.x) / (terrain_params.x * 2.0) + 0.5 / 2048.0, 0.0).r;
	float ground = terrain_exact(root.xz) + (scar_count > 0 ? scar_height(root.xz) : 0.0);
	float d = distance(MODEL_MATRIX[3].xz, focus_position.xz);
	fade = vec2(past(d, band.x, band.y), past(d, band.z, band.w));
	vec2 hit = impact_at(root.xz);
	float up = 1.0 - 0.88 * clamp(hit.g * 1.6, 0.0, 1.0);
	bool shown = field >= 0.93 && !(scar_count > 0 && scar_mask(root.xz) > 0.6);
	vec3 w = vec3(at.x, ground + VERTEX.y * up, at.z);
	w.xz += normalize(root.xz - focus_position.xz + vec2(0.01)) * (1.0 - up) * VERTEX.y * 0.8;
	vec2 away = root.xz - focus_position.xz;
	float near = 1.0 - smoothstep(0.30, 0.95, length(away));
	w.xz += normalize(away + vec2(0.001)) * near * 0.40 * clamp(VERTEX.y, 0.0, 1.0);
	w = shown ? plant_sway(w, vec3(root.x, ground, root.z), 2.4, COLOR.b, seed, 0.0, seed) : vec3(root.x, ground - 1.0, root.z);
	VERTEX = (VIEW_MATRIX * vec4(w, 1.0)).xyz;
	NORMAL = (VIEW_MATRIX * vec4(normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz), 0.0)).xyz;
}

void fragment() {
	if (fade.x < 1.0 || fade.y > 0.0) {
		float noise = fade_noise(FRAGCOORD.xy);
		if (noise >= fade.x || noise < fade.y) {
			discard;
		}
	}
	Leaf l = plain_part(code, COLOR, seed);
	float wet = clamp(wetness, 0.0, 1.0);
	ALBEDO = l.albedo * mix(0.55, 1.0, l.ao) * mix(1.0, 0.87, wet);
	BACKLIGHT = vec3(l.through * l.ao * 0.5);
	NORMAL = normalize(FRONT_FACING ? NORMAL : -NORMAL);
	ROUGHNESS = mix(0.7, 0.55, wet);
	SPECULAR = 0.25;
	AO = l.ao;
	AO_LIGHT_AFFECT = 0.4;
}
