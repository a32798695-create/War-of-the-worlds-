// Cut-out edges and cross-fades for a renderer without temporal anti-aliasing.
//
// CUT(c) is for foliage: a pixel is there or it is not. Nothing is ever mixed, so it does not
// matter which leaf is drawn first, and the engine draws it with the solid things, front to back
// and before the sky: a phone skips whatever is hidden.
//
// COVER(c) hands the coverage c (0..1) to the samples of the pixel. The engine still mixes every
// covered sample with what is there at that moment, by the same c. That is right only where
// nothing of the same kind can be drawn behind it later: a leaf in front of a leaf would keep a
// rim of sky. So it is for hair on a head and the like, never for foliage. The material needs
// `depth_draw_always, alpha_to_coverage` and throws no shadow of its own. Never through
// ALPHA_ANTIALIASING_EDGE: there the engine takes the derivative of a 16 bit number, which the
// rules of Vulkan forbid, and nobody can say what a phone makes of it. Never with
// `alpha_to_coverage_and_one` either: many phones cannot do it.
// Without multisampling (`cover_cut` 0.5) it falls back to a plain cut.
#ifndef COVERAGE
#define COVERAGE

// Set by Settings.
global uniform float cover_cut;

#define CUT(c) { if ((c) < 0.5) { discard; } }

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
