// Everything green that is drawn as a picture: trees, stretches of wood, hedges and maize in
// the distance, from one atlas of 8 x 16 cells (tools/world/veg/bake.py).
#ifndef PICTURE
#define PICTURE
#include "world_common.gdshaderinc"
#include "coverage.gdshaderinc"

uniform sampler2D tree_far_albedo : source_color, filter_linear_mipmap, repeat_disable;
// rgb normal in the plane of the picture, a light let through.
uniform sampler2D tree_far_normal : filter_linear_mipmap, repeat_disable;
// Fade in from x to y, out from z to w (metres from the camera).
uniform vec4 band = vec4(58.0, 64.0, 290.0, 330.0);

const vec2 ATLAS = vec2(8.0, 16.0);

// Colour of one plant among its neighbours; the same as plant_tint() for the near models.
vec3 picture_tint(float seed, bool evergreen) {
	vec3 hue = mix(vec3(0.74, 0.94, 0.70), vec3(1.22, 0.98, 0.78), fract(seed * 13.7));
	return mix(vec3(1.0), hue, evergreen ? 0.25 : 1.0) * (evergreen ? 0.86 : 0.80) * (1.0 + (evergreen ? 0.33 : 0.45) * fract(seed * 91.3));
}

// Share of the pixel that is covered: sharp close by, the plain mean when a leaf is much
// smaller than a pixel. `gain` makes up for gaps that the small mips lose.
float picture_cover(float a, vec2 dx, vec2 dy, float gain) {
	vec2 size = vec2(textureSize(tree_far_albedo, 0));
	float level = 0.5 * log2(max(max(dot(dx * size, dx * size), dot(dy * size, dy * size)), 1e-6));
	float full = a * (1.0 + max(level, 0.0) * gain);
	return mix(clamp((full - 0.40) / max(fwidth(a), 0.04) + 0.5, 0.0, 1.0), clamp(full * 1.1, 0.0, 1.0), clamp(level - 0.5, 0.0, 1.0));
}
#endif
