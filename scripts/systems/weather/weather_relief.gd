class_name WeatherRelief
extends RefCounted
## Heights of the ground around one spot, read once on the main thread so that a
## bolt built on a worker thread knows where the land is.

const CELLS := 8
const STEP := 36.0

var _corner := Vector2.ZERO
var _heights := PackedFloat32Array()


static func around(spot: Vector3) -> WeatherRelief:
	var relief := WeatherRelief.new()
	relief._corner = Vector2(spot.x, spot.z) - Vector2.ONE * (CELLS * STEP * 0.5)
	relief._heights.resize((CELLS + 1) * (CELLS + 1))
	for z in CELLS + 1:
		for x in CELLS + 1:
			var at := relief._corner + Vector2(x, z) * STEP
			relief._heights[z * (CELLS + 1) + x] = Game.world.get_height(at.x, at.y)
	return relief


## Height of the ground; beyond the edge that of the nearest point known.
func height(x: float, z: float) -> float:
	var at := ((Vector2(x, z) - _corner) / STEP).clamp(Vector2.ZERO, Vector2.ONE * (CELLS - 0.001))
	var cell := Vector2i(at)
	var part := at - Vector2(cell)
	var i := cell.y * (CELLS + 1) + cell.x
	return lerpf(lerpf(_heights[i], _heights[i + 1], part.x),
		lerpf(_heights[i + CELLS + 1], _heights[i + CELLS + 2], part.x), part.y)
