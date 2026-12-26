shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled, skip_vertex_transform;
// Light of cars after dark, one MultiMesh for all of it. A lamp is a round shine that faces the eye; what
// it throws on the road lies there as a fan that opens away from the car. COLOR is the light, its alpha
// how dark the day is. custom x = 0: a lamp, and the first column of the instance matrix is its radius.
// custom x = 1: a fan, and the matrix lays it on the road, x across and y along the beam.

#include "res://shaders/tripod/machine_common.gdshaderinc"

varying vec3 shine;
varying vec3 spot;

void vertex() {
	float fan = INSTANCE_CUSTOM.x;
	vec3 middle = (VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz, 1.0)).xyz;
	float far = length(middle);
	float size = length(MODEL_MATRIX[0].xyz);
	// Towards the eye, so that the lamp's own glass does not cut the shine in half.
	vec3 lamp = middle * (1.0 - min(size * 0.6, far * 0.5) / max(far, 0.01)) + vec3(VERTEX.xy, 0.0) * size;
	// A little nearer than the road, so that no bump of it shows through the light.
	vec3 road = (VIEW_MATRIX * MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz * 0.975;
	spot = vec3(VERTEX.xy, fan);
	VERTEX = mix(lamp, road, fan);
	// Somebody who stands inside a shine would see nothing but a white veil.
	shine = COLOR.rgb * COLOR.a * mix(smoothstep(0.3, 3.0, far), 1.0, fan);
}

void fragment() {
	float r = dot(spot.xy, spot.xy);
	float body = max(1.0 - r, 0.0);
	float lamp = (body * body * 0.22 + exp(-r * 34.0) * 1.5) * body;
	float along = spot.y * 0.5 + 0.5;
	float across = spot.x / mix(0.20, 0.96, sqrt(along));
	float beam = max(1.0 - across * across, 0.0);
	float fan = beam * beam * smoothstep(0.0, 0.16, along) * (1.0 - along) * (1.0 - along * 0.6);
	ALBEDO = dither(shine * mix(lamp, fan, spot.z), FRAGCOORD.xy) / EXPOSURE;
}
