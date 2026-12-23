// Shared by the ground of an emergence and the marks around it. One clock drives
// everything; MachineGround sets these for both materials.
#include "res://shaders/tripod/machine_common.gdshaderinc"

const float HOLE = 24.0;
const vec3 EMBER = vec3(1.0, 0.27, 0.045);
const vec3 FURNACE = vec3(0.16, 0.44, 1.0);

/// Seconds into the rise: -180..0 is the wait, below that the lightning.
uniform float now = -1000.0;
/// Strikes so far, and seconds since the last one.
uniform float strikes = 0.0;
uniform float since = 100.0;
/// How far the fissures have come, 0 centre .. 1 the bites, and how hot they are.
uniform float front = 0.0;
uniform float ember = 0.0;
/// Shaking of the ground, metres.
uniform float tremor = 0.0;
/// How far the edge of the crater has been pushed up, metres.
uniform float rim = 0.0;
/// Height of the undisturbed ground above the site, every two metres.
uniform sampler2D height_map : filter_linear, repeat_disable;
/// xy world position of the first texel, z texels per metre / size, w half a texel.
uniform vec4 height_frame = vec4(0.0, 0.0, 1.0, 0.0);
/// World x and z of the site, cosine and sine of its yaw.
uniform vec4 site = vec4(0.0, 0.0, 1.0, 0.0);
/// R nearness to a fissure, G when it opens, B nearness to a fused streak, A its strike.
uniform sampler2D marks_map : filter_linear_mipmap, repeat_disable;
/// R soft, G fine, B cells, A ridges.
uniform sampler2D noise_map : filter_linear_mipmap, repeat_enable;

float land(vec2 xz) {
	return textureLod(height_map, (xz - height_frame.xy) * height_frame.z + height_frame.w, 0.0).r;
}

// The terrain outside the hole rises like this, see WorldScars.profile().
float rim_height(float r) {
	float f = clamp((1.6 - r / HOLE) / 0.6, 0.0, 1.0);
	return rim * f * f;
}

vec2 to_site(vec2 xz) {
	vec2 d = xz - site.xy;
	return vec2(d.x * site.z - d.y * site.w, d.x * site.w + d.y * site.z);
}

vec2 from_site(vec2 at) {
	return site.xy + vec2(at.x * site.z + at.y * site.w, at.y * site.z - at.x * site.w);
}

// How badly the soil is burnt, 0..1. The scorch grows with the strikes. Its border is
// broken at two scales, big lobes and small tongues, and thins out over many metres.
float scorch(vec2 at, vec4 near_crack) {
	float around = atan(at.y, at.x) * (3.0 / 6.2831853);
	float lobe = textureLod(noise_map, vec2(around, 0.37), 3.0).r;
	vec2 tongue = texture(noise_map, at * 0.061).rg;
	float grain = texture(noise_map, at * 0.29).g;
	float reach = mix(5.0, 47.0, pow(clamp(strikes / 26.0, 0.0, 1.0), 0.7)) * (0.55 + 0.90 * lobe);
	float burn = 1.18 - length(at) / reach + (tongue.x - 0.5) * 1.15 + (tongue.y - 0.5) * 0.45;
	// Arms of burnt grass follow the open cracks beyond the rest.
	burn = max(burn, near_crack.z * 1.25 - 0.25 + (tongue.x - 0.5) * 0.6);
	// Thinning grass: single burnt tufts between green ones.
	return smoothstep(0.0, 0.62, burn + (grain - 0.5) * 0.85) * step(0.5, strikes);
}

// Burnt turf: charcoal with brown earth and paler ash in it, never plain black.
vec3 burnt(vec2 at) {
	vec4 ash = texture(noise_map, at * 0.113 + 0.31);
	vec3 tone = mix(vec3(0.026, 0.021, 0.017), vec3(0.082, 0.064, 0.047), smoothstep(0.30, 0.72, ash.r));
	return mix(tone, vec3(0.150, 0.140, 0.128), smoothstep(0.62, 0.86, ash.g * 0.6 + ash.r * 0.45) * 0.55);
}

// Fissures and fused streaks at a point of the site: x open gap, y fire inside,
// z charred soil beside it, w fused glass.
vec4 crack_state(vec2 at, out float glass_heat) {
	vec4 m = texture(marks_map, at / 120.0 + 0.5);
	float behind = front - m.g;
	float width = smoothstep(0.0, 0.08, behind) * (0.12 + 0.33 * clamp(behind * 2.2, 0.0, 1.0));
	float inside = (m.r - 1.0 + width) / max(width, 0.01);
	float blur = max(fwidth(m.r) / max(width, 0.03), 0.10);
	float gap = smoothstep(-blur, blur, inside) * step(0.004, width);
	// The fire lies at different depths: hot spots, dull stretches, dark ones.
	vec4 coal = texture(noise_map, at * 0.047 + vec2(0.0, now * 0.006));
	float heat = smoothstep(0.36, 0.74, coal.r * 0.72 + coal.g * 0.28) * (0.55 + 0.9 * coal.a);
	float fire = gap * pow(clamp(inside * 1.5, 0.0, 1.0), 1.4) * ember * (0.05 + 1.25 * heat) * smoothstep(1.02, 0.35, m.g);
	float soot = smoothstep(0.0, 0.55, m.r) * smoothstep(0.0, 0.05, behind);
	float age = strikes - m.a * 26.0;
	float glass = smoothstep(0.30, 0.62, m.b) * step(0.0, age);
	glass_heat = glass * exp(-max(age - 1.0, 0.0) * 1.1 - since * 0.75) * smoothstep(0.35, 0.8, m.b);
	return vec4(gap, fire, soot, glass);
}
