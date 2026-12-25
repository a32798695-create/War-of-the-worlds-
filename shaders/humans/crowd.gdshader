// Everybody who is not close by. An instance is no transform but a small record that is only written when the
// person decides something; this shader works out where they are now, how far their step is, and poses them
// from the bone picture. Clip changes are blended here.
//
// Record (rows of the instance matrix, then colour and custom data):
//   from x, y, z, yaw | to x, y, z, yaw | start, seconds, person, old clip + 64 * clip
//   old offset, old rate, offset, rate | clip change time, head turn, head lift, share of the
//   sky's light that is missing where they are (indoors)
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_lambert, specular_schlick_ggx, skip_vertex_transform;

#include "crowd_pose.gdshaderinc"

// Metres by which a figure is thinner than usual: those that only throw shadows must not shade themselves.
uniform highp float thinner = 0.0;

varying lowp vec4 shade;

void vertex() {
	vec3 place;
	vec3 facing;
	vec4 paint;
	int person = crowd_vertex(MODEL_MATRIX, COLOR, INSTANCE_CUSTOM, VERTEX.xy, place, facing, paint);
	VERTEX = (VIEW_MATRIX * vec4(place - facing * thinner, 1.0)).xyz;
	NORMAL = (VIEW_MATRIX * vec4(facing, 0.0)).xyz;
	shade = vec4(crowd_color(person, paint), 1.0 - INSTANCE_CUSTOM.w);
}

void fragment() {
	ALBEDO = shade.rgb;
	AO = shade.a;
	NORMAL = normalize(NORMAL);
	ROUGHNESS = 0.85;
	SPECULAR = 0.15;
}
