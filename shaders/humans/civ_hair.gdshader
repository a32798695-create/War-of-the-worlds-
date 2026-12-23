// Hair cards of the people close by.
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_lambert, specular_schlick_ggx;

#include "civ_paint.gdshaderinc"
#include "civ_face.gdshaderinc"

uniform sampler2DArray hair_layers : source_color, filter_linear_mipmap, repeat_disable;

varying flat lowp vec3 tint;
varying flat float layer;

void vertex() {
	tint = zone_color(6, int(civ_person + 0.5));
	layer = floor(CUSTOM0.x * 255.0 + 0.5);
}

void fragment() {
	lowp vec4 strand = texture(hair_layers, vec3(UV, layer));
	ALBEDO = strand.rgb * tint;
	// Smaller copies of the picture lose thin strands; win them back.
	mediump float size = float(textureSize(hair_layers, 0).x);
	mediump vec2 dx = dFdx(UV * size);
	mediump vec2 dy = dFdy(UV * size);
	mediump float level = max(0.0, 0.5 * log2(max(dot(dx, dx), dot(dy, dy))));
	ALPHA = clamp(strand.a * (1.0 + level * 0.25), 0.0, 1.0);
	ALPHA_SCISSOR_THRESHOLD = 0.5;
	ALPHA_ANTIALIASING_EDGE = 0.3;
	ALPHA_TEXTURE_COORDINATE = UV * size;
	NORMAL = normalize(FRONT_FACING ? NORMAL : -NORMAL);
	ROUGHNESS = 0.55;
	SPECULAR = 0.4;
}
