shader_type spatial;
render_mode blend_add, depth_draw_never, cull_disabled, unshaded, shadows_disabled, skip_vertex_transform, fog_disabled;
// The blue ray: a ribbon between two points that always faces the eye. A white-hot
// core, a sheath that boils along it, packets of light that race from the emitter to
// the target and swell it, and two arcs that leap out of it and strike another way
// many times a second. UV.x goes across, UV.y along.
#include "machine_common.gdshaderinc"

uniform sampler2D noise_map : filter_linear_mipmap, repeat_enable;
uniform vec3 sheath : source_color = vec3(0.13, 0.38, 1.0);
uniform vec3 from = vec3(0.0);
uniform vec3 to = vec3(0.0);
/// 0 off .. 1 full, and half the width of the sheath in metres.
uniform float power = 0.0;
uniform float width = 1.6;
uniform float clock = 0.0;
/// Counts how often the arcs have struck anew.
uniform float beat = 0.0;

// The ribbon is so many times broader than the sheath: room for the arcs.
const float ROOM = 2.6;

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
	at += normalize(cross(way, eye)) * (UV.x * 2.0 - 1.0) * wide * ROOM;
	VERTEX = (VIEW_MATRIX * vec4(at, 1.0)).xyz;
}

// The light of one arc. It hangs on both ends of the ray and is a pixel wide at least.
float arc(float metres, float across, float seed, float ends, float pixel) {
	float jump = fract(seed + beat * (0.37 + 0.21 * seed));
	vec4 bend = textureLod(noise_map, vec2(metres * 0.016 + jump - clock * 0.35, jump * 0.7 + 0.13), 4.0);
	float kink = textureLod(noise_map, vec2(metres * 0.05 - jump, jump * 0.31 + 0.6), 3.0).a;
	float away = across - ((bend.r - 0.5) * 8.0 + (kink - 0.43) * 1.1) * ends;
	float thick = max(0.03, pixel);
	return thick * thick / (away * away + thick * thick) * smoothstep(0.34, 0.62, bend.b);
}

void fragment() {
	float metres = UV.y * length_m;
	float across = (UV.x * 2.0 - 1.0) * ROOM;
	float boil = texture(noise_map, vec2(metres * 0.021 - clock * 2.3, across * 0.23 + clock * 0.31)).a;
	float curl = texture(noise_map, vec2(metres * 0.055 - clock * 4.1, across * 0.4 - clock * 0.17)).r;
	float packet = pow(0.5 + 0.5 * sin(metres * 0.33 - clock * 38.0 + boil * 2.0), 6.0);
	float x = abs(across) * (1.0 + (boil - 0.5) * 0.9) / (0.75 + 0.5 * packet);
	float core = smoothstep(0.15, 0.03, x + (curl - 0.5) * 0.09);
	float glow = pow(max(1.0 - x, 0.0), 2.6);
	vec3 light = sheath * glow * (0.35 + boil) * (0.6 + 0.9 * packet) + vec3(0.72, 0.88, 1.0) * core * (1.1 + 0.7 * packet);
	float ends = smoothstep(0.0, 0.05, UV.y) * smoothstep(1.0, 0.94, UV.y);
	float pixel = fwidth(across);
	float arcs = arc(metres, across, 0.0, ends, pixel) + arc(metres, across, 0.5, ends, pixel);
	light += vec3(0.30, 0.55, 1.0) * arcs * smoothstep(ROOM, ROOM * 0.85, abs(across));
	ALBEDO = min(dither(light * power * smoothstep(1.5, 8.0, far), FRAGCOORD.xy), vec3(2.0)) / EXPOSURE;
}
