// The inside of a car. How much of the sky each corner sees, and how the sun gets in from four
// sides, was worked out beforehand (tools/vehicles/build.py): so seats and dashboard look right
// without any shadow, and turn light and dark as the car turns.
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, specular_schlick_ggx, skip_vertex_transform;

#include "car_state.gdshaderinc"

global uniform float night_factor;

// Grained plastic, seat cloth, plain cloth, carpet: rgb a factor (half is 1), a height.
uniform sampler2DArray cabin_tiles : filter_linear_mipmap, repeat_enable;
// Dials, radio, vents; a: what is lit from behind.
uniform sampler2D cabin_controls : source_color, filter_linear_mipmap_anisotropic, repeat_disable;

const int PLASTIC = 0;
const int SOFT = 1;
const int CLOTH = 2;
const int PLAIN = 3;
const int CARPET = 4;
const int LINING = 5;
const int PAINT = 6;
const int RUBBER = 7;
const int CONTROLS = 8;
const int CHROME = 9;
const int MIRROR = 10;
const int NEEDLE = 11;
const int TILE_OF[12] = { 0, 0, 1, 2, 3, 2, 0, 0, 0, 0, 0, 0 };
// Repeats a metre.
const float SCALE_OF[12] = { 7.0, 5.0, 3.2, 6.0, 4.0, 9.0, 5.0, 6.0, 1.0, 1.0, 1.0, 1.0 };
const float ROUGH_OF[12] = { 0.62, 0.74, 0.95, 0.95, 1.0, 0.95, 0.3, 0.8, 0.45, 0.25, 0.03, 0.6 };

varying flat int code;
varying vec4 v_tint;
// Sun from the front, the right, behind and the left.
varying vec4 v_sun;
// The car's right and back as the camera sees them.
varying flat vec3 car_right;
varying flat vec3 car_back;

void vertex() {
	int packed = int(UV2.x + 0.5);
	code = min(packed & 63, NEEDLE);
	v_tint = COLOR;
	if (code == RUBBER) {
		v_tint.rgb *= 0.05;
	}
	v_sun = CUSTOM0;
	vec3 v = VERTEX;
	vec3 n = NORMAL;
	int part = packed >> 6;
	bool shown = car_move(part, v, n);
	if (part == DOOR_LEFT || part == DOOR_RIGHT) {
		// An open door stands in the light.
		float open = clamp((part == DOOR_LEFT ? turns_.z : turns_.w) * 1.5, 0.0, 1.0);
		v_tint.a = mix(v_tint.a, 0.85, open);
		v_sun = mix(v_sun, vec4(1.0), open);
	}
	mat4 to_view = VIEW_MATRIX * MODEL_MATRIX;
	VERTEX = shown ? (to_view * vec4(v, 1.0)).xyz : vec3(0.0, 0.0, 1e6);
	NORMAL = normalize((to_view * vec4(n, 0.0)).xyz);
	car_right = normalize(to_view[0].xyz);
	car_back = normalize(to_view[2].xyz);
}

void fragment() {
	vec3 colour = v_tint.rgb * 2.0;
	float rough = ROUGH_OF[code];
	float steady = min(0.62 * EXPOSURE, 1.0);
	float on = max(lamps_.x, step(0.1, lamps_.y));
	METALLIC = 0.0;
	SPECULAR = 0.35;
	if (code == CONTROLS) {
		vec4 t = texture(cabin_controls, UV);
		colour = t.rgb;
		EMISSION = t.rgb * vec3(0.72, 1.0, 0.80) * (t.a * on * steady * mix(0.25, 1.1, night_factor));
	} else if (code == NEEDLE) {
		colour = vec3(0.75, 0.10, 0.03);
		EMISSION = vec3(1.0, 0.16, 0.04) * (on * steady * mix(0.3, 1.2, night_factor));
	} else if (code == CHROME || code == MIRROR) {
		colour = code == CHROME ? vec3(0.60) * colour : vec3(0.80);
		METALLIC = 0.95;
	} else {
		vec4 t = texture(cabin_tiles, vec3(UV * SCALE_OF[code], float(TILE_OF[code])));
		colour *= t.rgb * 2.0;
		rough = clamp(rough + (0.5 - t.a) * 0.2, 0.05, 1.0);
	}
	// Whatever has burnt out is black inside too.
	colour = mix(colour, vec3(0.012), self_.y * 0.95);
	ALBEDO = colour;
	ROUGHNESS = rough;
	AO = v_tint.a;
	AO_LIGHT_AFFECT = 0.0;
	LIGHT_VERTEX = VERTEX + NORMAL * 0.02;
}

void light() {
	float seen = ATTENUATION;
	if (LIGHT_IS_DIRECTIONAL) {
		vec2 from = vec2(dot(LIGHT, car_right), dot(LIGHT, car_back));
		from /= max(length(from), 0.001);
		vec4 way = max(vec4(-from.y, from.x, from.y, -from.x), vec4(0.0));
		way *= way;
		seen = min(seen, smoothstep(0.04, 0.60, dot(way, v_sun)));
	}
	float facing = max(dot(NORMAL, LIGHT), 0.0);
	DIFFUSE_LIGHT += LIGHT_COLOR * (facing * seen / PI);
	// A broad sheen on plastic, hardly any on cloth.
	vec3 half_way = normalize(LIGHT + VIEW);
	float gloss = (1.0 - ROUGHNESS) * (1.0 - ROUGHNESS);
	SPECULAR_LIGHT += LIGHT_COLOR * (pow(max(dot(NORMAL, half_way), 0.0), mix(6.0, 90.0, gloss)) * facing * seen * gloss * 0.22);
}
