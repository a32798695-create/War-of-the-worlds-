shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled, skip_vertex_transform;
// Round light that faces the eye: lamp glass, muzzle, impact, the pit's furnace.
// One MultiMesh for all of them. The first column of the instance matrix is the
// radius, colour is light. custom x pulls it towards the eye so that the thing it
// belongs to does not cut it in half; custom y = 1 lays it flat on the ground.

#include "machine_common.gdshaderinc"

varying vec3 shine;

void vertex() {
	float size = length(MODEL_MATRIX[0].xyz);
	vec3 eye = (VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz, 1.0)).xyz;
	float distance_to_eye = length(eye);
	eye *= 1.0 - min(size * INSTANCE_CUSTOM.x, distance_to_eye * 0.5) / max(distance_to_eye, 0.01);
	vec3 away = normalize(CAMERA_POSITION_WORLD - MODEL_MATRIX[3].xyz);
	float squash = mix(1.0, abs(away.y) * 0.94 + 0.06, INSTANCE_CUSTOM.y);
	VERTEX = eye + vec3(VERTEX.x, VERTEX.y * squash, 0.0) * size;
	// Somebody who stands inside a glow would see nothing but a white veil.
	shine = COLOR.rgb * COLOR.a * smoothstep(0.3, 3.0, distance_to_eye) * mix(0.12, 1.0, smoothstep(0.2, 1.5, distance_to_eye / size));
}

void fragment() {
	vec2 q = UV * 2.0 - 1.0;
	float r = dot(q, q);
	float body = max(1.0 - r, 0.0);
	ALBEDO = dither(shine * (body * body * 0.35 + exp(-r * 26.0) * 1.4) * body, FRAGCOORD.xy) / EXPOSURE;
}
