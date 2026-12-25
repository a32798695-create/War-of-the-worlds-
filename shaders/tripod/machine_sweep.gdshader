shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled, skip_vertex_transform;
// A wave that runs outwards over the ground: the light of a scan, or the shock of a stomp.
// The mesh is a unit ring: x and z point outwards, UV.x goes round, UV.y from the inside (0)
// to the front (1). UV2.y lifts the outermost row into a low curtain that also shows over
// hedges and between houses.

#include "machine_common.gdshaderinc"
#include "res://shaders/weather/land.gdshaderinc"

/// Metres from the middle to the front, and from the front back to where the light ends.
uniform float front = 10.0;
uniform float depth = 40.0;
/// Height of the curtain at the front, metres.
uniform float curtain = 9.0;
uniform vec3 shine : source_color = vec3(0.25, 0.62, 1.0);
/// Fades the whole wave.
uniform float power = 1.0;
/// How many fine lines there are round the ring, 0 for none.
uniform float ticks = 180.0;

varying vec3 v_at;
varying float v_fade;

void vertex() {
	vec3 middle = MODEL_MATRIX[3].xyz;
	float far = max(front - depth * (1.0 - UV.y), 0.0);
	vec3 world = vec3(middle.x + VERTEX.x * far, 0.0, middle.z + VERTEX.z * far);
	world.y = land_height(world.xz, middle.y) + 0.35 + UV2.y * curtain;
	v_at = vec3(UV.x, UV.y, UV2.y);
	v_fade = power * smoothstep(0.0, 6.0, far);
	vec3 view = (VIEW_MATRIX * vec4(world, 1.0)).xyz;
	// The land is drawn with fewer corners far away: lift the light towards the eye.
	view *= 1.0 - 0.006 - 0.05 / max(-view.z, 6.0);
	VERTEX = view;
}

void fragment() {
	float near = v_at.y * v_at.y;
	// A sharp front, a soft tail, and a grid of fine lines in it like the marks of a gauge.
	float body = near * near * 0.75 + smoothstep(0.90, 1.0, v_at.y) * 1.1;
	float across = abs(fract(v_at.x * ticks) - 0.5) * 2.0;
	float line = ticks > 0.0 ? smoothstep(0.80, 1.0, across) * near * 0.5 : 0.0;
	float rows = smoothstep(0.86, 1.0, abs(fract(v_at.y * 6.0) - 0.5) * 2.0) * near * 0.35;
	float up = 1.0 - v_at.z;
	vec3 light = shine * (body + (line + rows) * step(v_at.z, 0.001)) * up * up * v_fade;
	ALBEDO = dither(light, FRAGCOORD.xy) / EXPOSURE;
}
