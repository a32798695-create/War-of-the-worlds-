shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_lambert, specular_schlick_ggx;
// Hull of the Harrow. One material for the whole machine, five texture reads.
//
// COLOR    r occlusion, g edge wear, b soot and grease, a soil
//          (glow group: g is a light gradient, 1 at the hot core)
// CUSTOM0  x kind (0 iron, 1 ceramic, 2 copper, 3 rubber, 4 soil, 5 steel,
//          6 furnace, 7 lamp glass), y glow group, zw rest position x, y
// CUSTOM1  x rest position z, y random per part
// UV       metres, for the tiling layers. UV2: atlas of the nearest level; the
//          other levels point at a neutral texel.
// Kind, group and position are packed into 0..1, see EXTRA_* in glb.py.

#include "res://shaders/tripod/machine_common.gdshaderinc"

/// R, G tangent normal, B occlusion, A wear. Layer 0 leg, 1 body.
uniform sampler2DArray bake_map : filter_linear_mipmap, repeat_disable;
/// Iron, ceramic, copper, soil.
uniform sampler2DArray layer_color : source_color, filter_linear_mipmap, repeat_enable;
/// R, G tangent normal, B roughness, A height.
uniform sampler2DArray layer_detail : filter_linear_mipmap, repeat_enable;
/// R soft, G fine, B cells, A ridges.
uniform sampler2D noise_map : filter_linear_mipmap, repeat_enable;

group_uniforms Condition;
/// Fresh earth all over the machine: 1 while it climbs out, fades as it walks.
uniform float soil_cover : hint_range(0.0, 1.0) = 0.0;
uniform float wear_amount : hint_range(0.0, 1.5) = 1.0;
uniform float rust_amount : hint_range(0.0, 1.5) = 1.0;
uniform float soot_amount : hint_range(0.0, 1.5) = 1.0;

group_uniforms Glow;
/// Furnace slits 0..7, heat of the emitter parts.
uniform vec4 slit_a = vec4(0.0);
uniform vec4 slit_b = vec4(0.0);
/// x emitter core, y emitter rings, z lamp a, w lamp b
uniform vec4 heat = vec4(0.0);
uniform vec3 slit_color : source_color = vec3(0.16, 0.44, 1.0);
uniform vec3 lamp_color : source_color = vec3(1.0, 0.72, 0.38);
/// World position of the burning emitter: lights the inside of the bell.
uniform vec3 emitter_position = vec3(0.0, -1000.0, 0.0);

/// xyz shift of the noise per part, w layer of bake_map.
instance uniform vec4 part = vec4(0.0);

varying flat int v_kind;
varying flat float v_layer;
varying flat float v_level;
varying flat vec4 v_random;
varying vec3 v_rest;
varying vec3 v_world_normal;
varying float v_emitter;

float glow_level(int g) {
	if (g < 0) {
		return 0.0;
	}
	if (g < 4) {
		return slit_a[g];
	}
	if (g < 8) {
		return slit_b[g - 4];
	}
	return heat[min(g - 8, 3)];
}

void vertex() {
	v_kind = int(CUSTOM0.x * 64.0 - 0.5);
	v_level = glow_level(int(CUSTOM0.y * 64.0 + 0.5) - 1);
	v_layer = v_kind == 1 ? 1.0 : (v_kind == 2 ? 2.0 : (v_kind == 4 ? 3.0 : 0.0));
	v_rest = vec3(CUSTOM0.zw, CUSTOM1.x) * 128.0 - 64.0;
	v_random = fract(CUSTOM1.y * vec4(7.13, 13.71, 29.17, 1.0) + vec4(0.0, 0.31, 0.67, 0.0));
	v_world_normal = (MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz;
	// Whatever faces the burning emitter is lit by it, also without a real light.
	vec3 to_core = emitter_position - (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float reach = dot(to_core, to_core);
	v_emitter = heat.x * 5.0 / (1.0 + reach * 0.12) * smoothstep(-0.1, 1.0, dot(normalize(v_world_normal), to_core) / sqrt(max(reach, 0.01)));
}

void fragment() {
	vec2 side = vec2(v_rest.x + v_rest.z, v_rest.y) + part.xy;
	if (v_kind >= 6) {
		// Furnace and lamp glass: self-lit, dark when cold. COLOR.g runs from the
		// edge of the slit to its core, the bake darkens what the bars cover.
		vec3 light;
		if (v_kind == 7) {
			light = mix(lamp_color, vec3(1.0, 0.95, 0.84), smoothstep(0.35, 1.0, v_level) * 0.7) * v_level * 2.0;
		} else {
			float flame = texture(noise_map, vec2(side.x * 0.21, side.y * 0.055 - TIME * 0.02)).r;
			float slow = texture(noise_map, vec2(side.y * 0.013 + TIME * 0.007, v_random.x)).r;
			float body = clamp(0.25 + 1.1 * COLOR.g * COLOR.g + (flame - 0.5) * 2.2, 0.12, 1.5) * (0.35 + 1.3 * slow);
			float hot = v_level * body * mix(0.25, 1.0, texture(bake_map, vec3(UV2, part.w)).b);
			light = mix(slit_color * hot * 1.25, vec3(0.80, 0.93, 1.0) * hot * 1.35, smoothstep(0.55, 1.35, hot));
		}
		ALBEDO = vec3(0.012, 0.013, 0.016);
		ROUGHNESS = v_kind == 7 ? 0.08 : 0.6;
		EMISSION = min(light, vec3(2.0)) / EXPOSURE;
	} else {
		vec4 bake = texture(bake_map, vec3(UV2, part.w));
		vec4 blot = texture(noise_map, side * 0.071 + v_random.xy);
		vec4 run = texture(noise_map, vec2(side.x * 0.31 + v_random.z, side.y * 0.021));
		vec3 n_world = normalize(v_world_normal);
		float occlusion = COLOR.r * bake.b;
		float up = clamp(n_world.y * 0.62 + 0.38, 0.0, 1.0);
		bool recess = v_level > 0.0 || COLOR.g > 0.99 && bake.a == 0.0 && v_kind == 0;
		float edge = max(recess ? 0.0 : COLOR.g, bake.a) * wear_amount;
		float speck = blot.g - 0.5;
		float broken = (blot.r - 0.5) * 1.1 + speck * 0.45;
		float worn = smoothstep(0.55, 0.95, edge + broken * 0.8);

		// Earth: always on the feet, everywhere after climbing out. A crust has a
		// sharp rim, so it simply replaces the layer.
		float cover = max(COLOR.a, soil_cover * (0.30 + 0.75 * up + (1.0 - occlusion) * 0.35));
		float soil = step(0.52, cover + (blot.r - 0.5) * 1.1 + speck * 0.5 - worn * 0.30);
		float layer = mix(v_layer, 3.0, soil);
		vec3 uv = vec3(UV * 0.5, layer);
		vec3 albedo = texture(layer_color, uv).rgb;
		vec4 detail = texture(layer_detail, uv);
		float rough = detail.b;
		float metal = 0.0;

		if (soil < 0.5) {
			float tone = v_random.x;
			if (v_kind == 1) {
				// Dirty bone grey; every plate was fired and replaced on its own.
				albedo = mix(vec3(dot(albedo, vec3(0.34))), albedo * vec3(1.04, 1.0, 0.92), 0.4 + 0.5 * v_random.y);
				albedo *= (0.24 + 0.24 * tone) * (0.72 + 0.56 * blot.r);
				rough = clamp(rough + (v_random.y - 0.42) * 0.42, 0.24, 0.9);
				// Glaze chipped off: raw biscuit, then the iron under it.
				float deep = smoothstep(0.80, 1.05, edge + broken * 0.55);
				albedo = mix(albedo, vec3(0.105, 0.082, 0.057), worn * 0.7);
				albedo = mix(albedo, vec3(0.022, 0.018, 0.016), deep);
				rough = mix(rough, 0.9, worn);
			} else if (v_kind == 2) {
				albedo *= 0.62 + 0.55 * tone;
				albedo = mix(albedo, vec3(0.34, 0.15, 0.08), worn * 0.7);
				rough = mix(rough, 0.38, worn);
				metal = mix(0.35, 0.9, worn);
			} else if (v_kind == 5) {
				albedo = albedo * 1.6 + vec3(0.10, 0.098, 0.094) * (0.6 + 0.7 * tone);
				rough = rough * 0.62;
				metal = 0.85;
			} else if (v_kind == 3) {
				albedo *= 0.7;
				rough = 0.82;
			} else {
				albedo *= 0.75 + 0.7 * tone;
				albedo = mix(albedo, vec3(0.20, 0.195, 0.185), worn * 0.65);
				rough = mix(rough, 0.42, worn);
				metal = mix(0.30, 0.85, worn);
			}

			// Rust and dirty water run down from edges and out of corners.
			float wall = 1.0 - abs(n_world.y);
			float bleed = smoothstep(0.52, 0.78, run.r * 0.75 + run.g * 0.25 + (1.0 - occlusion) * 0.28 + edge * 0.10 + (blot.r - 0.5) * 0.4) * wall;
			float rust = bleed * rust_amount * (v_kind == 1 ? 0.55 : (v_kind == 2 ? 0.2 : 0.6));
			albedo = mix(albedo, mix(vec3(0.050, 0.019, 0.009), vec3(0.150, 0.062, 0.024), blot.g), rust);
			rough = mix(rough, 0.9, rust * 0.7);
			metal *= 1.0 - rust;
			float wash = smoothstep(0.50, 0.70, run.g * 0.5 + run.a * 0.35 + (blot.r - 0.5) * 0.4) * wall;
			albedo *= 1.0 - wash * (v_kind == 1 ? 0.42 : 0.2);

			// Soot from the crown and grease around the bearings.
			float soot = COLOR.b * (0.8 + 1.3 * run.r) + (blot.r - 0.5) * 0.7 + (1.0 - occlusion) * 0.35 - 0.10;
			soot = smoothstep(0.12, 0.95, soot) * soot_amount;
			albedo = mix(albedo, albedo * 0.10 + 0.003, soot * 0.9);
			rough = mix(rough, 0.82, soot * 0.5);
			metal *= 1.0 - soot * 0.6;
		}

		// Rain: porous layers darken, water sits in low spots and runs.
		float film = clamp(wetness * (0.62 + up * 0.5 - (detail.a - 0.5) * 0.7), 0.0, 1.0);
		albedo *= 1.0 - 0.42 * film;
		rough = mix(rough, 0.16, film * (soil > 0.5 ? 0.55 : 0.8));

		// The nearest level fades its baked relief out before the next one takes over.
		float close = 1.0 - smoothstep(42.0, 66.0, -VERTEX.z);
		vec2 bump = (bake.rg * 2.0 - 1.0) * close + (detail.rg * 2.0 - 1.0) * (1.0 - 0.45 * film);

		ALBEDO = albedo;
		ROUGHNESS = clamp(rough, 0.08, 1.0);
		METALLIC = clamp(metal, 0.0, 1.0);
		AO = occlusion;
		AO_LIGHT_AFFECT = 0.45;
		NORMAL_MAP = vec3(bump * 0.5 + 0.5, 1.0);
		EMISSION = slit_color * (albedo + 0.03) * v_emitter * occlusion / EXPOSURE;
		if (v_level > 0.0) {
			EMISSION += slit_color * (albedo * 2.0 + 0.10) * v_level * COLOR.g * COLOR.g * 1.6 / EXPOSURE;
		}
	}
}
