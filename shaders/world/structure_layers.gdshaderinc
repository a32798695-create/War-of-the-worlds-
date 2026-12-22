// The building material array: thirty-two layers, uv in metres, no tangents needed.
#ifndef STRUCTURE_LAYERS
#define STRUCTURE_LAYERS

// rgb albedo, a height.
uniform sampler2DArray structure_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
// r roughness, g normal toward +v, b occlusion, a normal toward +u.
uniform sampler2DArray structure_normal : filter_linear_mipmap_anisotropic, repeat_enable;

const int S_BRICK_RED = 0;
const int S_BRICK_BUFF = 1;
const int S_BRICK_DARK = 2;
const int S_RUBBLE = 3;
const int S_ASHLAR = 4;
const int S_RENDER = 5;
const int S_CLAPBOARD = 6;
const int S_PLANKS = 7;
const int S_TILES = 8;
const int S_SLATE = 9;
const int S_CORRUGATED = 10;
const int S_CORRUGATED_RUST = 11;
const int S_CONCRETE = 12;
const int S_ASPHALT = 13;
const int S_SETTS = 14;
const int S_FLAGS = 15;
const int S_PAINT_WOOD = 16;
const int S_PAINT_METAL = 17;
const int S_RUST = 18;
const int S_GALVANISED = 19;
const int S_TIMBER = 20;
const int S_PLASTER = 21;
const int S_FLOOR = 22;
const int S_BALLAST = 23;
const int S_CANVAS = 24;
const int S_IVY = 25;
const int S_STRAW = 26;
const int S_COAL = 27;
const int S_FELT = 28;
const int S_SLABS = 29;
const int S_LEAVES = 30;
const int S_GRAVEL = 31;

const float S_TILE[32] = { 1.8, 1.8, 1.8, 2.4, 2.4, 2.4, 1.8, 2.0, 1.92, 2.4, 2.0, 2.0, 3.0, 3.0, 1.6, 2.4, 1.0, 1.5, 2.0, 1.5, 1.5, 2.4, 2.0, 1.2, 1.0, 1.6, 1.5, 2.0, 2.0, 3.0, 1.5, 1.5 };

struct Skin {
	vec3 albedo;
	float height;
	vec2 slope;
	float roughness;
	float ao;
};

Skin skin_grad(int layer, vec2 uv, vec2 dx, vec2 dy) {
	float k = 1.0 / S_TILE[layer];
	vec4 a = textureGrad(structure_albedo, vec3(uv * k, float(layer)), dx * k, dy * k);
	vec4 n = textureGrad(structure_normal, vec3(uv * k, float(layer)), dx * k, dy * k);
	Skin s;
	s.albedo = a.rgb;
	s.height = a.a;
	s.slope = n.ag * 2.0 - 1.0;
	s.roughness = n.r;
	s.ao = n.b;
	return s;
}

// Tangent frame from screen derivatives (Mikkelsen); slope is along +u, +v.
vec3 tilt_normal(vec3 n, vec3 dpx, vec3 dpy, vec2 dux, vec2 duy, vec2 slope) {
	vec3 a = cross(dpy, n);
	vec3 b = cross(n, dpx);
	vec3 t = a * dux.x + b * duy.x;
	vec3 s = a * dux.y + b * duy.y;
	float m = max(dot(t, t), dot(s, s));
	if (m < 1e-20) {
		return n;
	}
	float k = inversesqrt(m);
	return normalize(n * sqrt(max(1.0 - dot(slope, slope), 0.05)) + (t * slope.x + s * slope.y) * k);
}
#endif
