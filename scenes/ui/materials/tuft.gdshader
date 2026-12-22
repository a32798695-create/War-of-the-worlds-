shader_type spatial;
render_mode cull_disabled;
// Long autumn grass in front of the menu camera, bent by the same wind that
// drives the clouds. Vertex colour: r height along the blade, g tint.

global uniform vec2 wind_direction;
global uniform float wind_strength;
global uniform float wind_phase;

uniform sampler2D gusts : repeat_enable, filter_linear_mipmap, hint_default_black;
uniform vec3 root : source_color = vec3(0.13, 0.14, 0.05);
uniform vec3 green : source_color = vec3(0.36, 0.38, 0.14);
uniform vec3 straw : source_color = vec3(0.68, 0.57, 0.32);

varying float along;
varying vec3 shade;

void vertex() {
	along = COLOR.r;
	vec3 foot = MODEL_MATRIX[3].xyz;
	// Waves of wind run over the field; every blade adds its own flutter.
	vec2 wave_at = (foot.xz - wind_direction * wind_phase * 9.0) / 34.0;
	float wave = textureLod(gusts, wave_at, 0.0).g;
	float push = wind_strength * (0.30 + 0.95 * wave);
	float flutter = sin(TIME * (5.0 + 3.0 * COLOR.g) + foot.x * 3.1 + foot.z * 2.3 + COLOR.g * 40.0) * 0.10 * (0.3 + wind_strength);
	float bend = along * along * (push * 0.62 + flutter);
	vec3 world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world.xz += wind_direction * bend;
	world.y -= bend * bend * 0.65;
	VERTEX = (inverse(MODEL_MATRIX) * vec4(world, 1.0)).xyz;
	vec3 blade = mix(green, straw, clamp(INSTANCE_CUSTOM.r * 0.8 + COLOR.g * 0.45, 0.0, 1.0));
	shade = mix(root, blade, smoothstep(0.0, 0.75, along)) * (0.75 + 0.5 * COLOR.g);
}

void fragment() {
	ALBEDO = shade;
	ROUGHNESS = 0.82;
	SPECULAR = 0.25;
	AO = mix(0.35, 1.0, along);
	BACKLIGHT = shade * 0.55 * along;
}
