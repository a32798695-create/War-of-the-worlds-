// The ground material: sixteen layers in two arrays, blended by height.
#ifndef GROUND_LAYERS
#define GROUND_LAYERS

// rgb albedo, a height.
uniform sampler2DArray ground_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
// r roughness, g normal toward +z, b occlusion, a normal toward +x.
uniform sampler2DArray ground_normal : filter_linear_mipmap_anisotropic, repeat_enable;
// Four tileable noise fields of different grain.
uniform sampler2D macro_noise : filter_linear_mipmap, repeat_enable;

const float LAYER_TILE[16] = { 2.6, 3.0, 2.6, 2.4, 2.8, 3.0, 1.8, 2.6, 2.6, 5.0, 5.0, 2.6, 2.0, 3.6, 2.6, 2.8 };
// How far a layer stands proud when layers meet.
const float LAYER_RISE[16] = { 0.9, 1.0, 0.7, 0.5, 0.45, 0.35, 0.7, 0.8, 0.8, 1.2, 1.2, 0.35, 0.7, 1.1, 0.8, 0.9 };

// Fallen leaves and needles lie in the shade nearly everywhere: lighter than life. Pale rock in
// the sun would pass for snow.
const float LAYER_GAIN[16] = { 1.0, 1.0, 1.30, 1.70, 1.0, 1.0, 1.0, 1.0, 1.0, 0.86, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0 };

struct Ground {
	vec3 albedo;
	float height;
	vec2 slope;
	float roughness;
	float ao;
};

vec2 turn(vec2 p, float c, float s) {
	return vec2(p.x * c - p.y * s, p.x * s + p.y * c);
}

bool is_row_crop(int id) {
	return id == 7 || id == 8 || id == 14;
}

// Colour and height of one layer; uv in metres.
vec4 ground_colour(int id, vec2 uv, vec2 dx, vec2 dy) {
	float k = 1.0 / LAYER_TILE[id];
	vec4 c = textureGrad(ground_albedo, vec3(uv * k, float(id)), dx * k, dy * k);
	return vec4(c.rgb * LAYER_GAIN[id], c.a);
}

// Roughness, slope along +u, slope along +v, occlusion.
vec4 ground_relief(int id, vec2 uv, vec2 dx, vec2 dy) {
	float k = 1.0 / LAYER_TILE[id];
	vec4 n = textureGrad(ground_normal, vec3(uv * k, float(id)), dx * k, dy * k);
	return vec4(n.r, n.a * 2.0 - 1.0, n.g * 2.0 - 1.0, n.b);
}

// Everything about one layer on the ground plane, two reads.
Ground ground_layer(int id, vec2 xz, vec2 dx, vec2 dy) {
	vec4 c = ground_colour(id, xz, dx, dy);
	vec4 r = ground_relief(id, xz, dx, dy);
	Ground g;
	g.albedo = c.rgb;
	g.height = c.a;
	g.slope = r.yz;
	g.roughness = r.x;
	g.ao = r.w;
	return g;
}

// Darkening, puddles and shine of wet ground. `low` is 1 in hollows that fill first. `leafy`: rain runs
// off grass and leaves; they hardly get darker and go on scattering light, where soil soaks it up.
void wet_ground(inout vec3 albedo, inout float roughness, inout vec2 slope, float porous, float low, float leafy) {
	float w = clamp(wetness, 0.0, 1.0);
	float film = smoothstep(1.02 - 0.55 * w, 1.10 - 0.55 * w, low) * smoothstep(0.30, 0.65, w);
	albedo *= mix(1.0, mix(0.52, 0.84, leafy), w * porous);
	roughness = mix(roughness, roughness * mix(0.55, 0.92, leafy), w);
	albedo *= mix(1.0, 0.72, film);
	roughness = mix(roughness, 0.06, film);
	slope *= 1.0 - 0.92 * film;
}
#endif
