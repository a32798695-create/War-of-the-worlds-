shader_type sky;
render_mode disable_fog;
// The sky itself: scattering, sun, moon, stars and high cloud at full
// resolution, over it the cloud pictures SkyDome has finished. Two pictures are
// blended, each moved to where its clouds are now, so slow updates never show.

#include "sky_common.gdshaderinc"

uniform sampler2D dome_a : repeat_disable, filter_linear;
uniform sampler2D dome_b : repeat_disable, filter_linear;
uniform sampler2D aux_a : repeat_disable, filter_linear;
uniform sampler2D aux_b : repeat_disable, filter_linear;
uniform float dome_blend = 1.0;
// Movement since each picture: xyz eye, then xz wind drift and storm turn.
uniform vec3 eye_moved_a = vec3(0.0);
uniform vec3 eye_moved_b = vec3(0.0);
uniform vec3 carried_a = vec3(0.0);
uniform vec3 carried_b = vec3(0.0);
uniform vec3 eye = vec3(0.0);
uniform vec3 storm_center = vec3(0.0);
uniform float storm_core = 0.0;

uniform sampler2D cirrus_map : repeat_enable, filter_linear_mipmap;
uniform float cirrus_amount = 0.3;
uniform vec2 cirrus_drift = vec2(0.0);
uniform vec3 cirrus_light = vec3(1.0);
uniform vec3 cirrus_ambient = vec3(0.2);

uniform vec3 sun_disc_light = vec3(1.0);
uniform sampler2D moon_map : repeat_enable, filter_linear_mipmap, source_color;
uniform float moon_light = 0.0;
uniform float stars_gain = 0.0;
uniform mat3 star_rotation;
uniform float clock = 0.0;

// xyz position, w strength of the strike being drawn right now.
uniform vec4 flash = vec4(0.0);
uniform vec3 flash_color = vec3(0.72, 0.82, 1.0);
// 1 when the flash is inside the storm core the dome was drawn for.
uniform float flash_in_core = 0.0;
uniform vec3 ground_color = vec3(0.08, 0.08, 0.06);
// Under closed cloud the air shows filtered sunlight, not the blue of the sky.
uniform float air_grey = 0.0;

const float SUN_RADIUS = 0.0062;
const float MOON_RADIUS = 0.0135;

float hash21(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

vec3 star_field(vec3 dir, float pixel) {
	vec3 d = star_rotation * dir;
	vec3 a = abs(d);
	// Cube faces keep the density even and give stable cells.
	vec2 uv;
	float face;
	if (a.x > a.y && a.x > a.z) {
		uv = d.yz / a.x;
		face = d.x > 0.0 ? 1.0 : 2.0;
	} else if (a.y > a.z) {
		uv = d.xz / a.y;
		face = d.y > 0.0 ? 3.0 : 4.0;
	} else {
		uv = d.xy / a.z;
		face = d.z > 0.0 ? 5.0 : 6.0;
	}
	vec3 total = vec3(0.0);
	float squash = 1.0 / sqrt(1.0 + dot(uv, uv));
	for (int layer = 0; layer < 2; layer++) {
		float cells = layer == 0 ? 26.0 : 74.0;
		vec2 g = uv * cells;
		vec2 id = floor(g) + face * 131.0 + float(layer) * 977.0;
		vec2 at = vec2(hash21(id), hash21(id + 71.7)) * 0.8 + 0.1;
		float size = hash21(id + 13.1);
		// Real skies: three times as many stars for every step down in brightness.
		float bright = (layer == 0 ? 0.0052 : 0.0017) * pow(1.0006 - size, -0.8);
		float away = length(fract(g) - at) / cells * squash;
		float width = max(pixel * 0.8, 0.00045);
		float spot = exp(-away * away / (width * width)) * min(1.0, 0.0000012 / (width * width));
		float twinkle = 0.78 + 0.22 * sin(clock * (2.0 + 5.0 * hash21(id + 5.5)) + 40.0 * size);
		vec3 tint = mix(vec3(1.0, 0.80, 0.62), vec3(0.70, 0.82, 1.0), hash21(id + 31.9));
		total += tint * bright * spot * twinkle;
	}
	// The band of our galaxy.
	float lane = dot(d, normalize(vec3(0.35, 0.62, 0.70)));
	float along = atan(d.z, d.x) * 0.5;
	float grain = textureLod(cirrus_map, vec2(along, lane * 0.8), 2.0).b;
	float dust = textureLod(cirrus_map, vec2(along * 1.7 + 0.3, lane * 1.6 + 0.2), 1.0).a;
	float band = exp(-lane * lane * 26.0) * (0.35 + 0.65 * grain) * (1.0 - 0.75 * dust * exp(-lane * lane * 110.0));
	return total + vec3(0.62, 0.68, 0.86) * band * 0.011;
}

vec4 moon_disc(vec3 dir) {
	vec3 f = moon_direction;
	vec3 right = normalize(cross(vec3(0.0, 1.0, 0.0), f));
	vec3 up = cross(f, right);
	vec2 p = vec2(dot(dir, right), dot(dir, up)) / MOON_RADIUS;
	float r2 = dot(p, p);
	if (r2 > 1.0 || dot(dir, f) < 0.0) {
		return vec4(0.0);
	}
	vec3 n = normalize(right * p.x + up * p.y - f * sqrt(1.0 - r2));
	vec2 uv = vec2(atan(p.x, sqrt(1.0 - r2)) / (2.0 * SKY_PI) + 0.31, acos(clamp(p.y, -1.0, 1.0)) / SKY_PI);
	vec4 map = textureLod(moon_map, uv, 0.0);
	float slope = textureLod(moon_map, uv + vec2(0.0016, 0.0), 0.0).a - map.a;
	float lit = smoothstep(-0.02, 0.30, dot(n, sun_direction) - slope * 1.6);
	float edge = smoothstep(1.0, 0.94, sqrt(r2));
	return vec4(map.rgb * (lit + 0.012), edge);
}

vec4 high_cloud(vec3 dir, vec3 sky_color) {
	float t = shell_distance(max(dir.y, 0.004), eye.y, 8600.0);
	vec2 p = (eye.xz + dir.xz * t - cirrus_drift);
	float spread = clamp(log2(t / 14000.0), 0.0, 5.0);
	vec4 a = textureLod(cirrus_map, p / 46000.0, spread);
	vec4 b = textureLod(cirrus_map, vec2(p.x * 0.8 + p.y * 0.6, p.y * 0.8 - p.x * 0.6) / 19000.0, spread);
	float veil = smoothstep(1.0 - cirrus_amount, 1.55 - cirrus_amount * 0.5, a.r * 0.62 + a.a * 0.42 + (b.r - 0.5) * 0.3);
	float ripples = (b.g * b.g * 0.7 + 0.15) * smoothstep(0.80 - cirrus_amount * 0.35, 1.10, a.b * 0.8 + a.r * 0.3) * 0.5;
	float amount = clamp(veil * 0.75 + ripples * cirrus_amount, 0.0, 0.85);
	float nu = dot(dir, sun_direction);
	vec3 lit = cirrus_light * (0.10 + 0.9 * henyey(nu, 0.62)) + cirrus_ambient;
	float clear_air = exp(-t / 95000.0);
	return vec4(mix(sky_color, lit, clear_air), amount * smoothstep(0.0, 0.06, dir.y));
}

// Four taps half a texel apart: hides what is left of the march's dither.
vec4 smooth_tap(sampler2D picture, vec2 uv) {
	vec2 h = 0.5 / vec2(textureSize(picture, 0));
	return (textureLod(picture, uv + h, 0.0) + textureLod(picture, uv - h, 0.0)
			+ textureLod(picture, uv + vec2(h.x, -h.y), 0.0) + textureLod(picture, uv + vec2(-h.x, h.y), 0.0)) * 0.25;
}

// Where in a picture the cloud now in this direction was drawn.
vec2 dome_lookup(vec3 dir, float far, vec3 moved, vec3 carried) {
	vec3 p = dir * far + moved;
	p.xz -= carried.xy;
	vec2 rel = p.xz + eye.xz - moved.xz - storm_center.xz;
	float turn = carried.z * storm_core * exp(-dot(rel, rel) / 12960000.0);
	float c = cos(turn);
	float s = sin(turn);
	p.xz += mat2(vec2(c, -s), vec2(s, c)) * rel - rel;
	return dome_encode(normalize(vec3(p.x, max(p.y, 0.002 * far), p.z)));
}

void sky() {
	vec3 dir = EYEDIR;
	vec3 up_dir = normalize(vec3(dir.x, max(dir.y, 0.0012), dir.z));
	vec3 sky_color = clear_sky(up_dir);
	sky_color = mix(sky_color, vec3(dot(sky_color, vec3(0.2126, 0.7152, 0.0722))), air_grey);
	sky_color = rim_light(sky_color, up_dir);
	vec3 color = sky_color;
	float below = smoothstep(0.0, -0.10, dir.y);

	if (!AT_CUBEMAP_PASS) {
		if (stars_gain > 0.001) {
			float pixel = length(fwidth(EYEDIR));
			color += star_field(up_dir, pixel) * stars_gain * smoothstep(0.0, 0.14, dir.y);
		}
		if (moon_light > 0.0 && moon_direction.y > -0.05) {
			vec4 disc = moon_disc(dir);
			color = mix(color, color * 0.5 + disc.rgb * moon_light, disc.a);
		}
	}
	if (cirrus_amount > 0.0) {
		vec4 c = high_cloud(up_dir, sky_color);
		color = mix(color, c.rgb, c.a);
	}

	vec2 uv = dome_encode(up_dir);
	vec4 near = textureLod(aux_b, uv, 0.0);
	float far = max(near.b * 40000.0, 900.0);
	vec2 uv_b = dome_lookup(up_dir, far, eye_moved_b, carried_b);
	vec4 cloud = AT_CUBEMAP_PASS ? textureLod(dome_b, uv_b, 0.0) : smooth_tap(dome_b, uv_b);
	vec4 aux = textureLod(aux_b, uv_b, 0.0);
	if (dome_blend < 1.0) {
		vec2 uv_a = dome_lookup(up_dir, far, eye_moved_a, carried_a);
		cloud = mix(AT_CUBEMAP_PASS ? textureLod(dome_a, uv_a, 0.0) : smooth_tap(dome_a, uv_a), cloud, dome_blend);
		aux = mix(textureLod(aux_a, uv_a, 0.0), aux, dome_blend);
	}

	if (!AT_CUBEMAP_PASS) {
		float away = acos(clamp(dot(dir, sun_direction), -1.0, 1.0)) / SUN_RADIUS;
		if (away < 1.4) {
			float rim = sqrt(max(1.0 - away * away, 0.0));
			float disc = smoothstep(1.06, 0.97, away) * (0.42 + 0.58 * rim);
			color += sun_disc_light * disc * smoothstep(-0.004, 0.004, dir.y);
		}
	}
	color = color * cloud.a + cloud.rgb;

	// The reflection picture leaves flashes out: it updates too slowly for them.
	if (!AT_CUBEMAP_PASS && flash.w > 0.0) {
		vec3 to_flash = flash.xyz - eye;
		float far_flash = length(to_flash);
		float near_line = max(dot(up_dir, to_flash / far_flash), 0.0);
		float sheet = pow(near_line, 7.0) + 0.10;
		float open = aux.g * sheet * 0.55;
		float core = aux.r * flash_in_core;
		float scale = 1.0 / (1.0 + pow(far_flash / 5200.0, 2.0));
		// Bend the brightest parts over, so folds stay visible inside the glare.
		core = core / (1.0 + core * 1.1);
		color += flash_color * flash.w * (core * 1.05 + open * scale);
		// Air between the clouds catches it too.
		color += flash_color * flash.w * scale * (0.012 + 0.10 * pow(near_line, 24.0)) * cloud.a;
	}

	// Below the horizon the haze carries on, then the ground.
	color = mix(color, color * 0.55 + ground_color, below);
	COLOR = min(color, vec3(900.0));
}
