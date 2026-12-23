shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_lambert, specular_schlick_ggx;
// The ground that an emergence tears open: slabs, the shaft, furrows along the
// legs, turf plates, flying debris, rubble in the final crater. Every piece moves as
// a pure function of the clock. Made by tools/tripod/make_emergence.py, which
// documents the vertex data:
// CUSTOM0  pivot x, pivot z, time or strike, random 0..1
// CUSTOM1  kind, and by kind
//   0 FALL    how fast it tips, speed at which the burst throws it up, thickness
//   1 RIM     final tilt (+ inner side up), lift, thickness
//   2 SHAFT   radius in the final crater, roughness, 0 rim .. 1 bottom;
//             pivot is the direction here
//   3 FURROW  -
//   4 PLATE   direction of the hinge, final angle
//   5 DEBRIS  where it starts, metres from the centre, flight time, size
//   6 RUBBLE  size, roughness
//   7 FLAKE   direction of the hinge, final angle

#include "res://shaders/tripod/emergence_common.gdshaderinc"

/// 0 open shaft .. 1 filled up to the final crater.
uniform float settle = 0.0;
// A blow from below has thrown the lid up by so many metres.
uniform float jolt = 0.0;
/// Height change of the terrain by the crater, every 2 m from its centre.
uniform float bowl[13];
/// Light of the furnace shining up the shaft, and how deep the body is.
uniform float under = 0.0;
uniform float under_depth = 14.0;
/// 1 once the terrain itself shows the crater: only loose pieces remain.
uniform float closed = 0.0;
/// World ground arrays: rgb albedo a height; r roughness, g and a slope, b occlusion.
uniform sampler2DArray ground_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2DArray ground_normal : filter_linear_mipmap, repeat_enable;
/// Layer that grows on the site.
uniform int surface_layer = 1;
uniform float surface_tile = 3.0;

varying vec4 v_color;
varying vec3 v_rest;
varying vec3 v_normal;
varying vec3 v_glow;
varying flat float v_random;
varying flat float v_top;

vec3 spin(vec3 p, vec3 axis, float angle) {
	float s = sin(angle);
	float c = cos(angle);
	return p * c + cross(axis, p) * s + axis * dot(axis, p) * (1.0 - c);
}

// Sagging while it waits, then a dome that the rising body pushes up. The edge of
// the hole never moves, so it always meets the terrain.
float heave_height() {
	float sag = -0.42 * smoothstep(-172.0, -40.0, now) * (1.0 - smoothstep(0.0, 5.0, now));
	return sag + jolt + 4.4 * smoothstep(1.0, 16.0, now) - 2.8 * smoothstep(17.0, 36.0, now);
}

float heave(float r) {
	float d = max(1.0 - r * r / (HOLE * HOLE), 0.0);
	return heave_height() * d * d;
}

float heave_slope(float r) {
	return heave_height() * 4.0 * r / (HOLE * HOLE) * max(1.0 - r * r / (HOLE * HOLE), 0.0);
}

float bowl_at(float r) {
	float g = min(r * 0.5, 11.999);
	int i = int(g);
	return mix(bowl[i], bowl[i + 1], g - float(i));
}

// A jolt that overshoots and comes to rest at 1.
float lurch(float s, float rate) {
	return s > 0.0 ? 1.0 - exp(-rate * s) * cos(rate * 2.4 * s) : 0.0;
}

float land_at(vec2 p) {
	return land(from_site(p));
}

void vertex() {
	vec2 pivot = CUSTOM0.xy;
	float when = CUSTOM0.z;
	float random = CUSTOM0.w;
	int kind = int(CUSTOM1.x + 0.5);
	vec3 more = CUSTOM1.yzw;
	vec3 p = VERTEX;
	vec3 n = NORMAL;
	float r0 = length(pivot);
	vec2 dir = r0 > 0.05 ? pivot / r0 : vec2(1.0, 0.0);
	// Turning about this axis by a positive angle leans a piece outwards.
	vec3 across = vec3(dir.y, 0.0, -dir.x);
	float s = now - when;
	bool gone = false;
	float shake = tremor * (sin(now * 41.0 + random * 40.0) + sin(now * 27.0 + random * 71.0)) * 0.5;
	vec4 col = COLOR;
	v_rest = VERTEX;

	if (kind <= 1) {
		// Slabs hang together like cloth while they only sag; then each goes its own way.
		float loose = smoothstep(0.5, 9.0, now);
		float r = length(p.xz);
		float together = land_at(p.xz) + heave(r) + rim_height(max(r, HOLE)) * smoothstep(12.0, HOLE, r);
		float lean = heave_slope(r0) + (random - 0.5) * 0.11;
		float twist = 0.0;
		float drop = 0.0;
		vec3 hinge = vec3(pivot.x, -0.5 * more.z, pivot.y);
		if (kind == 0) {
			float fall = max(s, 0.0);
			bool thrown = more.y > 0.0;
			lean -= thrown ? (random - 0.35) * 3.4 * fall : more.x * fall * fall;
			twist = (random - 0.5) * fall * (thrown ? 2.2 : 0.5);
			drop = thrown ? 4.9 * fall * fall - more.y * fall : 0.22 * fall * fall + 4.2 * pow(max(fall - 0.9, 0.0), 2.0);
			gone = drop > 46.0 || now < -300.0;
			pivot += dir * (thrown ? fall * 1.4 * (random - 0.4) : -min(fall * 0.55, 3.0));
		} else {
			float k = lurch(s, 1.5);
			lean += more.x * k;
			drop = -more.y * k;
			hinge += vec3(dir.x, 0.0, dir.y) * 2.1;
			gone = now < -300.0;
		}
		vec3 q = p - hinge;
		q = spin(q, across, lean);
		q = spin(q, vec3(0.0, 1.0, 0.0), twist);
		n = mix(n, spin(spin(n, across, lean), vec3(0.0, 1.0, 0.0), twist), loose);
		vec3 apart = q + hinge + vec3(pivot.x - CUSTOM0.x, 0.0, pivot.y - CUSTOM0.y);
		apart.y += land_at(hinge.xz) + heave(r0) + rim_height(HOLE) * smoothstep(12.0, HOLE, r0) - drop;
		p.y += together;
		p = mix(p, apart, loose);
		p.y += shake;
	} else if (kind == 2) {
		float r = length(p.xz);
		vec2 low = pivot * more.x;
		float final = land_at(low) + (more.x < HOLE ? bowl_at(more.x) + 0.18 + more.y * 0.55 * smoothstep(23.5, 20.0, more.x) : rim_height(more.x) - 0.12);
		float k = smoothstep(0.0, 1.0, settle * 1.35 - 0.35 * more.z);
		p.y += land_at(p.xz * (HOLE / max(r, HOLE))) + rim * smoothstep(14.0, HOLE, r);
		// Earth sliding down the walls keeps them moving.
		p.y -= 0.8 * smoothstep(17.0, 60.0, now) * more.z;
		p = mix(p, vec3(low.x, final - closed * 1.4, low.y), k);
		n = normalize(mix(n, vec3(-pivot.x * 0.35, 1.0, -pivot.y * 0.35), k));
		col.r = mix(col.r, 0.85, k);
		col.a = mix(col.a, 0.10 + 0.12 * random, k);
		gone = now < 5.0 || closed > 0.99;
	} else if (kind == 3) {
		float k = lurch(s, 2.6);
		p.y = land_at(p.xz) + rim_height(length(p.xz)) + mix(-0.6, p.y, k);
		gone = s <= 0.0;
	} else if (kind == 4 || kind == 7) {
		float k = kind == 4 ? lurch(s, 2.2) : lurch((strikes - when) * 1.3 + (strikes >= when && strikes < when + 1.0 ? since : 0.0), 1.6);
		vec3 hinge = vec3(pivot.x, -0.04, pivot.y);
		vec3 axis = vec3(cos(more.x), 0.0, sin(more.x));
		p = spin(p - hinge, axis, more.y * k) + hinge;
		n = spin(n, axis, more.y * k);
		p.y += land_at(pivot) + rim_height(r0) + (kind == 7 ? heave(r0) - 0.5 * smoothstep(0.0, 5.0, now) : 0.0) + shake;
		gone = k <= 0.0 || (kind == 7 && now > 5.0);
	} else if (kind == 5) {
		float u = clamp(s / more.y, 0.0, 1.0);
		float tumble = (1.0 - u) * (6.0 + 8.0 * random);
		vec3 axis = normalize(vec3(random - 0.5, 0.35, fract(random * 7.3) - 0.5));
		p = spin(p, axis, tumble + random * 6.0);
		n = spin(n, axis, tumble + random * 6.0);
		vec2 at = mix(dir * more.x, pivot, u);
		p += vec3(at.x, land_at(at) + rim_height(max(length(at), HOLE)) + more.z * 0.10 + 1.226 * more.y * more.y * 4.0 * u * (1.0 - u), at.y);
		gone = s <= 0.0;
	} else {
		vec3 axis = normalize(vec3(random - 0.5, 0.3, fract(random * 5.7) - 0.5));
		p = spin(p, axis, random * 6.0);
		n = spin(n, axis, random * 6.0);
		p += vec3(pivot.x, land_at(pivot) + bowl_at(r0) + more.x * 0.12 - 5.0 * (1.0 - smoothstep(0.35, 1.0, settle)), pivot.y);
		gone = settle < 0.3;
	}
	if (kind > 1) {
		col.b = 0.0;
	}
	v_top = NORMAL.y > 0.99 && COLOR.g > 0.5 ? 1.0 : 0.0;
	v_random = random;
	if (kind == 5) {
		v_rest.xz += pivot;
	}
	v_color = col;
	v_normal = (MODEL_MATRIX * vec4(n, 0.0)).xyz;
	// The furnace below shines on whatever faces down the shaft.
	vec3 to_core = vec3(0.0, -under_depth, 0.0) - p;
	float d2 = dot(to_core, to_core);
	float face = max(dot(n, to_core) / sqrt(d2 + 0.01), 0.0) * 0.8 + 0.2;
	v_glow = FURNACE * under * face * 42.0 / (30.0 + d2) * (kind == 2 || kind <= 1 ? 1.0 : 0.0);
	if (gone) {
		p = vec3(0.0, -60.0, 0.0);
	}
	VERTEX = p;
	NORMAL = n;
}

void fragment() {
	float depth = v_color.a * 8.0;
	vec4 blot = texture(noise_map, v_rest.xz * 0.043 + (v_top > 0.5 ? 0.0 : v_random * 3.7));
	float r = length(v_rest.xz);
	// Layers of soil, their borders wavering: sod, topsoil, clay, gravel, rock.
	float d = depth + (blot.r - 0.5) * 1.1 + (blot.g - 0.5) * 0.5;
	int layer = 4;
	float tile = 2.8;
	vec3 tint = vec3(0.84, 0.74, 0.64);
	if (d > 5.6) {
		layer = 10;
		tile = 5.0;
		tint = vec3(0.78);
	} else if (d > 3.9) {
		layer = 6;
		tile = 1.8;
		tint = vec3(0.84, 0.76, 0.68);
	} else if (d > 1.5) {
		layer = 5;
		tile = 3.0;
		tint = vec3(1.38, 1.02, 0.68);
	} else if (d > 0.35) {
		layer = 5;
		tile = 3.0;
		tint = vec3(0.90, 0.76, 0.62);
	}
	bool top = v_top > 0.5;
	vec2 uv = UV;
	if (top) {
		uv = v_rest.xz;
		// Outside the scorched middle some of the turf is left.
		bool turf = blot.r + (r - 20.0) * 0.012 > 0.44;
		layer = turf ? surface_layer : 4;
		tile = turf ? surface_tile : 2.8;
		tint = vec3(0.92);
	}
	vec4 color = texture(ground_albedo, vec3(uv / tile, float(layer)));
	vec4 relief = texture(ground_normal, vec3(uv / tile, float(layer)));
	vec3 albedo = color.rgb * tint * (0.86 + 0.28 * blot.b);
	float rough = relief.r;
	float glass_heat = 0.0;
	vec4 crack = vec4(0.0);
	if (top) {
		// Burnt like the terrain around it, see WorldImpacts and terrain.gdshaderinc.
		float burn = 0.9 * smoothstep(34.8, 12.2, r);
		albedo = mix(albedo, vec3(0.034, 0.028, 0.023) + albedo * 0.12, smoothstep(0.05, 0.75, burn + (color.a - 0.5) * 0.35 * burn));
		crack = crack_state(v_rest.xz, glass_heat);
		albedo = mix(albedo, burnt(v_rest.xz), 0.90 * scorch(v_rest.xz, crack));
		if (now >= 40.0) {
			crack = vec4(0.0);
			glass_heat = 0.0;
		} else {
			crack *= 1.0 - smoothstep(6.0, 20.0, now) * vec4(1.0, 1.0, 0.0, 0.0);
			albedo = mix(albedo, vec3(0.012, 0.010, 0.009), max(crack.x, crack.z * 0.5));
			rough = mix(rough, 0.18, crack.w * (1.0 - crack.x));
		}
	}
	float wet = clamp(wetness, 0.0, 1.0) * (top ? 1.0 : 0.6);
	albedo *= mix(1.0, 0.60, wet);
	rough *= mix(1.0, 0.6, wet);

	vec3 n = normalize(v_normal);
	vec3 t = normalize(cross(vec3(0.31, 0.94, 0.17), n));
	vec2 bump = vec2(relief.a, relief.g) * 2.0 - 1.0;
	n = normalize(n + (t * bump.x + cross(n, t) * bump.y) * (top ? 0.7 : 1.1));

	ALBEDO = albedo;
	ROUGHNESS = clamp(rough, 0.1, 1.0);
	SPECULAR = 0.3;
	AO = v_color.r * mix(1.0, relief.b, 0.8);
	AO_LIGHT_AFFECT = 0.7;
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	vec3 light = v_glow * (albedo * 3.0 + 0.02);
	// Broken edges smoulder, hottest where the crack is youngest.
	light += EMBER * ember * v_color.b * smoothstep(0.62, 0.95, blot.g * 0.6 + blot.a * 0.6) * (top ? 0.12 : 0.45) * smoothstep(2.6, 0.0, depth) * smoothstep(26.0, 12.0, r);
	light += EMBER * crack.y * 1.9 + EMBER * glass_heat;
	EMISSION = min(dither(light, FRAGCOORD.xy), vec3(2.0)) / EXPOSURE;
}
