// Shared by every machine shader: the project-wide weather globals.
global uniform float wetness;
global uniform float rain_amount;
global uniform float storm_darkness;
global uniform float night_factor;
global uniform vec4 lightning_flash;
global uniform vec2 wind_direction;
global uniform float wind_strength;
global uniform float wind_phase;

// The phone's picture stores light in steps that show in dark gradients. This adds
// half a step of noise; `amount` is the light it is added to.
vec3 dither(vec3 amount, vec2 pixel) {
	float grain = fract(52.9829189 * fract(dot(pixel, vec2(0.06711056, 0.00583715)))) - 0.5;
	return max(amount + grain * 0.0042 * clamp(amount * 220.0, 0.0, 1.0), 0.0);
}
