// Cut-out edges and cross-fades for a renderer without temporal anti-aliasing.
//
// COVER(c) hands the coverage c (0..1) to the samples of the pixel, without a blended pass. The
// material needs `depth_draw_always, alpha_to_coverage` and throws no shadow of its own. Never
// through ALPHA_ANTIALIASING_EDGE: there the engine takes the derivative of a 16 bit number,
// which the rules of Vulkan forbid, and nobody can say what a phone makes of it.
// Without multisampling (`cover_cut` 0.5) it falls back to a plain cut.
#ifndef COVERAGE
#define COVERAGE

// Set by Settings.
global uniform float cover_cut;

#define COVER(c) { float cover_ = clamp((c), 0.0, 1.0); if (cover_ < cover_cut) { discard; } ALPHA = cover_cut > 0.4 ? 1.0 : cover_; }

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
