class_name MachineLeaves
extends RefCounted
## Tree crowns, as far as cameras care: whether one stands in them, how much of a view they cover,
## and how high one has to be to pass over them and over the roofs.
##
## The world is asked for a wide circle and seldom; whoever moves a few metres gets the same list.

## Share of a tree's height at which its crown begins.
const BEGINS := 0.2
## Trees farther from the camera than this do not hide a machine, whose bell and shoulders are so
## wide to either side.
const MATTERS := 40.0
const WIDE := 13.0
## Metres round the place that are asked for, metres it may move and seconds that may pass until
## the next question.
const ASKS := 46.0
const STAYS := 6.0
const KEEPS := 0.6
## Numbers per tree: x, z, radius of the crown, y of the foot, y of the top.
const NUMBERS := 5

var _middle := Vector2.INF
var _asked := 0
var _list := PackedFloat32Array()


func _trees(at: Vector3) -> PackedFloat32Array:
	var here := Vector2(at.x, at.z)
	var now := Time.get_ticks_msec()
	if here.distance_to(_middle) > STAYS or now - _asked > int(KEEPS * 1000.0):
		_middle = here
		_asked = now
		_list = Game.world.get_trees(at, ASKS)
	return _list


## Inside a crown, or hardly outside.
func is_in(at: Vector3, room := 1.5) -> bool:
	var trees := _trees(at)
	for i in range(0, trees.size(), NUMBERS):
		var low := lerpf(trees[i + 3], trees[i + 4], BEGINS) - room
		if at.y > low and at.y < trees[i + 4] + room and Vector2(at.x - trees[i], at.z - trees[i + 1]).length() < trees[i + 2] + room:
			return true
	return false


## 0 .. 1: how much of a machine whose middle is there is hidden behind the crowns near the camera.
func covers(from: Vector3, to: Vector3) -> float:
	var way := Vector2(to.x - from.x, to.z - from.z)
	var far := way.length()
	if far < 1.0:
		return 0.0
	way /= far
	var reach := minf(far, MATTERS)
	var trees := _trees(from)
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
		# As wide as the tree looks from here, against the machine behind it.
		sum += (1.0 - beside / wide * 0.5) * clampf(wide * far / (WIDE * maxf(along, 1.0)), 0.0, 1.0)
	return minf(sum, 1.0)


## How high one has to be here to touch neither ground, nor crown, nor roof.
func clear_height(at: Vector3, room := 2.0) -> float:
	var world := Game.world
	var high := maxf(world.get_height(at.x, at.z), world.get_water_height(at.x, at.z)) + 2.5
	var trees := _trees(at)
	for i in range(0, trees.size(), NUMBERS):
		if Vector2(at.x - trees[i], at.z - trees[i + 1]).length() < trees[i + 2] + room:
			high = maxf(high, trees[i + 4] + room)
	var houses := world.get_blockers(at, 24.0)
	for i in range(0, houses.size(), 6):
		if houses[i + 5] + room > high and HarrowFooting.distance_to_box(at.x, at.z, houses, i) < room:
			high = houses[i + 5] + room
	return high
