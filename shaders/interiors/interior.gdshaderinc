// What everything indoors shares: finishes looked up by number, relief, and light that was worked out beforehand
// (tools/interiors/light.py) and is only multiplied by the weather, the hour and the switches here.
#ifndef INTERIOR
#define INTERIOR

uniform sampler2DArray pictures : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray reliefs : filter_linear_mipmap, repeat_enable;
// Four per finish: three colours with picture, relief and roughness behind them; then sizes, relief strength, metal and glow.
uniform vec4 finish[512];
// Per room: its main lamps, its small ones, the main lamps of the room it is open to, what its curtains let in.
uniform vec4 levels[16];
// Per room: the middle of its windows and how large they are (0 none, 1 plenty).
uniform vec4 windows[16];
// Light of the open sky outside, as an evenly lit white floor would send it back.
uniform vec3 day_light = vec3(0.5);
uniform vec3 lamp_tint = vec3(1.0, 0.76, 0.50);
// A burning house: light of its flames, the four nearest of them (place in the world, strength), colour and thickness
// of the smoke, the floor it hangs above.
uniform vec3 fire_light = vec3(0.0);
uniform vec4 flames[4];
uniform vec4 smoke = vec4(0.0);
uniform float smoke_floor = 0.0;

// Metres the ground outside comes above the floor of this house: the floor is raised by them.
uniform float lift = 0.0;

float raised(float y) {
	return y + lift * (1.0 - clamp(y * 2.0, 0.0, 1.0));
}

// What was baked is stored as fourth roots (1.0 stands for 2). Eyes get used to a dim room far more than a
// camera does: daylight counts with less than its square root, lamplight with its power of three quarters, and what
// is bright already is held back.
vec3 light_of(vec4 stored, vec4 level, float exposure) {
	float day = 8.6 * pow(stored.r, 1.65) * level.w;
	float lamps = 1.9 * dot(stored.gba * stored.gba * stored.gba, level.rgb);
	return day_light * (day / ((1.0 + 0.2 * day) * exposure)) + lamp_tint * (lamps / (1.0 + 0.25 * lamps)) + fire_light * 0.04;
}

// Smoke hangs under the ceiling and hides more the farther one looks through it. `place` and `from` are in the world.
vec4 smoke_before(vec3 place, vec3 from) {
	float high = 0.5 * (smoothstep(0.4, 2.1, place.y - smoke_floor) + smoothstep(0.4, 2.1, from.y - smoke_floor));
	return vec4(smoke.rgb, 1.0 - exp(-smoke.a * length(place - from) * (0.2 + 0.8 * high)));
}

// What the nearest flames give a place in the world.
vec3 from_flames(vec3 place, vec3 normal) {
	float sum = 0.0;
	for (int i = 0; i < 4; i++) {
		vec3 way = flames[i].xyz - place;
		float far = dot(way, way);
		sum += flames[i].w * (0.35 + 0.65 * max(dot(normal, way * inversesqrt(far + 0.01)), 0.0)) / (0.7 + far);
	}
	return fire_light * sum;
}

// Which way the windows of a room are, seen from a place in it, and how much they matter there.
vec4 window_from(int room, vec3 place, mat4 modelview) {
	vec3 way = windows[room].xyz - place;
	float far = dot(way, way);
	return vec4(mat3(modelview) * way * inversesqrt(max(far, 0.01)), windows[room].w * levels[room].w / (1.0 + 0.05 * far));
}

// The windows as smooth things mirror them.
vec3 sheen(vec3 mirrored, vec4 window, float roughness, float exposure) {
	float gloss = 1.0 - roughness;
	gloss *= gloss;
	return day_light * (16.0 * gloss * window.w * pow(max(dot(mirrored, window.xyz), 0.0), mix(4.0, 70.0, gloss)) / exposure);
}

vec3 tilted(vec3 n, vec3 dpx, vec3 dpy, vec2 dux, vec2 duy, vec2 slope) {
	vec3 r1 = cross(dpy, n);
	vec3 r2 = cross(n, dpx);
	float det = dot(dpx, r1);
	vec3 along_u = (r1 * dux.x + r2 * duy.x) * sign(det);
	vec3 along_v = (r1 * dux.y + r2 * duy.y) * sign(det);
	float size = max(dot(along_u, along_u), dot(along_v, along_v));
	return normalize(n - (along_u * slope.x + along_v * slope.y) * inversesqrt(max(size, 1e-20)));
}

#endif
