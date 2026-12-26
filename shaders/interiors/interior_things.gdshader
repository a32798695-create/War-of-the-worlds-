// Furniture, doors, joinery and curtains of one storey, all in one mesh. Light sits in the corners.
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_lambert, specular_schlick_ggx;

#include "interior.gdshaderinc"

// Hinge and angle of everything that turns.
uniform vec4 movers[64];
// Per pair of curtains: a point of the wall (x, z) and the way along it, then where both ends hang and how far they
// are drawn (0 open, 1 shut).
uniform vec4 curtain_line[24];
uniform vec4 curtain_span[24];
// Hour and minute hand, in turns.
uniform vec2 hands = vec2(0.32, 0.10);

const int HANDS = 112;

varying flat lowp vec4 colour_a;
varying flat lowp vec4 colour_b;
varying flat lowp vec4 colour_c;
varying flat vec4 sizes;
varying flat vec4 kinds;
varying vec4 lit;
varying vec4 window;

void vertex() {
	int code = int(CUSTOM1.r * 255.0 + 0.5);
	int part = int(CUSTOM1.b * 255.0 + 0.5);
	float par = floor(CUSTOM1.a * 255.0 + 0.5);
	vec4 a = finish[code * 4];
	vec4 b = finish[code * 4 + 1];
	vec4 c = finish[code * 4 + 2];
	sizes = finish[code * 4 + 3];
	colour_a = vec4(a.rgb, 1.0);
	colour_b = vec4(b.rgb, 1.0);
	colour_c = vec4(c.rgb, 1.0);
	kinds = vec4(a.w, b.w, c.w, floor(sizes.w * 0.5));
	sizes.w -= kinds.w * 2.0;
	if (code == HANDS) {
		// All corners sit on the pin and carry their way from it.
		vec3 t = normalize(cross(vec3(0.0, 1.0, 0.0), NORMAL));
		float turn = 6.2831853 * (par < 1.5 ? hands.x : hands.y);
		vec2 q = mat2(vec2(cos(turn), -sin(turn)), vec2(sin(turn), cos(turn))) * UV;
		VERTEX += t * q.x + vec3(0.0, q.y, 0.0);
	}
	VERTEX.y = raised(VERTEX.y);
	if (part > 0 && part < 64) {
		vec4 m = movers[part];
		float s = sin(m.w);
		float k = cos(m.w);
		vec3 v = VERTEX - m.xyz;
		VERTEX = m.xyz + vec3(v.x * k + v.z * s, v.y, v.z * k - v.x * s);
		NORMAL = vec3(NORMAL.x * k + NORMAL.z * s, NORMAL.y, NORMAL.z * k - NORMAL.x * s);
	}
	if (part >= 64) {
		// Cloth is made drawn shut; open, it is pushed together towards the end it hangs on.
		vec4 line = curtain_line[part - 64];
		vec4 span = curtain_span[part - 64];
		vec2 out_ = vec2(-line.w, line.z);
		vec2 p = VERTEX.xz - line.xy;
		float s = dot(p, line.zw);
		float d = dot(p, out_);
		float wide = (span.y - span.x) * 0.5 + 0.02;
		float heap = clamp(UV.x / wide, 0.0, 1.0) * (0.09 + 0.10 * wide);
		bool left = par < 0.5;
		s = mix(left ? span.x + heap : span.y - heap, s, span.z);
		d = 0.075 + (d - 0.075) * mix(1.5, 1.0, span.z);
		VERTEX.xz = line.xy + line.zw * s + out_ * d;
	}
	vec4 baked = CUSTOM0 * 255.0;
	int packed = int(baked.a + 0.5);
	vec4 stored = vec4(baked.rgb / 255.0, float(packed / 16) / 15.0);
	vec4 level = levels[packed & 15];
	float shade = CUSTOM1.g;
	float glow = kinds.w < 0.5 ? 0.0 : (kinds.w < 1.5 ? level.x : (kinds.w < 2.5 ? level.y : 1.0));
	lit = vec4(light_of(stored, level, EXPOSURE) * shade, glow);
	window = window_from(packed & 15, VERTEX, MODELVIEW_MATRIX);
}

void fragment() {
	vec2 at = UV * sizes.x;
	vec3 t = texture(pictures, vec3(at, kinds.x)).rgb;
	vec4 m = texture(reliefs, vec3(UV * sizes.y, kinds.y));
	vec3 albedo = t.r * colour_a.rgb + t.g * colour_b.rgb + t.b * colour_c.rgb;
	vec2 slope = (m.ag * 2.0 - 1.0) * sizes.z;
	vec3 n = NORMAL;
	NORMAL = tilted(n, dFdx(VERTEX), dFdy(VERTEX), dFdx(UV), dFdy(UV), slope);
	vec3 up = VIEW_MATRIX[1].xyz;
	float above = dot(NORMAL - n, up);
	ALBEDO = albedo;
	METALLIC = sizes.w;
	ROUGHNESS = clamp(m.r * kinds.z, 0.05, 1.0);
	SPECULAR = 0.4;
	vec3 light = lit.rgb * (0.4 + 0.6 * m.b) * clamp(1.0 + 0.8 * above, 0.4, 1.6);
	// Small things have few corners to keep light in: their form shows by the side the windows are on.
	light *= 1.0 + (0.24 * dot(NORMAL, window.xyz) - 0.02) * min(window.w * 1.6, 1.0);
	IRRADIANCE = vec4(light, 1.0);
	vec3 r = reflect(-VIEW, NORMAL);
	float high = dot(r, up);
	RADIANCE = vec4(light * mix(0.35, 1.25, smoothstep(-0.6, 0.9, high)) + sheen(r, window, ROUGHNESS, EXPOSURE), 1.0);
	EMISSION = albedo * lamp_tint * lit.a * 1.9 * min(0.62 * EXPOSURE, 1.0);
	FOG = vec4(0.0);
	if (smoke.a > 0.0) {
		vec3 place = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
		IRRADIANCE.rgb += from_flames(place, mat3(INV_VIEW_MATRIX) * NORMAL);
		FOG = smoke_before(place, CAMERA_POSITION_WORLD);
	}
}
