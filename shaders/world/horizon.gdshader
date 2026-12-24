// Everything built as plain walls and roofs, one mesh per map tile (tools/world/s12_far.py).
// Seen beyond the cells of StructureLayer; the caster of all building shadows everywhere.
// UV: window field across and up; UV2: object row, map cell + 16384 * window pattern.
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_lambert, specular_schlick_ggx;

#include "world_common.gdshaderinc"

uniform sampler2D object_state : filter_nearest, repeat_disable;
// 1 where StructureLayer draws a cell itself.
uniform sampler2D cell_state : filter_nearest, repeat_disable;
// Height at which the walls of an object end; out of reach while it stands.
uniform highp sampler2D object_top : filter_nearest, repeat_disable;
uniform float mains = 1.0;

const float WINDOW_WIDTH[4] = { 0.30, 0.45, 0.62, 0.84 };

varying flat float burnt;
varying flat int pattern;
varying flat float seed;

void vertex() {
	int row = int(UV2.x + 0.5);
	int packed = int(UV2.y + 0.5);
	int cell = packed & 16383;
	pattern = packed >> 14;
	seed = float(row & 1023);
	ivec4 q = ivec4(texelFetch(object_state, ivec2(row & 127, row >> 7), 0) * 255.0 + 0.5);
	burnt = float(q.a >> 1) / 127.0;
	bool shown = q.g < 128;
	float top = texelFetch(object_top, ivec2(row & 127, row >> 7), 0).r;
	if (IN_SHADOW_PASS) {
		// Behind the real walls, so that these do not shade themselves.
		VERTEX -= NORMAL * 0.14;
		// A ruin throws its own shadow (StructureBuilder).
		shown = shown && top > 1e5;
	} else {
		shown = shown && texelFetch(cell_state, ivec2(cell & 127, cell >> 7), 0).r < 0.5;
		// Walls broken off unevenly. The same corner gets the same height in every face.
		VERTEX.y = min(VERTEX.y, top + 1.9 * hash12(floor(VERTEX.xz * 1.7)));
	}
	if (!shown) {
		VERTEX = vec3(0.0, -1e5, 0.0);
	}
}

void fragment() {
	vec3 c = COLOR.rgb * COLOR.rgb;
	float wet = clamp(wetness, 0.0, 1.0);
	float pane = step(0.5, COLOR.a);
	float lit = 0.0;
	if (pattern > 0) {
		vec2 q = vec2(0.5 * WINDOW_WIDTH[(pattern >> 8) & 3], 0.275) - abs(fract(UV) - 0.5);
		vec2 aa = max(fwidth(UV), vec2(1e-4));
		vec2 k = clamp(q / aa + 0.5, 0.0, 1.0) * step(vec2(0.0), UV) * step(UV, vec2(float(pattern & 31), float((pattern >> 5) & 7)));
		pane = k.x * k.y;
		lit = step(hash12(floor(UV) + seed * 7.0), 0.52);
	} else if (pane > 0.5) {
		lit = 0.4;
	}
	c = mix(c, vec3(0.040, 0.044, 0.048), pane);
	ALBEDO = mix(c, vec3(0.014, 0.012, 0.011), burnt * 0.9) * mix(1.0, 0.70, wet);
	ROUGHNESS = mix(mix(0.85, 0.5, wet), 0.22, pane);
	SPECULAR = mix(0.25, 0.7, pane);
	EMISSION = vec3(1.0, 0.76, 0.46) * (pane * lit * night_factor * mains * (1.0 - burnt) * 0.95) + vec3(1.3, 0.24, 0.03) * (smoothstep(0.55, 1.0, burnt) * min(0.62 * EXPOSURE, 1.0) * 0.018);
}
