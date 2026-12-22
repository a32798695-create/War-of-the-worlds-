shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled, ambient_light_disabled;
// Lightning channel drawn as ribbons that face the eye: a white-hot core inside
// a violet corona. Far bolts keep a core of about two pixels and a soft skirt of
// a few more. That stops them from breaking up into beads, and temporal
// smoothing would hold the dark sky of the frame before around anything sharper.

uniform float leader = 1.0;       // how far the stepped leader has come down
uniform float current = 0.0;      // strength of the return stroke right now
uniform float ember = 0.0;        // afterglow of the cooling channel
uniform float seed = 0.0;
uniform vec3 core_color = vec3(0.86, 0.92, 1.0);
uniform vec3 halo_color = vec3(0.36, 0.44, 1.0);
uniform vec3 cool_color = vec3(0.85, 0.28, 0.75);
uniform float soften = 1.0;

const float LEAST_CORE = 1.05;    // pixels
const float LEAST_REACH = 7.5;

varying vec4 channel;
varying float reach_pixels;
varying float core_pixels;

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
	// Size of a pixel out there. The projection is upside down on some renderers,
	// and the top of a near bolt can lie behind the eye.
	float pixel = max(-view.z, 1.0) * 2.0 / (VIEWPORT_SIZE.y * abs(PROJECTION_MATRIX[1][1]));
	core_pixels = CUSTOM0.x * 0.62 / pixel;
	reach_pixels = max(reach / pixel, LEAST_REACH);
	view += side * UV.x * reach_pixels * pixel;
	POSITION = PROJECTION_MATRIX * vec4(view, 1.0);
}

void fragment() {
	// Before the return stroke the leader feels its way down in steps: a dim thread
	// with a glowing end. It must never be taken for a bolt that stops in the air.
	float behind = leader - channel.z;
	float tip = exp(-max(behind, 0.0) * 30.0) * smoothstep(0.0, 0.012, behind);
	float stepped = 0.35 + 0.65 * step(0.45, hash(floor(UV.y / 24.0) + floor(leader * 60.0)));
	float faint = step(0.0, behind) * (0.045 + 0.34 * tip) * stepped * step(leader, 0.9999);
	float strength = current * channel.y * (0.86 + 0.14 * hash(floor(UV.y / 9.0) + floor(TIME * 60.0)));
	float d = abs(UV.x);
	float wide = max(core_pixels, LEAST_CORE);
	// What is drawn wider than it is shines less, but never fades away.
	float thin = pow(min(core_pixels / LEAST_CORE, 1.0), 0.45);
	float across = d * reach_pixels / wide;
	float core = exp(-across * across);
	float halo = pow(1.0 - d, 3.0);
	vec3 hot = (core_color * core * 22.0 + halo_color * halo * 1.5) * strength;
	hot += (core_color * core * 2.6 + halo_color * halo * 0.5) * faint * channel.y;
	// Beads of the channel cool last.
	float bead = 0.5 + 0.5 * hash(floor(UV.y / 14.0));
	hot += mix(cool_color, core_color, ember) * core * ember * ember * 5.0 * bead * channel.y;
	ALBEDO = hot * thin * soften / EXPOSURE;
}
