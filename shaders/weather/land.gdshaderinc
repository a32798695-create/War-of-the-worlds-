// Height of the land under a point. Things that stand in the air fade into the
// ground with it instead of reading the depth of the picture, which would make a
// phone copy the whole picture first.

// 16-bit heights, low byte in red, high byte in green.
global uniform sampler2D terrain_heightmap : filter_nearest, repeat_disable;
// x: half extent, y: lowest height, z: height range, w: metres per sample, 0
// where no valley is loaded (the menu, the test ground).
global uniform vec4 terrain_params;

float land_sample(ivec2 at) {
	vec2 bytes = texelFetch(terrain_heightmap, clamp(at, ivec2(0), textureSize(terrain_heightmap, 0) - 1), 0).rg;
	return (bytes.r + bytes.g * 256.0) * (255.0 / 65535.0) * terrain_params.z + terrain_params.y;
}

// On the triangles of the ground, whose cells are `coarse` samples wide.
float land_height_at(vec2 xz, float otherwise, int coarse) {
	if (terrain_params.w <= 0.0 || max(abs(xz.x), abs(xz.y)) >= terrain_params.x) {
		return otherwise;
	}
	vec2 g = (xz + terrain_params.x) / (terrain_params.w * float(coarse));
	vec2 f = fract(g);
	ivec2 i = ivec2(floor(g));
	bool right = f.x > f.y;
	float a = land_sample(i * coarse);
	float d = land_sample((i + 1) * coarse);
	float e = land_sample((i + (right ? ivec2(1, 0) : ivec2(0, 1))) * coarse);
	return a + (e - a) * max(f.x, f.y) + (d - e) * min(f.x, f.y);
}

float land_height(vec2 xz, float otherwise) {
	return land_height_at(xz, otherwise, 1);
}
