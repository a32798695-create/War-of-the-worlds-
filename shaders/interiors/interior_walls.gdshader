// Walls, floors and ceilings of one storey. Light comes from a sheet with a place for every spot of them.
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_lambert, specular_schlick_ggx;

#include "interior.gdshaderinc"

uniform sampler2D light_sheet : filter_linear, repeat_disable;

varying flat lowp vec4 colour_a;
varying flat lowp vec4 colour_b;
varying flat lowp vec4 colour_c;
varying flat vec4 sizes;
varying flat vec4 kinds;
varying flat vec4 level;
varying vec4 window;

void vertex() {
	int code = int(CUSTOM1.r * 255.0 + 0.5);
	int room = int(CUSTOM1.g * 255.0 + 0.5);
	vec4 a = finish[code * 4];
	vec4 b = finish[code * 4 + 1];
	vec4 c = finish[code * 4 + 2];
	sizes = finish[code * 4 + 3];
	colour_a = vec4(a.rgb, 1.0);
	colour_b = vec4(b.rgb, 1.0);
	colour_c = vec4(c.rgb, 1.0);
	kinds = vec4(a.w, b.w, c.w, 0.0);
	level = levels[room];
	VERTEX.y = raised(VERTEX.y);
	window = window_from(room, VERTEX, MODELVIEW_MATRIX);
}

void fragment() {
	vec3 t = texture(pictures, vec3(UV * sizes.x, kinds.x)).rgb;
	vec4 m = texture(reliefs, vec3(UV * sizes.y, kinds.y));
	vec3 albedo = t.r * colour_a.rgb + t.g * colour_b.rgb + t.b * colour_c.rgb;
	vec2 slope = (m.ag * 2.0 - 1.0) * sizes.z;
	vec3 n = NORMAL;
	NORMAL = tilted(n, dFdx(VERTEX), dFdy(VERTEX), dFdx(UV), dFdy(UV), slope);
	vec3 up = VIEW_MATRIX[1].xyz;
	float above = dot(NORMAL - n, up);
	ALBEDO = albedo;
	METALLIC = 0.0;
	ROUGHNESS = clamp(m.r * kinds.z, 0.05, 1.0);
	SPECULAR = 0.35;
	vec3 light = light_of(texture(light_sheet, UV2), level, EXPOSURE) * (0.4 + 0.6 * m.b) * clamp(1.0 + 0.8 * above, 0.4, 1.6);
	IRRADIANCE = vec4(light, 1.0);
	vec3 r = reflect(-VIEW, NORMAL);
	RADIANCE = vec4(light * mix(0.35, 1.0, smoothstep(-0.6, 0.9, dot(r, up))) + sheen(r, window, ROUGHNESS, EXPOSURE), 1.0);
	FOG = vec4(0.0);
	if (smoke.a > 0.0) {
		vec3 place = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
		IRRADIANCE.rgb += from_flames(place, mat3(INV_VIEW_MATRIX) * NORMAL);
		FOG = smoke_before(place, CAMERA_POSITION_WORLD);
	}
}
