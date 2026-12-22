shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_back, shadows_disabled, fog_disabled;
// Light of a strike on the land around its foot: a net that lies on the ground.
// A lamp would do the same, but everything it reaches would have to change its
// shader program at that moment, and phones stumble over that.
#include "land.gdshaderinc"

uniform vec3 color = vec3(0.55, 0.72, 1.0);
uniform float strength = 0.0;

void vertex() {
	vec3 world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	// Far ground is drawn with larger cells, so this net has to follow them.
	float far = distance(MODEL_MATRIX[3].xz, CAMERA_POSITION_WORLD.xz);
	world.y = land_height_at(world.xz, world.y, far < 64.0 ? 1 : 2 << int(log2(far / 64.0))) + 0.15 + far * 0.0008;
	// A little towards the eye, so it never fights with the ground it lies on.
	POSITION = PROJECTION_MATRIX * vec4((VIEW_MATRIX * vec4(world, 1.0)).xyz * 0.997, 1.0);
}

void fragment() {
	float r = length(UV * 2.0 - 1.0);
	float rim = max(1.0 - r, 0.0);
	ALBEDO = color * strength * rim * rim * (0.10 + 1.0 / (1.0 + r * r * 90.0)) / EXPOSURE;
}
