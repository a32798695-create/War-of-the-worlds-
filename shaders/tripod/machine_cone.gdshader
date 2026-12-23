shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_front, shadows_disabled, fog_disabled;
// Searchlight beam in the haze: a cone that glows where the eye looks through a lot
// of it. The mesh is a unit cone along -Z; the instance scales it to length and
// spread. Colour is light; custom x is the haze that makes a beam visible at all.

#include "machine_common.gdshaderinc"

varying vec3 shine;
varying float along;
varying vec3 place;
varying vec3 around;

void vertex() {
	along = -VERTEX.z;
	place = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	around = normalize((MODELVIEW_MATRIX * vec4(VERTEX.xy, 0.0, 0.0)).xyz);
	shine = COLOR.rgb * COLOR.a * (INSTANCE_CUSTOM.x + rain_amount * 0.35);
}

void fragment() {
	float facing = abs(dot(normalize(around), normalize(place)));
	// Bright near the glass, thinning as the light spreads, nothing at the rim.
	float reach = (1.0 - along) * (1.0 - along) / (along * 7.0 + 0.4);
	float near = clamp(-place.z * 0.06, 0.0, 1.0);
	float body = facing * facing * facing * (1.6 - 0.6 * facing);
	ALBEDO = dither(shine * body * reach * near * 0.36, FRAGCOORD.xy) / EXPOSURE;
}
