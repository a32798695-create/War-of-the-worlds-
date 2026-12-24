// Somebody the light has caught: the figure stands still, glows, and breaks up into rising specks from the
// feet to the head. Only ever a handful of people, so holes in the surface are affordable here.
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, unshaded, skip_vertex_transform;

#include "crowd_pose.gdshaderinc"

const float LASTS = 1.25;

varying lowp vec3 shade;
varying vec3 spot; // measured from where they stand
varying flat vec2 look; // how far gone, and a number of their own

void vertex() {
	vec3 place;
	vec3 facing;
	vec4 paint;
	int person = crowd_vertex(MODEL_MATRIX, COLOR, INSTANCE_CUSTOM, VERTEX.xy, place, facing, paint);
	float gone = clamp((crowd_time - INSTANCE_CUSTOM.w) / LASTS, 0.0, 1.0);
	look = vec2(gone, mod(float(person), 61.0));
	spot = place - vec3(MODEL_MATRIX[0][1], MODEL_MATRIX[1][1], MODEL_MATRIX[2][1]);
	place.y += gone * gone * 0.35;
	place += facing * gone * 0.05;
	VERTEX = (VIEW_MATRIX * vec4(place, 1.0)).xyz;
	NORMAL = (VIEW_MATRIX * vec4(facing, 0.0)).xyz;
	shade = crowd_color(person, paint) * 0.35;
}

void fragment() {
	float gone = look.x;
	// No short numbers here: a phone would lose the difference between one speck and the next, and nobody
	// would break up (tools/phone_chip shows it).
	float speck = fract(sin(dot(floor(spot * 26.0), vec3(12.99, 78.23, 37.72)) + look.y) * 437.58);
	float edge = gone * 1.7 - spot.y * 0.36;
	if (speck < edge) {
		discard;
	}
	lowp float glow = smoothstep(edge + 0.45, edge, speck) * step(0.001, gone) + gone * 0.55;
	ALBEDO = mix(shade, vec3(0.62, 0.86, 1.0) * 1.7, clamp(glow, 0.0, 1.0));
}
