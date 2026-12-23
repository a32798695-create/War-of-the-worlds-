shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, specular_disabled, shadows_disabled, skip_vertex_transform;
// Smoke, dust and steam of all machines in one draw call.
//
// A puff has no state: its instance says where, when and how it was born, and this
// shader works out where it is now. The instance matrix is therefore no matrix:
//   column 0  velocity at birth      column 1  velocity it settles to (wind, lift)
//   column 2  birth, life, drag      column 3  birthplace
//   custom    size at birth, size at death, ground below the birthplace, glow + seed
// Four billows are lit from a baked direction set: red holds light from the right,
// green from the left, blue from above, alpha the thickness.

global uniform float night_factor;
uniform sampler2D puffs : filter_linear_mipmap, repeat_disable;
uniform float clock = 0.0;
uniform vec3 ember : source_color = vec3(1.0, 0.24, 0.05);
uniform vec3 furnace : source_color = vec3(0.42, 0.64, 0.90);

varying flat vec4 tint;
varying flat vec2 turn;
varying flat vec3 heat;
varying float lift;
varying float wear;
varying float over_ground;
varying vec3 relief;
varying flat float old;

void vertex() {
	vec4 when = MODEL_MATRIX[2];
	float age = clock - when.x;
	float t = age / when.y;
	float seed = fract(abs(INSTANCE_CUSTOM.w));
	// The velocity eases from the first to the second value.
	vec3 settle = MODEL_MATRIX[1].xyz;
	float eased = (1.0 - exp(-when.z * age)) / when.z;
	vec3 at = MODEL_MATRIX[3].xyz + (MODEL_MATRIX[0].xyz - settle) * eased + settle * age;
	float size = mix(INSTANCE_CUSTOM.x, INSTANCE_CUSTOM.y, 1.0 - (1.0 - clamp(t, 0.0, 1.0)) * (1.0 - clamp(t, 0.0, 1.0)));

	float roll = (seed - 0.5) * 5.4 + (fract(seed * 7.3) - 0.5) * age * 0.22;
	turn = vec2(cos(roll), sin(roll));
	vec2 corner = vec2(VERTEX.x * turn.x - VERTEX.y * turn.y, VERTEX.x * turn.y + VERTEX.y * turn.x) * size;
	vec3 eye = (VIEW_MATRIX * vec4(at, 1.0)).xyz;
	// Nothing right in front of the lens: such sprites cost a whole screen each.
	float near = smoothstep(size * 0.25 + 1.0, size * 0.8 + 3.0, -eye.z);
	bool alive = age >= 0.0 && t < 1.0 && near > 0.01;
	VERTEX = alive ? eye + vec3(corner, 0.0) : vec3(0.0, 0.0, 10.0);
	NORMAL = vec3(0.0, 0.0, 1.0);

	vec3 right = vec3(VIEW_MATRIX[0][0], VIEW_MATRIX[1][0], VIEW_MATRIX[2][0]);
	vec3 up = vec3(VIEW_MATRIX[0][1], VIEW_MATRIX[1][1], VIEW_MATRIX[2][1]);
	over_ground = (at.y + right.y * corner.x + up.y * corner.y - INSTANCE_CUSTOM.z) / (0.25 * size + 0.4);

	float cell = floor(fract(seed * 13.7) * 4.0);
	UV = (UV + vec2(mod(cell, 2.0), floor(cell * 0.5))) * 0.5;
	tint = COLOR;
	tint.a *= smoothstep(0.0, 0.1, t) * near * (1.0 - t * t);
	// Thin parts dissolve first, so a cloud breaks up instead of fading like glass.
	wear = 0.55 * t * t;
	old = smoothstep(0.0, 0.75, t);
	// Fire in the smoke dies at once. The light of the furnace comes from the pit where
	// the dust was born: it reaches only so high.
	bool from_below = INSTANCE_CUSTOM.w < 0.0;
	float glow = floor(abs(INSTANCE_CUSTOM.w)) * 0.125 * (from_below ? 1.0 - t : exp(-7.0 * t));
	// In the dark the eye opens, and smoke that glows would read as flames.
	heat = (from_below ? furnace : ember * vec3(1.0 - 0.7 * night_factor, 1.0 - 0.85 * night_factor, 1.0 - 0.7 * night_factor)) * glow;
	lift = from_below ? (at.y + right.y * corner.x + up.y * corner.y - MODEL_MATRIX[3].y) / 12.0 : 0.0;
}

void fragment() {
	vec4 billow = texture(puffs, UV);
	relief = billow.rgb;
	// Lit crowns over dark undersides, whatever the light. Old smoke mixes with air
	// and turns grey.
	float grey = dot(tint.rgb, vec3(0.3, 0.5, 0.2));
	// The heart of a cloud lies in its own shade, its thin edges let light through.
	ALBEDO = mix(tint.rgb, vec3(grey * 1.15 + 0.012), old * 0.62) * (0.42 + 0.85 * billow.b) * (1.25 - 0.55 * billow.a);
	EMISSION = heat * (1.15 - billow.b) * (1.15 - billow.b) * billow.a / ((1.0 + max(lift, 0.0) * max(lift, 0.0)) * EXPOSURE);
	ROUGHNESS = 1.0;
	// Density falls off smoothly: thick only in the heart of a billow.
	float thick = clamp((billow.a - wear) / (1.0 - wear), 0.0, 1.0);
	ALPHA = thick * tint.a * clamp(over_ground, 0.0, 1.0);
}

void light() {
	// Turn the light into the frame of the rolled picture and mix its three sides.
	vec2 side = vec2(LIGHT.x * turn.x + LIGHT.y * turn.y, LIGHT.y * turn.x - LIGHT.x * turn.y);
	float lit = max(side.x, 0.0) * relief.r + max(-side.x, 0.0) * relief.g + max(side.y, 0.0) * relief.b;
	lit += (0.22 + 0.3 * abs(LIGHT.z)) * (relief.r + relief.g) * 0.5;
	DIFFUSE_LIGHT += lit * ATTENUATION * LIGHT_COLOR / PI;
}
