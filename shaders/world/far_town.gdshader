// Whole towns in one mesh per tile, for everything beyond the reach of the single
// buildings (tools/world/s12_far.py). UV: building row, height of its middle; UV2: its
// middle in the tile. The switch happens per building at `swap`.
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

#include "world_common.gdshaderinc"

uniform float swap = 420.0;
uniform float mains = 1.0;
// One texel per building: how badly it is burnt.
uniform sampler2D burnt_map : filter_nearest, repeat_disable;
uniform bool burnt_used = false;

varying flat float burnt;
varying vec3 world_pos;
varying vec3 world_n;

void vertex() {
	vec3 middle = (MODEL_MATRIX * vec4(UV2.x, 0.0, UV2.y, 1.0)).xyz;
	middle.y = UV.y;
	if (distance(middle, CAMERA_POSITION_WORLD) <= swap && distance(middle.xz, focus_position.xz) < swap + 20.0) {
		VERTEX = vec3(0.0, -10000.0, 0.0);
	}
	int row = int(UV.x + 0.5);
	burnt = burnt_used ? texelFetch(burnt_map, ivec2(row & 127, row >> 7), 0).r : 0.0;
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_n = NORMAL;
}

void fragment() {
	vec3 c = COLOR.rgb * COLOR.rgb;
	float wet = clamp(wetness, 0.0, 1.0);
	bool pane = COLOR.a > 0.5;
	ALBEDO = mix(c, vec3(0.014, 0.012, 0.011), burnt * 0.9) * mix(1.0, 0.70, wet);
	ROUGHNESS = pane ? 0.12 : mix(0.85, 0.5, wet);
	SPECULAR = pane ? 0.8 : 0.25;
	if (pane) {
		// The same windows are lit as in structure.gdshaderinc.
		vec3 n = normalize(world_n);
		float ws = fract(sin(dot(floor(world_pos * 0.9 + n * 0.7), vec3(12.99, 78.23, 37.72))) * 4375.85);
		float lit = night_factor * mains * step(ws, 0.52) * (1.0 - burnt);
		EMISSION = mix(vec3(1.0, 0.72, 0.38), vec3(1.0, 0.86, 0.62), fract(ws * 13.7)) * lit * 0.95;
	}
	EMISSION += vec3(1.4, 0.30, 0.05) * smoothstep(0.6, 1.0, burnt) * 0.12;
}
