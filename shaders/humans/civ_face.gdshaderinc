// Small moves of a person near the camera that need no bones: lids, mouth, brows, fingers, glances.
#ifndef CIV_FACE
#define CIV_FACE

// Row in the palette.
instance uniform float civ_person : hint_range(0.0, 4095.0) = 0.0;
// Lids shut, mouth open, brows raised, fingers closed.
instance uniform vec4 civ_face = vec4(0.0);
// Glance (to its right, up), index finger closed, unused.
instance uniform vec4 civ_gaze = vec4(0.0);

// Share of the sky's light that is missing where the person is, as in a room.
instance uniform float civ_dim : hint_range(0.0, 1.0) = 0.0;

void move_face(vec4 delta, vec3 n, vec3 t, vec3 b, inout vec3 place, inout vec2 uv) {
	int kind = int(delta.w + 0.5);
	if (kind == 0) {
		return;
	}
	if (kind == 6) {
		uv += vec2(delta.x * civ_gaze.x, delta.y * civ_gaze.y);
		return;
	}
	float share = kind == 1 ? civ_face.x : (kind == 2 ? civ_face.y : (kind == 3 ? civ_face.z : (kind == 4 ? civ_face.w : civ_gaze.z)));
	place += (t * delta.x + b * delta.y + n * delta.z) * share;
}

#endif
