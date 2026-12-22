shader_type canvas_item;
// The surveyor's sheet. Drawn either from the world's own map picture, toned to
// match the interface, or from measured heights with contour lines.

uniform sampler2D picture : filter_linear_mipmap, repeat_disable, source_color, hint_default_black;
// r height in metres, g depth of water, b woods, a streets
uniform sampler2D survey : filter_linear, repeat_disable, hint_default_black;
uniform bool has_picture = false;
uniform float half_extent = 1024.0;
uniform vec2 centre = vec2(0.0);
uniform float metres_per_pixel = 1.0;
uniform vec2 sheet_size = vec2(1920.0, 1080.0);
// Share of the survey that has been plotted, from north to south.
uniform float plotted = 1.0;
uniform vec3 ink : source_color = vec3(0.035, 0.047, 0.055);
uniform vec3 paper : source_color = vec3(0.925, 0.902, 0.851);
uniform vec3 water : source_color = vec3(0.30, 0.44, 0.52);
uniform vec3 accent : source_color = vec3(0.90, 0.66, 0.25);

float line(float value, float spacing, float width) {
	float v = value / spacing;
	float d = abs(fract(v - 0.5) - 0.5) / max(fwidth(v), 0.0001);
	return 1.0 - smoothstep(width * 0.5, width * 0.5 + 1.0, d);
}

void fragment() {
	vec2 at = centre + (UV - 0.5) * sheet_size * metres_per_pixel;
	vec2 uv = at / (2.0 * half_extent) + 0.5;
	bool inside = uv.x >= 0.0 && uv.x <= 1.0 && uv.y >= 0.0 && uv.y <= 1.0;
	vec3 color = ink;
	if (inside) {
		if (has_picture) {
			vec3 c = texture(picture, uv).rgb;
			float l = dot(c, vec3(0.2126, 0.7152, 0.0722));
			color = mix(vec3(l), c, 0.62) * 0.80 + ink * 0.2;
		} else {
			vec4 s = texture(survey, uv);
			float e = 6.0 / half_extent;
			float slope_x = texture(survey, uv + vec2(e, 0.0)).r - texture(survey, uv - vec2(e, 0.0)).r;
			float slope_y = texture(survey, uv + vec2(0.0, e)).r - texture(survey, uv - vec2(0.0, e)).r;
			float shade = clamp(0.5 + (slope_x + slope_y) * 0.018, 0.0, 1.0);
			color = mix(ink, paper, 0.055 + 0.10 * shade);
			// Woods as a fine stipple, streets as a tone.
			vec2 cell = fract(at / (metres_per_pixel * 7.0) + vec2(0.0, 0.5) * step(1.0, mod(floor(at.x / (metres_per_pixel * 7.0)), 2.0))) - 0.5;
			color += paper * 0.16 * smoothstep(0.45, 0.6, s.b) * (1.0 - smoothstep(0.10, 0.22, length(cell)));
			color += paper * 0.07 * smoothstep(0.4, 0.6, s.a);
			float fine = line(s.r, 10.0, 1.0) * 0.20 * smoothstep(4.0, 1.5, metres_per_pixel);
			float thick = line(s.r, 50.0, 1.6) * 0.42;
			float dry = 1.0 - smoothstep(0.0, 0.4, s.g);
			color = mix(color, paper, max(fine, thick) * dry);
			color = mix(color, water * (0.55 - 0.02 * min(s.g, 10.0)), smoothstep(0.02, 0.35, s.g));
			color = mix(color, water, line(s.g, 0.35, 1.4) * step(0.02, s.g) * step(s.g, 0.5));
			color = mix(ink, color, step(uv.y, plotted));
			color = mix(color, accent, step(abs(uv.y - plotted) * half_extent * 2.0, metres_per_pixel * 1.2) * step(plotted, 0.999));
		}
		// Kilometre grid.
		vec2 g = abs(fract(at / 500.0 - 0.5) - 0.5) * 500.0 / metres_per_pixel;
		color = mix(color, paper, (1.0 - smoothstep(0.0, 1.0, min(g.x, g.y))) * 0.10);
	}
	vec2 rim = min(uv, 1.0 - uv) * 2.0 * half_extent / metres_per_pixel;
	color = mix(color, paper, (1.0 - smoothstep(0.5, 2.0, abs(min(rim.x, rim.y)))) * 0.45);
	// The sheet darkens towards the edges of the screen.
	vec2 v = UV * 2.0 - 1.0;
	color *= 1.0 - 0.35 * smoothstep(0.55, 1.45, length(v));
	COLOR = vec4(color, 1.0);
}
