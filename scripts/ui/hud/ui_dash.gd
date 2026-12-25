class_name UiDash
extends Control
## The instruments of a car at the lower edge: how fast, in which gear, how hard the engine turns,
## and whether lamps and handbrake are on. No words but the unit.

const SIZE := Vector2(560, 124)
const REVS_WIDE := 440.0
## Revolutions above this share are drawn as a warning, and so is an engine in worse shape than this.
const HIGH_REVS := 0.9
const POORLY := 0.45

var _alpha := 0.0
var _speed := 0.0
var _revs := 0.0
var _shows: Dictionary = {}


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size = SIZE
	modulate.a = 0.0


func fit(area: Rect2, middle: float) -> void:
	position = Vector2(middle - SIZE.x * 0.5, area.end.y - SIZE.y - 4.0)


func update(delta: float) -> void:
	var now := Game.vehicles.get_dashboard()
	if not now.is_empty():
		_shows = now
	var before := _alpha
	_alpha = move_toward(_alpha, 1.0 if not now.is_empty() else 0.0, delta / UiStyle.seconds(&"slow"))
	visible = _alpha > 0.0
	if not visible:
		return
	if before != _alpha:
		modulate.a = _alpha
	var speed: float = _shows.get("speed", 0.0)
	var revs: float = _shows.get("revs", 0.0)
	_speed = lerpf(_speed, absf(speed) * 3.6, 1.0 - exp(-delta * 9.0))
	_revs = lerpf(_revs, revs, 1.0 - exp(-delta * 12.0))
	queue_redraw()


static func gear_name(gear: int) -> String:
	return "R" if gear < 0 else ("N" if gear == 0 else str(gear))


func _draw() -> void:
	var paper := UiStyle.color(&"paper")
	var middle := SIZE.x * 0.5
	var line := 58.0
	UiStyle.draw_wash(self, Rect2(Vector2.ZERO, SIZE), UiStyle.color(&"ink", 0.34))
	UiStyle.draw_text(self, &"heading", Vector2(middle - 180.0, line), str(roundi(_speed)), paper, HORIZONTAL_ALIGNMENT_RIGHT, 190.0)
	UiStyle.draw_text(self, &"label", Vector2(middle + 24.0, line + 16.0), "km/h", Color(paper, 0.8))
	var gear: int = _shows.get("gear", 0)
	var backs := gear < 0
	UiStyle.draw_text(self, &"subheading", Vector2(middle - 222.0, line), gear_name(gear), UiStyle.color(&"accent") if backs else paper, HORIZONTAL_ALIGNMENT_CENTER, 70.0)
	var lamps := bool(_shows.get("lights", false))
	var held := bool(_shows.get("handbrake", false))
	UiSigns.draw(self, &"headlights", Vector2(middle + 176.0, line), 46.0, UiStyle.color(&"accent") if lamps else Color(paper, 0.32))
	UiSigns.draw(self, &"handbrake", Vector2(middle + 238.0, line), 46.0, UiStyle.color(&"alert") if held else Color(paper, 0.32))
	var from := Vector2(middle - REVS_WIDE * 0.5, SIZE.y - 14.0)
	var condition: float = _shows.get("condition", 1.0)
	var tint := UiStyle.color(&"alert") if _revs > HIGH_REVS or condition < POORLY else paper
	draw_line(from, from + Vector2(REVS_WIDE, 0), Color(paper, 0.22), 4.0)
	draw_line(from, from + Vector2(REVS_WIDE * clampf(_revs, 0.0, 1.0), 0), Color(tint, 0.95), 5.0)
