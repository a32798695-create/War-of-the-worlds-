class_name UiCompass
extends Control
## A strip of the horizon at the top of the picture: bearings, the way to the
## current goal, and the direction of machines the player has seen or heard.

## Degrees of the horizon shown across the strip.
const SWEEP := 130.0
## Share of dark edge behind letters and strokes, for bright skies.
const HALO := 0.45
const NAMES: Dictionary[int, String] = {0: "N", 45: "NE", 90: "E", 135: "SE", 180: "S", 225: "SW", 270: "W", 315: "NW"}


class Mark:
	extends RefCounted
	var bearing := 0.0
	var tint: StringName = &"accent"
	var strength := 1.0
	## Text below the mark, e.g. a distance.
	var note := ""
	var danger := false
	var scale := 1.0


## Heading in degrees, clockwise from north.
var heading := 0.0
var marks: Array[Mark] = []
## Bright clouds stand behind it half of the time.
var _ground := UiStyle.ground(0.34)
var _notch := UiInk.new()


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(840, 118)


static func bearing_of(from: Vector3, to: Vector3) -> float:
	return fposmod(rad_to_deg(atan2(to.x - from.x, -(to.z - from.z))), 360.0)


static func far(metres: float) -> String:
	if metres >= 995.0:
		return "%.1f km" % (metres / 1000.0)
	return "%d m" % (roundi(metres / 10.0) * 10 if metres > 60.0 else roundi(metres))


func _x(bearing: float) -> float:
	return size.x * 0.5 + angle_difference(deg_to_rad(heading), deg_to_rad(bearing)) * rad_to_deg(1.0) / SWEEP * size.x


func _fade(x: float) -> float:
	return 1.0 - smoothstep(0.62, 1.0, absf(x / size.x * 2.0 - 1.0))


## Shade, strokes, letters, one after the other and not mixed: each of these is one go for the engine.
func _draw() -> void:
	draw_style_box(_ground, Rect2(size.x * 0.12, 14.0, size.x * 0.76, 58.0))
	var paper := UiStyle.color(&"paper")
	var words: Array[Array] = []
	UiSigns.stroke(self, Vector2(size.x * 0.12, 65), Vector2(size.x * 0.88, 65), 1.6, Color(paper, 0.25))
	var first := int(floorf((heading - SWEEP * 0.5) / 15.0)) * 15
	for d in range(first, first + int(SWEEP) + 30, 15):
		var bearing := posmod(d, 360)
		var x := _x(bearing)
		var fade := _fade(x)
		if fade <= 0.0:
			continue
		if NAMES.has(bearing):
			words.append([&"label", Vector2(x, 30.0), NAMES[bearing], Color(paper, (1.0 if bearing % 90 == 0 else 0.7) * fade), 80.0])
			UiSigns.stroke(self, Vector2(x, 50), Vector2(x, 65), 3.2, Color(paper, 0.9 * fade))
		else:
			UiSigns.stroke(self, Vector2(x, 56), Vector2(x, 65), 2.6, Color(paper, 0.55 * fade))
	for mark in marks:
		_draw_mark(mark, words)
	# The notch marks where the player looks.
	if _notch.points.is_empty():
		_notch.fill([Vector2(-14, 0), Vector2(14, 0), Vector2(0, 16)], UiStyle.color(&"ink", HALO)).fill([Vector2(-10, 0), Vector2(10, 0), Vector2(0, 11)], Color(paper, 0.9))
	_notch.draw(self, Transform2D(0.0, Vector2(size.x * 0.5, 0.0)))
	UiStyle.draw_words(self, words, HALO)


func _draw_mark(mark: Mark, words: Array[Array]) -> void:
	var x := _x(mark.bearing)
	var beyond := absf(x - size.x * 0.5) > size.x * 0.44
	x = clampf(x, size.x * 0.06, size.x * 0.94)
	var tint := UiStyle.color(mark.tint, mark.strength)
	if mark.danger:
		# Three strokes, like the three feet.
		for i: int in [-1, 0, 1]:
			var lean := Vector2(i * 12.0 * mark.scale, 0.0)
			UiSigns.stroke(self, Vector2(x, 72) + lean * 0.25, Vector2(x, 72 + 22.0 * mark.scale) + lean, 3.6 + mark.scale, tint)
	else:
		# Two strokes that meet above, like the point of an arrow.
		for side: float in [-1.0, 1.0]:
			UiSigns.stroke(self, Vector2(x + side * 11.0, 86), Vector2(x - side * 1.2, 72), 4.6, tint)
	if not mark.note.is_empty() and not beyond:
		words.append([&"small", Vector2(x, 104.0), mark.note, Color(tint, mark.strength * 0.95), 180.0])
