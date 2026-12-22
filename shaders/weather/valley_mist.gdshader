shader_type spatial;
render_mode unshaded, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled, blend_premul_alpha;
// Mist lying in low ground, drawn as banks: long soft cards that rest on the land,
// face the eye and drift with the air. Their places repeat in a square that moves
// with the eye, so there always are some around it and none has to be made.
#include "land.gdshaderinc"
#include "mist_light.gdshaderinc"

const float COLUMNS = 6.0;
const float SPAN = 1500.0;

varying vec3 place;
varying float shown;
varying vec2 across;

float hash(float n) {
	return fract(sin(n * 127.1) * 43758.5453);
}

void vertex() {
	float id = float(INSTANCE_ID);
	vec2 home = (vec2(mod(id, COLUMNS), floor(id / COLUMNS)) + vec2(hash(id + 1.0), hash(id + 7.0))) * SPAN / COLUMNS;
	vec3 eye = CAMERA_POSITION_WORLD;
	vec2 at = mod(home + drift - eye.xz + SPAN * 0.5, SPAN) - SPAN * 0.5;
	float away = length(at);
	at += eye.xz;
	float ground = land_height(at, floor_height);
	// Only hollows hold it: on a slope above the valley floor it is gone.
	float low = exp(-max(ground - floor_height, 0.0) / thickness);
	shown = low * smoothstep(25.0, 110.0, away) * (1.0 - smoothstep(SPAN * 0.36, SPAN * 0.49, away));
	shown *= 1.0 - exp(-density * 150.0);
	vec2 size = vec2(170.0 + 190.0 * hash(id + 3.0), thickness * (0.9 + 0.7 * hash(id + 5.0)));
	vec2 to_eye = (eye.xz - at) / max(away, 1.0);
	vec3 side = vec3(to_eye.y, 0.0, -to_eye.x);
	place = vec3(at.x, ground - 3.0, at.y) + side * VERTEX.x * size.x + vec3(0.0, (VERTEX.y + 0.5) * size.y, 0.0);
	// The ends follow the ground they stand on.
	place.y += land_height(place.xz, ground) - ground;
	across = vec2(VERTEX.x * size.x + id * 311.0, (VERTEX.y + 0.5) * size.y);
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(place, 1.0);
	if (shown < 0.004) {
		POSITION = vec4(0.0, 0.0, 2.0, 1.0);
	}
}

void fragment() {
	vec2 at = UV * 2.0 - 1.0;
	float wide = textureLod(banks, vec2(across.x - drift.x * 0.4, across.y * 3.0) / 700.0, 1.0).g;
	float torn = textureLod(banks, vec2(across.x - drift.x * 0.7, across.y * 2.2) / 190.0 + 0.37, 1.0).r;
	float ends = 1.0 - at.x * at.x;
	// The top is ragged: the noise decides how high the bank reaches here.
	float height = 1.0 - UV.y;
	float body = smoothstep(0.0, 0.10, height) * (1.0 - smoothstep(0.15, 0.95, height + (0.62 - wide * 0.7 - torn * 0.5) * 0.9));
	float amount = clamp(body * ends * ends * shown * 0.85, 0.0, 1.0);
	ALBEDO = mist_color(normalize(place - CAMERA_POSITION_WORLD)) * amount;
	ALPHA = amount;
}
