// Somebody the light has caught: the figure stands still, glows, and breaks up into rising specks from the
// feet to the head. Only ever a handful of people, so holes in the surface are affordable here.
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, unshaded, skip_vertex_transform;

#include "crowd_pose.gdshaderinc"

const float LASTS = 1.25;

varying lowp vec3 shade;
varying mediump vec3 spot;
varying flat mediump float gone;

void vertex() {
	vec3 place;
	vec3 facing;
	vec4 paint;
	int person = crowd_vertex(MODEL_MATRIX, COLOR, INSTANCE_CUSTOM, VERTEX.xy, place, facing, paint);
	gone = clamp((crowd_time - INSTANCE_CUSTOM.w) / LASTS, 0.0, 1.0);
	float ground = MODEL_MATRIX[1][1];
	spot = vec3(place.x, place.y - ground, place.z);
	place.y += gone * gone * 0.35;
	place += facing * gone * 0.05;
	VERTEX = (VIEW_MATRIX * vec4(place, 1.0)).xyz;
	NORMAL = (VIEW_MATRIX * vec4(facing, 0.0)).xyz;
	shade = crowd_color(person, paint) * 0.35;
}

void fragment() {
	mediump vec3 cell = floor(spot * 26.0);
	mediump float speck = fract(sin(dot(cell, vec3(12.99, 78.23, 37.72))) * 437.58);
	mediump float edge = gone * 1.7 - spot.y * 0.36;
	if (speck < edge) {
		discard;
	}
	lowp float glow = smoothstep(edge + 0.45, edge, speck) * step(0.001, gone) + gone * 0.55;
	ALBEDO = mix(shade, vec3(0.62, 0.86, 1.0) * 1.7, clamp(glow, 0.0, 1.0));
}
