// Cut-out edges and cross-fades for a renderer without temporal anti-aliasing.
//
// COVER(c) hands the coverage c (0..1) to the samples of the pixel, exactly and without a
// blended pass: the material needs `alpha_to_coverage_and_one`. Godot only reaches that code
// path with a scissor, and rounds alpha on the way; the tiny numbers keep the value intact.
// Without multisampling (`cover_cut` 0.5) it falls back to a plain cut.
#ifndef COVERAGE
#define COVERAGE

uniform float cover_cut = 0.08;

#define COVER(c) { float cover_ = clamp((c), 0.0, 1.0); if (cover_ < (IN_SHADOW_PASS ? 0.5 : cover_cut)) { discard; } ALPHA = 0.0001 * (cover_ + 1.5); ALPHA_SCISSOR_THRESHOLD = 0.00001; ALPHA_ANTIALIASING_EDGE = 0.00019; }

// Ordered noise that stays where it is on the screen: two levels of detail that share a
// cross-fade complete each other pixel by pixel.
float fade_noise(vec2 frag) {
	return fract(52.9829189 * fract(dot(floor(frag), vec2(0.06711056, 0.00583715))));
}

// How much of a distance band is behind us: 0 before `from`, 1 after `to`.
float past(float d, float from, float to) {
	return clamp((d - from) / max(to - from, 0.01), 0.0, 1.0);
}
#endif
