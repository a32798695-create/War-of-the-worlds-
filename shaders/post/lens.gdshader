shader_type canvas_item;
render_mode blend_premul_alpha, unshaded;
// What the eye itself adds: soft corners, a breath of grain, the blue-white
// burn of the beam, water over the face. Blended straight on, no screen copy.

uniform float vignette = 0.28;
uniform float grain = 0.030;
// 0..1 exposure to the beam, and 0..1 the last dissolve into light.
uniform float burn = 0.0;
uniform float dissolve = 0.0;
uniform float underwater = 0.0;
// Eyes closing: 1 is black. Used for fades between scenes.
uniform float shut = 0.0;
uniform float clock = 0.0;
uniform float aspect = 1.78;

float hash(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

float soft(vec2 p) {
	vec2 i = floor(p);
	vec2 f = p - i;
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + 1.0), f.x), f.y);
}

void fragment() {
	vec2 at = (UV * 2.0 - 1.0) * vec2(mix(1.0, aspect / 1.78, 0.6), 1.0);
	float edge = dot(at, at);
	vec3 add = vec3(0.0);
	float cover = 0.0;

	// Corners fall off the way a lens does, as the fourth power of the angle.
	float corner = 1.0 - 1.0 / pow(1.0 + edge * 0.30, 2.0);
	cover = corner * vignette;

	// Grain, stronger in the dark because it covers rather than adds.
	float g = hash(FRAGCOORD.xy + fract(clock * 7.31) * 511.0) + hash(FRAGCOORD.xy * 1.37 + fract(clock * 3.17) * 253.0) - 1.0;
	add += max(g, 0.0) * grain * 0.55;
	cover = 1.0 - (1.0 - cover) * (1.0 - max(-g, 0.0) * grain * 1.6);

	if (underwater > 0.0) {
		float sway = soft(UV * vec2(3.0, 5.0) + vec2(clock * 0.35, clock * 0.2));
		float a = underwater * (0.55 + 0.2 * sway);
		add = mix(add, vec3(0.020, 0.065, 0.062), a);
		cover = 1.0 - (1.0 - cover) * (1.0 - a);
	}

	if (burn > 0.0 || dissolve > 0.0) {
		// Light eats in from the edges in rising threads.
		vec2 q = UV * vec2(9.0 * aspect, 5.0) + vec2(0.0, clock * 1.6);
		float threads = soft(q) * 0.6 + soft(q * 2.7 + 7.0) * 0.4;
		float reach = burn * 1.25 + dissolve * 2.4;
		float b = smoothstep(1.35 - reach, 2.1 - reach * 0.8, sqrt(edge) * 0.95 + threads * 0.55);
		b = clamp(b * (0.35 + 0.65 * burn) + burn * burn * 0.30 + dissolve * dissolve, 0.0, 1.0);
		vec3 light = mix(vec3(0.42, 0.66, 1.0), vec3(0.93, 0.97, 1.0), clamp(b * b + dissolve * 0.5, 0.0, 1.0));
		add = mix(add, light, b);
		cover = 1.0 - (1.0 - cover) * (1.0 - b);
	}
	add *= 1.0 - shut;
	cover = max(cover, shut);
	COLOR = vec4(add, cover);
}
