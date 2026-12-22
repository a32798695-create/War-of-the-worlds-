shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_disabled;
// Blown leaf: one of eight from the sheet, lit from both sides.
uniform sampler2D leaves : source_color, filter_linear_mipmap_anisotropic;
global uniform float wetness;
varying flat float cell;
varying float shown;

void vertex() {
	cell = floor(fract(INSTANCE_CUSTOM.w * 7.13) * 8.0);
	shown = COLOR.a;
	VERTEX.z += 0.22 * (VERTEX.x * VERTEX.x + VERTEX.y * VERTEX.y) * sign(INSTANCE_CUSTOM.z - 0.5);
}

void fragment() {
	vec2 uv = (UV + vec2(mod(cell, 4.0), floor(cell / 4.0))) / vec2(4.0, 2.0);
	vec4 c = texture(leaves, uv);
	ALBEDO = c.rgb * mix(0.85, 0.6, wetness);
	ALPHA = c.a * step(0.02, shown);
	ALPHA_SCISSOR_THRESHOLD = 0.45;
	ROUGHNESS = mix(0.8, 0.35, wetness);
	BACKLIGHT = c.rgb * 0.6;
	NORMAL = FRONT_FACING ? NORMAL : -NORMAL;
}
