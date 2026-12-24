// Vertex and fragment stage shared by structure.gdshader (whole map cells merged into one
// mesh) and structure_single.gdshader (one object close by or on the move).
#include "structure.gdshaderinc"

// One texel per object (WorldStateMap): r wall | roof << 4, g trim | door << 3 | moved << 7,
// b random number, a drawn alone | burnt << 1.
uniform sampler2D object_state : filter_nearest, repeat_disable;

#ifdef SINGLE
// x: object row (65535: none), y: 1 when it is wrecked and without power, z: how far a ride has turned.
instance uniform vec4 self_ = vec4(65535.0, 0.0, 0.0, 0.0);
#endif

varying flat int code;
varying flat float par;
varying flat ivec4 v_look;
// x: random number, y: burnt, z: power.
varying flat vec3 v_state;
varying vec3 world_pos;
varying vec3 world_n;
varying vec4 v_tint;
varying float above;

void vertex() {
	// Codes from 64 on belong to one dress of one side wall.
	code = int(UV2.x + 0.5) & 63;
	int choice = int(UV2.x + 0.5) >> 6;
	par = UV2.y;
	bool gone = false;
#ifdef SINGLE
	if (code < 32 && par > 15.5) {
		if (par < 39.5) {
			// The cars of the big wheel hang upright from its rim (wheel_ring in kit/country.py).
			float a = (par - 16.0) / 14.0 * TAU;
			vec2 hook = vec2(sin(a), cos(a)) * 14.6;
			float c = cos(self_.z);
			float s = sin(self_.z);
			mat2 back = mat2(vec2(c, -s), vec2(s, c));
			VERTEX.xy = hook + back * (VERTEX.xy - hook);
			NORMAL.xy = back * NORMAL.xy;
		} else {
			VERTEX.y += 0.26 * sin(self_.z * 4.0 + par * 2.4);
		}
	}
#endif
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
#ifdef SINGLE
	int row = int(self_.x + 0.5);
	int flags = int(self_.y + 0.5) * 2;
	v_tint = COLOR;
#else
	ivec4 tag = ivec4(CUSTOM0 * 255.0 + 0.5);
	int row = tag.x | tag.y << 8;
	int flags = tag.z;
	v_tint = CUSTOM1;
#endif
	v_look = ivec4(0);
	v_state = vec3(0.0, 0.0, (flags & 2) != 0 ? 0.0 : 1.0);
	if (row < 0xffff) {
		ivec4 q = ivec4(texelFetch(object_state, ivec2(row & 127, row >> 7), 0) * 255.0 + 0.5);
		v_look = ivec4(q.r & 15, q.r >> 4, q.g & 7, (q.g >> 3) & 15);
		v_state.x = float(q.b) / 255.0;
		v_state.y = float(q.a >> 1) / 127.0;
#ifdef SINGLE
	} else {
		v_state.x = hash12(floor(MODEL_MATRIX[3].xz * 4.0 + 0.5));
	}
#else
		// A ruin stays in sight while its house, drawn alone, sinks into it.
		gone = (q.a & 1) != 0 && (flags & 4) == 0;
	} else {
		v_state.x = CUSTOM0.a;
	}
#endif
	if (choice > 0 && dress_of((choice - 1) >> 2, v_state.x) != ((choice - 1) & 3)) {
		gone = true;
	}
	above = 0.0;
	if ((flags & 1) != 0) {
		// Fences are bent over the ground.
		above = w.y;
		w.y += terrain_shown(w.xz) + (scar_count > 0 ? scar_height(w.xz) : 0.0);
		gone = gone || (scar_count > 0 && scar_mask(w.xz) > 0.6);
	} else if (abs(NORMAL.y) < 0.5) {
		above = w.y - terrain_shown(w.xz);
	}
	world_pos = w;
	world_n = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	VERTEX = gone ? vec3(0.0, 0.0, 1e6) : (VIEW_MATRIX * vec4(w, 1.0)).xyz;
	NORMAL = (VIEW_MATRIX * vec4(world_n, 0.0)).xyz;
}

void fragment() {
	vec3 n = normalize(NORMAL);
	vec2 dux = dFdx(UV);
	vec2 duy = dFdy(UV);
	vec3 dpx = dFdx(VERTEX);
	vec3 dpy = dFdy(VERTEX);
	vec3 wn = normalize(world_n);
	vec3 ray = vec3(0.0, 0.0, 1.0);
	if (code == 40) {
		// Pane space: x right, y up, z into the house.
		vec3 right = normalize(cross(vec3(0.0, 1.0, 0.0), wn) + vec3(1e-5, 0.0, 0.0));
		vec3 look_dir = normalize(world_pos - CAMERA_POSITION_WORLD);
		ray = vec3(dot(look_dir, right), look_dir.y, max(-dot(look_dir, wn), 0.02));
	}
	Face f = shade_face(code, UV, v_tint, par, v_look, v_state.x, world_pos, wn, ray, dux, duy, length(VERTEX), above);
	// At night the eye opens more than threefold, and every window would be a white hole. Held at one
	// brightness it keeps the colour of lamplight. EXPOSURE is one over the factor the engine applies.
	float steady = min(0.62 * EXPOSURE, 1.0);
	f.emission *= v_state.z * steady * vec3(1.15, 0.92, 0.66);
	finish_face(f, code, v_state.y, UV, dux, duy, v_state.x, pane_seed(v_tint.a, v_state.x), steady, world_pos, wn, above);
	NORMAL = tilt_normal(n, dpx, dpy, dux, duy, f.slope);
	// Doors and window frames set back into a wall lie about where the plain shape that throws the
	// shadow has its face (STEP in s12_far.py). They look for the sun from just outside the wall.
	LIGHT_VERTEX = VERTEX + n * 0.13;
	ALBEDO = f.albedo;
	EMISSION = min(f.emission, vec3(2.0));
	ROUGHNESS = f.roughness;
	METALLIC = f.metallic;
	SPECULAR = f.specular;
	AO = f.ao;
	AO_LIGHT_AFFECT = 0.35;
}
