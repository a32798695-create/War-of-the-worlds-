// How a record becomes a posed person, see crowd.gdshader.
#ifndef CROWD_POSE
#define CROWD_POSE

#include "civ_paint.gdshaderinc"

const int CLIPS = 64;
const int HEAD = 5;
const int NECK = 4;
const int BONES_PER_ROW = 3;

uniform highp sampler2D people_shapes : filter_nearest, repeat_disable;
uniform highp sampler2D people_motion : filter_nearest, repeat_disable;
// Row of the outfit, row of the head, height, width.
uniform highp sampler2D people_traits : filter_nearest, repeat_disable;
// First row, frames, seconds, metres per round.
uniform highp vec4 clip_table[CLIPS];
uniform highp float crowd_time = 0.0;
// 1: blend between frames, 0: nearest frame (far away).
uniform bool smooth_frames = true;
const vec3 HEAD_JOINT = vec3(0.0, 1.573, -0.013);

void add_bone(int row, int bone, float share, inout vec4 x, inout vec4 y, inout vec4 z) {
	int column = bone * BONES_PER_ROW;
	x += texelFetch(people_motion, ivec2(column, row), 0) * share;
	y += texelFetch(people_motion, ivec2(column + 1, row), 0) * share;
	z += texelFetch(people_motion, ivec2(column + 2, row), 0) * share;
}

void add_clip(int clip, float phase, float share, ivec2 bones, float second, inout vec4 x, inout vec4 y, inout vec4 z) {
	vec4 info = clip_table[clip];
	int frames = int(info.y);
	float at = fract(phase) * info.y;
	int row = int(info.x);
	int now = int(at) % frames;
	if (!smooth_frames) {
		add_bone(row + now, bones.x, share * (1.0 - second), x, y, z);
		add_bone(row + now, bones.y, share * second, x, y, z);
		return;
	}
	int next = (now + 1) % frames;
	float part = fract(at);
	add_bone(row + now, bones.x, share * (1.0 - second) * (1.0 - part), x, y, z);
	add_bone(row + next, bones.x, share * (1.0 - second) * part, x, y, z);
	if (second > 0.02) {
		add_bone(row + now, bones.y, share * second * (1.0 - part), x, y, z);
		add_bone(row + next, bones.y, share * second * part, x, y, z);
	}
}

// Returns the person; place and facing in the world, paint is the third texel of the point.
int crowd_vertex(mat4 record, vec4 rates, vec4 more, vec2 point, out vec3 place, out vec3 facing, out vec4 paint) {
	vec4 from = vec4(record[0][0], record[1][0], record[2][0], record[3][0]);
	vec4 to = vec4(record[0][1], record[1][1], record[2][1], record[3][1]);
	vec4 act = vec4(record[0][2], record[1][2], record[2][2], record[3][2]);
	int person = int(act.z + 0.5);
	int clips = int(act.w + 0.5);
	float gone = crowd_time - act.x;
	vec3 ground = mix(from.xyz, to.xyz, clamp(gone / max(act.y, 0.001), 0.0, 1.0));
	float yaw = mix(from.w, to.w, smoothstep(0.0, 1.0, clamp(gone / clamp(act.y, 0.05, 0.5), 0.0, 1.0)));

	vec4 traits = texelFetch(people_traits, ivec2(0, person), 0);
	int row = int((point.y > 0.5 ? traits.y : traits.x) + 0.5);
	int column = int(point.x + 0.5) * 3;
	vec4 a = texelFetch(people_shapes, ivec2(column, row), 0);
	vec4 b = texelFetch(people_shapes, ivec2(column + 1, row), 0);
	paint = texelFetch(people_shapes, ivec2(column + 2, row), 0);
	int pair = int(a.w + 0.5);
	ivec2 bones = ivec2(pair % 32, pair / 32);

	vec3 spot = a.xyz;
	vec3 way = b.xyz;
	// The head turns towards what the person looks at.
	float turns = bones.x == HEAD ? 1.0 : (bones.x == NECK ? 0.45 : 0.0);
	if (turns > 0.0 && abs(more.y) + abs(more.z) > 0.01) {
		float s = sin(more.y * turns);
		float c = cos(more.y * turns);
		float u = sin(more.z * turns);
		float v = cos(more.z * turns);
		mat3 look = mat3(vec3(c, 0.0, -s), vec3(0.0, 1.0, 0.0), vec3(s, 0.0, c)) * mat3(vec3(1.0, 0.0, 0.0), vec3(0.0, v, u), vec3(0.0, -u, v));
		spot = HEAD_JOINT + look * (spot - HEAD_JOINT);
		way = look * way;
	}

	vec4 x = vec4(0.0);
	vec4 y = vec4(0.0);
	vec4 z = vec4(0.0);
	float blend = clamp((crowd_time - more.x) / 0.35, 0.0, 1.0);
	blend = blend * blend * (3.0 - 2.0 * blend);
	add_clip(clips / CLIPS, rates.z + crowd_time * rates.w, blend, bones, b.w, x, y, z);
	if (blend < 0.99) {
		add_clip(clips % CLIPS, rates.x + crowd_time * rates.y, 1.0 - blend, bones, b.w, x, y, z);
	}
	vec4 whole = vec4(spot, 1.0);
	vec3 posed = vec3(dot(x, whole), dot(y, whole), dot(z, whole));
	vec3 bent = vec3(dot(x.xyz, way), dot(y.xyz, way), dot(z.xyz, way));
	posed *= vec3(traits.w, traits.z, 0.5 * (traits.w + traits.z));
	float sy = sin(yaw);
	float cy = cos(yaw);
	place = ground + vec3(posed.x * cy + posed.z * sy, posed.y, posed.z * cy - posed.x * sy);
	facing = normalize(vec3(bent.x * cy + bent.z * sy, bent.y, bent.z * cy - bent.x * sy));
	return person;
}

vec3 crowd_color(int person, vec4 paint) {
	int zones = int(paint.x + 0.5);
	vec3 one = zone_color(zones % 16, person);
	if (paint.z > 0.02) {
		one = mix(one, zone_color(zones / 16, person), paint.z);
	}
	return one * paint.y * (0.55 + 0.45 * paint.w);
}

#endif
