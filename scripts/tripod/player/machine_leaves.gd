class_name MachineLeaves
extends RefCounted
## Tree crowns, as far as cameras care: whether one stands in them, how much of a view they cover,
## and how high one has to be to pass over them and over the roofs.

## Share of a tree's height at which its crown begins.
const BEGINS := 0.2
## Trees farther from the camera than this do not hide a machine.
const MATTERS := 40.0
## Numbers per tree: x, z, radius of the crown, y of the foot, y of the top.
const NUMBERS := 5


static func _trees(at: Vector3, radius: float) -> PackedFloat32Array:
	return Game.world.call(&"get_trees", at, radius) if Game.world.has_method(&"get_trees") else PackedFloat32Array()


## Inside a crown, or hardly outside.
static func is_in(at: Vector3, room := 1.5) -> bool:
	var trees := _trees(at, 9.0)
	for i in range(0, trees.size(), NUMBERS):
		var low := lerpf(trees[i + 3], trees[i + 4], BEGINS) - room
		if at.y > low and at.y < trees[i + 4] + room and Vector2(at.x - trees[i], at.z - trees[i + 1]).length() < trees[i + 2] + room:
			return true
	return false


## 0 .. 1: how much of the view towards a point the crowns near the camera cover.
static func covers(from: Vector3, to: Vector3) -> float:
	var way := Vector2(to.x - from.x, to.z - from.z)
	var far := way.length()
	if far < 1.0:
		return 0.0
	way /= far
	var reach := minf(far, MATTERS)
	var trees := _trees(from + Vector3(way.x, 0.0, way.y) * reach * 0.5, reach * 0.5 + 5.0)
	var sum := 0.0
	for i in range(0, trees.size(), NUMBERS):
		var off := Vector2(trees[i] - from.x, trees[i + 1] - from.z)
		var along := off.dot(way)
		var wide := trees[i + 2]
		if along < -wide or along > reach:
			continue
		var beside := absf(off.cross(way))
		if beside >= wide:
			continue
		var y := lerpf(from.y, to.y, clampf(along / far, 0.0, 1.0))
		if y < lerpf(trees[i + 3], trees[i + 4], BEGINS) or y > trees[i + 4]:
			continue
		sum += (1.0 - beside / wide * 0.5) * clampf(1.6 * wide / maxf(along, 1.0), 0.0, 1.0)
	return minf(sum, 1.0)


## How high one has to be here to touch neither ground, nor crown, nor roof.
static func clear_height(at: Vector3, room := 2.0) -> float:
	var world := Game.world
	var high := maxf(world.get_height(at.x, at.z), world.get_water_height(at.x, at.z)) + 2.5
	var trees := _trees(at, 9.0)
	for i in range(0, trees.size(), NUMBERS):
		if Vector2(at.x - trees[i], at.z - trees[i + 1]).length() < trees[i + 2] + room:
			high = maxf(high, trees[i + 4] + room)
	var houses := world.get_blockers(at, 24.0)
	for i in range(0, houses.size(), 6):
		if houses[i + 5] + room > high and HarrowFooting.distance_to_box(at.x, at.z, houses, i) < room:
			high = houses[i + 5] + room
	return high
