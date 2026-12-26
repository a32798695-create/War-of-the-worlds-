// Window panes seen from both sides, mirrors, frosted door glass and the screen of the television.
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, shadows_disabled, diffuse_lambert, specular_schlick_ggx;

#include "interior.gdshaderinc"

global uniform float rain_amount;
uniform float power = 1.0;
// What the television does: 0 off, 1 snow, 2 a notice.
uniform float screen = 0.0;
uniform vec4 movers[64];

varying flat int kind;
varying flat vec3 level;

float hash(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

void vertex() {
	kind = int(CUSTOM1.r * 255.0 + 0.5);
	level = levels[int(CUSTOM1.g * 255.0 + 0.5)].xyz;
	int part = int(CUSTOM1.b * 255.0 + 0.5);
	if (part > 0) {
		vec4 m = movers[part];
		float s = sin(m.w);
		float k = cos(m.w);
		vec3 v = VERTEX - m.xyz;
		VERTEX = m.xyz + vec3(v.x * k + v.z * s, v.y, v.z * k - v.x * s);
		NORMAL = vec3(NORMAL.x * k + NORMAL.z * s, NORMAL.y, NORMAL.z * k - NORMAL.x * s);
	}
}

void fragment() {
	float facing = abs(dot(NORMAL, VIEW));
	float edge = pow(1.0 - facing, 4.0);
	vec3 room = day_light * 0.16 / EXPOSURE + lamp_tint * 0.30 * (level.x + 0.4 * level.y);
	ROUGHNESS = 0.08;
	SPECULAR = 0.5;
	METALLIC = 0.0;
	ALBEDO = vec3(0.0);
	IRRADIANCE = vec4(0.0, 0.0, 0.0, 1.0);
	if (kind == 0) {
		// Clean enough to see through, with a little grime at the edges and runs of rain.
		vec2 q = abs(UV - 0.5) * 2.0;
		float grime = 0.05 + 0.10 * pow(max(q.x, q.y), 6.0);
		ALBEDO = vec3(0.45, 0.47, 0.45);
		RADIANCE = vec4(FRONT_FACING ? day_light * 0.7 / EXPOSURE : room, 1.0);
		ALPHA = clamp(grime + 0.55 * edge, 0.0, 0.8);
	} else if (kind == 1) {
		// A mirror shows a room that is a little darker than the real one.
		vec3 r = reflect(-VIEW, NORMAL);
		float high = dot(r, VIEW_MATRIX[1].xyz);
		float soft = 0.5 + 0.5 * sin(r.x * 5.0 + UV.x * 1.4) * sin(r.z * 4.0 + 1.0);
		vec3 there = room * mix(0.45, 1.25, smoothstep(-0.7, 0.8, high)) * mix(0.7, 1.15, soft);
		EMISSION = there * vec3(0.93, 0.97, 0.95) * EXPOSURE;
		RADIANCE = vec4(room, 1.0);
		ALPHA = 1.0;
	} else if (kind == 2) {
		ALBEDO = vec3(0.55, 0.58, 0.55);
		IRRADIANCE = vec4(room, 1.0);
		RADIANCE = vec4(room, 1.0);
		ROUGHNESS = 0.35;
		ALPHA = 0.62;
	} else {
		ALBEDO = vec3(0.025, 0.028, 0.030);
		RADIANCE = vec4(room * 1.2, 1.0);
		vec2 cell = floor(UV * vec2(150.0, 110.0));
		float tick = floor(TIME * 24.0);
		float snow = hash(cell + vec2(tick * 7.0, tick * 3.0));
		float band = 0.75 + 0.25 * sin(UV.y * 9.0 - TIME * 3.0);
		float on = step(0.5, screen) * step(0.5, power);
		EMISSION = vec3(0.72, 0.80, 0.95) * (0.10 + 0.75 * snow * band) * on * min(0.62 * EXPOSURE, 1.0);
		ALPHA = 1.0;
	}
	FOG = vec4(0.0);
	if (smoke.a > 0.0 && !FRONT_FACING) {
		vec4 before = smoke_before((INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz, CAMERA_POSITION_WORLD);
		float whole = 1.0 - (1.0 - before.a) * (1.0 - ALPHA);
		FOG = vec4(before.rgb, before.a / max(whole, 0.001));
		ALPHA = whole;
	}
}
