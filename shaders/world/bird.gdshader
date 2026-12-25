// A whole flock in one mesh (WorldFlockMesh). Every bird finds its own way here: from the place
// where it rests to the place where the flock flies, each a moment later than the next. The
// script (WorldBirds) only moves the flock.
// UV: x along the wing (0 at the body, 1 at the tip), y across it. UV2: x number of the bird
// as a share of the flock, y part: 0 body, 1 wing, 2 tail, 3 beak, 4 leg.
shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_disabled, skip_vertex_transform;

#include "world_common.gdshaderinc"

// Middle of the place where they rest, and how far they are spread over it.
instance uniform vec4 rest_at;
// Middle of the flock in the air, and its width.
instance uniform vec4 fly_at;
// Its speed (metres a second), and how far everybody has risen: 0 all sit, 1 all fly.
instance uniform vec4 going;
// How it bends (metres a second, squared), and the clock of the flock in seconds.
instance uniform vec4 bends;
// Metres from wing tip to wing tip, kind (row of COAT), share of the birds that exist,
// and where they rest: 0 on the ground, 1 in the crown of a tree, 2 on water.
instance uniform vec4 flock;

// Rook, wood pigeon, gull: back and body, wing, wing tip, beak.
const vec3 COAT[12] = {
	vec3(0.020, 0.021, 0.026), vec3(0.024, 0.026, 0.034), vec3(0.016, 0.016, 0.020), vec3(0.30, 0.28, 0.26),
	vec3(0.250, 0.275, 0.320), vec3(0.200, 0.215, 0.245), vec3(0.075, 0.080, 0.092), vec3(0.42, 0.26, 0.20),
	vec3(0.700, 0.710, 0.720), vec3(0.400, 0.430, 0.470), vec3(0.055, 0.058, 0.065), vec3(0.42, 0.12, 0.07) };
// Beats a second, height of a beat, share of the time without a beat.
const vec3 BEAT[3] = { vec3(3.6, 0.62, 0.25), vec3(5.6, 0.75, 0.10), vec3(2.9, 0.50, 0.45) };

varying vec3 coat;

vec3 spin(vec3 v, vec3 right, vec3 up, vec3 back) {
	return right * v.x + up * v.y + back * v.z;
}

void vertex() {
	float who = UV2.x;
	int part = int(UV2.y + 0.5);
	int kind = int(flock.y + 0.5);
	int where_ = int(flock.w + 0.5);
	float t = bends.w;
	vec4 r = vec4(hash12(vec2(who * 91.7, 3.1)), hash12(vec2(who * 57.3, 8.7)), hash12(vec2(who * 33.1, 5.9)), hash12(vec2(who * 71.9, 1.3)));

	// Where it sits.
	float around = r.x * 6.2831853;
	vec3 seat;
	if (where_ == 1) {
		// On the outer twigs, more of them near the top.
		float high = sqrt(r.y);
		seat = rest_at.xyz + vec3(cos(around), 0.0, sin(around)) * rest_at.w * sqrt(1.0 - high * high * 0.92) + vec3(0.0, high * rest_at.w * 0.95, 0.0);
	} else {
		vec2 step_ = vec2(sin(t * 0.11 + r.z * 40.0), cos(t * 0.09 + r.w * 40.0)) * 0.7;
		vec2 xz = rest_at.xz + vec2(cos(around), sin(around)) * sqrt(r.y) * rest_at.w + step_;
		seat = vec3(xz.x, where_ == 2 ? rest_at.y + 0.02 * sin(t * 1.3 + r.x * 20.0) : terrain_shown(xz) + scar_height(xz), xz.y);
	}

	// Where it flies: some lead, some follow, and nobody keeps a straight line.
	float lag = r.z * 1.1;
	vec3 slot = vec3(r.x - 0.5, (r.y - 0.5) * 0.45, r.w - 0.5) * 2.0 * fly_at.w;
	slot += vec3(sin(t * 0.83 + r.x * 60.0), 0.5 * sin(t * 1.07 + r.y * 60.0), cos(t * 0.71 + r.z * 60.0)) * fly_at.w * 0.22;
	vec3 air = fly_at.xyz - going.xyz * lag + bends.xyz * (0.5 * lag * lag) + slot;

	// One after the other they leave, and one after the other they come down.
	float late = r.w * 0.55;
	float up_ = smoothstep(late, late + 0.45, going.w);
	vec3 at = mix(seat, air, up_);
	// First up, then away.
	at.y += (air.y - seat.y) * (up_ * (1.0 - up_)) * 0.9;

	// Which way it looks.
	float yaw = r.z * 6.2831853 + 0.9 * sin(t * 0.17 + r.x * 30.0);
	vec3 sit = vec3(sin(yaw), 0.0, cos(yaw));
	vec3 fly = going.xyz + (air - seat) * (1.0 - up_) * 0.6 + vec3(sin(t * 0.9 + r.x * 60.0), 0.0, cos(t * 0.8 + r.y * 60.0)) * 0.8;
	float free = smoothstep(0.02, 0.14, up_);
	vec3 ahead = normalize(mix(sit, fly / max(length(fly), 0.01), free) + vec3(0.0, 0.0001, 0.0));
	// It pecks, looks up, pecks again.
	float peck = where_ == 0 ? smoothstep(0.35, 0.75, sin(t * (0.5 + 0.4 * r.y) + r.x * 50.0)) : 0.0;
	ahead.y += (1.0 - free) * (where_ == 2 ? 0.04 : 0.42 - peck * (0.95 + 0.25 * sin(t * 7.0 + r.y * 9.0)));
	ahead = normalize(ahead);
	vec3 right = normalize(cross(ahead, vec3(0.0, 1.0, 0.0)));
	vec3 over = cross(right, ahead);
	// Into the bend.
	float lean = clamp(dot(bends.xyz, right) * 0.085, -0.8, 0.8) * free + 0.12 * sin(t * 1.3 + r.w * 30.0) * free;
	vec3 side = right * cos(lean) - over * sin(lean);
	over = cross(side, ahead);

	vec3 p = VERTEX;
	vec3 n = NORMAL;
	vec3 beat = BEAT[kind];
	if (part == 1) {
		float hand = p.x < 0.0 ? -1.0 : 1.0;
		float phase = t * beat.x * (0.92 + 0.16 * r.x) * 6.2831853 + r.y * 40.0;
		// Now and then it only glides; getting up is hard work.
		float work = mix(smoothstep(-1.0 + 2.0 * beat.z, -0.8 + 2.0 * beat.z, sin(t * 0.55 + r.z * 50.0)), 1.0, 1.0 - smoothstep(0.75, 1.0, up_));
		float swing = beat.y * work * mix(1.35, 1.0, up_);
		float a = 0.14 + swing * sin(phase);
		float b = a + 0.10 + swing * 0.55 * sin(phase - 1.0) - 0.18 * swing;
		const float ROOT = 0.045;
		const float WRIST = 0.240;
		float x = abs(p.x) - ROOT;
		float inner = min(x, WRIST - ROOT);
		float outer = max(x - (WRIST - ROOT), 0.0);
		vec3 open_ = vec3(hand * (ROOT + inner * cos(a) + outer * cos(b)), p.y + inner * sin(a) + outer * sin(b), p.z);
		// Folded, it lies along the back.
		vec3 shut = vec3(hand * (0.052 - 0.030 * UV.x), 0.034 - 0.050 * UV.y * (1.0 - UV.x), -0.070 + 0.34 * UV.x + 0.07 * UV.y * (1.0 - UV.x));
		p = mix(shut, open_, free);
		n = mix(vec3(hand * 0.7, 0.7, 0.0), vec3(-hand * sin(a), cos(a), 0.0), free);
	} else if (part == 2) {
		p.x *= mix(0.45, 1.0, free);
	} else if (part == 4) {
		p = free > 0.3 || where_ == 2 ? vec3(0.0) : p;
	}
	// It stands on its legs, lies in the water, sits on a twig.
	float lift = where_ == 2 ? 0.03 : 0.155;
	vec3 w = at + spin(p * flock.x, side, over, -ahead) + vec3(0.0, lift * flock.x * (1.0 - free), 0.0);
	if (who > flock.z) {
		w = vec3(0.0, -1e5, 0.0);
	}
	vec3 body = COAT[kind * 4];
	coat = part == 1 ? mix(COAT[kind * 4 + 1], COAT[kind * 4 + 2], smoothstep(0.55, 0.9, UV.x)) : part == 3 || part == 4 ? COAT[kind * 4 + 3] : body;
	coat *= 0.85 + 0.3 * r.y;
	VERTEX = (VIEW_MATRIX * vec4(w, 1.0)).xyz;
	NORMAL = normalize((VIEW_MATRIX * vec4(spin(n, side, over, -ahead), 0.0)).xyz);
}

void fragment() {
	// Wings let a little light through and are seen from both sides.
	NORMAL = FRONT_FACING ? NORMAL : -NORMAL;
	ALBEDO = coat;
	ROUGHNESS = 0.7;
}
