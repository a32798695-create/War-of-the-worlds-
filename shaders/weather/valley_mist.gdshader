shader_type spatial;
render_mode unshaded, depth_test_disabled, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled, blend_premul_alpha;
// Mist lying in low ground. Density falls off with height, so the amount along
// each line of sight has an exact answer and needs no marching. Two samples of a
// drifting map break it into banks and wisps.

uniform sampler2D depth_texture : hint_depth_texture, filter_nearest, repeat_disable;
uniform sampler2D banks : repeat_enable, filter_linear_mipmap;
// Light of the whole sky on the mist, and of the sun or moon through it.
uniform vec3 light = vec3(0.3);
uniform vec3 beam = vec3(0.0);
uniform vec3 beam_direction = vec3(0.0, 1.0, 0.0);
uniform float floor_height = 0.0;
uniform float thickness = 20.0;
// Extinction per metre at the floor.
uniform float density = 0.0;
uniform vec2 drift = vec2(0.0);

const float REACH = 7000.0;

void vertex() {
	POSITION = vec4(VERTEX.xy * 2.0, 1.0, 1.0);
}

float henyey(float nu, float g) {
	float d = 1.0 + g * g - 2.0 * g * nu;
	return (1.0 - g * g) / (12.566 * d * sqrt(d));
}

float bank(vec2 p, float lod) {
	vec4 wide = textureLod(banks, (p - drift) / 5200.0, lod);
	vec4 fine = textureLod(banks, (p - drift * 1.3) / 1150.0 + 0.37, lod);
	return smoothstep(0.30, 0.78, wide.g * 0.62 + fine.r * 0.38);
}

void fragment() {
	float depth = textureLod(depth_texture, SCREEN_UV, 0.0).r;
	vec4 v = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, depth, 1.0);
	vec3 to = (INV_VIEW_MATRIX * vec4(v.xyz / v.w, 0.0)).xyz;
	float len = length(to);
	vec3 dir = to / max(len, 0.001);
	// The air right in front of the eye stays clear.
	float start = min(len, 9.0);
	vec3 from = CAMERA_POSITION_WORLD + dir * start;
	len = min(len - start, REACH);
	float y0 = max((from.y - floor_height) / thickness, -1.2);
	float k = dir.y / thickness;
	if (k < 0.0) {
		// Stop where the ground must be, or the sum would run away.
		len = min(len, (y0 + 1.6) / -k);
	}
	float path = abs(k * len) < 0.001 ? len : (1.0 - exp(-k * len)) / k;
	float optical = density * exp(-y0) * path;
	// Look for the banks where the line of sight still runs through the mist, and
	// let them average out far away, or they would stand on the horizon as bars.
	float reach = min(len, thickness * 1.3 / max(abs(dir.y), 0.0004));
	float near_ = bank(from.xz + dir.xz * min(reach * 0.35, 90.0), 0.0);
	float far_ = bank(from.xz + dir.xz * reach * 0.8, clamp(log2(reach / 900.0), 0.0, 4.0));
	far_ = mix(far_, 0.42, smoothstep(700.0, 3200.0, reach));
	optical *= 0.30 + 1.15 * mix(near_, far_, 0.6);
	float amount = 1.0 - exp(-optical);
	float nu = dot(dir, beam_direction);
	vec3 color = light + beam * (henyey(nu, 0.72) * 1.4 + 0.05);
	ALBEDO = color * amount;
	ALPHA = amount;
}
