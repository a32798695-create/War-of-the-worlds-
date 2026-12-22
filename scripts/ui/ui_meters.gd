class_name UiMeters
extends Control
## What the body feels, drawn around the middle of the picture and only while it
## matters: breath, the light of the beam, and how visible the player is.

const RING := 150.0

## 0..1, eased by update().
var stamina := 1.0
var winded := false
var exposure := 0.0
## Angle on screen towards the beam, clockwise from up, in radians.
var source := 0.0
var has_source := false
var visibility := 0.0
var threat := 0.0
var has_target := false
var show_dot := true

var _stamina_shown := 0.0
var _threat_shown := 0.0
var _slit := 0.0
var _dot := 0.0
var _clock := 0.0


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func update(delta: float) -> void:
	_clock += delta
	_stamina_shown = move_toward(_stamina_shown, 1.0 if stamina < 0.985 else 0.0, delta * (4.0 if stamina < 0.985 else 1.2))
	_threat_shown = move_toward(_threat_shown, 1.0 if threat > 0.12 else 0.0, delta * 1.6)
	_slit = lerpf(_slit, visibility, 1.0 - exp(-delta * 5.0))
	_dot = lerpf(_dot, 1.0 if has_target else 0.0, 1.0 - exp(-delta * 14.0))
	queue_redraw()


func _draw() -> void:
	var middle := size * 0.5
	var paper := UiStyle.color(&"paper")
	if show_dot:
		draw_circle(middle, 3.4 + 3.0 * _dot, Color(paper, 0.55 + 0.4 * _dot), true, -1.0, true)
	var bottom := size.y - UiSafe.margins.w
	if _stamina_shown > 0.01:
		_draw_stamina(Vector2(middle.x, bottom - 84.0))
	if _threat_shown > 0.01:
		_draw_slit(Vector2(middle.x, bottom - 44.0))
	if exposure > 0.004:
		_draw_exposure(middle)


## A line that shrinks from both ends.
func _draw_stamina(at: Vector2) -> void:
	var half := 210.0
	var tint := UiStyle.color(&"alert") if winded else UiStyle.color(&"paper")
	draw_line(at - Vector2(half + 2.0, 0), at + Vector2(half + 2.0, 0), UiStyle.color(&"ink", 0.4 * _stamina_shown), 9.0)
	draw_line(at - Vector2(half, 0), at + Vector2(half, 0), UiStyle.color(&"paper", 0.22 * _stamina_shown), 4.0)
	draw_line(at - Vector2(half * stamina, 0), at + Vector2(half * stamina, 0), Color(tint, 0.95 * _stamina_shown), 5.0)


## An eyelid: the wider it stands open, the easier the player is to find.
func _draw_slit(at: Vector2) -> void:
	var half := 84.0
	var open := lerpf(1.8, 22.0, clampf(_slit, 0.0, 1.0))
	var tint := UiStyle.color(&"paper").lerp(UiStyle.color(&"cold"), smoothstep(0.35, 0.8, _slit))
	var upper := PackedVector2Array()
	var lower := PackedVector2Array()
	for i in 25:
		var t := i / 24.0 * 2.0 - 1.0
		var y := (1.0 - t * t) * open
		upper.append(at + Vector2(t * half, -y))
		lower.append(at + Vector2(t * half, y))
	draw_polyline(upper, Color(tint, 0.9 * _threat_shown), 3.4, true)
	draw_polyline(lower, Color(tint, 0.9 * _threat_shown), 3.4, true)
	draw_circle(at, clampf(open * 0.55, 1.6, 10.0), Color(tint, 0.95 * _threat_shown), true, -1.0, true)


## A ring that closes around the view; its thick part points at the beam.
func _draw_exposure(at: Vector2) -> void:
	var cold := UiStyle.color(&"cold")
	var near := smoothstep(0.55, 1.0, exposure)
	var pulse := 1.0 + 0.05 * near * sin(_clock * 14.0)
	var radius := RING * pulse
	draw_arc(at, radius, 0.0, TAU, 72, Color(cold, 0.18), 3.0, true)
	var towards := source - PI * 0.5 if has_source else -PI * 0.5
	var half := maxf(exposure * PI, 0.03)
	draw_arc(at, radius, towards - half, towards + half, 72, Color(cold, 0.6 + 0.4 * near), 5.0 + 5.0 * near, true)
	if has_source:
		var out := Vector2.from_angle(towards)
		var side := out.orthogonal()
		draw_colored_polygon(PackedVector2Array([at + out * (radius + 36.0), at + out * (radius + 13.0) + side * 14.0, at + out * (radius + 13.0) - side * 14.0]), Color(cold, 0.95))
