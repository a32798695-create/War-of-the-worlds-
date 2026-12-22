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

Ground ground_fetch(int id, vec2 uv, vec2 dx, vec2 dy) {
	vec4 a = textureGrad(ground_albedo, vec3(uv, float(id)), dx, dy);
	vec4 n = textureGrad(ground_normal, vec3(uv, float(id)), dx, dy);
	Ground g;
	g.albedo = a.rgb;
	g.height = a.a;
	g.slope = n.ag * 2.0 - 1.0;
	g.roughness = n.r;
	g.ao = n.b;
	return g;
}

bool is_row_crop(int id) {
	return id == 7 || id == 8 || id == 14;
}

// One layer on the ground plane. `spin` is the direction of crop rows, `vary` breaks up
// the tiling by sliding between two offsets chosen from slow noise.
Ground ground_layer(int id, vec2 xz, vec2 dx, vec2 dy, float spin, float vary, bool rich) {
	float k = 1.0 / LAYER_TILE[id];
	if (is_row_crop(id)) {
		float c = cos(spin);
		float s = sin(spin);
		Ground g = ground_fetch(id, turn(xz, c, s) * k, turn(dx, c, s) * k, turn(dy, c, s) * k);
		g.slope = turn(g.slope, c, -s);
		return g;
	}
	if (!rich) {
		return ground_fetch(id, xz * k, dx * k, dy * k);
	}
	float v = vary * 8.0;
	float i = floor(v);
	float f = v - i;
	vec2 oa = sin(vec2(3.0, 7.0) * (i + 1.0)) * 0.5;
	vec2 ob = sin(vec2(3.0, 7.0) * (i + 2.0)) * 0.5;
	Ground a = ground_fetch(id, xz * k + oa, dx * k, dy * k);
	Ground b = ground_fetch(id, xz * k + ob, dx * k, dy * k);
	float w = smoothstep(0.25, 0.75, f + 0.35 * (b.height - a.height));
	a.albedo = mix(a.albedo, b.albedo, w);
	a.height = mix(a.height, b.height, w);
	a.slope = mix(a.slope, b.slope, w);
	a.roughness = mix(a.roughness, b.roughness, w);
	a.ao = mix(a.ao, b.ao, w);
	return a;
}

// Rock on steep faces, projected along the two horizontal axes.
Ground ground_cliff(int id, vec3 p, vec3 dpx, vec3 dpy, vec3 n) {
	float k = 1.0 / LAYER_TILE[id];
	vec2 w = pow(abs(n.xz), vec2(4.0));
	w /= w.x + w.y;
	Ground a = ground_fetch(id, vec2(p.z, -p.y) * k, vec2(dpx.z, -dpx.y) * k, vec2(dpy.z, -dpy.y) * k);
	Ground b = ground_fetch(id, vec2(p.x, -p.y) * k, vec2(dpx.x, -dpx.y) * k, vec2(dpy.x, -dpy.y) * k);
	Ground g;
	g.albedo = a.albedo * w.x + b.albedo * w.y;
	g.height = a.height * w.x + b.height * w.y;
	g.slope = a.slope * w.x + b.slope * w.y;
	g.roughness = a.roughness * w.x + b.roughness * w.y;
	g.ao = a.ao * w.x + b.ao * w.y;
	return g;
}

// Darkening, puddles and shine of wet ground. `low` is 1 in hollows that fill first.
void wet_ground(inout vec3 albedo, inout float roughness, inout vec2 slope, float porous, float low) {
	float w = clamp(wetness, 0.0, 1.0);
	float film = smoothstep(1.02 - 0.55 * w, 1.10 - 0.55 * w, low);
	albedo *= mix(1.0, 0.52, w * porous);
	roughness = mix(roughness, roughness * 0.55, w);
	albedo *= mix(1.0, 0.72, film);
	roughness = mix(roughness, 0.06, film);
	slope *= 1.0 - 0.92 * film;
}
#endif
