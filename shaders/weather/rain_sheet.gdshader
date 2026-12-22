shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_front, shadows_disabled, fog_disabled;
// Rain further out: a tall drum round the eye with falling streaks, fading
// softly into anything it cuts through.
uniform sampler2D streaks : repeat_enable, filter_linear_mipmap;
uniform sampler2D depth_texture : hint_depth_texture, filter_nearest;
uniform vec3 light = vec3(0.4, 0.45, 0.5);
uniform float amount = 0.0;
uniform vec3 mask = vec3(1.0, 0.0, 0.0);
uniform vec2 tiles = vec2(10.0, 2.0);
uniform float scroll = 0.0;
uniform vec2 lean = vec2(0.0);
uniform float opacity = 0.35;

void vertex() {
	VERTEX.xz -= lean * VERTEX.y;
}

void fragment() {
	float v = UV.y * 2.0; // the side of a cylinder uses the upper half of the map
	vec2 uv = vec2(UV.x * tiles.x, v * tiles.y - scroll);
	float drops = dot(texture(streaks, uv).rgb, mask);
	drops += dot(texture(streaks, uv * vec2(1.7, 0.83) + vec2(0.31, -scroll * 0.13)).rgb, mask) * 0.6;
	float raw = textureLod(depth_texture, SCREEN_UV, 0.0).r;
	vec4 behind = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, raw, 1.0);
	float gap = -behind.z / behind.w + VERTEX.z;
	ALBEDO = light;
	ALPHA = clamp(drops * smoothstep(0.0, 0.5, amount) * opacity, 0.0, 1.0)
			* clamp(gap / 2.5, 0.0, 1.0) * smoothstep(0.0, 0.12, v) * (1.0 - smoothstep(0.72, 1.0, v));
}
