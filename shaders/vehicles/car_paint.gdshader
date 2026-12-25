// The outside of a car that is driven: the same finishes as the parked ones have, on parts that
// move, with lamps that light up, mud, dents and scratches.
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_lambert, specular_schlick_ggx, skip_vertex_transform;

#include "res://shaders/world/structure.gdshaderinc"
#include "car_state.gdshaderinc"

// One texel for each object of the world: r wall | roof << 4, g trim | door << 3, b random number, a burnt << 1.
uniform sampler2D object_state : filter_nearest, repeat_disable;

const vec3 MUD = vec3(0.105, 0.080, 0.052);
const vec3 PRIMER = vec3(0.135, 0.128, 0.118);
const vec3 HALOGEN = vec3(1.0, 0.90, 0.70);

varying flat int code;
varying flat int part;
varying flat float par;
// Random number, burnt.
varying flat vec2 v_state;
varying vec4 v_tint;
// Place on the car itself, and where that was when the car was taken.
varying vec3 on_car;
varying vec3 home_pos;
varying vec3 world_n;

void vertex() {
	int packed = int(UV2.x + 0.5);
	code = packed & 63;
	part = packed >> 6;
	par = UV2.y;
	v_tint = COLOR;
	on_car = VERTEX;
	float c = cos(home_.w);
	float s = sin(home_.w);
	home_pos = home_.xyz + vec3(VERTEX.x * c + VERTEX.z * s, VERTEX.y, VERTEX.z * c - VERTEX.x * s);
	int row = int(self_.x + 0.5);
	v_state = vec2(0.31, 0.0);
	if (row < 0xffff) {
		ivec4 q = ivec4(texelFetch(object_state, ivec2(row & 127, row >> 7), 0) * 255.0 + 0.5);
		v_state = vec2(float(q.b) / 255.0, float(q.a >> 1) / 127.0);
	}
	vec3 v = VERTEX;
	vec3 n = NORMAL;
	bool shown = car_move(part, v, n);
	world_n = normalize((MODEL_MATRIX * vec4(n, 0.0)).xyz);
	VERTEX = shown ? (VIEW_MATRIX * (MODEL_MATRIX * vec4(v, 1.0))).xyz : vec3(0.0, 0.0, 1e6);
	NORMAL = (VIEW_MATRIX * vec4(world_n, 0.0)).xyz;
}

// What a lamp gives, by the part it belongs to.
vec3 lamp_light(float steady) {
	int which = int(lamps_.w + 0.5);
	if (part == HEAD) {
		if ((which & (on_car.x < 0.0 ? 4 : 8)) != 0) {
			return vec3(0.0);
		}
		// The bulb is far brighter than the bowl behind it.
		return HALOGEN * lamps_.x * (code == 40 ? 2.0 : 0.55 + 0.5 * smoothstep(0.10, 0.02, length(dFdx(on_car)) * 40.0));
	}
	if (part == TAIL) {
		return vec3(1.0, 0.035, 0.018) * (lamps_.y > 0.6 ? 1.9 * lamps_.y : 0.75 * lamps_.y * steady);
	}
	if (part == REVERSE) {
		return vec3(0.95, 0.92, 0.84) * lamps_.z * 1.5;
	}
	if (part == LEFT || part == RIGHT) {
		return vec3(1.0, 0.36, 0.02) * ((which & (part == LEFT ? 1 : 2)) != 0 ? 1.8 : 0.0);
	}
	return vec3(0.0);
}

void fragment() {
	vec3 n = normalize(NORMAL);
	vec2 dux = dFdx(UV);
	vec2 duy = dFdy(UV);
	vec3 dpx = dFdx(VERTEX);
	vec3 dpy = dFdy(VERTEX);
	vec3 wn = normalize(world_n);
	float far = length(VERTEX);
	Face f = shade_face(code, UV, v_tint, par, ivec4(0), v_state.x, home_pos, wn, vec3(0.0, 0.0, 1.0), dux, duy, far, on_car.y);
	float steady = min(0.62 * EXPOSURE, 1.0);
	f.emission = vec3(0.0);
	finish_face(f, code, max(v_state.y, self_.y), UV, dux, duy, v_state.x, 0.0, steady, home_pos, wn, on_car.y);
	bool on_wheel = part >= WHEELS && part < DOOR_LEFT;
	if (on_wheel && code == 45 && far < 14.0) {
		// Grooves round the tyre and across its shoulders.
		vec3 d = on_car - hub[part - WHEELS];
		float r = length(d.yz) / hub[part - WHEELS].y;
		float near = smoothstep(14.0, 7.0, far);
		float round_ = atan(d.y, d.z) * 13.0;
		float across = smoothstep(0.30, 0.42, abs(fract(round_ + sign(d.x) * 0.25 + d.x * 5.0) - 0.5)) * smoothstep(0.030, 0.036, abs(d.x));
		float along = smoothstep(0.0055, 0.0035, abs(abs(d.x) - 0.024));
		f.albedo *= 1.0 - near * 0.75 * smoothstep(0.955, 0.975, r) * max(across, along);
		// Dust in the letters and ribs of the wall.
		f.albedo += near * 0.012 * smoothstep(0.90, 0.86, r) * step(0.5, fract(r * 34.0));
	}
	// Mud from below, thickest behind the wheels, and dust on everything that lies flat.
	if (state_.x > 0.01 && f.metallic < 0.9) {
		float splash = max(smoothstep(0.75, 0.0, abs(on_car.z - hub[0].z - 0.45)), smoothstep(0.75, 0.0, abs(on_car.z - hub[2].z - 0.45)));
		float high = on_wheel ? 0.55 : smoothstep(0.30 + 0.45 * splash, 0.12, on_car.y - 0.12 * splash) + 0.10 * smoothstep(1.0, 0.4, on_car.y);
		float patches = texture(macro_noise, vec2(on_car.z * 0.55 + on_car.x * 0.2, on_car.y * 0.8)).g;
		float k = clamp(state_.x * high * (0.4 + 1.5 * patches), 0.0, 0.93);
		f.albedo = mix(f.albedo, MUD * (0.8 + 0.5 * patches), k);
		f.roughness = mix(f.roughness, mix(0.92, 0.45, wetness), k);
		f.metallic *= 1.0 - k;
	}
	if (code == 37 && dent_a.w + dent_b.w + dent_c.w > 0.001) {
		// Scratches down to the primer where something was hit.
		float worn = max(car_worn(dent_a, on_car), max(car_worn(dent_b, on_car), car_worn(dent_c, on_car)));
		float lines = hash12(floor(vec2(on_car.y * 170.0 + on_car.x * 60.0, on_car.z * 9.0 + on_car.y * 3.0)));
		float k = smoothstep(1.02 - 0.62 * worn, 1.05 - 0.50 * worn, lines) * step(0.05, worn);
		f.albedo = mix(f.albedo, PRIMER, k * 0.85);
		f.roughness = mix(f.roughness, 0.55, max(k, worn * 0.35));
	}
	NORMAL = tilt_normal(n, dpx, dpy, dux, duy, f.slope);
	// The plain shape that throws the shadow does not lie exactly in the metal.
	LIGHT_VERTEX = VERTEX + n * 0.06;
	ALBEDO = f.albedo;
	EMISSION = min(lamp_light(steady), vec3(2.0)) * (1.0 - v_state.y);
	ROUGHNESS = f.roughness;
	METALLIC = f.metallic;
	SPECULAR = f.specular;
	AO = f.ao;
	AO_LIGHT_AFFECT = 0.35;
}
