// The plain shapes that throw the shadows of all buildings, one mesh per 256 m of the map
// (tools/world/s12_far.py). They are never seen themselves.
// UV2: object row, map cell + 16384 * how far the corner may step back into the body in cm.
// Both sides throw a shadow: cloth and tin are single faces here, whichever way they look.
shader_type spatial;
render_mode cull_disabled, unshaded;

uniform sampler2D object_state : filter_nearest, repeat_disable;
// Height at which the walls of an object end; out of reach while it stands.
uniform highp sampler2D object_top : filter_nearest, repeat_disable;

// A sheet without any inside goes this far away from the light instead (AWAY in s12_far.py).
const float AWAY = 0.09;

void vertex() {
	int row = int(UV2.x + 0.5);
	ivec2 at = ivec2(row & 127, row >> 7);
	// Behind the real walls, so that these do not shade themselves.
	float inside = float(int(round(UV2.y)) >> 14) * 0.01;
	VERTEX -= NORMAL * inside + INV_VIEW_MATRIX[2].xyz * max(AWAY - 0.65 * inside, 0.0);
	// What has gone throws none, and a ruin throws its own (StructureBuilder).
	if (texelFetch(object_state, at, 0).g > 0.5 || texelFetch(object_top, at, 0).r < 1e5) {
		VERTEX = vec3(0.0, -1e5, 0.0);
	}
}

void fragment() {
	ALBEDO = vec3(0.0);
}
