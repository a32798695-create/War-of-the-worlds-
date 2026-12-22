// What both kinds of valley mist share: the light in it and its banks.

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

float henyey(float nu, float g) {
	float d = 1.0 + g * g - 2.0 * g * nu;
	return (1.0 - g * g) / (12.566 * d * sqrt(d));
}

vec3 mist_color(vec3 dir) {
	return (light + beam * (henyey(dot(dir, beam_direction), 0.72) * 1.4 + 0.05)) / EXPOSURE;
}
