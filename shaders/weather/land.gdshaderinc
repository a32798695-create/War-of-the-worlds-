// Height of the land under a point. Things that stand in the air fade into the
// ground with it instead of reading the depth of the picture, which would make a
// phone copy the whole picture first.

global uniform sampler2D terrain_heightmap : filter_linear, repeat_disable;
// x: half extent, y: lowest height, z: height range, w: metres per sample, 0
// where no valley is loaded (the menu, the test ground).
global uniform vec4 terrain_params;

float land_height(vec2 xz, float otherwise) {
	if (terrain_params.w <= 0.0 || max(abs(xz.x), abs(xz.y)) >= terrain_params.x) {
		return otherwise;
	}
	vec2 uv = (xz + terrain_params.x) / (terrain_params.x * 2.0) + 0.5 / float(textureSize(terrain_heightmap, 0).x);
	return textureLod(terrain_heightmap, uv, 0.0).r * terrain_params.z + terrain_params.y;
}
