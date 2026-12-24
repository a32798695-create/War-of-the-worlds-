// Grass, stubble and young wheat around the viewer. The mesh only holds blade roots and
// random numbers; the maps decide what grows, how tall and in which colour, so the sward
// always matches the ground below it. Solid blades, never thinner than a pixel, that shrink
// into the ground where the ring ends: nothing is cut out and nothing flickers.
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_lambert, specular_disabled, skip_vertex_transform;

#include "world_common.gdshaderinc"

uniform sampler2D ground_ids : filter_nearest, repeat_disable;
uniform sampler2D aux_map : filter_linear, repeat_disable;
uniform sampler2D macro_noise : filter_linear_mipmap, repeat_enable;
// Where this set of patches starts and ends: fade in from x to y, out from z to w.
uniform vec4 band = vec4(-2.0, -1.0, 12.0, 17.0);

const vec3 LAYER_MEAN[16] = { vec3(0.091, 0.110, 0.027), vec3(0.174, 0.134, 0.057), vec3(0.173, 0.092, 0.030), vec3(0.074, 0.039, 0.019),
	vec3(0.142, 0.092, 0.041), vec3(0.052, 0.033, 0.018), vec3(0.202, 0.177, 0.136), vec3(0.087, 0.049, 0.025), vec3(0.149, 0.106, 0.050), vec3(0.232, 0.211, 0.179),
	vec3(0.119, 0.115, 0.109), vec3(0.261, 0.197, 0.110), vec3(0.068, 0.095, 0.020), vec3(0.172, 0.155, 0.126), vec3(0.075, 0.073, 0.023), vec3(0.113, 0.087, 0.037) };
// Share of blades that grow on each layer, and how tall they are compared to the map.
const vec2 LAYER_GROW[16] = { vec2(1.0, 1.0), vec2(0.95, 1.05), vec2(0.10, 1.2), vec2(0.05, 1.0), vec2(0.10, 0.6), vec2(0.35, 1.0), vec2(0.04, 0.6), vec2(0.0, 0.0),
	vec2(0.75, 1.0), vec2(0.0, 0.0), vec2(0.0, 0.0), vec2(0.05, 0.8), vec2(0.85, 1.0), vec2(0.12, 0.8), vec2(0.95, 1.0), vec2(0.90, 0.9) };

varying vec3 tone;
varying float along;

void vertex() {
	vec3 root = (MODEL_MATRIX * vec4(VERTEX.x, 0.0, VERTEX.z, 1.0)).xyz;
	float t = VERTEX.y;
	float rank = UV2.x;
	float d = distance(root.xz, focus_position.xz);
	// Blades grow in and out one after the other.
	float keep = smoothstep(band.x, band.y, d + rank * (band.y - band.x) * 0.5) * (1.0 - smoothstep(band.z - (band.w - band.z) * rank, band.w, d));
	vec4 aux = textureLod(aux_map, (root.xz + terrain_params.x) / (terrain_params.x * 2.0) + 0.5 / 2048.0, 0.0);
	// The nearest map cell, with a wobble that lets neighbours mingle.
	vec2 g = (root.xz + terrain_params.x) / terrain_params.w + 0.5 + (COLOR.ra - 0.5) * 0.9;
	int v = int(texelFetch(ground_ids, clamp(ivec2(g), ivec2(0), ivec2(4095)), 0).r * 255.0 + 0.5);
	int id = v & 15;
	vec2 grow = LAYER_GROW[id];
	float tall = aux.r * 1.2 * grow.y;
	if (aux.r > 0.93 || aux.a * 16.0 - 4.0 < 0.15 || fract(COLOR.r * 17.0) > grow.x) {
		tall = 0.0;
	}
	// Worn tracks keep a little growth between the wheels.
	float soft = float(v >> 4) * 0.16 - 1.6;
	tall *= mix(1.0, soft < -1.3 ? 0.35 : 0.0, 1.0 - smoothstep(0.0, 0.7, soft));
	float height = tall * (0.45 + 0.85 * COLOR.g) * keep;
	vec2 heading = vec2(cos(COLOR.b * 6.2831853), sin(COLOR.b * 6.2831853));
	float lean = 0.30 + 0.75 * fract(COLOR.b * 7.7);
	// Half the width of a blade: at least half a pixel, so far blades stand for whole tufts.
	float width = max(UV2.y * 0.01, d * 1.1 / (VIEWPORT_SIZE.y * PROJECTION_MATRIX[1][1]));
	bool crop = id == 8 || id == 14;
	if (crop) {
		// Drilled in rows.
		float spin = aux.b * 3.14159265;
		vec2 cross_ = vec2(sin(spin), -cos(spin));
		float gap = 0.26;
		float q = dot(root.xz, cross_);
		root.xz += cross_ * ((floor(q / gap) + 0.5) * gap - q + (COLOR.a - 0.5) * 0.05);
		lean *= id == 8 ? 0.15 : 0.8;
		height = tall * (0.75 + 0.5 * COLOR.g) * keep;
		width *= id == 8 ? 0.8 : 0.9;
	}
	vec2 hit = impact_at(root.xz);
	height *= (1.0 - 0.80 * hit.r) * (scar_count > 0 ? 1.0 - scar_mask(root.xz) : 1.0);
	vec3 w = vec3(root.x, -1000.0, root.z);
	if (height > 0.012 && !in_hole(root.xz)) {
		w.y = terrain_exact(root.xz) + (scar_count > 0 ? scar_height(root.xz) : 0.0) - hit.g * PRESS_DEPTH - 0.015;
		// Bend: own curl, wind, feet.
		float gust = wind_gust(root.xz * 2.2, 1.6);
		float flick = sin(wind_phase * 6.5 + COLOR.a * 40.0 + dot(root.xz, vec2(1.3, 0.9)));
		vec2 bow = heading * lean + wind_direction * wind_strength * (0.25 + 1.35 * gust + 0.22 * flick) * (id == 8 ? 0.25 : 1.0);
		vec2 away = root.xz - focus_position.xz;
		bow += normalize(away + vec2(1e-4)) * (1.0 - smoothstep(0.15, 0.75, length(away))) * 2.2;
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
		side = normalize(mix(side, facing * sign(dot(side, facing) + 1e-3), 0.45 + 0.4 * smoothstep(5.0, 16.0, d)));
		w += side * (UV.x - 0.5) * 2.0 * width * (0.55 + 0.45 * smoothstep(0.02, 0.30, tall)) * max(1.0 - t * t, 0.0);
	}
	float slow = textureLod(macro_noise, root.xz / 311.0, 0.0).r;
	vec3 base = LAYER_MEAN[id];
	bool grassy = id <= 1 || id == 15 || id == 12;
	base *= mix(vec3(1.0), mix(vec3(0.86, 0.98, 0.80), vec3(1.22, 1.08, 0.80), aux.g), grassy ? 1.0 : 0.25) * (0.84 + 0.32 * slow);
	vec3 plain = base;
	// Single blades vary from green to straw.
	vec3 straw = vec3(0.30, 0.225, 0.095);
	float dead = smoothstep(0.80 - 0.45 * aux.g, 1.05, COLOR.a + (id == 1 ? 0.30 : 0.0));
	base = id == 8 ? mix(base * 1.7, straw * 1.25, COLOR.a) : mix(base * (1.05 + 0.55 * t) * (0.75 + 0.5 * COLOR.a), straw, dead * (id == 14 ? 0.0 : 0.65));
	// Toward the end of the sward the blades take on the colour of the ground.
	base = mix(base, plain * (0.9 + 0.35 * t), smoothstep(band.z * 0.6, band.w, d) * step(20.0, band.w));
	base = mix(base, vec3(0.02, 0.017, 0.014), smoothstep(0.1, 0.6, hit.r));
	// Between tall blades less light gets down to the roots.
	float deep = smoothstep(0.15, 0.55, tall);
	tone = base * mix(mix(0.62, 0.36, deep), 1.0, smoothstep(0.0, 0.6 + 0.3 * deep, t)) * mix(1.0, 0.88, clamp(wetness, 0.0, 1.0));
	along = t;
	float edge = (UV.x * 2.0 - 1.0) * 0.30;
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(vec3(heading.x * edge + wind_direction.x * 0.1, 1.0, heading.y * edge + wind_direction.y * 0.1)), 0.0)).xyz);
	VERTEX = (VIEW_MATRIX * vec4(w, 1.0)).xyz;
}

void fragment() {
	ALBEDO = tone;
	BACKLIGHT = tone * (0.35 + 0.65 * along);
	// The engine turns the normal of a blade seen from behind to the ground, where no light comes from.
	NORMAL = normalize(FRONT_FACING ? NORMAL : -NORMAL);
	ROUGHNESS = 0.8;
	AO = mix(0.7, 1.0, along);
	AO_LIGHT_AFFECT = 0.2;
}
