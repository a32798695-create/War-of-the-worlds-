// Shared by the sky and the cloud dome: scattering tables, dome mapping, noise.

const float SKY_PI = 3.14159265;
// Smaller than Earth, so cloud decks curve down to the horizon within 45 km.
const float PLANET_RADIUS = 1200000.0;

uniform sampler3D sky_rayleigh : repeat_disable, filter_linear;
uniform sampler3D sky_mie : repeat_disable, filter_linear;
// Unit vector towards the sun, and its elevation as a table coordinate.
uniform vec3 sun_direction = vec3(0.0, 0.5, 0.86);
uniform float sun_slice = 0.5;
// The moon lights the night sky through the same tables.
uniform vec3 moon_direction = vec3(0.0, 0.5, -0.86);
uniform float moon_slice = 0.5;
uniform float moon_gain = 0.0;
// Overall brightness of sunlight, and how much haze hangs in the air.
uniform float sun_power = 8.0;
uniform float haze = 1.0;
uniform vec3 sky_tint = vec3(1.0);
// Strange light low along the horizon after a rising. White means none.
uniform vec3 rim_tint = vec3(1.0);

// Hemisphere <-> square, octahedral. Even texel density from zenith to horizon.
vec2 dome_encode(vec3 d) {
	d.y = max(d.y, 0.0);
	d /= abs(d.x) + d.y + abs(d.z);
	return vec2(d.x + d.z, d.x - d.z) * 0.5 + 0.5;
}

vec3 dome_decode(vec2 uv) {
	vec2 q = uv * 2.0 - 1.0;
	vec2 p = vec2(q.x + q.y, q.x - q.y) * 0.5;
	return normalize(vec3(p.x, max(1.0 - abs(p.x) - abs(p.y), 0.0), p.y));
}

float henyey(float nu, float g) {
	float k = 1.0 + g * g - 2.0 * g * nu;
	return (1.0 - g * g) / (4.0 * SKY_PI * k * sqrt(k));
}

float interleaved_noise(vec2 pixel) {
	return fract(52.9829189 * fract(dot(pixel, vec2(0.06711056, 0.00583715))));
}

vec3 scatter_from(vec3 dir, vec3 light, float slice, float haze_amount) {
	float elevation = asin(clamp(dir.y, 0.0, 1.0));
	float v = sqrt(elevation / (SKY_PI * 0.5));
	vec2 a = dir.xz;
	vec2 b = light.xz;
	float c = dot(a, b) / max(sqrt(dot(a, a) * dot(b, b)), 1e-6);
	float u = acos(clamp(c, -1.0, 1.0)) / SKY_PI;
	vec3 at = vec3((u * 31.0 + 0.5) / 32.0, (v * 63.0 + 0.5) / 64.0, (slice * 47.0 + 0.5) / 48.0);
	float nu = dot(dir, light);
	float phase = mix(henyey(nu, 0.76), henyey(nu, 0.93), 0.12) + 0.02 * haze_amount;
	return textureLod(sky_rayleigh, at, 0.0).rgb + textureLod(sky_mie, at, 0.0).rgb * phase * haze_amount;
}

// Clear sky radiance in a direction, without sun disc, clouds or stars.
vec3 clear_sky(vec3 dir) {
	vec3 light = scatter_from(dir, sun_direction, sun_slice, haze) * sun_power;
	if (moon_gain > 0.0) {
		light += scatter_from(dir, moon_direction, moon_slice, haze) * sun_power * moon_gain * vec3(0.72, 0.86, 1.12);
	}
	return light * sky_tint;
}

vec3 rim_light(vec3 air, vec3 dir) {
	return air * mix(vec3(1.0), rim_tint, exp(-max(dir.y, 0.0) * 6.0));
}

// Distance along a ray to a shell `rise` metres above the eye.
float shell_distance(float mu, float eye_altitude, float altitude) {
	float r = PLANET_RADIUS + eye_altitude;
	float b = r * mu;
	float c = (altitude - eye_altitude) * (2.0 * r + altitude - eye_altitude);
	return c / (b + sqrt(max(b * b + c, 0.0)));
}

float altitude_at(float mu, float eye_altitude, float t) {
	return eye_altitude + t * mu + t * t * (1.0 - mu * mu) / (2.0 * (PLANET_RADIUS + eye_altitude));
}
