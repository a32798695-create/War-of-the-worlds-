shader_type spatial;
render_mode cull_disabled, depth_draw_always, alpha_to_coverage;
// Leaves of the trees behind the main menu.
#include "res://shaders/world/coverage.gdshaderinc"

global uniform vec2 wind_direction;
global uniform float wind_strength;
global uniform float wind_phase;

uniform sampler2D leaves : source_color, filter_linear_mipmap_anisotropic, hint_default_black;

void vertex() {
	vec3 world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float sway = sin(wind_phase * 1.3 + world.x * 0.35 + world.z * 0.28) * 0.5 + 0.5;
	float shake = sin(TIME * 9.0 + world.y * 6.0 + world.x * 5.0 + UV.y * 3.0);
	float give = UV.y * (0.10 + 0.30 * sway) * wind_strength;
	world.xz += wind_direction * give;
	world += vec3(0.6, 0.8, -0.5) * shake * 0.035 * UV.y * (0.2 + wind_strength);
	VERTEX = (inverse(MODEL_MATRIX) * vec4(world, 1.0)).xyz;
}

void fragment() {
	vec4 c = texture(leaves, UV);
	COVER((c.a - 0.42) / max(fwidth(c.a), 0.08) + 0.5)
	ALBEDO = c.rgb;
	ROUGHNESS = 0.75;
	SPECULAR = 0.3;
	BACKLIGHT = c.rgb * 0.7;
	NORMAL = FRONT_FACING ? NORMAL : -NORMAL;
}
