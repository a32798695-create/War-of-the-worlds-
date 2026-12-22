class_name UiCompass
extends Control
## A strip of the horizon at the top of the picture: bearings, the way to the
## current goal, and the direction of machines the player has seen or heard.

## Degrees of the horizon shown across the strip.
const SWEEP := 140.0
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


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(760, 74)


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


func _stroke(from: Vector2, to: Vector2, tint: Color, width: float) -> void:
	var along := (to - from).normalized() * 1.5
	draw_line(from - along, to + along, UiStyle.color(&"ink", tint.a * HALO), width + 3.0)
	draw_line(from, to, tint, width, true)


func _draw() -> void:
	var paper := UiStyle.color(&"paper")
	var first := int(floorf((heading - SWEEP * 0.5) / 15.0)) * 15
	for d in range(first, first + int(SWEEP) + 30, 15):
		var bearing := posmod(d, 360)
		var x := _x(bearing)
		var fade := _fade(x)
		if fade <= 0.0:
			continue
		if NAMES.has(bearing):
			var major := bearing % 90 == 0
			UiStyle.draw_text(self, &"label" if major else &"small", Vector2(x - 30.0, 14.0), NAMES[bearing], Color(paper, (1.0 if major else 0.75) * fade), HORIZONTAL_ALIGNMENT_CENTER, 60.0, HALO)
			_stroke(Vector2(x, 28), Vector2(x, 38), Color(paper, 0.9 * fade), 2.0)
		else:
			_stroke(Vector2(x, 32), Vector2(x, 38), Color(paper, 0.5 * fade), 1.5)
	draw_line(Vector2(size.x * 0.12, 38.5), Vector2(size.x * 0.88, 38.5), Color(paper, 0.16), UiStyle.hair(self))
	for mark in marks:
		_draw_mark(mark)
	# The notch marks where the player looks.
	draw_colored_polygon(PackedVector2Array([Vector2(size.x * 0.5 - 9, 0), Vector2(size.x * 0.5 + 9, 0), Vector2(size.x * 0.5, 10.5)]), UiStyle.color(&"ink", HALO))
	draw_colored_polygon(PackedVector2Array([Vector2(size.x * 0.5 - 6, 0), Vector2(size.x * 0.5 + 6, 0), Vector2(size.x * 0.5, 7)]), Color(paper, 0.9))


func _draw_mark(mark: Mark) -> void:
	var x := _x(mark.bearing)
	var beyond := absf(x - size.x * 0.5) > size.x * 0.44
	x = clampf(x, size.x * 0.06, size.x * 0.94)
	var tint := UiStyle.color(mark.tint, mark.strength)
	if mark.danger:
		# Three strokes, like the three feet.
		for i: int in [-1, 0, 1]:
			var lean := Vector2(i * 8.0 * mark.scale, 0.0)
			_stroke(Vector2(x, 44) + lean * 0.25, Vector2(x, 44 + 15.0 * mark.scale) + lean, tint, 2.4 + mark.scale)
	else:
		var tip := Vector2(x, 41)
		draw_colored_polygon(PackedVector2Array([tip + Vector2(0, -3), tip + Vector2(10, 13), tip + Vector2(0, 10.5), tip + Vector2(-10, 13)]), UiStyle.color(&"ink", mark.strength * HALO))
		draw_colored_polygon(PackedVector2Array([tip, tip + Vector2(7, 11), tip + Vector2(0, 8), tip + Vector2(-7, 11)]), tint)
	if not mark.note.is_empty() and not beyond:
		UiStyle.draw_text(self, &"small", Vector2(x - 60.0, 65.0), mark.note, Color(tint, mark.strength * 0.9), HORIZONTAL_ALIGNMENT_CENTER, 120.0, HALO)
