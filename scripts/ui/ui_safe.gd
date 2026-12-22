class_name UiSafe
extends RefCounted
## The part of the glass that nothing covers: no camera hole, no round corner, no
## system bar. Pages and controls stay inside it. It changes when the phone is
## turned to its other side, so UiStack asks again now and then.

## Covered strips at the left, top, right and bottom, in design pixels.
static var margins := Vector4.ZERO
## Goes up whenever the margins change.
static var revision := 0
## Tests and pictures put a phone's covered strips here, in design pixels.
static var pretend := Vector4.ZERO

static var _next := 0


## Look again, at most twice a second unless `now` is set.
static func refresh(on: Viewport, now := false) -> void:
	var time := Time.get_ticks_msec()
	if not now and time < _next:
		return
	_next = time + 500
	var fresh := pretend
	if OS.has_feature("mobile"):
		var window := Vector2(DisplayServer.window_get_size())
		fresh = covered(DisplayServer.get_display_safe_area(), window, on.get_visible_rect().size)
	if not fresh.is_equal_approx(margins):
		margins = fresh
		revision += 1


## Strips outside `safe` of a screen, measured in the pixels of `picture`.
static func covered(safe: Rect2i, screen: Vector2, picture: Vector2) -> Vector4:
	if safe.size.x <= 0 or safe.size.y <= 0 or screen.x <= 0.0 or screen.y <= 0.0:
		return Vector4.ZERO
	var scale := picture / screen
	var out := Vector4(safe.position.x * scale.x, safe.position.y * scale.y,
			(screen.x - safe.end.x) * scale.x, (screen.y - safe.end.y) * scale.y)
	# A nonsense answer from a system must never push the interface off the glass.
	var most := Vector4(picture.x, picture.y, picture.x, picture.y) * 0.15
	return out.clamp(Vector4.ZERO, most)


## The free part of a control that fills the picture.
static func area(size: Vector2) -> Rect2:
	return Rect2(margins.x, margins.y, size.x - margins.x - margins.z, size.y - margins.y - margins.w)
