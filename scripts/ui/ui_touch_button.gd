class_name UiTouchButton
extends Control
## A button under a thumb: a thin circle with a sign in it, or a wide one with
## words when it has to say what it does. It is not a Godot button: UiTouchPad
## follows the fingers and tells it when it is held, so several can be down at the
## same time while another finger looks around.

## A finger came down on it.
signal pushed
## The finger left. `meant` is false when it had slid away or was taken back.
signal let_go(meant: bool)

const WORDS_HEIGHT := 128.0
const WORDS_SIDE := 44.0

var sign_: StringName
## Half the width of the circle in design pixels.
var radius := 75.0:
	set(value):
		if radius != value:
			radius = value
			queue_redraw()
## Middle of the circle, or of the right (or left) end of a wide button.
var spot := Vector2.ZERO:
	set(value):
		if spot != value:
			spot = value
			queue_redraw()
## Wide buttons grow away from the thumb: -1 to the left, 1 to the right.
var grows := -1.0
## Whether there is any use for it now.
var wanted := true
## Its tool is switched on.
var lit := false:
	set(value):
		if lit != value:
			lit = value
			queue_redraw()
## False while it rests after use: the sign is pale until the rim is full again.
var ready_ := true:
	set(value):
		if ready_ != value:
			ready_ = value
			queue_redraw()
## Fingers slide between buttons of the same family without leaving the glass.
var family: StringName
## Text on a wide button; empty for a round one.
var words := "":
	set(value):
		if words != value:
			words = value
			_wide = UiStyle.text_width(&"touch", value) + WORDS_SIDE * 2.0 if not value.is_empty() else 0.0
			queue_redraw()
## Number beside the sign, or -1 for none.
var count := -1:
	set(value):
		if count != value:
			count = value
			queue_redraw()
## 0..1 around the rim: how much is left, or how far along a held action is.
var share := 0.0:
	set(value):
		if not is_equal_approx(share, value):
			share = value
			queue_redraw()

var held := false:
	set(value):
		if held != value:
			held = value
			queue_redraw()
## 0 hidden .. 1 there.
var shown := 0.0

var _wide := 0.0


static func make(sign_name: StringName, half := 75.0) -> UiTouchButton:
	var button := UiTouchButton.new()
	button.sign_ = sign_name
	button.radius = half
	button.accessibility_name = String(sign_name)
	return button


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	modulate.a = 0.0
	visible = false


## How far a finger is from the button; 0 or less is on it. Small ones can be hit
## as if they were 9 mm wide.
func distance_to(at: Vector2) -> float:
	if words.is_empty():
		return at.distance_to(spot) - maxf(radius, 75.0)
	var box := face()
	return (at - at.clamp(box.position, box.end)).length() if not box.has_point(at) else 0.0


## The words' plate in the pad's own coordinates.
func face() -> Rect2:
	var high := WORDS_HEIGHT * radius / 75.0
	var wide := maxf(_wide * radius / 75.0, high)
	return Rect2(spot.x - (wide if grows < 0.0 else 0.0), spot.y - high * 0.5, wide, high)


func update(delta: float) -> void:
	var goal := 1.0 if wanted or held else 0.0
	if shown != goal:
		shown = move_toward(shown, goal, delta / UiStyle.seconds(&"fast"))
		modulate.a = shown
		visible = shown > 0.0


func _draw() -> void:
	var paper := UiStyle.color(&"paper")
	var accent := UiStyle.color(&"accent")
	var tint := accent if lit or held else paper
	if not words.is_empty():
		_draw_words(tint)
		return
	UiSigns.draw(self, &"ring_lit" if held or lit else &"ring", spot, radius, tint if ready_ else Color(paper, 0.55))
	UiSigns.draw(self, sign_, spot, radius, Color(paper if held else tint, 1.0 if ready_ else 0.42))
	if count >= 0:
		UiStyle.draw_text(self, &"touch", spot + Vector2(radius * 0.42, radius * 0.52), str(count), paper, HORIZONTAL_ALIGNMENT_CENTER, 40.0, 0.7)
	if share > 0.0:
		draw_arc(spot, radius + 7.0, -PI * 0.5, -PI * 0.5 + TAU * share, 40, accent, 5.0, true)


func _draw_words(tint: Color) -> void:
	var box := face()
	var plate := StyleBoxFlat.new()
	plate.bg_color = UiStyle.color(&"accent", 0.30) if held else UiStyle.color(&"ink", 0.42)
	plate.border_color = tint
	plate.set_border_width_all(3)
	plate.set_corner_radius_all(int(box.size.y * 0.5))
	plate.shadow_color = UiStyle.color(&"ink", 0.30)
	plate.shadow_size = 5
	draw_style_box(plate, box)
	if share > 0.0:
		var track := Rect2(box.position.x + box.size.y * 0.5, box.end.y - 22.0, box.size.x - box.size.y, 6.0)
		draw_rect(track, UiStyle.color(&"paper", 0.22))
		draw_rect(Rect2(track.position, Vector2(track.size.x * share, track.size.y)), UiStyle.color(&"accent"))
	UiStyle.draw_text(self, &"touch", Vector2(box.position.x, box.get_center().y - (6.0 if share > 0.0 else 0.0)), words, UiStyle.color(&"paper"), HORIZONTAL_ALIGNMENT_CENTER, box.size.x)
