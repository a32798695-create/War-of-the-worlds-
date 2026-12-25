// Skin and cloth of the people close by. One material for everybody.
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_lambert, specular_schlick_ggx;

#include "civ_paint.gdshaderinc"
#include "civ_face.gdshaderinc"

uniform sampler2DArray albedo_layers : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2DArray detail_layers : filter_linear_mipmap, repeat_disable;
global uniform float wetness;
global uniform float night_factor;

varying flat lowp vec3 tint;
varying flat lowp vec3 tint_two;
varying flat vec3 look;

void vertex() {
	int zone = int(CUSTOM0.y * 255.0 + 0.5);
	int person = int(civ_person + 0.5);
	tint = zone == 0 ? vec3(1.0) : zone_color(zone, person);
	int second = int(CUSTOM0.z * 255.0 + 0.5);
	tint_two = second == 0 ? tint : zone_color(second, person);
	look = vec3(CUSTOM0.x * 255.0, CUSTOM0.w, zone == 5 ? 1.0 : 0.0);
	move_face(CUSTOM1, NORMAL, TANGENT, BINORMAL, VERTEX, UV);
}

void fragment() {
	float layer = floor(look.x + 0.5);
	lowp vec3 color = texture(albedo_layers, vec3(UV, layer)).rgb;
	lowp vec4 detail = texture(detail_layers, vec3(UV, layer));
	color *= mix(tint, tint_two, detail.a);
	lowp float open = detail.b;
	// Creases stay dark, also in direct light.
	ALBEDO = color * (0.55 + 0.45 * open);
	mediump vec2 bend = detail.rg * 2.0 - 1.0;
	NORMAL = normalize(TANGENT * bend.x + BINORMAL * bend.y + NORMAL * sqrt(max(1.0 - dot(bend, bend), 0.06)));
	lowp float wet = wetness * (1.0 - look.z * 0.6);
	ROUGHNESS = mix(look.y, look.y * 0.55, wet);
	ALBEDO *= 1.0 - 0.3 * wet * (1.0 - look.z);
	// Dry cloth has no gloss at its edge: a light behind somebody would draw them round with white wire.
	SPECULAR = mix(0.15, 0.27, max(look.z, wet));
	// Seen along its surface, skin would mirror the bright sky: a pale line along the jaw of a dark face in the shade.
	SPECULAR *= smoothstep(0.0, 0.5, dot(NORMAL, VIEW));
	AO = open * (1.0 - civ_dim);
	AO_LIGHT_AFFECT = 0.25;
	// Blood under the skin: light leaks a little round the edge. The engine gives it to the whole side
	// turned away, which by lamplight would be all there is to see of it.
	BACKLIGHT = look.z * color * vec3(0.30, 0.11, 0.07) * (1.0 - 0.8 * night_factor);
}
