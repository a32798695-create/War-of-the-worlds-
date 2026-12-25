shader_type spatial;
// Ground behind the main menu: turf and trodden earth near the camera, soft
// patches of field further out. Vertex colour: r bare earth, g crown of the
// track, b slow patches.

global uniform float wetness;

uniform sampler2D relief : repeat_enable, filter_linear_mipmap_anisotropic, hint_default_black;
uniform sampler2D tone : repeat_enable, filter_linear_mipmap_anisotropic, hint_default_black;
uniform vec3 turf_low : source_color = vec3(0.31, 0.30, 0.17);
uniform vec3 turf_high : source_color = vec3(0.56, 0.51, 0.31);
uniform vec3 stubble : source_color = vec3(0.53, 0.45, 0.29);
uniform vec3 earth : source_color = vec3(0.44, 0.36, 0.28);
uniform vec3 stone : source_color = vec3(0.42, 0.39, 0.34);

varying vec3 place;

void vertex() {
	place = VERTEX;
}

void fragment() {
	vec2 at = place.xz;
	vec2 uv = at / 3.0;
	// Measured from the eye: the page of the two modes looks at this land from other places than the menu.
	float away = length(VERTEX);
	vec4 bumps = texture(relief, uv);
	vec3 t = texture(tone, uv).rgb;
	float slow = texture(tone, at / 41.0).b;
	float wide = texture(tone, at.yx / 260.0).b;

	float bare = smoothstep(0.52, 0.82, COLOR.r + (t.g - t.r) * 0.45);
	vec3 grass = mix(turf_low, turf_high, t.r * 0.75 + slow * 0.35);
	// Strips of cut and uncut field in the distance.
	float strip = smoothstep(0.42, 0.58, texture(tone, vec2(at.x * 0.0011 + at.y * 0.0004, at.y * 0.00009)).b);
	grass = mix(grass, mix(turf_low, stubble, 0.35 + 0.65 * strip) * (0.75 + 0.5 * wide), smoothstep(60.0, 260.0, away));
	grass *= 0.82 + 0.36 * COLOR.b;
	vec3 soil = mix(earth * (0.55 + 0.7 * t.g), stone, smoothstep(0.62, 0.92, t.g));
	float wet = wetness * mix(0.45, 1.0, bare);
	ALBEDO = mix(grass, soil, bare) * (1.0 - 0.42 * wet);
	ROUGHNESS = mix(0.94, 0.34, wet * bare * smoothstep(0.7, 0.3, t.g)) ;
	SPECULAR = 0.35;
	NORMAL_MAP = vec3(mix(bumps.rg, bumps.ba, bare), 1.0);
	NORMAL_MAP_DEPTH = 1.0 - smoothstep(12.0, 70.0, away);
	AO = mix(0.55 + 0.45 * t.r, 0.6 + 0.4 * t.g, bare);
}
