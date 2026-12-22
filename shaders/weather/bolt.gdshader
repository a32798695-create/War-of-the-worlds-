shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled, ambient_light_disabled;
// Lightning channel drawn as ribbons that face the eye: a white-hot core inside
// a violet corona. Never thinner than a pixel, so far bolts do not break up.

uniform float leader = 1.0;       // how far the stepped leader has come down
uniform float current = 0.0;      // strength of the return stroke right now
uniform float ember = 0.0;        // afterglow of the cooling channel
uniform float seed = 0.0;
uniform vec3 core_color = vec3(0.86, 0.92, 1.0);
uniform vec3 halo_color = vec3(0.36, 0.44, 1.0);
uniform vec3 cool_color = vec3(0.85, 0.28, 0.75);
uniform float soften = 1.0;

varying vec4 channel;
varying float shrink;

float hash(float n) {
	return fract(sin(n * 127.1 + seed * 7.3) * 43758.5453);
}

void vertex() {
	channel = CUSTOM0;
	vec3 view = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 along = normalize((MODELVIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec3 side = cross(along, normalize(view));
	side /= max(length(side), 0.12);
	// The ribbon carries the corona; the core fills its middle.
	float reach = CUSTOM0.x * mix(7.0, 11.0, clamp(current, 0.0, 1.0));
	float pixel = -view.z * 2.0 / (VIEWPORT_SIZE.y * PROJECTION_MATRIX[1][1]);
	float shown = max(reach, pixel * 3.2);
	shrink = reach / shown;
	view += side * UV.x * shown;
	POSITION = PROJECTION_MATRIX * vec4(view, 1.0);
}

void fragment() {
	// Before the return stroke the leader feels its way down in bright steps.
	float reached = step(channel.z, leader);
	float tip = exp(-max(leader - channel.z, 0.0) * 26.0);
	float stepped = 0.35 + 0.65 * step(0.45, hash(floor(UV.y / 24.0) + floor(leader * 60.0)));
	float faint = reached * (0.05 + 1.1 * tip) * stepped * step(leader, 0.9999);
	float strength = current * channel.y * (0.86 + 0.14 * hash(floor(UV.y / 9.0) + floor(TIME * 60.0)));
	float d = abs(UV.x);
	float core = exp(-d * d * 240.0 * mix(0.35, 1.0, shrink));
	float halo = pow(1.0 - d, 3.0) * 0.16;
	vec3 hot = (core_color * core * 46.0 + halo_color * halo * 5.0) * strength;
	hot += (core_color * core * 5.0 + halo_color * halo) * faint * channel.y;
	// Beads of the channel cool last.
	float bead = 0.5 + 0.5 * hash(floor(UV.y / 14.0));
	hot += mix(cool_color, core_color, ember) * core * ember * ember * 7.0 * bead * channel.y;
	ALBEDO = hot * shrink * soften;
}
