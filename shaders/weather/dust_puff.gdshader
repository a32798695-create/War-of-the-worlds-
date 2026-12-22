shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, specular_disabled, shadows_disabled;
// Soft card of dust or mist facing the eye, shaded as a lump rather than a plane.
// It thins out towards the land under it, so it never shows a cut edge there.
#include "land.gdshaderinc"

uniform sampler2D dust : filter_linear_mipmap;
uniform vec3 tint : source_color = vec3(0.45, 0.38, 0.28);
uniform float opacity = 0.35;
uniform float softness = 1.6;
uniform float near_fade = 1.5;
uniform float glow = 0.0;
// Height of the ground where no valley is loaded.
uniform float floor_height = -10000.0;

varying vec4 info;
varying float shown;
varying float above;

void vertex() {
	info = INSTANCE_CUSTOM;
	shown = COLOR.a;
	float size = length(MODEL_MATRIX[0].xyz);
	float roll = (INSTANCE_CUSTOM.w * 2.0 - 1.0) * 3.1416;
	float c = cos(roll);
	float s = sin(roll);
	vec2 at = mat2(vec2(c, s), vec2(-s, c)) * VERTEX.xy * size;
	vec3 view = (VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz, 1.0)).xyz + vec3(at, 0.0);
	vec3 world = (INV_VIEW_MATRIX * vec4(view, 1.0)).xyz;
	above = world.y - land_height(world.xz, floor_height);
	POSITION = PROJECTION_MATRIX * vec4(view, 1.0);
	VERTEX = (inverse(MODELVIEW_MATRIX) * vec4(view, 1.0)).xyz;
}

void fragment() {
	float pick = floor(fract(info.w * 5.7) * 4.0);
	vec2 uv = (UV + vec2(mod(pick, 2.0), floor(pick / 2.0))) * 0.5;
	vec4 puff = texture(dust, uv);
	float a = puff.a * shown * opacity;
	a *= clamp(above / softness, 0.0, 1.0) * smoothstep(0.2, near_fade, -VERTEX.z);
	vec2 slope = (puff.rg * 2.0 - 1.0) * 0.9;
	vec2 bulge = (UV * 2.0 - 1.0) * vec2(1.0, -1.0) * 0.6;
	NORMAL = normalize(vec3(bulge + slope * vec2(1.0, -1.0), 0.8));
	ALBEDO = tint * mix(0.8, 1.15, puff.b);
	BACKLIGHT = tint * 0.55;
	ROUGHNESS = 1.0;
	EMISSION = tint * glow;
	ALPHA = a;
}
