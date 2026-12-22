// Vertex and fragment stage shared by structure.gdshader (buildings, whose look comes
// from the instance) and prop.gdshader (everything small, whose look comes from where
// it stands).
#include "structure.gdshaderinc"

// For wrecks: the whole material is charred.
uniform float charred = 0.0;

#ifndef LOOK_FROM_PLACE
// Wall, roof, trim and door finish.
instance uniform vec4 look = vec4(0.0);
// x: random number 0..1, y: burnt 0..1.
instance uniform vec4 state = vec4(0.0);
#endif

varying flat int code;
varying flat float par;
varying flat vec4 v_look;
varying flat vec2 v_state;
varying vec3 world_pos;
varying vec3 world_n;

void vertex() {
	code = int(UV2.x + 0.5);
	par = UV2.y;
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_n = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
#ifdef LOOK_FROM_PLACE
	vec2 at = floor(MODEL_MATRIX[3].xz * 4.0 + 0.5);
	float a = hash12(at);
	float b = hash12(at.yx + 71.3);
	v_look = vec4(floor(b * 15.99), floor(a * 3.99), floor(fract(a * 7.31) * 7.99), floor(fract(b * 5.17) * 11.99));
	v_state = vec2(a, charred);
#else
	v_look = look;
	v_state = state.xy;
#endif
}

void fragment() {
	if (scar_count > 0 && scar_mask(world_pos.xz) > 0.9 && world_pos.y < terrain_smooth(world_pos.xz) + 1.5) {
		discard;
	}
	vec3 n = normalize(NORMAL);
	vec2 dux = dFdx(UV);
	vec2 duy = dFdy(UV);
	vec3 dpx = dFdx(VERTEX);
	vec3 dpy = dFdy(VERTEX);
	vec3 ray = vec3(0.0, 0.0, 1.0);
	if (code == 40) {
		// Pane space: x right, y up, z into the house.
		vec3 wn = normalize(world_n);
		vec3 right = normalize(cross(vec3(0.0, 1.0, 0.0), wn) + vec3(1e-5, 0.0, 0.0));
		vec3 look_dir = normalize(world_pos - CAMERA_POSITION_WORLD);
		ray = vec3(dot(look_dir, right), look_dir.y, max(-dot(look_dir, wn), 0.02));
	}
	Face f = shade_face(code, UV, COLOR, par, v_look, v_state.x, world_pos, normalize(world_n), ray, dux, duy, length(VERTEX));
	finish_face(f, v_state.y, world_pos, normalize(world_n));
	NORMAL = tilt_normal(n, dpx, dpy, dux, duy, f.slope);
	ALBEDO = f.albedo;
	EMISSION = f.emission;
	ROUGHNESS = f.roughness;
	METALLIC = f.metallic;
	SPECULAR = f.specular;
	AO = f.ao;
	AO_LIGHT_AFFECT = 0.35;
}
