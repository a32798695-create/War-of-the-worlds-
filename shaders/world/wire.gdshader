// Overhead wires: ribbons that turn to the camera, never thinner than a pixel. NORMAL holds
// the direction of the wire, UV.y the edge (-1 or 1), UV2.x the radius in millimetres,
// UV2.y how freely that point swings.
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_burley, specular_disabled, skip_vertex_transform, alpha_to_coverage_and_one;

#include "world_common.gdshaderinc"
#include "coverage.gdshaderinc"

// Wires thin out until they end here.
uniform float wire_end = 330.0;

varying float cover;

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float swing = UV2.y;
	float gust = wind_gust(w.xz * 0.4, 1.0);
	w.xz += wind_direction * swing * wind_strength * (0.25 + 0.55 * gust + 0.12 * sin(wind_phase * 2.1 + w.x * 0.05 + w.z * 0.07));
	w.y += swing * wind_strength * 0.08 * sin(wind_phase * 1.7 + w.x * 0.11);
	vec3 v = (VIEW_MATRIX * vec4(w, 1.0)).xyz;
	vec3 along = normalize((VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec3 side = cross(along, normalize(v));
	float l = length(side);
	side = l > 0.02 ? side / l : vec3(0.0, 1.0, 0.0);
	float real = UV2.x * 0.001;
	float wide = max(real, -v.z * 0.60 / (VIEWPORT_SIZE.y * 0.5 * PROJECTION_MATRIX[1][1]));
	// Thicker than life, or a hair of a quarter pixel would never be seen on a phone.
	cover = clamp(real * 2.2 / wide, 0.0, 1.0) * smoothstep(wire_end, wire_end * 0.7, -v.z);
	VERTEX = v + side * UV.y * wide;
	NORMAL = normalize(-v);
}

void fragment() {
	COVER(cover)
	ALBEDO = vec3(0.035, 0.034, 0.033);
	ROUGHNESS = 0.6;
}
