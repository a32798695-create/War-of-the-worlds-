// Flames in a burning house: upright cards that lick up walls and curtains, eaten away by rising noise. All of them
// are one mesh; a card shows once the fire has got as far as its number.
shader_type spatial;
render_mode blend_premul_alpha, unshaded, cull_disabled, depth_draw_never, shadows_disabled;

uniform sampler2D macro_noise : filter_linear_mipmap, repeat_enable;
// How far the fire has got, 0 to 1.
uniform float burning = 0.0;

varying vec3 card;                 // its own number, how much of it burns, how high up

void vertex() {
	// All four corners sit on the foot of the card and carry their way from it, its number is in the blue of the colour.
	vec3 right = normalize(cross(vec3(0.0, 1.0, 0.0), INV_VIEW_MATRIX[2].xyz) + vec3(1e-5));
	float number = COLOR.b;
	float grown = smoothstep(number, number + 0.22, burning);
	float size = mix(0.35, 1.0, grown) * (0.85 + 0.15 * sin(TIME * (5.0 + 3.0 * number) + number * 40.0));
	vec3 foot = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 at = foot + right * (UV2.x * size) + vec3(0.0, UV2.y * size, 0.0);
	VERTEX = (VIEW_MATRIX * vec4(at, 1.0)).xyz;
	POSITION = grown > 0.0 ? PROJECTION_MATRIX * vec4(VERTEX, 1.0) : vec4(0.0, 0.0, 2.0, 1.0);
	card = vec3(number, grown, 1.0 - UV.y);
}

void fragment() {
	vec2 q = UV - 0.5;
	float up = card.z;
	float pick = card.x * 7.0;
	float n = texture(macro_noise, vec2(UV.x * 0.45 + pick, UV.y * 0.5 + TIME * 0.70 + pick * 3.0)).b;
	float n2 = texture(macro_noise, vec2(UV.x * 1.1 - pick, UV.y * 1.1 + TIME * 1.25)).g;
	float body = 1.0 - length(vec2(q.x * (1.25 + 2.3 * up), q.y * 1.10 + 0.08)) * 2.0;
	float k = smoothstep(0.0, 0.55, body + (n * 0.7 + n2 * 0.5 - 0.62) * (0.6 + 0.9 * up)) * card.y;
	float heat = k * (1.0 - 0.45 * up);
	vec3 hot = mix(vec3(0.60, 0.070, 0.008), vec3(1.10, 0.32, 0.035), smoothstep(0.05, 0.45, heat));
	ALBEDO = mix(hot, vec3(1.60, 0.88, 0.25), smoothstep(0.42, 0.90, heat));
	ALPHA = k * 0.6;
	PREMUL_ALPHA_FACTOR = k;
}
