class_name WorldLayer
extends RefCounted
## One kind of scenery that is streamed in square cells around the focus (buildings,
## trees, collision, navigation ...). WorldStreamer decides when; the layer knows how.

enum { ABSENT, QUEUED, BUILDING, WAITING, READY }

## Side of a cell in metres. Must divide 8192.
var cell := 128.0
## A cell loads when any part of it is closer to the focus than this.
var reach := 300.0
## Extra distance before a loaded cell is dropped again.
var slack := 40.0
## Lower values are served first at equal distance.
var priority := 1.0
## Cells of this layer must be in place before play starts (see WorldStreamer.is_ready_at).
var essential := false
## Called on the main thread when a cell has been set up or removed.
var on_change := Callable()

var state: Dictionary[int, int] = {}


func side() -> int:
	return int(WorldData.HALF * 2.0 / cell)


func corner(key: int) -> Vector2:
	var n := side()
	return Vector2(key % n * cell - WorldData.HALF, key / n * cell - WorldData.HALF)


## False for cells that have nothing in them.
func wants(_key: int) -> bool:
	return true


## Worker thread: gather everything the cell needs without touching the scene.
func build(_key: int) -> Variant:
	return null


## Main thread: put the payload into the scene until the clock runs out.
## Returns true when the cell is finished.
func commit(_key: int, _payload: Variant, _until_usec: int) -> bool:
	return true


## Main thread: remove the cell.
func drop(_key: int) -> void:
	pass


## Called once per frame after streaming; for upkeep that follows the focus.
func update(_focus: Vector3, _delta: float) -> void:
	pass


## A graphics setting changed.
func apply_settings() -> void:
	pass


## The world is going away: give back whatever is still held.
func release() -> void:
	pass
