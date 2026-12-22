shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;
// Hull of the Harrow. One material for the whole machine: vertices carry the
// layer of the texture arrays, baked occlusion, edge wear, soot and soil.
//
// COLOR    r occlusion, g edge wear, b soot and grease, a soil
// CUSTOM0  x layer (0 iron, 1 ceramic, 2 copper, 3 cable, 4 soil, 5 steel,
//          6 glow, 7 lamp glass), y glow group, zw rest position x, y
// CUSTOM1  x rest position z, y random per part
// Layer, group and position are packed into 0..1, see EXTRA_* in glb.py.

#include "res://shaders/tripod/machine_common.gdshaderinc"

uniform sampler2DArray layer_color : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray layer_detail : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D noise_map : filter_linear_mipmap, repeat_enable;

group_uniforms Condition;
/// Fresh earth all over the machine: 1 while it climbs out, fades as it walks.
uniform float soil_cover : hint_range(0.0, 1.0) = 0.0;
uniform float wear_amount : hint_range(0.0, 1.5) = 1.0;
uniform float rust_amount : hint_range(0.0, 1.5) = 1.0;
uniform float soot_amount : hint_range(0.0, 1.5) = 1.0;
uniform float normal_strength : hint_range(0.0, 2.0) = 1.0;

group_uniforms Glow;
/// Furnace slits 0..7 (x of each pair of vec4), heat of the emitter parts.
uniform vec4 slit_a = vec4(0.0);
uniform vec4 slit_b = vec4(0.0);
/// x emitter core, y emitter rings, z lamp a, w lamp b
uniform vec4 heat = vec4(0.0);
uniform vec3 slit_color : source_color = vec3(0.22, 0.52, 1.0);
uniform vec3 lamp_color : source_color = vec3(1.0, 0.74, 0.40);
uniform float glow_energy = 9.0;
/// World position of the burning emitter: lights the inside of the bell.
uniform vec3 emitter_position = vec3(0.0, -1000.0, 0.0);

instance uniform vec3 noise_offset = vec3(0.0);

varying flat int v_layer;
varying flat int v_glow;
varying vec3 v_rest;
varying float v_seed;
varying vec3 v_world_normal;
varying vec3 v_world;

void vertex() {
	v_layer = int(CUSTOM0.x * 64.0 - 0.5);
	v_glow = int(CUSTOM0.y * 64.0 + 0.5) - 1;
	v_rest = vec3(CUSTOM0.zw, CUSTOM1.x) * 128.0 - 64.0 + noise_offset;
	v_seed = CUSTOM1.y;
	v_world_normal = (MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz;
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

/// Cheap object-space noise: two planes are enough on a machine.
float grain(vec3 p, float scale) {
	return texture(noise_map, p.xy * scale + p.z * scale * 0.37).r * 0.5 + texture(noise_map, p.zy * scale + 0.31).r * 0.5;
}

float glow_level(int g) {
	if (g < 4) {
		return slit_a[g];
	}
	if (g < 8) {
		return slit_b[g - 4];
	}
	return heat[min(g - 8, 3)];
}

void fragment() {
	float layer = float(v_layer);
	float occlusion = COLOR.r;
	float wear_mask = COLOR.g;
	float soot_mask = COLOR.b;
	float soil_mask = COLOR.a;
	float macro = grain(v_rest, 0.021);
	float mid = grain(v_rest + 7.3, 0.17);
	float fine = grain(v_rest + 3.1, 1.1);
	vec3 n_world = normalize(v_world_normal);

	if (v_layer >= 6) {
		// Furnace mouths and lamp glass: self-lit, dark when cold.
		float level = v_glow >= 0 ? glow_level(v_glow) : 0.0;
		vec3 tint = v_layer == 7 ? lamp_color : slit_color;
		float facing = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
		float flicker = 0.82 + 0.36 * grain(v_rest + vec3(0.0, -TIME * 0.35, TIME * 0.11), 0.33);
		float core = v_layer == 7 ? 1.0 : mix(0.35, 1.0, facing) * flicker;
		vec3 hot = mix(tint, vec3(1.0), smoothstep(0.55, 1.6, level * core) * 0.65);
		ALBEDO = v_layer == 7 ? vec3(0.05, 0.045, 0.04) : vec3(0.012, 0.014, 0.018);
		ROUGHNESS = v_layer == 7 ? 0.06 : 0.55;
		METALLIC = 0.0;
		SPECULAR = 0.6;
		EMISSION = hot * level * core * glow_energy;
	} else {
		float scale = v_layer == 3 ? 1.0 : 0.5;
		vec2 uv = UV * scale;
		vec4 c = texture(layer_color, vec3(uv, layer));
		vec4 d = texture(layer_detail, vec3(uv, layer));
		vec3 albedo = c.rgb;
		float rough = c.a;
		float metal = v_layer == 5 ? 0.95 : (v_layer == 0 ? 0.35 : (v_layer == 2 ? 0.55 : 0.0));
		vec2 bump = d.rg * 2.0 - 1.0;
		// Every part comes from its own mould: slight tone differences.
		albedo *= 0.78 + 0.34 * fract(v_seed * 7.13) + (macro - 0.5) * 0.4;

		// Edge wear, broken up by the relief so it never forms a clean line.
		float edge = wear_mask * wear_mask * wear_amount;
		float worn = smoothstep(0.62, 0.92, edge + (mid - 0.5) * 0.9 + (d.b - 0.5) * 0.5 + (fine - 0.5) * 0.35);
		if (v_layer == 0) {
			vec4 s = texture(layer_color, vec3(uv, 5.0));
			albedo = mix(albedo, s.rgb * 0.62, worn * 0.8);
			rough = mix(rough, 0.42, worn);
			metal = mix(metal, 0.9, worn);
		} else if (v_layer == 1) {
			// Glaze chipped off: raw biscuit, then the iron stain under it.
			float deep = smoothstep(0.95, 1.25, edge + (mid - 0.5) * 1.1 + (d.b - 0.5) * 0.5);
			albedo = mix(albedo, vec3(0.30, 0.245, 0.175), worn * 0.75);
			albedo = mix(albedo, vec3(0.055, 0.042, 0.034), deep * 0.85);
			rough = mix(rough, 0.92, worn);
		} else if (v_layer == 2) {
			albedo = mix(albedo, vec3(0.42, 0.185, 0.095), worn * 0.75);
			rough = mix(rough, 0.36, worn);
			metal = mix(metal, 0.95, worn);
		}

		// Rust bleeds down from edges and out of sheltered corners.
		vec2 run = vec2(v_rest.x + v_rest.z, v_rest.y * 0.075);
		float streak = texture(noise_map, run * 0.42 + v_seed).r * 0.65 + texture(noise_map, run * vec2(1.7, 1.0) + 0.4).r * 0.35;
		float side = 1.0 - abs(n_world.y);
		float bleed = smoothstep(0.60, 0.86, streak + (1.0 - occlusion) * 0.30 + wear_mask * 0.12 + (macro - 0.5) * 0.7) * side;
		float rust = bleed * rust_amount * (v_layer == 1 ? 0.62 : (v_layer == 0 ? 0.6 : (v_layer == 5 ? 0.25 : 0.12)));
		vec3 rust_color = mix(vec3(0.082, 0.030, 0.013), vec3(0.215, 0.092, 0.034), fine);
		albedo = mix(albedo, rust_color, clamp(rust, 0.0, 1.0) * 0.72);
		rough = mix(rough, 0.88, rust * 0.8);
		metal *= 1.0 - clamp(rust, 0.0, 1.0) * 0.8;

		// Soot from the crown and grease around the bearings.
		float smear = texture(noise_map, vec2(v_rest.x - v_rest.z, v_rest.y * 0.045) * 0.55 + v_seed * 3.0).g;
		float soot = soot_mask * (0.75 + 1.5 * smear) + (macro - 0.5) * 0.55 + (streak - 0.5) * 0.45 + (1.0 - occlusion) * 0.35 - 0.06;
		soot = smoothstep(0.12, 0.95, soot) * soot_amount;
		albedo = mix(albedo, albedo * vec3(0.085, 0.085, 0.092) + 0.004, soot * 0.88);
		rough = mix(rough, 0.80, soot * 0.45);
		metal *= 1.0 - soot * 0.5;

		// Earth: always on the feet, everywhere after climbing out.
		float up = clamp(n_world.y * 0.62 + 0.38, 0.0, 1.0);
		float cover = max(soil_mask, soil_cover * (0.30 + 0.75 * up + (1.0 - occlusion) * 0.35));
		float soil = smoothstep(0.42, 0.62, cover + (mid - 0.5) * 0.75 + (fine - 0.5) * 0.35 - worn * 0.30 - (d.b - 0.5) * 0.25);
		if (soil > 0.01) {
			vec4 sc = texture(layer_color, vec3(uv * 1.0 + v_seed, 4.0));
			vec4 sd = texture(layer_detail, vec3(uv * 1.0 + v_seed, 4.0));
			albedo = mix(albedo, sc.rgb, soil);
			rough = mix(rough, sc.a, soil);
			bump = mix(bump, (sd.rg * 2.0 - 1.0) * 1.1, soil);
			metal *= 1.0 - soil;
		}

		// Rain: porous layers darken, water sits in the low spots and runs.
		float porous = v_layer == 1 ? 0.45 : 0.8;
		float film = wetness * clamp(0.55 + up * 0.5 - (d.b - 0.5) * 0.7, 0.0, 1.0);
		film *= 0.75 + 0.5 * texture(noise_map, vec2(run.x * 0.9, run.y * 1.6 - TIME * 0.05 * rain_amount)).r;
		film = clamp(film, 0.0, 1.0);
		albedo *= mix(1.0, 0.52, film * mix(porous, 1.0, soil));
		rough = mix(rough, 0.13, film * mix(0.86, 0.6, soil));
		bump *= mix(1.0, 0.55, film);

		ALBEDO = albedo;
		ROUGHNESS = clamp(rough, 0.05, 1.0);
		METALLIC = clamp(metal, 0.0, 1.0);
		SPECULAR = 0.5;
		AO = occlusion * mix(1.0, 0.55 + 0.45 * smoothstep(0.1, 0.6, d.b), 0.7);
		AO_LIGHT_AFFECT = 0.35;
		NORMAL_MAP = vec3(bump * normal_strength * 0.5 + 0.5, 1.0);
		// Whatever faces the burning emitter is lit by it, also without a real light.
		vec3 to_core = emitter_position - v_world;
		float reach = dot(to_core, to_core);
		float lit = max(dot(n_world, to_core), 0.0) / sqrt(max(reach, 0.01)) / (1.0 + reach * 0.12);
		EMISSION = slit_color * heat.x * lit * (albedo + 0.03) * occlusion * 5.0;
	}
}
