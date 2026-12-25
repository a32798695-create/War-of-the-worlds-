shader_type canvas_item;
// The living picture of one side of the mode page: cut to the shape its card has now, dim while the
// other side is chosen, and dark towards the foot, where the words stand.

// Part of the picture that is seen, across and down.
uniform vec2 part = vec2(1.0);
// 1 chosen .. 0 the other one is.
uniform float lit = 1.0;
// Where the dark ground of the words begins, from above.
uniform float ground = 0.6;
// 0 while there is nothing to see yet.
uniform float shown = 1.0;
uniform vec4 ink : source_color = vec4(0.035, 0.047, 0.055, 1.0);

void fragment() {
	vec3 c = texture(TEXTURE, (UV - 0.5) * part + 0.5).rgb;
	float grey = dot(c, vec3(0.2126, 0.7152, 0.0722));
	c = mix(mix(vec3(grey), c, 0.55) * 0.42, c, lit);
	float dark = smoothstep(ground - 0.24, min(ground + 0.26, 1.0), UV.y) * 0.90;
	// The corners fall off a little, more so while it waits.
	vec2 q = UV * 2.0 - 1.0;
	dark = max(dark, dot(q, q) * mix(0.24, 0.10, lit));
	COLOR.rgb = mix(ink.rgb, mix(c, ink.rgb, dark), shown);
	COLOR.a = 1.0;
}
