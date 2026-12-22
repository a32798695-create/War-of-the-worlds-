// Rivers, streams, ponds and lakes: refraction through depth-tinted water, ripples that
// travel with the current, foam at the shore, rain rings and reflected banks.
shader_type spatial;
render_mode blend_mix, depth_draw_always, cull_disabled, diffuse_burley, specular_schlick_ggx, skip_vertex_transform, shadows_disabled;

#include "world_common.gdshaderinc"

uniform sampler2D ripple_map : filter_linear_mipmap_anisotropic, repeat_enable, hint_normal;
uniform sampler2D macro_noise : filter_linear_mipmap, repeat_enable;
uniform sampler2D screen_map : hint_screen_texture, filter_linear, repeat_disable;
uniform sampler2D depth_map : hint_depth_texture, filter_nearest, repeat_disable;
// Light that survives one metre of water, and the colour scattered back.
uniform vec3 clearness = vec3(0.30, 0.46, 0.40);
uniform vec3 murk : source_color = vec3(0.115, 0.125, 0.085);
uniform int mirror_steps = 18;
uniform float reach = 60.0;

varying vec3 world_pos;
varying vec2 current;
varying float rapid;

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_pos = w;
	current = UV;
	rapid = COLOR.r;
	VERTEX = (VIEW_MATRIX * vec4(w, 1.0)).xyz;
	NORMAL = (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz;
}

vec2 ripple(vec2 uv, vec2 dx, vec2 dy) {
	return textureGrad(ripple_map, uv, dx, dy).rg * 2.0 - 1.0;
}

vec3 scene_at(vec2 uv, mat4 inverse_projection, out bool sky) {
	float d = textureLod(depth_map, uv, 0.0).r;
	sky = d <= 0.000001;
	vec4 v = inverse_projection * vec4(uv * 2.0 - 1.0, d, 1.0);
	return v.xyz / v.w;
}

// Expanding rings from raindrops.
vec2 drops(vec2 p, float t) {
	vec2 g = vec2(0.0);
	for (int layer = 0; layer < 2; layer++) {
		vec2 q = p * (layer == 0 ? 3.1 : 5.3) + float(layer) * 17.0;
		vec2 id = floor(q);
		vec2 f = fract(q) - 0.5;
		vec2 r = hash22(id);
		float phase = fract(t * (0.9 + 0.5 * r.x) + r.y);
		vec2 o = f - (hash22(id + floor(t * (0.9 + 0.5 * r.x) + r.y)) - 0.5) * 0.5;
		float d = length(o);
		float ring = sin((d - phase * 0.46) * 44.0) * smoothstep(0.10, 0.0, abs(d - phase * 0.46)) * (1.0 - phase);
		g += normalize(o + 1e-4) * ring;
	}
	return g;
}

void fragment() {
	vec2 xz = world_pos.xz;
	if (in_hole(xz) || (scar_count > 0 && scar_height(xz) > 0.6)) {
		discard;
	}
	vec2 dx = dFdx(xz);
	vec2 dy = dFdy(xz);
	float foot = max(length(dx), length(dy));
	float dist = length(VERTEX);
	float speed = length(current);
	// Two phases of the same ripples, each carried by the current, fade into one another.
	float cycle = TIME * 0.22;
	float p1 = fract(cycle);
	float p2 = fract(cycle + 0.5);
	float w2 = abs(p1 - 0.5) * 2.0;
	vec2 carry = current * 4.5;
	vec2 n1 = ripple((xz - carry * p1) / 3.1, dx / 3.1, dy / 3.1);
	vec2 n2 = ripple((xz - carry * p2) / 3.1 + 0.43, dx / 3.1, dy / 3.1);
	vec2 fine = mix(n1, n2, w2);
	vec2 drift = wind_direction * wind_phase * 0.35;
	vec2 swell = ripple((xz - drift) / 11.0, dx / 11.0, dy / 11.0) + ripple((xz.yx - drift * 0.8) / 23.0 + 0.3, dx.yx / 23.0, dy.yx / 23.0);
	float open = smoothstep(0.5, 0.05, speed);
	float wind = clamp(wind_strength, 0.0, 1.6);
	vec2 slope = fine * (0.10 + 0.20 * min(speed, 1.5) + 0.45 * rapid) + swell * (0.05 + 0.20 * wind) * mix(0.45, 1.0, open);
	float gust = texture(macro_noise, (xz - drift * 2.0) / 143.0).r;
	slope *= 0.65 + 0.7 * gust;
	if (rain_amount > 0.01 && dist < 45.0) {
		slope += drops(xz, TIME) * 0.38 * rain_amount * smoothstep(45.0, 12.0, dist);
	}
	// Distant ripples average out into roughness.
	float far = smoothstep(0.05, 0.9, foot);
	vec3 nw = normalize(vec3(-slope.x * (1.0 - 0.75 * far), 1.0, -slope.y * (1.0 - 0.75 * far)));
	vec3 n = normalize((VIEW_MATRIX * vec4(nw, 0.0)).xyz);
	vec3 v = normalize(-VERTEX);
	bool sky;
	vec3 straight = scene_at(SCREEN_UV, INV_PROJECTION_MATRIX, sky);
	float thick = max(length(straight) - dist, 0.0);
	vec2 bend = (n.xy - NORMAL.xy) * clamp(thick * 0.35, 0.0, 1.0) * 0.16 / max(dist * 0.12, 1.0);
	vec2 uv = SCREEN_UV + vec2(bend.x, -bend.y);
	vec3 seen = scene_at(uv, INV_PROJECTION_MATRIX, sky);
	if (seen.z > VERTEX.z || sky) {
		uv = SCREEN_UV;
		seen = straight;
	}
	thick = max(length(seen) - dist, 0.0);
	float bed = terrain_smooth(xz);
	float depth = max(world_pos.y - bed, 0.0);
	vec3 pass = pow(clearness, vec3(min(thick, 30.0) * 0.8 + depth * 0.35));
	vec3 below = textureLod(screen_map, uv, 0.0).rgb;
	// The sheet also ends softly where it meets the bank.
	float edge = smoothstep(0.0, 0.10, min(thick, depth * 1.6));
	float cosine = clamp(dot(n, v), 0.0, 1.0);
	float fresnel = 0.02 + 0.98 * pow(1.0 - cosine, 5.0);

	// Reflected banks and trees, found by marching through the depth buffer.
	vec3 mirror = vec3(0.0);
	float found = 0.0;
	if (mirror_steps > 0 && fresnel > 0.03) {
		vec3 ray = reflect(-v, normalize(mix(NORMAL, n, 0.55)));
		float jitter = hash12(FRAGCOORD.xy + fract(TIME) * 61.0);
		float span = 0.5;
		vec3 at = VERTEX + ray * span * (0.3 + jitter);
		for (int i = 0; i < mirror_steps; i++) {
			vec4 c = PROJECTION_MATRIX * vec4(at, 1.0);
			vec2 q = c.xy / c.w * 0.5 + 0.5;
			if (q.x < 0.0 || q.x > 1.0 || q.y < 0.0 || q.y > 1.0 || c.w <= 0.0) {
				break;
			}
			bool nothing;
			vec3 hit = scene_at(q, INV_PROJECTION_MATRIX, nothing);
			float behind = hit.z - at.z;
			if (!nothing && behind > 0.0 && behind < span * 1.6 + 0.6) {
				vec2 border = smoothstep(vec2(0.0), vec2(0.08), q) * smoothstep(vec2(0.0), vec2(0.08), 1.0 - q);
				mirror = textureLod(screen_map, q, 0.0).rgb;
				found = border.x * border.y;
				break;
			}
			span *= 1.32;
			at += ray * span;
		}
	}

	// Foam where the water shoals and in rapids.
	float shore = 1.0 - smoothstep(0.02, 0.16 + 0.10 * gust, depth);
	vec2 fuv = xz / 2.1 - carry * 0.12;
	float bubbles = texture(macro_noise, (xz - carry * p1) / 2.6).a * (1.0 - w2) + texture(macro_noise, (xz - carry * p2) / 2.6 + 0.37).a * w2;
	float foam = smoothstep(0.62, 0.90, bubbles + shore * 0.16 * (0.3 + min(speed, 1.0)) + rapid * 0.42) * clamp(rapid * 1.5 + shore * (0.25 + 0.5 * wind + min(speed, 1.2) * 0.4), 0.0, 1.0);
	foam *= smoothstep(140.0, 40.0, dist);

	vec3 body = murk * (1.0 - pass);
	ALBEDO = mix(body, vec3(0.62, 0.62, 0.58), foam);
	EMISSION = below * pass * (1.0 - fresnel) * (1.0 - foam);
	ALPHA = edge;
	NORMAL = n;
	ROUGHNESS = mix(0.045, 0.20, far) + foam * 0.5;
	SPECULAR = 0.5;
	METALLIC = 0.0;
	RADIANCE = vec4(mirror, found);
}
