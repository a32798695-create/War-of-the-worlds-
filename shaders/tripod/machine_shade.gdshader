shader_type spatial;
// The shadow of a machine where the shadow maps end: its simplest level pressed
// flat onto the land along the light. The stencil darkens every spot of ground
// once, however many parts lie above it.
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled, skip_vertex_transform;
stencil_mode read, write, compare_not_equal, 77;

#include "res://shaders/weather/land.gdshaderinc"

/// Direction to the light, world space.
uniform vec3 to_light = vec3(0.3, 0.8, 0.2);
/// Share of the light on the ground that the machine takes away.
uniform float strength : hint_range(0.0, 1.0) = 0.0;
/// Distances from the eye where the shadow map begins to fade and where it ends.
uniform vec2 takes_over = vec2(88.0, 110.0);
/// Share of the light lost in the air per metre.
uniform float haze = 0.0001;

void vertex() {
	vec3 p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float flat_ground = MODEL_MATRIX[3].y;
	float fall = 0.0;
	float land = flat_ground;
	for (int i = 0; i < 3; i++) {
		land = land_height(p.xz - to_light.xz * fall, flat_ground);
		fall = clamp((p.y - land) / to_light.y, 0.0, 400.0);
	}
	vec2 at = p.xz - to_light.xz * fall;
	vec3 view = (VIEW_MATRIX * vec4(at.x, land_height(at, flat_ground) + 0.1, at.y, 1.0)).xyz;
	// The far terrain is coarser than its height map: lift the shadow towards the eye.
	VERTEX = view * (1.0 - 0.012 - 0.1 / max(-view.z, 4.0));
	NORMAL = vec3(0.0, 0.0, 1.0);
}

void fragment() {
	float far = length(VERTEX);
	ALBEDO = vec3(0.0);
	ALPHA = strength * smoothstep(takes_over.x, takes_over.y, far) * exp(-far * haze) * smoothstep(3200.0, 2200.0, far);
}
