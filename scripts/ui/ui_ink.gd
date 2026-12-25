class_name UiInk
extends RefCounted
## Strokes and dots with soft edges that reach the engine in one piece. The engine draws every smooth arc
## or line in three steps of its own; a drawing that changes in each picture would cost dozens of them.
## Make the shape once, then draw it wherever it is needed.

## Width of the soft edge in design pixels.
const SOFT := 1.4

var points := PackedVector2Array()
var colors := PackedColorArray()
var indices := PackedInt32Array()


## A line through some points, so wide.
func stroke(line: PackedVector2Array, width: float, color: Color) -> UiInk:
	var from := points.size()
	var clear := Color(color, 0.0)
	var last := line.size() - 1
	# One row before and one behind the line fade out its ends.
	for i in range(-1, line.size() + 1):
		var here := clampi(i, 0, last)
		var along := (line[mini(here + 1, last)] - line[maxi(here - 1, 0)]).normalized()
		var at := line[here] + along * (SOFT * (i - here))
		var out := along.orthogonal()
		var edge := color if i == here else clear
		points.append_array([at + out * (width * 0.5 + SOFT), at + out * width * 0.5, at - out * width * 0.5, at - out * (width * 0.5 + SOFT)])
		colors.append_array([clear, edge, edge, clear])
	for row in line.size() + 1:
		var a := from + row * 4
		for i in 3:
			indices.append_array([a + i, a + i + 1, a + i + 4, a + i + 1, a + i + 5, a + i + 4])
	return self


## Part of a circle about the origin, from one angle to another.
func arc(radius: float, from: float, to: float, width: float, color: Color, steps := 16) -> UiInk:
	var line := PackedVector2Array()
	for i in steps + 1:
		line.append(Vector2.from_angle(lerpf(from, to, float(i) / steps)) * radius)
	return stroke(line, width, color)


## A flat shape that bulges outwards everywhere, with hard edges.
func fill(shape: PackedVector2Array, color: Color) -> UiInk:
	var from := points.size()
	points.append_array(shape)
	for i in shape.size():
		colors.append(color)
	for i in range(2, shape.size()):
		indices.append_array([from, from + i - 1, from + i])
	return self


func dot(at: Vector2, radius: float, color: Color, steps := 16) -> UiInk:
	var from := points.size()
	points.append(at)
	colors.append(color)
	for i in steps:
		var out := Vector2.from_angle(TAU * i / steps)
		points.append_array([at + out * (radius - SOFT * 0.5), at + out * (radius + SOFT * 0.5)])
		colors.append_array([color, Color(color, 0.0)])
		var a := from + 1 + i * 2
		var b := from + 1 + (i + 1) % steps * 2
		indices.append_array([from, a, b, a, a + 1, b, a + 1, b + 1, b])
	return self


## Another drawing on top of this one, moved and turned.
func add(other: UiInk, place := Transform2D.IDENTITY) -> UiInk:
	var from := points.size()
	points.append_array(place * other.points)
	colors.append_array(other.colors)
	for index in other.indices:
		indices.append(from + index)
	return self


## Draw it in _draw(), moved and turned. moved: the same points somewhere else, when its parts wander.
func draw(on: CanvasItem, place := Transform2D.IDENTITY, moved := points) -> void:
	RenderingServer.canvas_item_add_triangle_array(on.get_canvas_item(), indices, place * moved, colors)
