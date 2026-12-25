// Rivers, streams, ponds and lakes within a few hundred metres; farther away the ground itself
// is painted and lit as water (terrain.gdshaderinc). One see-through layer without reading the
// picture or its depth: the bed shines through by blending, its depth comes from the height
// field, and the banks are mirrored from the skyline stored in the vertices.
//   UV: current in m/s. UV2: skyline to the south and west. COLOR: rapids, square root of
//   depth / 8 m, skyline to the north and east. A skyline is the sine of its height angle.
shader_type spatial;
render_mode blend_premul_alpha, depth_draw_never, cull_back, diffuse_lambert, specular_schlick_ggx, skip_vertex_transform, shadows_disabled;

#include "world_common.gdshaderinc"

uniform sampler2D ripple_map : filter_linear_mipmap_anisotropic, repeat_enable, hint_normal;
uniform sampler2D macro_noise : filter_linear_mipmap, repeat_enable;
// Light that survives one metre of water, and the colour scattered back.
uniform vec3 clearness = vec3(0.30, 0.46, 0.40);
uniform vec3 murk : source_color = vec3(0.23, 0.25, 0.165);

varying vec3 world_pos;
varying vec2 current;
varying float rapid;
varying float deep;
// North, east, south, west.
varying vec4 skyline;

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	// The coarse levels of the ground hold the water surface themselves.
	w.y -= smoothstep(3.7, 3.98, distance(w.xz, focus_position.xz) / ground_base) * 0.7;
	world_pos = w;
	current = UV;
	rapid = COLOR.r;
	deep = COLOR.g * COLOR.g * 8.0;
	skyline = vec4(COLOR.b, COLOR.a, UV2.x, UV2.y);
	VERTEX = (VIEW_MATRIX * vec4(w, 1.0)).xyz;
	NORMAL = (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz;
}

vec2 ripple(vec2 uv, vec2 dx, vec2 dy) {
	return textureGrad(ripple_map, uv, dx, dy).rg * 2.0 - 1.0;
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

// Rings that a heavy shock in the ground throws up.
vec2 shock_rings(vec4 shock, vec2 xz) {
	vec2 away = xz - shock.xy;
	float d = length(away);
	float much = shock.w * exp(-0.9 * shock.z) * smoothstep(110.0, 15.0, d) * smoothstep(0.0, 0.3, shock.z - d / 120.0);
	return away / max(d, 0.5) * sin(d * 4.2 - shock.z * 17.0) * much;
}

// White water: a web of thin threads where two fields of noise meet, and sheets where it breaks.
// The more often it breaks (0..1), the wider the sheets.
float froth(vec2 uv, vec2 dx, vec2 dy, float breaks) {
	vec4 n = textureGrad(macro_noise, uv, dx, dy);
	float threads = smoothstep(0.17, 0.02, abs(n.a - n.g)) * smoothstep(0.25, 0.75, n.b + breaks * 0.4);
	float sheet = smoothstep(1.02 - 0.80 * breaks, 1.22 - 0.72 * breaks, n.r * 0.68 + n.a * 0.32);
	return max(threads * min(breaks * 1.3, 0.75), sheet * min(0.35 + breaks, 1.0));
}

void fragment() {
	vec2 xz = world_pos.xz;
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
	// Not too far at once: between the middle and the bank it would be drawn out into rays.
	vec2 carry = current * min(4.5, 3.6 / max(speed, 0.1));
	vec2 fine = mix(ripple((xz - carry * p1) / 3.1, dx / 3.1, dy / 3.1), ripple((xz - carry * p2) / 3.1 + 0.43, dx / 3.1, dy / 3.1), w2);
	vec2 drift = wind_direction * wind_phase * 0.35;
	vec2 swell = ripple((xz - drift) / 13.0, dx / 13.0, dy / 13.0) * 1.6;
	float open = smoothstep(0.5, 0.05, speed);
	float wind = clamp(wind_strength, 0.0, 1.6);
	vec2 slope = fine * (0.10 + 0.20 * min(speed, 1.5) + 0.45 * rapid) + swell * (0.05 + 0.20 * wind) * mix(0.45, 1.0, open);
	vec4 patches = texture(macro_noise, (xz - drift * 2.0) / 143.0 + carry * 0.0);
	slope *= 0.65 + 0.7 * patches.r;
	if (rain_amount > 0.01 && dist < 45.0) {
		slope += drops(xz, TIME) * 0.38 * rain_amount * smoothstep(45.0, 12.0, dist);
	}
	if (ground_shock_a.w + ground_shock_b.w > 0.0) {
		slope += (shock_rings(ground_shock_a, xz) + shock_rings(ground_shock_b, xz)) * 0.20 * smoothstep(110.0, 30.0, dist);
	}
	// Distant ripples average out into roughness.
	float far = smoothstep(0.05, 0.9, foot);
	vec3 nw = normalize(vec3(-slope.x * (1.0 - 0.75 * far), 1.0, -slope.y * (1.0 - 0.75 * far)));
	vec3 n = normalize((VIEW_MATRIX * vec4(nw, 0.0)).xyz);
	vec3 v = normalize(-VERTEX);

	float depth = deep;
	if (dist < 0.7 * ground_base) {
		depth = world_pos.y - terrain_exact(xz);
	}
	if (scar_count > 0) {
		depth -= scar_height(xz);
	}
	// How fast it gets deeper from one pixel to the next.
	float steep = fwidth(depth);
	depth = max(depth, 0.0);
	float down = max(abs((INV_VIEW_MATRIX * vec4(v, 0.0)).y), 0.12);
	vec3 pass = pow(clearness, vec3(min(depth * (0.45 + 0.35 / down), 30.0)));
	float edge = smoothstep(0.0, 0.07, depth);
	float cosine = clamp(dot(n, v), 0.0, 1.0);
	float fresnel = 0.02 + 0.98 * pow(1.0 - cosine, 5.0);

	// Where the mirrored ray ends below the skyline it meets the bank.
	vec3 ray = (INV_VIEW_MATRIX * vec4(reflect(-v, normalize(mix(NORMAL, n, 0.6))), 0.0)).xyz;
	vec2 aim = ray.xz * ray.xz / max(dot(ray.xz, ray.xz), 1e-5);
	float line = (ray.z < 0.0 ? skyline.x : skyline.z) * aim.y + (ray.x > 0.0 ? skyline.y : skyline.w) * aim.x;
	float bank = smoothstep(line + 0.05, line - 0.05, ray.y + (patches.g - 0.5) * 0.10);

	// Foam where the water shoals and in rapids, carried along like the ripples.
	// Below a steep bank or far away the rim would be a hard white line: there it stays away.
	float shore = 1.0 - smoothstep(0.02, 0.16 + 0.10 * patches.r, depth);
	shore *= (1.0 - smoothstep(0.03, 0.10, steep)) * (0.65 + 0.35 * sin(xz.x * 0.83 + 2.0 * sin(xz.y * 0.61)));
	float breaks = clamp(rapid * 0.62 + shore * (0.16 + 0.30 * wind + min(speed, 1.2) * 0.25), 0.0, 1.0);
	float foam = 0.0;
	if (breaks > 0.02) {
		foam = mix(froth((xz - carry * p1) / 8.7, dx / 8.7, dy / 8.7, breaks), froth((xz - carry * p2) / 8.7 + 0.31, dx / 8.7, dy / 8.7, breaks), w2);
		foam *= smoothstep(140.0, 40.0, dist) * edge;
	}

	float through = dot(pass, vec3(0.30, 0.45, 0.25));
	vec3 body = murk * (1.0 - pass) * (1.0 - fresnel);
	ALBEDO = mix(body, vec3(0.62, 0.62, 0.58), foam) * edge;
	ALPHA = edge * mix(1.0 - through * (1.0 - fresnel), 1.0, foam);
	NORMAL = n;
	ROUGHNESS = mix(0.05, 0.20, far) + foam * 0.5;
	SPECULAR = 0.5 * edge;
	METALLIC = 0.0;
	float day = mix(1.0, 0.03, night_factor);
	RADIANCE = vec4(vec3(0.085, 0.088, 0.060) * day, bank * 0.92);
}
