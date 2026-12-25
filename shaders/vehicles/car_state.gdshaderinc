// What moves on a car, worked out at every corner. Paint, inside, glass and shadow share it, so a
// door takes its pane and its lining along and one drawing is enough for all of them.
// UV2.x of a corner is code + 64 * part (tools/world/kit/cars.py, tools/vehicles/cabin.py).
#ifndef CAR_STATE
#define CAR_STATE

const int WHEELS = 1;
const int DOOR_LEFT = 5;
const int DOOR_RIGHT = 6;
const int HEAD = 7;
const int TAIL = 8;
const int REVERSE = 9;
const int LEFT = 10;
const int RIGHT = 11;
const int STEERING = 12;
const int SPEED = 13;
const int REVS = 14;
const int PEDAL_GAS = 15;
const int PEDAL_BRAKE = 16;
const int LEVER = 17;
const int BLUR = 18;
const int WIPER = 22;

// How far the steering wheel turns from the middle, and the needles of the dials (SWEEP in textures.py).
const float RIM_TURN = 1.3614;
const float SWEEP = 2.1817;

// Row in the world's table of looks (65535: none), 1: burnt out, gear lever -1 .. 1, how far the glass has cleared.
instance uniform vec4 self_ : instance_index(0) = vec4(65535.0, 0.0, 0.0, 1.0);
// Where the car stood when it was taken, and which way: its stains stay where they were.
instance uniform vec4 home_ : instance_index(1) = vec4(0.0);
// Front left, front right, rear left, rear right: how far they have rolled and how high they stand.
instance uniform vec4 spin_ : instance_index(2) = vec4(0.0);
instance uniform vec4 lift_ : instance_index(3) = vec4(0.0);
// Angle of the front wheels to the left, how far the two front doors are open (radians).
instance uniform vec4 turns_ : instance_index(4) = vec4(0.0);
// Steering wheel -1 .. 1, the two needles 0 .. 1, pedals: accelerator up to 1, brake down to -1.
instance uniform vec4 cabin_ : instance_index(5) = vec4(0.0);
// Head lamps, tail lamps, reversing lamps 0 .. 1, indicators: 1 left, 2 right, 3 both.
instance uniform vec4 lamps_ : instance_index(6) = vec4(0.0);
// Up to three dents: where, and how deep.
instance uniform vec4 dent_a : instance_index(7) = vec4(0.0);
instance uniform vec4 dent_b : instance_index(8) = vec4(0.0);
instance uniform vec4 dent_c : instance_index(9) = vec4(0.0);
// Dirt 0 .. 1, spokes that turn too fast to be seen 0 .. 1, wipers 0 .. 1, rain on the glass 0 .. 1.
instance uniform vec4 state_ : instance_index(10) = vec4(0.0);

// Where things are on this kind of car (CarShape).
uniform vec3 hub[4];
// Two points of the line round which the left door turns; the right one is its mirror image.
uniform vec3 hinge_low = vec3(-0.8, 0.3, -0.9);
uniform vec3 hinge_top = vec3(-0.8, 0.9, -0.9);
uniform vec3 rim_at;
uniform vec3 rim_axis = vec3(0.0, 0.4, 0.9);
uniform vec3 speed_at;
uniform vec3 revs_at;
uniform vec3 dial_axis = vec3(0.0, 0.3, 0.95);
uniform vec3 pedal_at;
uniform vec3 lever_at;
// The wipers: two pivots, and the way the screen looks.
uniform vec3 wiper_at[2];
uniform vec3 screen_axis = vec3(0.0, 0.8, -0.6);

vec3 car_turned(vec3 v, vec3 axis, float a) {
	float c = cos(a);
	float s = sin(a);
	return v * c + cross(axis, v) * s + axis * (dot(axis, v) * (1.0 - c));
}

void car_swing(inout vec3 v, inout vec3 n, vec3 at, vec3 axis, float a) {
	v = at + car_turned(v - at, axis, a);
	n = car_turned(n, axis, a);
}

// One dent: metal pushed towards the middle of the car, deepest where it was hit, with folds.
void car_dent(vec4 dent, inout vec3 v, inout vec3 n) {
	if (dent.w <= 0.001) {
		return;
	}
	vec3 d = v - dent.xyz;
	float size = 0.30 + dent.w * 2.2;
	float k = max(1.0 - dot(d, d) / (size * size), 0.0);
	if (k <= 0.0) {
		return;
	}
	vec3 to = normalize(vec3(0.0, mix(dent.y, 0.6, 0.5), dent.z * 0.55) - dent.xyz);
	float fold = 0.72 + 0.28 * sin(v.x * 19.0 + v.y * 27.0) * sin(v.z * 23.0 - v.y * 9.0);
	v += to * (dent.w * k * k * fold);
	// The slope of the hollow.
	n = normalize(n + d * (4.0 * dent.w * k / (size * size) * dot(to, n)));
}

// Moves a corner, and the way it looks, to where its part is now. False: it is not to be seen.
bool car_move(int part, inout vec3 v, inout vec3 n) {
	if (part == 0 || (part >= HEAD && part <= RIGHT)) {
		car_dent(dent_a, v, n);
		car_dent(dent_b, v, n);
		car_dent(dent_c, v, n);
		return true;
	}
	if (part < DOOR_LEFT || (part >= BLUR && part < WIPER)) {
		int i = (part >= BLUR ? part - BLUR : part - WHEELS) & 3;
		if (part >= BLUR && state_.y < 0.5) {
			return false;
		}
		vec3 at = hub[i];
		v -= at;
		float c = cos(spin_[i]);
		float s = sin(spin_[i]);
		// Forwards the top goes to -Z.
		v.yz = vec2(v.y * c + v.z * s, v.z * c - v.y * s);
		n.yz = vec2(n.y * c + n.z * s, n.z * c - n.y * s);
		if (i < 2) {
			c = cos(turns_[i]);
			s = sin(turns_[i]);
			v.xz = vec2(v.x * c + v.z * s, v.z * c - v.x * s);
			n.xz = vec2(n.x * c + n.z * s, n.z * c - n.x * s);
		}
		v += at;
		v.y += lift_[i];
		return true;
	}
	if (part <= DOOR_RIGHT) {
		car_dent(dent_a, v, n);
		car_dent(dent_b, v, n);
		car_dent(dent_c, v, n);
		float side = part == DOOR_LEFT ? 1.0 : -1.0;
		vec3 mirror = vec3(side, 1.0, 1.0);
		vec3 low = hinge_low * mirror;
		vec3 axis = normalize(hinge_top * mirror - low);
		car_swing(v, n, low, axis, part == DOOR_LEFT ? -turns_.z : turns_.w);
		return true;
	}
	if (part == STEERING) {
		car_swing(v, n, rim_at, rim_axis, -cabin_.x * RIM_TURN);
	} else if (part == SPEED) {
		car_swing(v, n, speed_at, dial_axis, SWEEP * (1.0 - 2.0 * cabin_.y));
	} else if (part == REVS) {
		car_swing(v, n, revs_at, dial_axis, SWEEP * (1.0 - 2.0 * cabin_.z));
	} else if (part == PEDAL_GAS) {
		car_swing(v, n, pedal_at, vec3(1.0, 0.0, 0.0), 0.26 * max(cabin_.w, 0.0));
	} else if (part == PEDAL_BRAKE) {
		car_swing(v, n, pedal_at, vec3(1.0, 0.0, 0.0), 0.20 * max(-cabin_.w, 0.0));
	} else if (part == LEVER) {
		car_swing(v, n, lever_at, vec3(1.0, 0.0, 0.0), -0.20 * self_.z);
	} else if (part == WIPER || part == WIPER + 1) {
		car_swing(v, n, wiper_at[part - WIPER], screen_axis, -1.55 * state_.z);
	}
	return true;
}

// How badly the paint has suffered here, 0 .. 1.
float car_worn(vec4 dent, vec3 p) {
	vec3 d = p - dent.xyz;
	float size = 0.34 + dent.w * 2.0;
	return dent.w > 0.001 ? max(1.0 - dot(d, d) / (size * size), 0.0) * min(0.35 + dent.w * 9.0, 1.0) : 0.0;
}
#endif
