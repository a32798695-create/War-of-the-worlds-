shader_type spatial;
render_mode blend_add, depth_draw_never, cull_disabled, unshaded, shadows_disabled, skip_vertex_transform, fog_disabled;
// The blue ray: a ribbon between two points that always faces the eye. A white-hot
// core, a sheath that boils along it, and pulses that run from the emitter to the
// target. UV.x goes across, UV.y along.
#include "machine_common.gdshaderinc"

uniform sampler2D noise_map : filter_linear_mipmap, repeat_enable;
uniform vec3 sheath : source_color = vec3(0.13, 0.38, 1.0);
uniform vec3 from = vec3(0.0);
uniform vec3 to = vec3(0.0);
/// 0 off .. 1 full, and half the width of the sheath in metres.
uniform float power = 0.0;
uniform float width = 1.6;
uniform float clock = 0.0;

varying float far;
varying flat float length_m;

void vertex() {
	vec3 way = to - from;
	length_m = length(way);
	vec3 at = from + way * UV.y;
	vec3 eye = CAMERA_POSITION_WORLD - at;
	far = length(eye);
	// Never thinner than a pixel or two, however far away.
	float wide = max(width * mix(0.7, 1.2, UV.y), far * 0.0035);
	at += normalize(cross(way, eye)) * (UV.x * 2.0 - 1.0) * wide;
	VERTEX = (VIEW_MATRIX * vec4(at, 1.0)).xyz;
}

void fragment() {
	float metres = UV.y * length_m;
	float across = UV.x * 2.0 - 1.0;
	float boil = texture(noise_map, vec2(metres * 0.021 - clock * 2.3, across * 0.23 + clock * 0.31)).a;
	float curl = texture(noise_map, vec2(metres * 0.055 - clock * 4.1, across * 0.4 - clock * 0.17)).r;
	float x = abs(across) * (1.0 + (boil - 0.5) * 0.7);
	float core = smoothstep(0.17, 0.05, x + (curl - 0.5) * 0.05);
	float glow = pow(max(1.0 - x, 0.0), 2.6);
	float pulse = 0.72 + 0.55 * pow(0.5 + 0.5 * sin(metres * 0.33 - clock * 38.0), 6.0);
	vec3 light = sheath * glow * (0.45 + 0.9 * boil) * pulse + vec3(0.72, 0.88, 1.0) * core * 1.5;
	ALBEDO = min(dither(light * power * smoothstep(1.5, 8.0, far), FRAGCOORD.xy), vec3(2.0)) / EXPOSURE;
}
