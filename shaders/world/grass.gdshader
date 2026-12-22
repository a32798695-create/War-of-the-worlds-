// Grass, stubble and young wheat around the viewer. The mesh only holds blade roots and
// random numbers; the maps decide what grows, how tall and in which colour, so the sward
// always matches the ground below it.
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_burley, specular_schlick_ggx, skip_vertex_transform;

#include "world_common.gdshaderinc"

uniform sampler2D control_map : filter_nearest, repeat_disable;
uniform sampler2D aux_map : filter_linear, repeat_disable;
uniform sampler2D macro_noise : filter_linear_mipmap, repeat_enable;
// Where this set of patches starts and ends: fade in from x to y, out from z to w.
uniform vec4 band = vec4(-2.0, -1.0, 12.0, 17.0);
uniform float density = 1.0;
uniform float patch_size = 8.0;

const vec3 LAYER_MEAN[16] = { vec3(0.091, 0.110, 0.027), vec3(0.174, 0.134, 0.057), vec3(0.173, 0.092, 0.030), vec3(0.074, 0.039, 0.019),
	vec3(0.142, 0.092, 0.041), vec3(0.052, 0.033, 0.018), vec3(0.202, 0.177, 0.136), vec3(0.087, 0.049, 0.025), vec3(0.149, 0.106, 0.050), vec3(0.232, 0.211, 0.179),
	vec3(0.119, 0.115, 0.109), vec3(0.261, 0.197, 0.110), vec3(0.068, 0.095, 0.020), vec3(0.172, 0.155, 0.126), vec3(0.075, 0.073, 0.023), vec3(0.113, 0.087, 0.037) };
// Share of blades that grow on each layer, and how tall they are compared to the map.
const vec2 LAYER_GROW[16] = { vec2(1.0, 1.0), vec2(0.95, 1.05), vec2(0.10, 1.2), vec2(0.05, 1.0), vec2(0.10, 0.6), vec2(0.35, 1.0), vec2(0.04, 0.6), vec2(0.0, 0.0),
	vec2(0.75, 1.0), vec2(0.0, 0.0), vec2(0.0, 0.0), vec2(0.05, 0.8), vec2(0.85, 1.0), vec2(0.12, 0.8), vec2(0.95, 1.0), vec2(0.90, 0.9) };

varying vec3 tone;
varying float along;
varying float wide;

void vertex() {
	vec3 root = (MODEL_MATRIX * vec4(VERTEX.x, 0.0, VERTEX.z, 1.0)).xyz;
	float t = VERTEX.y;
	float rank = UV2.x;
	float d = distance(root.xz, focus_position.xz);
	// Blades grow in and out one after the other.
	float keep = smoothstep(band.x, band.y, d + rank * 3.0) * (1.0 - smoothstep(band.z - (band.w - band.z) * rank, band.w, d));
	keep *= step(rank, density);
	vec2 uv = (root.xz + terrain_params.x) / (terrain_params.x * 2.0);
	vec4 aux = textureLod(aux_map, uv + 0.5 / 2048.0, 0.0);
	vec4 c = texelFetch(control_map, ivec2((root.xz + terrain_params.x) / terrain_params.w + 0.5), 0);
	int pair = int(c.r * 255.0 + 0.5);
	int id = COLOR.r < c.g ? pair >> 4 : pair & 15;
	vec2 grow = LAYER_GROW[id];
	float tall = aux.r * 1.2 * grow.y;
	if (aux.r > 0.93 || c.a * 16.0 - 4.0 < 0.15 || fract(COLOR.r * 17.0) > grow.x) {
		tall = 0.0;
	}
	// Worn tracks keep a little growth between the wheels.
	float soft = c.b * 8.0 - 2.0;
	tall *= mix(1.0, soft < -1.3 ? 0.35 : 0.0, 1.0 - smoothstep(0.0, 0.7, soft));
	float height = tall * (0.45 + 0.85 * COLOR.g) * keep;
	vec2 heading = vec2(cos(COLOR.b * 6.2831853), sin(COLOR.b * 6.2831853));
	float lean = 0.30 + 0.75 * fract(COLOR.b * 7.7);
	// Never much thinner than a pixel: far blades stand for whole tufts.
	float width = max(UV2.y * 0.01, d * 0.00085);
	bool crop = id == 8 || id == 14;
	if (crop) {
		// Drilled in rows.
		float spin = aux.b * 3.14159265;
		vec2 row = vec2(cos(spin), sin(spin));
		vec2 cross_ = vec2(row.y, row.x * -1.0);
		float gap = 0.26;
		float q = dot(root.xz, cross_);
		root.xz += cross_ * ((floor(q / gap) + 0.5) * gap - q + (COLOR.a - 0.5) * 0.05);
		lean *= id == 8 ? 0.15 : 0.8;
		height = tall * (0.75 + 0.5 * COLOR.g) * keep;
		width *= id == 8 ? 0.8 : 0.9;
	}
	vec2 hit = impact_at(root.xz);
	height *= (1.0 - 0.80 * hit.r) * (scar_count > 0 ? 1.0 - scar_mask(root.xz) : 1.0);
	if (in_hole(root.xz)) {
		height = 0.0;
	}
	float ground = terrain_exact(root.xz) + (scar_count > 0 ? scar_height(root.xz) : 0.0) - hit.g * PRESS_DEPTH;
	vec3 w = vec3(root.x, ground - 0.015, root.z);
	if (height > 0.012) {
		// Bend: own curl, wind, feet.
		float gust = wind_gust(root.xz * 2.2, 1.6);
		float flick = sin(wind_phase * 6.5 + COLOR.a * 40.0 + dot(root.xz, vec2(1.3, 0.9)));
		vec2 bow = heading * lean + wind_direction * wind_strength * (0.25 + 1.35 * gust + 0.22 * flick) * (crop && id == 8 ? 0.25 : 1.0);
		vec2 away = root.xz - focus_position.xz;
		float near = 1.0 - smoothstep(0.15, 0.75, length(away));
		bow += normalize(away + vec2(1e-4)) * near * 2.2;
		bow *= 1.0 + 2.5 * hit.g;
		float b = length(bow);
		float angle = atan(b) * t * 1.05 + hit.g * 1.2;
		vec2 dir = bow / max(b, 1e-4);
		w += vec3(dir.x * sin(angle), 0.0, dir.y * sin(angle)) * height * t;
		w.y += height * t * cos(angle * 0.85) * (1.0 - 0.85 * hit.g);
		vec3 side = normalize(vec3(-heading.y, 0.0, heading.x));
		vec3 view = normalize(CAMERA_POSITION_WORLD - w);
		// Turn blades that are seen edge-on a little toward the viewer.
		vec3 facing = normalize(cross(vec3(0.0, 1.0, 0.0), view) + vec3(1e-4));
		side = normalize(mix(side, facing * sign(dot(side, facing) + 1e-3), 0.45));
		float full = width * (0.55 + 0.45 * smoothstep(0.02, 0.30, tall)) * max(1.0 - t * t, 0.0);
		w += side * (UV.x - 0.5) * 2.0 * full;
	}
	float slow = textureLod(macro_noise, root.xz / 311.0, 0.0).r;
	vec3 base = LAYER_MEAN[id];
	bool grassy = id <= 1 || id == 15 || id == 12;
	vec3 tint = mix(vec3(0.86, 0.98, 0.80), vec3(1.22, 1.08, 0.80), aux.g);
	base *= mix(vec3(1.0), tint, grassy ? 1.0 : 0.25) * (0.84 + 0.32 * slow);
	// Single blades vary from green to straw.
	vec3 straw = vec3(0.30, 0.225, 0.095);
	float dead = smoothstep(0.80 - 0.45 * aux.g, 1.05, COLOR.a + (id == 1 ? 0.30 : 0.0));
	base = id == 8 ? mix(base * 1.7, straw * 1.25, COLOR.a) : mix(base * (1.05 + 0.55 * t) * (0.75 + 0.5 * COLOR.a), straw, dead * (id == 14 ? 0.0 : 0.65));
	base = mix(base, vec3(0.02, 0.017, 0.014), smoothstep(0.1, 0.6, hit.r));
	tone = base;
	along = t;
	wide = UV.x * 2.0 - 1.0;
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(vec3(heading.x * 0.30 * (UV.x * 2.0 - 1.0) + wind_direction.x * 0.1, 1.0, heading.y * 0.30 * (UV.x * 2.0 - 1.0) + wind_direction.y * 0.1)), 0.0)).xyz);
	VERTEX = (VIEW_MATRIX * vec4(w, 1.0)).xyz;
}

void fragment() {
	float wet = clamp(wetness, 0.0, 1.0);
	float shade = mix(0.66, 1.0, smoothstep(0.0, 0.6, along));
	ALBEDO = tone * shade * (0.88 + 0.12 * abs(wide)) * mix(1.0, 0.70, wet);
	BACKLIGHT = tone * (0.35 + 0.65 * along);
	NORMAL = normalize(NORMAL);
	ROUGHNESS = mix(0.72, 0.38, wet);
	SPECULAR = 0.12 + 0.2 * wet;
	AO = shade;
	AO_LIGHT_AFFECT = 0.2;
}
