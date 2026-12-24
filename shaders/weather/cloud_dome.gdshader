shader_type texture_blit;
render_mode blend_disabled;
// Ray-marches the clouds into a sky-dome texture, one tile per call. SkyDome
// spreads a full picture over many frames, so each texel can afford far more
// steps and real light marches than a per-frame cloud pass could.
//
//   COLOR0  rgb light scattered towards the eye, a transmittance
//   COLOR1  r answer to a flash in the storm core, g answer to a flash anywhere,
//           b mean distance / 40 km, a rain or cloud thickness
//
// All uniforms are frozen while one picture is being drawn.

#include "sky_common.gdshaderinc"

uniform sampler3D shape_noise : repeat_enable, filter_linear_mipmap;
uniform sampler3D detail_noise : repeat_enable, filter_linear_mipmap;
uniform sampler2D cloud_map : repeat_enable, filter_linear_mipmap;

uniform vec4 region = vec4(0.0, 0.0, 1.0, 1.0);
uniform float dome_size = 1024.0;
uniform int march_steps = 72;
uniform int light_steps = 5;
uniform float step_growth = 0.03;

uniform vec3 eye = vec3(0.0, 20.0, 0.0);
// How far the wind has carried the clouds, and how far they have changed.
uniform vec2 drift = vec2(0.0);
uniform float evolution = 0.0;

group_uniforms weather;
uniform float cloud_base = 1100.0;
uniform float cloud_thickness = 1500.0;
uniform float coverage = 0.4;
// 0 flat sheets .. 1 heaped cumulus
uniform float cloud_type = 1.0;
uniform float cloud_density = 1.0;
uniform float rain_shafts = 0.0;
uniform float visibility = 26000.0;

group_uniforms storm;
// xz centre, y ground height there
uniform vec3 storm_center = vec3(0.0);
// Where the storm comes from (unit xz) and how much of the sky it has taken.
uniform vec2 storm_from = vec2(-1.0, 0.0);
uniform float storm_cover = 0.0;
uniform float storm_core = 0.0;
uniform float storm_spin = 0.0;
uniform float storm_lowering = 0.0;
uniform float storm_yellow = 0.0;
uniform float storm_ember = 0.0;
uniform float storm_radius = 11000.0;

group_uniforms light;
// Brightest light on the clouds: the sun, or the pale horizon under a storm.
uniform vec3 key_direction = vec3(0.0, 0.5, 0.86);
uniform vec3 key_light = vec3(2.0);
uniform vec3 ambient_high = vec3(0.3, 0.4, 0.6);
uniform vec3 ambient_low = vec3(0.12, 0.12, 0.1);
uniform vec3 air_tint = vec3(1.0);
uniform float air_grey = 0.0;
uniform vec3 yellow_light = vec3(0.62, 0.415, 0.016);
uniform vec3 ember_light = vec3(0.40, 0.124, 0.005);
uniform float black_albedo = 0.55;

const float STORM_TOP = 2900.0;
const float EYE_RADIUS = 380.0;

float saturate_(float x) {
	return clamp(x, 0.0, 1.0);
}

// Mip level at which one voxel is as wide as the footprint of a dome texel.
float level(float foot, float voxel) {
	return max(log2(foot / voxel), 0.0);
}

// Extinction per metre of the everyday cloud layer. `fine` adds the small
// erosion only the primary march needs. `foot` is the width in metres to resolve.
float fair_cloud(vec3 p, float altitude, float foot, bool fine) {
	float h = (altitude - cloud_base) / cloud_thickness;
	if (h <= 0.0 || h >= 1.0 || coverage <= 0.0) {
		return 0.0;
	}
	vec2 q = p.xz - drift;
	vec4 map = textureLod(cloud_map, q / 21000.0, 0.0);
	float local = map.r * 0.72 + map.g * 0.28;
	float amount = saturate_((local - 1.0 + coverage) / 0.30);
	if (amount <= 0.0) {
		return 0.0;
	}
	float heaped = 0.0;
	float sheet = 0.0;
	vec3 at = vec3(q.x, altitude + evolution, q.y);
	if (cloud_type < 1.0) {
		// Sheets: smooth noise between two level surfaces.
		float k = h / (0.55 + 0.45 * map.b);
		if (k < 1.0) {
			// Flat layers: the pattern changes six times faster upwards than
			// sideways, or every gap would hang down like a curtain.
			float n = textureLod(shape_noise, at / vec3(7800.0, 1250.0, 7800.0), level(foot, 32.0)).g;
			float torn = textureLod(shape_noise, at.zyx / vec3(2100.0, 620.0, 2100.0), level(foot, 18.7)).r;
			n = n * 0.68 + torn * 0.32;
			float profile = smoothstep(0.0, 0.22, k) * (1.0 - smoothstep(0.6, 1.0, k));
			sheet = saturate_((n - 1.0 + amount * profile) / 0.62);
			if (fine && sheet > 0.0) {
				float wisp = textureLod(detail_noise, at / 900.0, level(foot, 19.0)).g;
				sheet = saturate_(sheet - wisp * 0.30 * (1.0 - sheet));
			}
		}
	}
	if (cloud_type > 0.0) {
		// Heaps: each column of rising air has a level base and a domed top that
		// billows of three sizes push outwards. Nothing floats free.
		float smooth_level = 2.2 + level(foot, 160.0);
		float near_mass = (textureLod(shape_noise, vec3(q.x, 700.0, q.y) / 5200.0, smooth_level).r - 1.06 + amount) / 0.55;
		if (near_mass > -0.55) {
			vec4 shape = textureLod(shape_noise, at / vec3(2300.0, 2100.0, 2300.0), level(foot, 22.7));
			float lump = shape.r * 0.55 + shape.b * 0.45 - 0.52;
			vec4 billows = vec4(0.60, 0.70, 0.5, 0.52);
			float small = 0.55;
			if (fine) {
				billows = textureLod(detail_noise, at / 640.0, level(foot, 13.0));
				small = textureLod(detail_noise, at.zyx / 215.0, level(foot, 4.5)).r;
			}
			// The outline wanders because the place is shifted, not the height: the
			// dome of a column is so steep at its rim that a change of height would
			// hardly move the edge, and one of mass would shed crumbs all around.
			vec2 wander = (vec2(shape.g, shape.a) - vec2(0.5, 0.6)) * 620.0 + (vec2(billows.r, billows.a) - vec2(0.60, 0.52)) * 230.0 + (small - 0.55) * vec2(60.0, -60.0);
			float mass = (textureLod(shape_noise, vec3(q.x + wander.x, 700.0, q.y + wander.y) / 5200.0, smooth_level).r - 1.06 + amount) / 0.55;
			mass = saturate_(mass + lump * 0.24 + (billows.r - 0.60) * 0.16);
			if (mass > 0.0) {
				float top = sqrt(mass) * (0.14 + 0.44 * amount * (0.25 + 0.75 * map.b));
				h -= max(shape.g - 0.35, 0.0) * 0.085;
				float room = top - h;
				room += lump * mix(0.20, 0.34, smoothstep(0.0, 0.08, h)) * smoothstep(0.0, 0.16, mass);
				float push = (billows.r - 0.60) * 0.19 + (small - 0.55) * 0.075;
				room += mix((billows.g - 0.7) * 0.10 + push * 1.15, push, smoothstep(0.02, 0.10, h));
				h -= (billows.r - 0.5) * 0.045 + (small - 0.5) * 0.020;
				heaped = saturate_(room / 0.07) * smoothstep(0.0, 0.035, h);
				heaped *= 0.35 + 0.65 * smoothstep(0.0, 0.35, h);
				// Thin where the column of air thins out: crumbs that the shift tears off are a haze
				// then and not single solid squares of the picture.
				heaped *= smoothstep(0.03, 0.24, mass);
			}
		}
	}
	return (sheet * 0.011 * (1.0 - cloud_type) + heaped * 0.050 * cloud_type) * cloud_density;
}

struct Storm {
	float black;
	float yellow;
	// Light and shade of the billows in the sulphur cloud, 0 fold .. 1 crest.
	float crest;
	// Yellow light that breaks through the dark cloud here, 0..1.
	float seam;
};

// Share of the sky the storm has taken above a point, 0..1.
float storm_presence(vec2 rel, float height) {
	if (storm_cover <= 0.0) {
		return 0.0;
	}
	vec4 map = textureLod(cloud_map, (rel + storm_center.xz) / 17000.0 + vec2(0.37, 0.11), 0.0);
	float ragged = (map.r - 0.5) * 2600.0 + (map.g - 0.5) * 900.0;
	// The anvil runs ahead of the base.
	ragged += (height - 1300.0) * 0.9;
	// A front that sweeps in from one side, then stands around the centre.
	float along = dot(rel, storm_from);
	float front = mix(storm_radius * 1.25, -storm_radius * 1.35, storm_cover);
	float swept = smoothstep(-900.0, 900.0, along - front + ragged);
	float inside = 1.0 - smoothstep(-1500.0, 1300.0, length(rel) - storm_radius + ragged * 1.4);
	// The first dark masses gather over the site itself.
	float seed = (1.0 - smoothstep(0.2, 1.0, length(rel) / (400.0 + 7000.0 * storm_cover) + ragged * -0.0002)) * smoothstep(0.02, 0.25, storm_cover);
	return max(swept * inside, seed);
}

Storm storm_cloud(vec3 p, float altitude, float presence, float foot, bool fine) {
	Storm s = Storm(0.0, 0.0, 0.6, 0.0);
	vec2 rel = p.xz - storm_center.xz;
	float r = length(rel);
	float ground = storm_center.y;
	float core = storm_core * exp(-pow(r / 1500.0, 2.0));
	float wide = storm_core * exp(-pow(r / 3600.0, 2.0));

	// The deck turns as one body; arms wind in towards the middle.
	float ca = cos(storm_spin);
	float sa = sin(storm_spin);
	vec2 turned = mat2(vec2(ca, -sa), vec2(sa, ca)) * rel;
	float angle = atan(turned.y, turned.x);
	float ring = log2(r / 700.0 + 0.35);
	vec3 polar = vec3(angle / (2.0 * SKY_PI) * 2.0 + ring * 0.42, ring * 0.62, altitude / 3300.0 + evolution / 9000.0);
	vec4 arms = textureLod(shape_noise, polar, level(foot, 21.3));
	vec3 rolling = vec3(turned.x, altitude * 1.5 + evolution, turned.y) / 5600.0;
	vec4 bulk = textureLod(shape_noise, rolling, level(foot, 53.3));

	// Stepped plates lower towards the centre, like an upturned stair.
	float plates = 460.0 - 170.0 * smoothstep(2900.0, 3400.0, r + (arms.g - 0.5) * 900.0)
			- 150.0 * smoothstep(1550.0, 1900.0, r + (arms.g - 0.5) * 600.0)
			- 140.0 * smoothstep(780.0, 980.0, r + (arms.g - 0.5) * 260.0);
	float base = ground + 1010.0 - plates * storm_core * (0.35 + 0.65 * storm_lowering) - 130.0 * storm_lowering * core;
	base += (arms.g - 0.5) * mix(150.0, 330.0, wide) + (bulk.g - 0.5) * 260.0 * (1.0 - core * 0.7);
	float room = altitude - base;

	// Torn scraps race along under the deck: patches, shredded by finer noise.
	float height = altitude - ground;
	if (fine && room < 60.0 && height < 720.0) {
		vec2 blown = p.xz - drift * 1.35;
		float patch_ = textureLod(cloud_map, blown / 9000.0 + vec2(0.61, 0.23), 0.0).g;
		float shred = textureLod(detail_noise, vec3(blown.x, altitude * 1.9 + evolution * 2.0, blown.y) / 1150.0, level(foot, 24.0)).r;
		float tatter = textureLod(detail_noise, vec3(blown.y, altitude * 1.5 + evolution * 3.0, blown.x) / 330.0, level(foot, 7.0)).r;
		float band = smoothstep(400.0, 480.0, height) * (1.0 - smoothstep(520.0, 720.0, height));
		float scrap = patch_ * 0.55 + shred * 0.35 + tatter * 0.22 - 0.30 * (1.0 - band);
		s.black = saturate_((scrap - 0.74) / 0.20) * band * 0.0045 * presence * smoothstep(EYE_RADIUS * 0.8, EYE_RADIUS * 2.0, r);
	}
	if (room < -190.0) {
		return s;
	}

	// Hanging lumps, folds and threads: relief of the underside in metres.
	vec4 lumps = textureLod(detail_noise, vec3(turned.x, altitude * 0.8 + evolution * 1.4, turned.y) / 1300.0, level(foot, 27.0));
	float relief = (lumps.a - 0.52) * 230.0 + (lumps.r - 0.52) * 130.0;
	if (fine) {
		vec4 folds = textureLod(detail_noise, vec3(turned.y, altitude + evolution * 2.2, turned.x) / 410.0, level(foot, 8.5));
		relief += (folds.r - 0.52) * 74.0 + (folds.g - 0.62) * 34.0;
	}
	room += relief * smoothstep(-190.0, 40.0, room);
	if (room <= 0.0) {
		return s;
	}
	float h = room / 1500.0;
	float body = smoothstep(0.0, 75.0, room) * (1.0 - smoothstep(0.75, 1.0, (altitude - ground) / STORM_TOP));

	// Dark cloud: solid low down, opening into gaps between the turning arms.
	float n = mix(bulk.r * 0.55 + bulk.g * 0.45, arms.g * 0.72 + bulk.r * 0.28, clamp(wide * 1.15, 0.0, 0.9));
	float fill = mix(0.16, 1.12, smoothstep(0.0, 0.85, presence)) - 0.36 * wide * min(storm_yellow, 1.0) * smoothstep(0.02, 0.35, h);
	float black = saturate_((n - 1.0 + fill * body) / 0.30);

	// The eye: a ragged throat above the site, wider with height.
	float throat = EYE_RADIUS * (0.55 + 0.45 * storm_lowering) * (1.0 + h * 1.6) + (arms.r - 0.5) * 300.0 + relief * 0.5;
	black *= mix(1.0, smoothstep(throat * 0.72, throat * 1.12, r), storm_core);
	s.black += black * smoothstep(0.0, 0.3, presence) * 0.024;

	// Sulphur cloud fills the throat and shows through the gaps above it.
	if (storm_yellow > 0.0) {
		float inner = exp(-pow(r / 2100.0, 2.0)) * smoothstep(0.10, 0.34, h + (0.5 - bulk.g) * 0.2) * (1.0 - smoothstep(0.62, 1.0, h));
		float throat_fill = (1.0 - smoothstep(throat * 0.75, throat * 1.25, r)) * smoothstep(0.02, 0.20, h);
		// Never quite closed: solid cloud lit from inside would be a flat pane.
		float want = max(inner * 0.76, throat_fill * 0.84) * smoothstep(0.0, 0.8, storm_yellow);
		float m = arms.r * 0.38 + lumps.r * 0.34 + bulk.r * 0.28;
		if (fine) {
			// Billows boil in the throat, so it reads as cloud and not as a curtain.
			vec4 boil = textureLod(detail_noise, vec3(turned.x, altitude * 0.9 - evolution * 2.5, turned.y) / 520.0, level(foot, 11.0));
			vec4 froth = textureLod(detail_noise, vec3(turned.y, altitude * 1.1 - evolution * 3.5, turned.x) / 175.0, level(foot, 3.7));
			m += (boil.r - 0.55) * 0.42 + (froth.r - 0.55) * 0.16;
			s.crest = smoothstep(0.30, 0.86, boil.r * 0.62 + froth.r * 0.24 + lumps.r * 0.14);
		}
		s.yellow = saturate_((m - 1.0 + want * 1.12) / 0.22) * presence * 0.0105 * (1.0 - saturate_(black * 1.4));
		// The throat is right above whoever stands in the village. What they see without looking up is the
		// underside kilometres away, so there the light breaks out as well, in patches along the arms.
		if (fine) {
			float torn = (1.0 - arms.g) * 0.45 + (1.0 - bulk.g) * 0.35 + lumps.r * 0.20;
			s.seam = smoothstep(0.50, 0.66, torn) * exp(-pow(r / 7000.0, 2.0)) * smoothstep(300.0, 1400.0, r) * smoothstep(0.1, 0.9, storm_yellow);
		}
	}
	return s;
}

// Extinction at a point: x everyday cloud, y storm cloud, z sulphur cloud.
vec3 cloud_at(vec3 p, float altitude, float foot, bool any_storm, out float crest, out float seam, out float presence) {
	crest = 0.6;
	seam = 0.0;
	presence = any_storm ? storm_presence(p.xz - storm_center.xz, altitude - storm_center.y) : 0.0;
	vec3 found = vec3(0.0);
	if (presence < 1.0) {
		found.x = fair_cloud(p, altitude, foot, true) * (1.0 - presence);
	}
	if (presence > 0.0) {
		Storm s = storm_cloud(p, altitude, presence, foot, true);
		found.yz = vec2(s.black, s.yellow);
		crest = s.crest;
		seam = s.seam;
	}
	return found;
}

// Optical depth from a point along a direction, with widening steps.
float depth_along(vec3 p, float altitude, vec3 dir, float first, int count, float presence, float foot) {
	float depth = 0.0;
	float step_length = first;
	float t = 0.0;
	for (int i = 0; i < count; i++) {
		vec3 q = p + dir * (t + step_length * 0.6);
		float a = altitude + dir.y * (t + step_length * 0.6);
		float width = max(foot, step_length * 0.35);
		// Where one of the two is all but alone, it alone throws the shadow.
		float d = presence < 0.7 ? fair_cloud(q, a, width, i == 0) * (1.0 - presence) : 0.0;
		if (presence > 0.05) {
			d += storm_cloud(q, a, presence, width, false).black;
		}
		depth += d * step_length;
		t += step_length;
		step_length *= 1.9;
	}
	return depth;
}

void blit() {
	vec2 uv = region.xy + UV * region.zw;
	vec3 dir = dome_decode(uv);
	float mu = max(dir.y, 0.003);
	float eye_altitude = eye.y;

	bool any_storm = storm_cover > 0.0;
	float low = cloud_base;
	float high = cloud_base + cloud_thickness;
	if (any_storm) {
		low = min(low, storm_center.y + 400.0);
		high = max(high, storm_center.y + STORM_TOP);
	}
	low = max(low, eye_altitude + 60.0);
	float t = shell_distance(mu, eye_altitude, low);
	float t_end = min(shell_distance(mu, eye_altitude, high), t + 26000.0);
	vec2 pixel = uv * dome_size;
	// Without a sine: phone chips lose the figures of a large angle, and the clouds would show stripes.
	vec3 grain = fract(vec3(floor(pixel).xyx) * 0.1031);
	grain += dot(grain, grain.yzx + 33.33);
	float dither = fract((grain.x + grain.y) * grain.z);
	t += (0.35 + 0.3 * dither) * max(20.0, t * step_growth);

	float nu = dot(dir, key_direction);
	float phase_sharp = mix(henyey(nu, 0.82), henyey(nu, -0.22), 0.32) * 4.0 * SKY_PI;
	float phase_wide = mix(henyey(nu, 0.45), henyey(nu, -0.12), 0.4) * 4.0 * SKY_PI;

	vec3 light = vec3(0.0);
	float through = 1.0;
	float flash_core = 0.0;
	float flash_any = 0.0;
	float distance_sum = 0.0;
	float weight_sum = 0.0;
	float heart_altitude = storm_center.y + 1150.0;
	// Stride through clear air; at the first touch close in on the surface by
	// halving, then go finely from there. Edges come out clean without dither.
	bool inside = false;
	int clear_run = 0;
	float dt = max(44.0, t * step_growth * 1.5);
	// The light at a place costs far more than the cloud there. It is worked out
	// anew at the first steps behind a surface and less and less often further in,
	// where little of it still reaches the eye.
	int lit = 0;
	int next_light = 0;
	float key_depth = 0.0;
	float up_depth = 0.0;
	float shade = 0.0;

	for (int i = 0; i < march_steps; i++) {
		if (t > t_end || through < 0.012) {
			break;
		}
		vec3 p = eye + dir * t;
		float altitude = altitude_at(mu, eye_altitude, t);
		float foot = t * 2.4 / dome_size;
		float crest = 0.6;
		float seam = 0.0;
		float presence = 0.0;
		vec3 found = cloud_at(p, altitude, foot, any_storm, crest, seam, presence);
		float extinct = found.x + found.y + found.z;
		if (extinct < 0.00004) {
			clear_run++;
			if (clear_run > 3) {
				inside = false;
			}
			dt = max(inside ? 17.0 : 40.0, t * step_growth * (inside ? 0.5 : 1.15));
			t += dt;
			continue;
		}
		clear_run = 0;
		if (!inside) {
			inside = true;
			lit = 0;
			next_light = 0;
			float clear_side = max(t - dt, 0.0);
			for (int k = 0; k < 5; k++) {
				float middle = (clear_side + t) * 0.5;
				vec3 there = cloud_at(eye + dir * middle, altitude_at(mu, eye_altitude, middle), foot, any_storm, crest, seam, presence);
				if (there.x + there.y + there.z < 0.00004) {
					clear_side = middle;
				} else {
					t = middle;
				}
			}
			dt = max(17.0, t * step_growth * 0.5);
			t += dt * 0.35;
			continue;
		}
		dt = max(17.0, t * step_growth * 0.5);
		float fair = found.x;
		Storm s = Storm(found.y, found.z, crest, seam);
		vec2 rel = p.xz - storm_center.xz;
		vec3 heart = vec3(-rel.x, heart_altitude - altitude, -rel.y);
		float d = length(heart);
		bool from_heart = any_storm && (storm_yellow > 0.0 || storm_ember > 0.0 || storm_core > 0.0);
		if (lit >= next_light) {
			next_light = lit + 1 + (lit + 1) / 2;
			key_depth = depth_along(p, altitude, key_direction, 55.0, light_steps, presence, foot);
			// Two fixed heights would show as contour lines on a cloud seen from below,
			// so the heights follow the billows.
			float uneven = textureLod(detail_noise, vec3(p.x - drift.x, altitude, p.z - drift.y) / 760.0, level(foot, 16.0)).r;
			up_depth = depth_along(p, altitude, vec3(0.0, 1.0, 0.0), 60.0 + 170.0 * uneven, 3, presence, foot);
			shade = 0.0;
			if (from_heart && d < 5200.0) {
				vec3 to_heart = heart / max(d, 1.0);
				float reach = min(d * 0.8, 420.0);
				shade = storm_cloud(p + to_heart * reach * 0.35, altitude + to_heart.y * reach * 0.35, presence, 60.0, false).black * reach * 0.6
						+ storm_cloud(p + to_heart * reach, altitude + to_heart.y * reach, presence, 90.0, false).black * reach * 0.6;
			}
		}
		lit++;
		// Beer's law in three widening orders stands in for multiple scattering.
		float beam = exp(-key_depth) * phase_sharp + 0.46 * exp(-key_depth * 0.33) * phase_wide + 0.17 * exp(-key_depth * 0.09);
		float powder = 1.0 - 0.55 * exp(-key_depth * 2.2 - extinct * 90.0);
		vec3 white = key_light * beam * powder * 0.30;
		vec3 sky_light = ambient_high * (0.65 * exp(-up_depth * 0.28) + 0.35 * exp(-up_depth * 0.05));
		vec3 below = ambient_low * exp(-max(altitude - low, 0.0) / 900.0);
		vec3 source = (white + sky_light + below) * (fair + s.black * black_albedo + s.yellow * 0.9);

		if (from_heart) {
			float seen = exp(-shade * 0.7) + 0.16 * exp(-shade * 0.12);
			float glow = seen / (1.0 + pow(d / 820.0, 2.2));
			source += yellow_light * storm_yellow * (glow * s.black * 0.50 + s.yellow * (0.10 + 1.25 * glow * exp(-up_depth * 0.10)) * mix(0.22, 1.25, s.crest)
					+ s.seam * s.black * (0.12 + 1.10 * exp(-up_depth * 0.22)));
			// Fire under the storm lights the lowest cloud.
			float pit = 1.0 / (1.0 + pow(dot(rel, rel) / 270000.0, 1.3));
			source += ember_light * storm_ember * pit * exp(-max(altitude - low, 0.0) / 260.0) * (s.black + s.yellow);
			// Flash: a bright line from the ground up into the heart.
			float axis = length(vec3(rel.x, max(altitude - heart_altitude, 0.0), rel.y));
			float hit = seen / (1.0 + pow(axis / 620.0, 1.9));
			flash_core += through * (1.0 - exp(-extinct * dt)) * hit;
		}
		flash_any += through * (1.0 - exp(-extinct * dt)) * exp(-up_depth * 0.10) * (0.35 + 0.65 * exp(-key_depth * 0.2));

		float passed = exp(-extinct * dt);
		vec3 gained = source / extinct * (1.0 - passed);
		light += through * gained;
		float w = through * (1.0 - passed);
		distance_sum += w * t;
		weight_sum += w;
		through *= passed;
		t += dt;
	}
	through = smoothstep(0.012, 1.0, through);
	// Right beside the sun a cloud shines twenty times as bright as white. Every texel of its edge would
	// burn out and the edge show as steps. Held near three times white it glares just as much.
	float glare = dot(light, vec3(0.2126, 0.7152, 0.0722)) / (max(1.0 - through, 0.001) * 3.0);
	light /= sqrt(1.0 + glare * glare);

	float mean = weight_sum > 0.0 ? distance_sum / weight_sum : low / mu;
	// Far cloud sinks into the haze of the air in front of it.
	vec3 air = clear_sky(normalize(vec3(dir.x, max(dir.y, 0.03), dir.z)));
	air = rim_light(mix(air, vec3(dot(air, vec3(0.2126, 0.7152, 0.0722))), air_grey) * air_tint, dir);
	float clear_air = exp(-mean / visibility);
	light = mix(air * (1.0 - through), light, clear_air);

	// Rain hanging under the clouds, seen from the side.
	if (rain_shafts > 0.0) {
		float reach = min(shell_distance(mu, eye_altitude, low), 14000.0);
		float wet = 0.0;
		for (int i = 0; i < 8; i++) {
			float along = (float(i) + 0.2 + 0.6 * dither) / 8.0;
			vec3 p = eye + dir * reach * along;
			// The wind carries falling rain sideways.
			vec2 q = (p.xz - drift * 0.6 + normalize(storm_from + vec2(0.001)) * p.y * 0.9) / 9000.0;
			float spread = 1.0 + 2.5 * along;
			wet += 0.22 + 0.32 * smoothstep(0.25, 1.05, textureLod(cloud_map, q, spread).g * 0.6 + textureLod(cloud_map, q * 0.31, spread).b * 0.5);
		}
		float veil = 1.0 - exp(-wet * 0.25 * reach * 0.00026 * rain_shafts);
		vec3 curtain = air * 0.55 + ambient_low * 0.5;
		light = mix(light, curtain, veil);
		through *= 1.0 - veil;
		flash_any *= 1.0 - veil * 0.5;
	}

	COLOR0 = vec4(max(light, vec3(0.0)), through);
	// Eight bits each: the root spends them on the dark end. The sky squares them.
	COLOR1 = vec4(sqrt(clamp(vec3(flash_core, flash_any, mean / 40000.0), 0.0, 1.0)), 1.0 - through);
}
