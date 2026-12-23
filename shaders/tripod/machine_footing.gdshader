shader_type spatial;
// The dark where a foot of a machine meets the ground, see machine_footing.gd.
// Pressed onto the land; it gathers and deepens while the foot comes down.
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled, skip_vertex_transform;

#include "res://shaders/weather/land.gdshaderinc"

/// Sole of each foot in world space, and the direction of its first blade.
instance uniform vec4 foot_a = vec4(0.0, -1000.0, 0.0, 0.0);
instance uniform vec4 foot_b = vec4(0.0, -1000.0, 0.0, 0.0);
instance uniform vec4 foot_c = vec4(0.0, -1000.0, 0.0, 0.0);
/// Metres around a standing foot that lie in its shade.
uniform float radius = 7.0;
uniform float darkness : hint_range(0.0, 1.0) = 0.72;

varying vec2 at;
varying float shade;

void vertex() {
	vec4 foot = COLOR.r < 0.25 ? foot_a : (COLOR.r < 0.75 ? foot_b : foot_c);
	float ground = MODEL_MATRIX[3].y;
	float lift = foot.y - land_height(foot.xz, ground);
	// Three blades, three lobes. A foot in the air throws a wide, faint shade.
	float lobe = 0.84 + 0.16 * cos(3.0 * (atan(VERTEX.z, VERTEX.x) - foot.w));
	vec2 xz = foot.xz + VERTEX.xz * lobe * (radius + max(lift, 0.0) * 0.45);
	vec3 view = (VIEW_MATRIX * vec4(xz.x, land_height(xz, ground) + 0.05, xz.y, 1.0)).xyz;
	float far = length(view);
	shade = darkness * (1.0 - smoothstep(0.0, 10.0, lift)) * smoothstep(-2.5, -1.0, lift) * smoothstep(420.0, 300.0, far);
	at = VERTEX.xz;
	// The far ground is coarser than its height map: lift the patch towards the eye.
	VERTEX = view * (1.0 - 0.010 - 0.06 / max(-view.z, 3.0));
	NORMAL = vec3(0.0, 0.0, 1.0);
}

void fragment() {
	float away = 1.0 - min(length(at), 1.0);
	ALBEDO = vec3(0.0);
	ALPHA = shade * away * away * (3.0 - 2.0 * away);
}
