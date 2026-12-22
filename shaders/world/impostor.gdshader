// Trees in the distance: one picture per tree, taken from four sides (tools/world/veg/bake.py).
// INSTANCE_CUSTOM: row of the kind, turn of the tree 0..1, burnt 0..1, size.
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_burley, specular_schlick_ggx, skip_vertex_transform;

#include "world_common.gdshaderinc"
#include "foliage.gdshaderinc"

uniform sampler2D tree_far_albedo : source_color, filter_linear_mipmap, repeat_disable;
// rgb normal in the plane of the picture, a light let through.
uniform sampler2D tree_far_normal : filter_linear_mipmap, repeat_disable;
uniform float swap_distance = 130.0;
uniform float far_start = 1080.0;
uniform float far_end = 1280.0;

const int KINDS = 21;
const vec2 FAR_SIZE[KINDS] = {
	vec2(16.79, 14.66), vec2(14.24, 18.15), vec2(12.29, 12.95), vec2(9.22, 15.10), vec2(12.95, 17.69), vec2(12.82, 16.36), vec2(6.27, 21.89),
	vec2(14.19, 10.83), vec2(11.59, 19.71), vec2(7.43, 20.31), vec2(7.25, 18.75), vec2(7.82, 5.75), vec2(6.46, 4.70), vec2(6.13, 6.67),
	vec2(3.71, 4.44), vec2(3.32, 5.54), vec2(9.66, 8.43), vec2(10.44, 11.36), vec2(10.89, 17.77), vec2(11.99, 21.06), vec2(6.27, 21.84)
};
const float ROWS = 11.0;

varying flat vec4 corner;
varying flat float blend;
varying flat float near_fade;
varying flat float far_fade;
varying flat vec3 tint;
varying flat float char_;
varying vec2 place;
varying flat mat3 frame;

vec2 cell_of(float kind, float view) {
	return vec2(mod(kind, 2.0) * 4.0 + mod(view, 4.0), floor(kind * 0.5)) / vec2(8.0, ROWS);
}

void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz;
	float kind = floor(INSTANCE_CUSTOM.x + 0.5);
	float turn = INSTANCE_CUSTOM.y * 6.2831853;
	char_ = INSTANCE_CUSTOM.z;
	float d = max(distance(root.xz, focus_position.xz), distance(root.xz, CAMERA_POSITION_WORLD.xz));
	near_fade = 1.0 - smoothstep(swap_distance - 16.0, swap_distance, d);
	far_fade = smoothstep(far_start, far_end, d + (hash12(root.xz) - 0.5) * 60.0);
	vec3 to = CAMERA_POSITION_WORLD - root;
	vec2 f = normalize(to.xz + vec2(1e-4));
	vec3 right = vec3(f.y, 0.0, -f.x);
	vec3 toward = vec3(f.x, 0.0, f.y);
	// Seen from above the picture leans back a little.
	float rise = clamp(to.y / max(length(to), 1.0), 0.0, 0.85);
	vec3 up = normalize(vec3(0.0, 1.0, 0.0) - toward * rise * 0.65);
	vec2 m = vec2(f.x * cos(turn) - f.y * sin(turn), f.x * sin(turn) + f.y * cos(turn));
	float view = atan(m.x, m.y) / 1.5707963 + 4.0;
	corner = vec4(cell_of(kind, floor(view)), cell_of(kind, floor(view) + 1.0));
	blend = fract(view);
	float seed = hash12(root.xz);
	tint = plant_tint(seed, kind == 8.0 ? 7.0 : kind == 9.0 || kind == 15.0 || kind == 20.0 ? 8.0 : kind == 16.0 ? 11.0 : 0.0);
	vec2 size = FAR_SIZE[int(kind)] * INSTANCE_CUSTOM.w;
	vec3 w = root + right * VERTEX.x * size.x + up * (VERTEX.y * size.y - 0.15);
	float h = VERTEX.y;
	w.xz += wind_direction * h * h * size.y * 0.030 * wind_strength * (0.3 + wind_gust(root.xz, 1.0));
	if (near_fade >= 1.0 || far_fade >= 1.0) {
		w = vec3(0.0, -10000.0, 0.0);
	}
	place = vec2(VERTEX.x + 0.5, 1.0 - VERTEX.y);
	frame = mat3(right, up, normalize(cross(right, up)));
	VERTEX = (VIEW_MATRIX * vec4(w, 1.0)).xyz;
	NORMAL = (VIEW_MATRIX * vec4(toward, 0.0)).xyz;
}

void fragment() {
	float noise = screen_noise(FRAGCOORD.xy);
	if (noise >= 1.0 - near_fade || fract(noise * 7.31) < far_fade) {
		discard;
	}
	vec2 local = clamp(place, vec2(0.004), vec2(0.996)) / vec2(8.0, ROWS);
	vec2 uv = local + (fract(noise * 13.7) < blend ? corner.zw : corner.xy);
	vec2 dx = dFdx(place) / vec2(8.0, ROWS);
	vec2 dy = dFdy(place) / vec2(8.0, ROWS);
	vec4 c = textureGrad(tree_far_albedo, uv, dx, dy);
	float level = max(log2(max(length(dx), length(dy)) * 2048.0), 0.0);
	if (c.a * (1.0 + level * 0.32) < 0.32 + 0.30 * fract(noise * 3.77)) {
		discard;
	}
	vec4 n = textureGrad(tree_far_normal, uv, dx, dy);
	vec3 nw = frame * normalize(n.rgb * 2.0 - 1.0);
	NORMAL = normalize((VIEW_MATRIX * vec4(nw, 0.0)).xyz);
	NORMAL = normalize(NORMAL + VIEW * max(0.35 - dot(NORMAL, VIEW), 0.0));
	ALBEDO = mix(c.rgb * tint * 1.12, vec3(0.022, 0.018, 0.015), char_) * mix(1.0, 0.72, clamp(wetness, 0.0, 1.0));
	BACKLIGHT = c.rgb * tint * n.a * 0.45 * (1.0 - char_);
	ROUGHNESS = 0.8;
	SPECULAR = 0.10;
}
