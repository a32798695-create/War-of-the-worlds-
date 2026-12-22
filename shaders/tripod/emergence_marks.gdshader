shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back, diffuse_lambert, specular_schlick_ggx, shadows_disabled, skip_vertex_transform;
// Cracks and fused streaks on the terrain around an emergence. The mesh is a grid
// on the terrain's own lattice, so it lies exactly on the ground.

#include "res://shaders/tripod/emergence_common.gdshaderinc"

/// Once the hole is open the ground mesh draws the cracks inside it.
uniform float inner = 0.0;

varying vec2 v_at;

void vertex() {
	vec3 world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_at = to_site(world.xz);
	float r = length(v_at);
	world.y += land(world.xz) + rim_height(r);
	vec3 view = (VIEW_MATRIX * vec4(world, 1.0)).xyz;
	// The terrain is coarser far away: lift the marks towards the eye.
	view *= 1.0 - 0.012 - 0.05 / max(-view.z, 4.0);
	VERTEX = view;
	NORMAL = (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz;
}

void fragment() {
	float r = length(v_at);
	if (r < inner) {
		discard;
	}
	float glass_heat;
	vec4 c = crack_state(v_at, glass_heat);
	float edge = 1.0 - smoothstep(44.0, 48.0, r);
	vec4 blot = texture(noise_map, v_at * 0.043);
	float burn = scorch(v_at, blot.r * 0.7 + blot.g * 0.3);
	ALBEDO = mix(vec3(0.016, 0.013, 0.011), vec3(0.030, 0.026, 0.022), c.w);
	ROUGHNESS = mix(0.95, 0.16, c.w * (1.0 - c.x));
	SPECULAR = 0.5 * c.w;
	vec3 light = EMBER * c.y * 1.9 + mix(EMBER, vec3(0.75, 0.88, 1.0), smoothstep(0.45, 1.0, glass_heat)) * glass_heat * 2.0;
	// Soil beside the fire catches its light.
	light += EMBER * c.z * c.z * ember * 0.05 * (1.0 - c.x);
	EMISSION = min(light, vec3(2.0));
	ALPHA = max(max(max(c.x, c.z * 0.55), c.w * 0.85), burn * 0.72) * edge;
}
